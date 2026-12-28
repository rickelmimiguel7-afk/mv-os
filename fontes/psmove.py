"""Central do PS Move: acende a esfera, mostra a bateria e calibra. Fala direto com /dev/hidraw*.
Pelo cabo USB o controle carrega e aceita a cor, mas NAO manda leitura: bateria e sensores so pelo Bluetooth."""
import json, os, re, select, threading, time

SYS = "/sys/class/hidraw"
MODELOS = {0x03D5: "PS Move (PS3)", 0x0C5E: "PS Move (PS4)"}
PADRAO = {"ligada": False, "cor": "#ff00aa", "brilho": 100, "usar": False}  # usar: so mexe na luz depois que o dono escolher
BATERIA = {0: "menos de 20%", 1: "20%", 2: "40%", 3: "60%", 4: "80%", 5: "cheia", 0xEE: "carregando", 0xEF: "cheia"}
NIVEL = {0: 10, 1: 20, 2: 40, 3: 60, 4: 80, 5: 100, 0xEF: 100}  # o controle so informa em degraus
trava = threading.Lock()
arquivo = None
vivos = {}  # controles vistos pelo Bluetooth: id -> (bateria, quando)


def controles():
    achados = []
    for n in sorted(os.listdir(SYS)) if os.path.isdir(SYS) else []:
        try:
            with open(f"{SYS}/{n}/device/uevent") as f:
                u = dict(l.strip().split("=", 1) for l in f if "=" in l)
            bus, vendedor, produto = (int(x, 16) for x in u["HID_ID"].split(":"))
        except (OSError, ValueError, KeyError):
            continue
        if vendedor == 0x054C and produto in MODELOS:
            achados.append({"id": n, "chave": (u.get("HID_UNIQ") or n).lower(), "modelo": MODELOS[produto], "zcm2": produto == 0x0C5E, "ligacao": "bluetooth" if bus == 5 else "usb"})
    return achados


