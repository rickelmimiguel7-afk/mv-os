#!/usr/bin/python3 -IXutf8
"""Unica parte do MV OS que roda como root. So aceita as acoes desta lista e confere tudo que recebe.
Os apps nunca recebem modo privilegiado, o socket do Docker nem pastas do sistema."""
import datetime, json, os, pwd, shutil, re, socket, subprocess, sys, time, urllib.error, urllib.request

DOCKER = "/usr/bin/docker"
BASE = "/opt/liquidos"
SPECS = "/var/lib/liquidos-apps"
ARQUIVOS = "/srv/liquidos/arquivos"
ID = re.compile(r"[a-z0-9][a-z0-9-]{0,39}")
IMAGEM = re.compile(r"[a-z0-9]([a-z0-9._:/-]{0,180}[a-z0-9])?(:[A-Za-z0-9_][A-Za-z0-9._-]{0,127})?")
os.umask(0o077)


def falha(msg):
    print("ERRO " + msg, flush=True)
    sys.exit(1)


def rodar(*args, ok=True, tempo=120):
    try:
        r = subprocess.run([DOCKER, *args], capture_output=True, text=True, timeout=tempo)
    except FileNotFoundError:
        falha("O Docker não está instalado.")
    except subprocess.TimeoutExpired:
        falha("O Docker demorou demais pra responder.")
    if ok and r.returncode:
        falha((r.stderr.strip().splitlines() or ["O Docker recusou o pedido."])[-1][:300])
    return r


def catalogo():
    with open(BASE + "/catalogo.json", encoding="utf-8") as f:
        return {a["id"]: a for a in json.load(f)}