def ler_tudo():
    try:
        with open(arquivo, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def gravar(d):
    with open(arquivo + ".tmp", "w", encoding="utf-8") as f:
        json.dump(d, f)
    os.replace(arquivo + ".tmp", arquivo)


def luz():
    return {**PADRAO, **ler_tudo().get("luz", {})}


def relatorio_luz(c):
    """Relatorio 0x06 do psmoveapi: tipo, zero, r, g, b, 0, vibracao, 0, 0."""
    q = c["brilho"] / 100 if c["ligada"] else 0
    return bytes([0x06, 0, *(round(int(c["cor"][i:i + 2], 16) * q) for i in (1, 3, 5)), 0, 0, 0, 0])


def abrir(i):
    return os.open("/dev/" + i, os.O_RDWR | os.O_NONBLOCK)


def acender(c):
    """Devolve a mensagem de erro, ou vazio se deu certo."""
    erro = ""
    for m in controles():
        try:
            fd = abrir(m["id"])
            try:
                os.write(fd, relatorio_luz(c))
            finally:
                os.close(fd)
        except PermissionError:
            erro = "O painel não tem permissão pra falar com o controle. Tira o cabo e coloca de novo."
        except OSError as e:
            erro = "O controle não respondeu: " + (e.strerror or "erro")
    return erro


def amostras(i, quantas, prazo):
    """Le os relatorios de entrada (so chegam pelo Bluetooth)."""
    fd, fim, l = abrir(i), time.monotonic() + prazo, []
    try:
        while len(l) < quantas and time.monotonic() < fim:
            if select.select([fd], [], [], 0.2)[0]:
                d = os.read(fd, 64)
                if len(d) >= 37 and d[0] == 0x01:
                    l.append(d)
    finally:
        os.close(fd)
    return l


def vetor(d, inicio, zcm2):
    v = [d[inicio + k] | d[inicio + k + 1] << 8 for k in (0, 2, 4)]
    return [x - 0x10000 if x & 0x8000 else x for x in v] if zcm2 else [x - 0x8000 for x in v]


def calibrar(i):
    """Zera o giroscopio com o controle parado."""
    m = next((m for m in controles() if m["id"] == i), None)
    if not m:
        raise ValueError("Esse controle não está mais conectado.")
    if m["ligacao"] != "bluetooth":
        raise ValueError("Pra calibrar, o controle precisa estar no Bluetooth. Pelo cabo ele não manda os sensores.")
    try:
        l = amostras(i, 200, 6)
    except OSError:
        raise ValueError("Não deu pra ler o controle.")
    if len(l) < 50:
        raise ValueError("O controle não mandou leituras. Aperta o botão PS e tenta de novo.")
    eixos = list(zip(*(vetor(d, 25, m["zcm2"]) for d in l)))
    media = [sum(e) / len(e) for e in eixos]
    desvio = [(sum((x - a) ** 2 for x in e) / len(e)) ** 0.5 for e, a in zip(eixos, media)]
    if max(desvio) > 60:
        raise ValueError("O controle se mexeu. Deixa ele parado na mesa e tenta de novo.")
    r = {"giro": [round(x, 1) for x in media], "tremor": round(max(desvio), 1), "quando": int(time.time())}
    with trava:
        d = ler_tudo()
        d.setdefault("calibracao", {})[m["chave"]] = r
        gravar(d)
    return r


def achar_bluetooth(i):
    m = next((m for m in controles() if m["id"] == i), None)
    if not m or m["ligacao"] != "bluetooth":
        raise ValueError("Isso só funciona com o controle no Bluetooth.")
    return m


def testar(i):
    """Uma leitura dos sensores, ja descontando a calibracao."""
    m = achar_bluetooth(i)
    try:
        l = amostras(i, 1, 2)
    except OSError:
        l = []
    if not l:
        raise ValueError("O controle não mandou leitura. Aperta o botão PS e tenta de novo.")
    zero = ler_tudo().get("calibracao", {}).get(m["chave"], {}).get("giro", [0, 0, 0])
    return {"acel": vetor(l[0], 13, m["zcm2"]), "giro": [round(v - z) for v, z in zip(vetor(l[0], 25, m["zcm2"]), zero)], "gatilho": l[0][6]}


def apagar_calibracao(i):
    m = next((m for m in controles() if m["id"] == i), None)
    if not m:
        raise ValueError("Esse controle não está mais conectado.")
    with trava:
        d = ler_tudo()
        d.get("calibracao", {}).pop(m["chave"], None)
        gravar(d)


def mudar(d):
    with trava:
        t = ler_tudo()
        c = {**PADRAO, **t.get("luz", {})}
        if isinstance(d.get("ligada"), bool):
            c["ligada"] = d["ligada"]
        if re.fullmatch(r"#[0-9a-f]{6}", str(d.get("cor", ""))):
            c["cor"] = d["cor"]
        if isinstance(d.get("brilho"), int) and 5 <= d["brilho"] <= 100:
            c["brilho"] = d["brilho"]
        c["usar"] = True
        t["luz"] = c
        gravar(t)
    return acender(c)


def ver():
    t, agora = ler_tudo(), time.time()
    l = []
    for m in controles():
        bat, quando = vivos.get(m["chave"], (None, 0))
        atual = bat if m["ligacao"] == "bluetooth" and agora - quando < 30 else None
        l.append({**m, "nivel": NIVEL.get(atual), "ultimo": t.get("nivel", {}).get(m["chave"]), "calibracao": t.get("calibracao", {}).get(m["chave"])})
    return {"controles": l, "luz": {**PADRAO, **t.get("luz", {})}}


def rodar():
    """O controle apaga a esfera sozinho em poucos segundos, entao a cor precisa ser reenviada."""
    volta = 0
    while True:
        time.sleep(2)
        try:
            c = luz()
            if c["usar"] and c["ligada"]:
                acender(c)
            if volta % 5 == 0:
                for m in controles():
                    if m["ligacao"] == "bluetooth":
                        l = amostras(m["id"], 1, 0.5)
                        if l:
                            vivos[m["chave"]] = (l[0][12], time.time())
                            if l[0][12] in NIVEL:  # lembra o ultimo nivel pra mostrar quando estiver no cabo
                                with trava:
                                    d = ler_tudo()
                                    d.setdefault("nivel", {})[m["chave"]] = {"pct": NIVEL[l[0][12]], "quando": int(time.time())}
                                    gravar(d)
            volta += 1
        except (OSError, ValueError, KeyError):
            pass


def iniciar(dados):
    global arquivo
    arquivo = os.path.join(dados, "psmove.json")
    threading.Thread(target=rodar, daemon=True).start()