def spec(app):
    try:
        with open(f"{SPECS}/{app}.json", encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        falha("Esse app não está instalado.")


def existe(nome):
    return rodar("container", "inspect", nome, ok=False).returncode == 0


def porta_livre(p):
    for fam, end in ((socket.AF_INET, "0.0.0.0"), (socket.AF_INET6, "::")):
        try:
            with socket.socket(fam, socket.SOCK_STREAM) as s:
                s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                if fam == socket.AF_INET6:
                    s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
                s.bind((end, p))
        except OSError as e:
            if e.errno == 98:
                return False
    return True


def baixar(imagem):
    print("FASE baixando", flush=True)
    p = subprocess.Popen([DOCKER, "pull", imagem], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    todas, prontas, ultima = set(), set(), ""
    for linha in p.stdout:
        ultima = linha.strip() or ultima
        m = re.match(r"([0-9a-f]{12}): (.+)", linha.strip())
        if m:
            todas.add(m[1])
            if m[2].startswith(("Pull complete", "Already exists")):
                prontas.add(m[1])
            print("PCT", int(100 * len(prontas) / len(todas)), flush=True)
    if p.wait():
        falha("Não deu pra baixar: " + ultima[:300])


def criar(s):
    args = ["run", "-d", "--name", "liquid-" + s["id"], "--label", "liquidos=1", "--restart", "unless-stopped",
            "--security-opt", "no-new-privileges", "--memory", s["mem"], "--pids-limit", "512",
            "--log-opt", "max-size=5m", "--log-opt", "max-file=2", "-e", "TZ=America/Sao_Paulo",
            "-p", f"{s['porta']}:{s['interna']}"]
    for i, destino in enumerate(s["volumes"]):
        args += ["-v", f"liquid-{s['id']}-{i}:{destino}"]
    for pasta, destino in s.get("pastas", {}).items():
        args += ["-v", f"{ARQUIVOS}/{pasta}:{destino}:ro"]
    for e in s.get("env", []):
        args += ["-e", e]
    return rodar(*args, s["imagem"], ok=False)


def instalar(app):
    if app:
        s = catalogo().get(app) or falha("Esse app não está na loja.")
    else:
        d = json.loads(sys.stdin.read(20000))
        nome = str(d.get("nome", "")).strip()[:24]
        slug = re.sub(r"[^a-z0-9]+", "-", nome.lower()).strip("-")[:30]
        img = str(d.get("imagem", "")).strip()
        if not slug:
            falha("Coloca um nome com letras ou números.")
        if not IMAGEM.fullmatch(img):
            falha("O nome da imagem não parece certo. Exemplo: nginx:latest")
        try:
            interna, porta = int(d["interna"]), int(d.get("porta") or 8110)
        except (KeyError, ValueError, TypeError):
            falha("As portas precisam ser números.")
        if not 1 <= interna <= 65535 or not 1024 <= porta <= 65000:
            falha("A porta do app vai de 1 a 65535, e a do servidor de 1024 a 65000.")
        dados = str(d.get("dados", "")).strip()
        if dados and (not re.fullmatch(r"/[A-Za-z0-9._/-]{1,200}", dados) or ".." in dados):
            falha("A pasta de dados precisa ser um caminho tipo /data")
        env = [l.strip() for l in str(d.get("env", "")).splitlines() if l.strip()]
        if len(env) > 40 or any(not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=[^\0]*", e) for e in env):
            falha("As variáveis precisam ser no formato NOME=valor, uma por linha.")
        s = {"id": "x-" + slug, "nome": nome, "imagem": img, "interna": interna, "porta": porta,
             "volumes": [dados] if dados else [], "env": env, "mem": "1g", "tipo": "Docker"}
    if not ID.fullmatch(s["id"]) or existe("liquid-" + s["id"]):
        falha("Esse app já está instalado.")
    baixar(s["imagem"])
    print("FASE ligando", flush=True)
    for p in range(s["porta"], s["porta"] + 30):
        if porta_livre(p):
            s["porta"] = p
            break
    else:
        falha("Não achei uma porta livre pra esse app.")
    r = criar(s)
    if r.returncode:
        rodar("rm", "-f", "liquid-" + s["id"], ok=False)
        falha(r.stderr.strip().splitlines()[-1][:300])
    os.makedirs(SPECS, exist_ok=True)
    with open(f"{SPECS}/{s['id']}.json", "w", encoding="utf-8") as f:
        json.dump(s, f, ensure_ascii=False)


def atualizar(app):
    s, nome = spec(app), "liquid-" + app
    baixar(s["imagem"])
    print("FASE ligando", flush=True)
    rodar("rm", "-f", nome + "-antigo", ok=False)
    rodar("stop", nome)
    rodar("rename", nome, nome + "-antigo")
    r = criar(s)
    if r.returncode:  # volta pra versao que funcionava
        rodar("rm", "-f", nome, ok=False)
        rodar("rename", nome + "-antigo", nome)
        rodar("start", nome)
        falha("A versão nova não ligou, então deixei a antiga: " + r.stderr.strip()[-200:])
    rodar("rm", nome + "-antigo", ok=False)
    rodar("image", "prune", "-f", ok=False)


def remover(app, apagar):
    s = spec(app)
    rodar("rm", "-f", "liquid-" + app)
    if apagar:
        for i in range(len(s["volumes"])):
            rodar("volume", "rm", f"liquid-{app}-{i}", ok=False)
    rodar("image", "rm", s["imagem"], ok=False)
    os.remove(f"{SPECS}/{app}.json")


def lista():
    r = rodar("ps", "-a", "--filter", "label=liquidos=1", "--format", "{{.Names}}\t{{.State}}\t{{.Status}}", tempo=15)
    estados = {l.split("\t")[0]: l.split("\t")[1:] for l in r.stdout.splitlines()}
    saida = []
    for arq in sorted(os.listdir(SPECS)) if os.path.isdir(SPECS) else []:
        if arq.endswith(".json"):
            s = spec(arq[:-5])
            e = estados.get("liquid-" + s["id"], ["sumiu", ""])
            saida.append({k: s.get(k) for k in ("id", "nome", "porta", "tipo", "icone", "cor", "imagem")} | {"estado": e[0], "texto": e[1]})
    print(json.dumps(saida, ensure_ascii=False))


def tamanhos():
    grupos = {"docker": ["/var/lib/docker", "/var/lib/containerd"],
              "nextcloud": ["/var/snap/nextcloud"], "minecraft": ["/var/opt/minecraft"]}
    saida = {}
    for nome, pastas in grupos.items():
        pastas = [p for p in pastas if os.path.isdir(p)]
        r = subprocess.run(["/usr/bin/nice", "-n", "15", "/usr/bin/du", "-sxc", "-B1", *pastas],
                           capture_output=True, text=True) if pastas else None
        saida[nome] = int(r.stdout.splitlines()[-1].split()[0]) if r and r.stdout else 0
    print(json.dumps(saida))


def progresso(pct, etapa, erro=""):
    """O painel le esse arquivo pra mostrar a barra da atualizacao."""
    tmp = "/run/mvos-atualizacao.tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"pct": pct, "etapa": etapa, "erro": erro, "quando": time.time()}, f, ensure_ascii=False)
    os.chmod(tmp, 0o644)
    os.replace(tmp, "/run/mvos-atualizacao.json")


def baixar_painel(mostrar=False):
    """Baixa o instalador do repositorio que o dono definiu no terminal. O painel nao consegue trocar esse endereco."""
    try:
        with open("/etc/liquidos-repo") as f:
            repo = f.read().strip()
    except FileNotFoundError:
        return "", b""
    if not re.fullmatch(r"[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}", repo):
        falha("O repositório configurado não é válido.")
    url = f"https://raw.githubusercontent.com/{repo}/HEAD/instalar-mv-os.sh?t={int(time.time())}"
    try:
        with urllib.request.urlopen(url, timeout=30) as r:
            total, dados = int(r.headers.get("Content-Length") or 0), b""
            while len(dados) <= 5_000_000 and (b := r.read(16384)):
                dados += b
                if mostrar and total:
                    progresso(min(25, int(25 * len(dados) / total)), "Baixando a versão nova")
    except urllib.error.HTTPError as e:
        falha("Não achei o instalar-mv-os.sh no GitHub. O repositório é público?" if e.code == 404 else f"O GitHub respondeu com erro {e.code}.")
    except OSError:
        falha("Não consegui falar com o GitHub. Tenta de novo daqui a pouco.")
    linhas = dados.rstrip().splitlines()
    if len(dados) > 5_000_000 or not dados.startswith(b"#!/usr/bin/env bash\n# MV OS ") or linhas[-1] != b"# FIM DO MV OS":
        falha("O arquivo no GitHub está incompleto ou não é do MV OS.")
    return repo, dados


VOLTAR = r"""
A=/opt/liquidos; V=$A.anterior; S=$A.saindo
responde() { for _ in $(seq 20); do sleep 1; /usr/bin/python3 -c "import urllib.request as u; u.build_opener(u.ProxyHandler({})).open('http://127.0.0.1:8090/', timeout=3)" 2>/dev/null && return 0; done; return 1; }
[ -f "$V/server.py" ] || exit 1
rm -rf "$S"; mv "$A" "$S" || exit 1
mv "$V" "$A" || { mv "$S" "$A"; exit 1; }
systemctl restart liquidos
if responde; then mv "$S" "$V"; else mv "$A" "$V"; mv "$S" "$A"; systemctl restart liquidos; fi
"""


def voltar_versao():
    """Troca a versao atual pela anterior. Se a anterior nao ligar, desfaz sozinho."""
    if not os.path.isfile(BASE + ".anterior/server.py"):
        falha("Não tem versão anterior guardada.")
    r = subprocess.run(["/usr/bin/systemd-run", "--on-active=2", "--unit=liquidos-voltar", "--collect", "/bin/bash", "-c", VOLTAR], capture_output=True, text=True)
    if r.returncode:
        falha("Não deu pra voltar: " + r.stderr.strip()[-200:])


def registro_painel():
    r = subprocess.run(["/usr/bin/journalctl", "-u", "liquidos", "-n", "60", "--no-pager", "-o", "short-iso"], capture_output=True, text=True)
    print(r.stdout[-8000:])


def versao_de(texto, padrao):
    m = re.search(padrao, texto, re.M)
    return m[1] if m else "0"


def comparar(mostrar=False):
    with open(BASE + "/server.py", encoding="utf-8") as f:
        atual = versao_de(f.read(), r'^VERSAO = "([0-9.]+)"')
    repo, dados = baixar_painel(mostrar)
    topo = dados[:4000].decode("utf-8", "replace")
    nova = versao_de(topo, r"^# MV OS ([0-9]+(?:\.[0-9]+)*) ")
    partes = lambda v: [int(x) for x in v.split(".")]
    return {"repo": repo, "atual": atual, "nova": nova if repo else "", "tem": bool(repo) and partes(nova) > partes(atual),
            "notas": re.findall(r"^# Novidade: (.{1,200})$", topo, re.M)[:10]}, dados


def atualizar_painel():
    progresso(0, "Falando com o GitHub")
    info, dados = comparar(True)
    if not info["tem"]:
        falha("Você já está na versão mais nova.")
    progresso(28, "Conferindo o arquivo")
    os.makedirs(SPECS, exist_ok=True)
    arq = SPECS + "/instalador-novo.sh"
    with open(arq, "wb") as f:
        f.write(dados)
    if subprocess.run(["/bin/bash", "-n", arq], capture_output=True).returncode:
        falha("O instalador novo está com erro, então não mexi em nada.")
    # Roda fora do servico do painel, porque ele vai ser reiniciado no meio
    r = subprocess.run(["/usr/bin/systemd-run", "--unit=liquidos-atualizar", "--collect", "/bin/bash", arq, "--auto"], capture_output=True, text=True)
    if r.returncode:
        falha("A atualização não começou: " + r.stderr.strip()[-200:])


# ---------- backup no HD externo ----------
MV = "/var/lib/mvos"
PONTO = "/run/mvos-backup"
UUID = re.compile(r"[A-Za-z0-9-]{4,40}")
FONTES = {
    "arquivos": [ARQUIVOS, "/srv/liquidos/membros"],
    "minecraft": ["/var/opt/minecraft/crafty/crafty-4/servers", "/var/opt/minecraft/crafty/crafty-4/backups", "/var/opt/minecraft/crafty/crafty-4/app/config"],
    "nextcloud": ["/var/snap/nextcloud/common/nextcloud/data"],
}


def ler_json(nome):
    try:
        with open(f"{MV}/{nome}.json", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def por_json(nome, dados):
    os.makedirs(MV, exist_ok=True)
    with open(f"{MV}/{nome}.tmp", "w", encoding="utf-8") as f:
        json.dump(dados, f, ensure_ascii=False)
    os.replace(f"{MV}/{nome}.tmp", f"{MV}/{nome}.json")


def externos():
    """Particoes de HD ou pendrive USB. Nunca devolve nada do disco onde o sistema esta."""
    r = subprocess.run(["/usr/bin/lsblk", "-J", "-b", "-o", "NAME,SIZE,TYPE,MODEL,TRAN,FSTYPE,UUID,LABEL,MOUNTPOINTS"], capture_output=True, text=True)
    saida = []
    for d in json.loads(r.stdout or '{"blockdevices":[]}')["blockdevices"]:
        partes = d.get("children") or [d]
        em_uso = any(m and m != PONTO for p in partes for m in p.get("mountpoints") or [])
        if d.get("tran") != "usb" or em_uso:
            continue
        for p in partes:
            if p.get("fstype") in ("ext4", "exfat", "ntfs", "btrfs") and UUID.fullmatch(p.get("uuid") or ""):
                saida.append({"uuid": p["uuid"], "nome": (p.get("label") or d.get("model") or p["name"]).strip(), "t": p["size"], "fs": p["fstype"]})
    return saida


def desmontar():
    if os.path.ismount(PONTO):
        subprocess.run(["/usr/bin/sync"])
        subprocess.run(["/usr/bin/umount", PONTO], capture_output=True)


def montar(uuid):
    d = next((x for x in externos() if x["uuid"] == uuid), None) or falha("O HD do backup não está conectado.")
    os.makedirs(PONTO, exist_ok=True)
    desmontar()
    fs = "ntfs3" if d["fs"] == "ntfs" else d["fs"]
    r = subprocess.run(["/usr/bin/mount", "-t", fs, "-o", "nosuid,nodev,noexec", "/dev/disk/by-uuid/" + uuid, PONTO], capture_output=True, text=True)
    if r.returncode:
        falha("Não consegui abrir o HD: " + r.stderr.strip()[-200:])


def copiar(origem, destino, antigos):
    os.makedirs(destino, exist_ok=True)
    r = subprocess.run(["/usr/bin/nice", "-n", "15", "/usr/bin/ionice", "-c3", "/usr/bin/rsync", "-rt", "--no-links", "--modify-window=2", "--delete-delay",
                        "--backup", "--backup-dir=" + antigos, origem.rstrip("/") + "/", destino + "/"], capture_output=True, text=True)
    if r.returncode in (23, 24):
        return "Alguns arquivos não puderam ser copiados."
    if r.returncode:
        raise RuntimeError("O HD está cheio." if "No space left" in r.stderr else (r.stderr.strip().splitlines() or ["A cópia parou."])[-1][:200])
    return ""


def exportar_nextcloud(raiz, antigos):
    """Banco de dados e configuracao, sem os quais as fotos voltam mas as contas nao."""
    pasta = "/var/snap/nextcloud/common/backups"
    antes = set(os.listdir(pasta)) if os.path.isdir(pasta) else set()
    r = subprocess.run(["/snap/bin/nextcloud.export", "-abc"], capture_output=True, text=True, timeout=3600)
    novas = sorted(set(os.listdir(pasta)) - antes) if os.path.isdir(pasta) else []
    try:
        if r.returncode or not novas:
            return "As contas e configurações do Nextcloud não foram copiadas, só os arquivos."
        return copiar(f"{pasta}/{novas[-1]}", raiz + "/nextcloud/contas", antigos + "/nextcloud/contas")
    finally:
        for n in novas:
            shutil.rmtree(f"{pasta}/{n}", ignore_errors=True)


def backup_rodar():
    cfg, inicio = ler_json("backup"), time.time()
    st = {"rodando": True, "inicio": inicio, "etapa": "abrindo o HD", "ultimo_ok": ler_json("backup-estado").get("ultimo_ok")}
    por_json("backup-estado", st)
    avisos, erro = [], ""
    try:
        montar(cfg.get("uuid", ""))
        raiz = PONTO + "/MV OS Backup"
        antigos = f"{raiz}/_versoes antigas/{datetime.date.today()}"
        for nome in cfg.get("itens", []):
            por_json("backup-estado", {**st, "etapa": "copiando " + {"arquivos": "seus arquivos", "minecraft": "o Minecraft", "nextcloud": "o Nextcloud"}[nome]})
            for origem in FONTES[nome]:
                if os.path.isdir(origem):
                    sub = nome if len(FONTES[nome]) == 1 else f"{nome}/{os.path.basename(origem)}"
                    if nome == "arquivos":
                        sub = "arquivos" if origem == ARQUIVOS else "contas da familia"
                    if nome == "nextcloud":
                        sub = "nextcloud/data"
                    avisos.append(copiar(origem, f"{raiz}/{sub}", f"{antigos}/{sub}"))
                elif nome == "nextcloud":
                    raise RuntimeError("Não achei a pasta de fotos do Nextcloud.")
            if nome == "nextcloud":
                avisos.append(exportar_nextcloud(raiz, antigos))
        limite = datetime.date.today() - datetime.timedelta(days=30)
        velhas = f"{raiz}/_versoes antigas"
        for d in os.listdir(velhas) if os.path.isdir(velhas) else []:
            if re.fullmatch(r"\d{4}-\d\d-\d\d", d) and d < str(limite):
                shutil.rmtree(f"{velhas}/{d}", ignore_errors=True)
        livre = shutil.disk_usage(PONTO).free
    except SystemExit:
        erro = "O HD do backup não está conectado ou não abriu."
    except (OSError, RuntimeError, KeyError, subprocess.SubprocessError) as e:
        erro = str(e)[:300]
    desmontar()
    avisos = sorted({a for a in avisos if a})
    por_json("backup-estado", {"rodando": False, "fim": time.time(), "tentou": inicio, "erro": erro, "avisos": avisos,
                               "ultimo_ok": st["ultimo_ok"] if erro else time.time(), **({} if erro else {"livre": livre})})


def unidade_ativa(nome):
    return subprocess.run(["/usr/bin/systemctl", "is-active", "--quiet", nome]).returncode == 0


def backup_ver():
    cfg, st = ler_json("backup"), ler_json("backup-estado")
    if st.get("rodando") and time.time() - st.get("inicio", 0) > 15 and not unidade_ativa("mvos-backup"):
        st.update(rodando=False, erro="O backup foi interrompido no meio.")
    print(json.dumps({"config": cfg, "estado": st, "discos": externos(), "rede": rede_ligada(),
                      "tem": [k for k, v in FONTES.items() if os.path.isdir(v[0])]}, ensure_ascii=False))


def backup_config():
    d = json.loads(sys.stdin.read(5000))
    uuid, itens = str(d.get("uuid", "")), [i for i in FONTES if i in (d.get("itens") or [])]
    if not UUID.fullmatch(uuid) or not itens:
        falha("Escolhe um HD e pelo menos uma coisa pra copiar.")
    nome = next((x["nome"] for x in externos() if x["uuid"] == uuid), ler_json("backup").get("nome", "HD externo"))
    por_json("backup", {"uuid": uuid, "nome": nome, "itens": itens, "auto": bool(d.get("auto"))})


def backup_iniciar():
    cfg = ler_json("backup")
    if not cfg:
        falha("Configura o backup primeiro.")
    if unidade_ativa("mvos-backup"):
        falha("O backup já está rodando.")
    if not any(x["uuid"] == cfg["uuid"] for x in externos()):
        por_json("backup-estado", {**ler_json("backup-estado"), "rodando": False, "tentou": time.time(), "erro": "O HD do backup não está conectado."})
        falha("O HD do backup não está conectado.")
    r = subprocess.run(["/usr/bin/systemd-run", "--unit=mvos-backup", "--collect", BASE + "/ajudante.py", "backup-rodar"], capture_output=True, text=True)
    if r.returncode:
        falha("O backup não começou: " + r.stderr.strip()[-200:])


# ---------- pasta de rede (Samba) ----------
SMB = "/etc/samba/smb.conf"
INI, FIM = "# >>> MV OS", "# <<< MV OS"


def smb_sem_bloco():
    try:
        with open(SMB, encoding="utf-8") as f:
            return re.sub(rf"\n?{INI}.*?{FIM}\n?", "\n", f.read(), flags=re.S)
    except FileNotFoundError:
        return ""


def rede_ligada():
    try:
        with open(SMB, encoding="utf-8") as f:
            return INI in f.read()
    except OSError:
        return False


def smb_por(texto):
    tmp = SMB + ".mvos"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(texto)
    os.chmod(tmp, 0o644)
    if subprocess.run(["/usr/bin/testparm", "-s", tmp], capture_output=True).returncode:
        os.remove(tmp)
        falha("A configuração da pasta de rede não passou no teste, então não mudei nada.")
    os.replace(tmp, SMB)
    subprocess.run(["/usr/bin/systemctl", "restart", "smbd"], capture_output=True)


def rede_ligar():
    senha = sys.stdin.read(300).rstrip("\n")
    if len(senha) < 8 or "\n" in senha:
        falha("A senha da pasta de rede precisa de pelo menos 8 caracteres.")
    if not os.path.exists("/usr/sbin/smbd"):
        env = {"DEBIAN_FRONTEND": "noninteractive", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin"}
        subprocess.run(["/usr/bin/apt-get", "update", "-qq"], capture_output=True, env=env)
        r = subprocess.run(["/usr/bin/apt-get", "install", "-y", "samba"], capture_output=True, text=True, env=env)
        if r.returncode:
            falha("Não deu pra instalar o Samba: " + r.stderr.strip()[-200:])
    try:
        pwd.getpwnam("mvos")
    except KeyError:
        subprocess.run(["/usr/sbin/useradd", "--system", "--no-create-home", "--shell", "/usr/sbin/nologin", "mvos"], check=True)
    r = subprocess.run(["/usr/bin/smbpasswd", "-a", "-s", "mvos"], input=senha + "\n" + senha + "\n", capture_output=True, text=True)
    if r.returncode:
        falha("O Samba não aceitou a senha.")
    # So a rede de casa e o Tailscale entram
    smb_por(smb_sem_bloco().rstrip() + f"""

{INI}
[MVOS]
   path = {ARQUIVOS}
   valid users = mvos
   force user = liquidos
   force group = liquidos
   read only = no
   guest ok = no
   create mask = 0644
   directory mask = 0755
   follow symlinks = no
   hosts allow = 127.0.0.1 192.168.0.0/16 10.0.0.0/8 172.16.0.0/12 100.64.0.0/10
{FIM}
""")


def rede_desligar():
    if rede_ligada():
        smb_por(smb_sem_bloco())
        subprocess.run(["/usr/bin/smbpasswd", "-x", "mvos"], capture_output=True)


PROIBIDAS = ("/proc", "/sys", "/dev", "/run", "/opt/liquidos", "/var/lib/liquidos", "/etc/sudoers.d")


def pasta_real(p):
    p = os.path.realpath("/" + str(p).lstrip("/"))
    if any(p == x or p.startswith(x + "/") for x in PROIBIDAS):
        falha("Essa pasta é do sistema, o MV OS não mexe nela.")
    if not os.path.isdir(p):
        falha("Essa pasta não existe.")
    return p


def raiz_listar():
    p = pasta_real(json.loads(sys.stdin.read()).get("pasta", "/"))
    itens = []
    with os.scandir(p) as it:
        for e in it:
            try:
                e.name.encode()
                d = e.is_dir()
                itens.append({"nome": e.name, "pasta": d, "t": 0 if d else e.stat(follow_symlinks=False).st_size})
            except (OSError, UnicodeEncodeError):
                continue
    itens.sort(key=lambda i: (not i["pasta"], i["nome"].lower()))
    print(json.dumps({"p": p, "itens": itens[:1000]}))


def raiz_gravar():
    """Le uma linha com os dados e depois o arquivo. Nunca sobrescreve."""
    ent = sys.stdin.buffer
    d = json.loads(ent.readline(20000))
    pasta, nome, resta = pasta_real(d["pasta"]), str(d["nome"]), int(d["tam"])
    if not nome or nome in (".", "..") or "/" in nome or "\0" in nome:
        falha("Esse nome não pode ser usado.")
    if resta < 0 or resta > shutil.disk_usage(pasta).free - 1024**3:
        falha("Não cabe no disco.")
    base, ext = os.path.splitext(nome)
    final, i = os.path.join(pasta, nome), 2
    while True:
        try:
            fd = os.open(final, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
            break
        except FileExistsError:
            final, i = os.path.join(pasta, f"{base} ({i}){ext}"), i + 1
    ok = False
    try:
        with os.fdopen(fd, "wb") as f:
            while resta:
                b = ent.read(min(262144, resta))
                if not b:
                    falha("O envio parou no meio.")
                f.write(b)
                resta -= len(b)
            dono = os.stat(pasta).st_uid
            if dono == 0:  # na pasta do root, o arquivo fica com a conta da pessoa
                dono = next((u.pw_uid for u in pwd.getpwall() if 1000 <= u.pw_uid < 60000), 0)
            os.fchown(f.fileno(), dono, pwd.getpwuid(dono).pw_gid)
            os.fchmod(f.fileno(), 0o644)
        ok = True
    finally:
        if not ok:
            os.remove(final)
    print(json.dumps({"nome": os.path.basename(final)}))


# ---------- PS Move no Bluetooth (mesmo metodo do "psmove pair", do psmoveapi) ----------
BT = "/var/lib/bluetooth"
INPUT_BT = "/etc/bluetooth/input.conf"
MARCA_BT = "# MV OS: liberado pro PS Move"
REGISTRO_HID = (
    "3601920900000A000100000900013503191124090004350D35061901000900113503190011090006350909656E09006A0901"
    "000900093508350619112409010009000D350F350D350619010009001335031900110901002513576972656C65737320436F"
    "6E74726F6C6C65720901012513576972656C65737320436F6E74726F6C6C6572090102251B536F6E7920436F6D7075746572"
    "20456E7465727461696E6D656E74090200090100090201090100090202080009020308210902042801090205280109020635"
    "9A35980822259405010904A101A102850175089501150026FF00810375019513150025013500450105091901291381027501"
    "950D0600FF8103150026FF0005010901A10075089504350046FF0009300931093209358102C0050175089527090181027508"
    "953009019102750895300901B102C0A1028502750895300901B102C0A10285EE750895300901B102C0A10285EF7508953009"
    "01B102C0C0090207350835060904090901000902082800090209280109020A280109020B09010009020C093E8009020D2800"
    "09020E2800")


def mac(b):
    return ":".join(f"{x:02X}" for x in reversed(b))


def move_no_cabo():
    for n in sorted(os.listdir("/sys/class/hidraw")) if os.path.isdir("/sys/class/hidraw") else []:
        try:
            with open(f"/sys/class/hidraw/{n}/device/uevent") as f:
                u = f.read()
        except OSError:
            continue
        m = re.search(r"^HID_ID=0003:0000054C:0000(03D5|0C5E)$", u, re.M)
        if m:
            return "/dev/" + n, int(m[1], 16)
    falha("Liga o PS Move no servidor com um cabo de dados antes de parear.")


def relatorio(fd, numero, dados):
    """HIDIOCSFEATURE (0x06) e HIDIOCGFEATURE (0x07)."""
    import fcntl
    fcntl.ioctl(fd, (3 << 30) | (len(dados) << 16) | (ord("H") << 8) | numero, dados, True)
    return dados


def sistema(*args, tempo=600):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=tempo, env={"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "DEBIAN_FRONTEND": "noninteractive", "LANG": "C"})
    except (OSError, subprocess.TimeoutExpired):
        falha("O comando do Bluetooth não respondeu.")


def adaptador():
    if not os.path.exists("/usr/bin/bluetoothctl"):
        sistema("/usr/bin/apt-get", "update", "-qq")
        if sistema("/usr/bin/apt-get", "install", "-y", "bluez").returncode:
            falha("Não deu pra instalar o Bluetooth.")
    sistema("/usr/bin/systemctl", "start", "bluetooth", tempo=30)
    sistema("/usr/bin/bluetoothctl", "power", "on", tempo=15)
    m = re.search(r"^Controller ([0-9A-F:]{17})", sistema("/usr/bin/bluetoothctl", "list", tempo=15).stdout, re.M)
    if not m:
        falha("Não achei Bluetooth no servidor. Se ele não tiver, precisa de um adaptador USB.")
    return m[1]


def liberar_entrada(liberar):
    """O Move conecta sem vinculo, e o BlueZ recusa isso por padrao. Guarda o arquivo original pra desfazer."""
    original = INPUT_BT + ".antes-do-mvos"
    if not liberar:
        if os.path.exists(original):
            os.replace(original, INPUT_BT)
        return
    try:
        with open(INPUT_BT) as f:
            texto = f.read()
    except FileNotFoundError:
        texto = "[General]\n"
    if MARCA_BT in texto:
        return
    with open(original, "w") as f:
        f.write(texto)
    texto = re.sub(r"(?m)^\s*ClassicBondedOnly\s*=.*\n?", "", texto)
    if "[General]" not in texto:
        texto += "\n[General]\n"
    with open(INPUT_BT, "w") as f:
        f.write(texto.replace("[General]", f"[General]\n{MARCA_BT}\nClassicBondedOnly=false", 1))
    os.chmod(INPUT_BT, 0o644)


def psmove_parear():
    no, produto = move_no_cabo()
    host = adaptador()
    fd = os.open(no, os.O_RDWR)
    try:
        atual = relatorio(fd, 0x07, bytearray([0x04]) + bytearray(15))
        controle = mac(atual[1:7])
        if mac(atual[10:16]) != host:
            novo = bytearray(23)
            novo[0] = 0x05
            novo[1:7] = bytes.fromhex(host.replace(":", ""))[::-1]
            relatorio(fd, 0x06, novo)
    except OSError:
        falha("O controle não aceitou o pareamento. Tira o cabo, coloca de novo e tenta.")
    finally:
        os.close(fd)
    base = f"{BT}/{host}"
    if not os.path.isdir(base):
        falha("O Bluetooth ainda não está pronto. Espera um pouco e tenta de novo.")
    sistema("/usr/bin/systemctl", "stop", "bluetooth", tempo=60)
    try:
        for pasta in (f"{base}/{controle}", f"{base}/cache"):
            os.makedirs(pasta, mode=0o700, exist_ok=True)
        with open(f"{base}/{controle}/info", "w") as f:
            f.write("[General]\nName=Motion Controller\nClass=0x002508\nSupportedTechnologies=BR/EDR\nTrusted=true\nBlocked=false\n"
                    "Services=00001124-0000-1000-8000-00805f9b34fb;\n\n[DeviceID]\nSource=1\nVendor=1356\n"
                    f"Product={produto}\nVersion=1\n")
        with open(f"{base}/cache/{controle}", "w") as f:
            f.write("[General]\nName=Motion Controller\n\n[ServiceRecords]\n0x00010000=" + REGISTRO_HID + "\n")
        liberar_entrada(True)
    finally:
        sistema("/usr/bin/systemctl", "start", "bluetooth", tempo=60)
    print("Pareado", flush=True)


def psmove_esquecer():
    """Apaga os PS Move pareados e devolve a configuracao de seguranca do Bluetooth."""
    sistema("/usr/bin/systemctl", "stop", "bluetooth", tempo=60)
    try:
        for d, ds, ns in os.walk(BT):
            if "info" in ns:
                with open(os.path.join(d, "info")) as f:
                    if "Name=Motion Controller" in f.read():
                        shutil.rmtree(d)
        liberar_entrada(False)
    finally:
        sistema("/usr/bin/systemctl", "start", "bluetooth", tempo=60)


def main():
    a = sys.argv[1:]
    acao, app = (a + ["", ""])[:2]
    if app and not ID.fullmatch(app):
        falha("App inválido.")
    simples = {"backup-ver": backup_ver, "backup-config": backup_config, "backup-iniciar": backup_iniciar, "backup-rodar": backup_rodar,
               "voltar-versao": voltar_versao, "registro-painel": registro_painel, "rede-ligar": rede_ligar, "rede-desligar": rede_desligar,
               "raiz-listar": raiz_listar, "raiz-gravar": raiz_gravar,
               "psmove-parear": psmove_parear, "psmove-esquecer": psmove_esquecer}
    if acao in simples:
        simples[acao]()
    elif acao == "energia" and app in ("reiniciar", "desligar"):
        subprocess.run(["/usr/bin/systemd-run", "--on-active=2", "/usr/bin/systemctl", "reboot" if app == "reiniciar" else "poweroff"], capture_output=True)
    elif acao == "lista":
        lista()
    elif acao == "tamanhos":
        tamanhos()
    elif acao == "verificar":
        print(json.dumps(comparar()[0], ensure_ascii=False))
    elif acao == "atualizar-painel":
        atualizar_painel()
    elif acao == "instalar" and app:
        instalar(app)
    elif acao == "instalar-imagem":
        instalar(None)
    elif acao == "atualizar":
        atualizar(app)
    elif acao in ("remover", "remover-tudo"):
        remover(app, acao == "remover-tudo")
    elif acao in ("ligar", "parar", "reiniciar"):
        spec(app)
        rodar({"ligar": "start", "parar": "stop", "reiniciar": "restart"}[acao], "liquid-" + app)
    elif acao == "registro":
        spec(app)
        r = rodar("logs", "--tail", "200", "liquid-" + app)
        print((r.stdout + r.stderr)[-40000:])
    elif acao == "limpar":
        print(rodar("image", "prune", "-f").stdout.strip().splitlines()[-1])
    elif acao == "servico" and app in ("crafty", "nextcloud"):
        cmd = ["/usr/bin/systemctl", "restart", "crafty"] if app == "crafty" else ["/usr/bin/snap", "restart", "nextcloud"]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode:
            falha(r.stderr.strip()[:300] or "O serviço não reiniciou.")
    else:
        falha("Ação desconhecida.")


main()
