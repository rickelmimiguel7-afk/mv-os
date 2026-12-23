#!/usr/bin/env python3
"""MV OS - painel para Ubuntu Server. So usa a biblioteca padrao do Python."""
import base64, collections, getpass, hashlib, hmac, http.client, json, mimetypes, os, re, secrets, shutil, socket, subprocess, sys, threading, time, unicodedata, urllib.error, urllib.request, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, unquote, urlsplit

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import janela

VERSAO = "1.8.0"
BASE = os.path.dirname(os.path.abspath(__file__))
DADOS = os.environ.get("LIQUID_DADOS", "/var/lib/liquidos")
CONFIG = os.path.join(DADOS, "config.json")
SESSOES = os.path.join(DADOS, "sessoes2.json")  # {chave: [validade, conta]}
PORTA = int(os.environ.get("LIQUID_PORTA", "8090"))
DURACAO = 30 * 24 * 3600  # renovada a cada dia de uso, entao so vence num aparelho parado
trava = threading.Lock()
sessoes, falhas = {}, {}

RAIZ = os.environ.get("LIQUID_ARQUIVOS", "/srv/liquidos")
ARQUIVOS, LIXEIRA, TEMP = (os.path.join(RAIZ, p) for p in ("arquivos", "lixeira", "enviando"))
MEMBROS, MINIS = os.path.join(RAIZ, "membros"), os.path.join(RAIZ, "miniaturas")
COMUM = "Compartilhado"  # todas as contas usam essa pasta juntas
COMPARTILHADO = os.path.join(ARQUIVOS, COMUM)
PASTAS = ("Documentos", "Fotos", "Vídeos", "Músicas", "Livros")  # usadas pelos apps: nao dá pra renomear nem apagar
RESERVA = 3 * 1024**3  # deixa 3 GB livres pro sistema e pro Minecraft
AJUDANTE = ["sudo", "-n", BASE + "/ajudante.py"]
CHAVE = secrets.token_bytes(32)  # trocada pela chave salva quando o painel liga
COR = re.compile(r"#[0-9a-f]{6}")
VISUAL = {"nome": "MV OS", "modo": "escuro", "fundo": "mare", "cores": ["#0e5d66", "#7d3b30", "#0a3a50"], "destaque": "#ffd3a0", "vidro": 50, "escurecer": 30,
          "cantos": 22, "icones": "m", "menu": "lado", "fonte": "padrao", "relogio": "grande", "saudacao": "", "frase": "auto", "apelido": "", "epoca": "auto", "enfeites": "muito", "blocos": ["relogio", "sistema", "apps", "servicos", "recentes", "espaco", "fotos", "backup"], "painel": 2, "ordem": [], "ocultos": []}
OPCOES = {"modo": ("escuro", "claro"), "fundo": ("mare", "brasa", "mata", "noite", "cores", "papel"), "icones": ("p", "m", "g"), "menu": ("lado", "baixo"),
          "fonte": ("padrao", "redonda", "serifa", "mono"), "relogio": ("grande", "pequeno"), "frase": ("auto", "minha"),
          "enfeites": ("muito", "pouco"), "epoca": ("auto", "desligado", "natal", "anonovo", "carnaval", "pascoa", "maes", "namorados", "junina", "orgulho", "pais", "independencia", "criancas", "bruxas", "consciencia", "verao")}
SERVICOS = {
    "minecraft": {"nome": "Minecraft", "porta": 25565, "reinicia": False},
    "crafty": {"nome": "Crafty", "porta": 8443, "reinicia": True},
    "nextcloud": {"nome": "Nextcloud", "porta": 80, "reinicia": True},
}
TIPOS = {"Fotos": "jpg jpeg png gif webp heic heif avif bmp svg raw dng", "Vídeos": "mp4 mkv mov avi webm m4v",
         "Músicas": "mp3 flac wav ogg m4a opus aac", "Documentos": "pdf doc docx xls xlsx ppt pptx odt ods txt md csv epub mobi cbz cbr"}
EXT = {e: t for t, l in TIPOS.items() for e in l.split()}


class Erro(Exception):
    def __init__(self, msg, status=400):
        super().__init__(msg)
        self.status = status


def ler_config():
    try:
        with open(CONFIG, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def salvar_config(cfg):
    os.makedirs(DADOS, exist_ok=True)
    tmp = CONFIG + ".tmp"
    with os.fdopen(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as f:
        json.dump(cfg, f, ensure_ascii=False, indent=2)
    os.replace(tmp, CONFIG)


def gerar_hash(senha, sal):
    return hashlib.pbkdf2_hmac("sha256", senha.encode(), bytes.fromhex(sal), 300_000).hex()


def definir_senha():
    while True:
        a = getpass.getpass("Crie a senha do painel (minimo 8 caracteres, nao aparece na tela): ")
        if len(a) < 8:
            print("Muito curta, tenta de novo.")
            continue
        if a != getpass.getpass("Repita a senha: "):
            print("As senhas nao bateram, tenta de novo.")
            continue
        break
    cfg = ler_config()
    cfg["sal"] = secrets.token_hex(16)
    cfg["hash"] = gerar_hash(a, cfg["sal"])
    cfg.setdefault("apps", [])
    salvar_config(cfg)


def ler(caminho, padrao=""):
    try:
        with open(caminho) as f:
            return f.read()
    except OSError:
        return padrao


class Medidor:
    """Mede CPU e rede em segundo plano."""
    cpu = 0.0
    baixa = 0.0
    sobe = 0.0

    @staticmethod
    def _cpu():
        v = [int(x) for x in ler("/proc/stat").splitlines()[0].split()[1:9]]
        return sum(v), v[3] + v[4]

    @staticmethod
    def _rede():
        r = t = 0
        for linha in ler("/proc/net/dev").splitlines()[2:]:
            nome, resto = linha.split(":", 1)
            if re.match(r"(en|eth|wl)", nome.strip()):
                c = resto.split()
                r, t = r + int(c[0]), t + int(c[8])
        return r, t

    passado = collections.deque(maxlen=1440)  # um ponto por minuto, ultimas 24 horas

    def rodar(self):
        somas, vezes = [0, 0, 0, 0], 0
        a, ra, ta = self._cpu(), self._rede(), time.monotonic()
        while True:
            time.sleep(2)
            b, rb, tb = self._cpu(), self._rede(), time.monotonic()
            total = b[0] - a[0]
            self.cpu = 100 * (1 - (b[1] - a[1]) / total) if total > 0 else 0
            self.baixa = max(0, rb[0] - ra[0]) / (tb - ta)
            self.sobe = max(0, rb[1] - ra[1]) / (tb - ta)
            a, ra, ta = b, rb, tb
            m = {l.split(":")[0]: int(l.split()[1]) for l in ler("/proc/meminfo").splitlines()[:5]}
            somas = [x + y for x, y in zip(somas, (self.cpu, 100 * (1 - m["MemAvailable"] / m["MemTotal"]), self.baixa, self.sobe))]
            vezes += 1
            if vezes == 30:
                self.passado.append([int(time.time())] + [round(x / 30, 1) for x in somas])
                somas, vezes = [0, 0, 0, 0], 0


medidor = Medidor()


def temperatura():
    achadas = []
    base = "/sys/class/hwmon"
    for d in sorted(os.listdir(base)) if os.path.isdir(base) else []:
        if ler(f"{base}/{d}/name").strip() in ("coretemp", "k10temp"):
            for arq in os.listdir(f"{base}/{d}"):
                if re.fullmatch(r"temp\d+_input", arq):
                    v = ler(f"{base}/{d}/{arq}").strip()
                    if v.isdigit():
                        achadas.append(int(v) / 1000)
    return round(max(achadas)) if achadas else None


def porta_aberta(porta):
    try:
        with socket.create_connection(("127.0.0.1", porta), timeout=0.5):
            return True
    except OSError:
        return False


def ajudante(*args, entrada=None, tempo=150):
    try:
        r = subprocess.run([*AJUDANTE, *args], input=entrada, capture_output=True, text=True, timeout=tempo)
    except (OSError, subprocess.TimeoutExpired):
        raise Erro("O servidor demorou demais pra responder.", 500)
    if r.returncode:
        m = re.search(r"^ERRO (.+)", r.stdout, re.M)
        raise Erro(m[1] if m else "Não deu certo. " + r.stderr.strip()[-200:], 500)
    return r.stdout


class Apps:
    """Lista de apps (com cache curto) e instalacoes em andamento."""
    def __init__(self):
        self.lista, self.erro, self.quando, self.jobs = [], None, 0, {}
        self.trava = threading.Lock()

    def ver(self, forcar=False):
        with self.trava:
            if forcar or time.monotonic() - self.quando > 30 or not self.quando:
                try:
                    self.lista, self.erro = json.loads(ajudante("lista", tempo=20)), None
                except (Erro, ValueError) as e:
                    self.erro = str(e)
                self.quando = time.monotonic()
            return self.lista

    def iniciar(self, chave, nome, args, entrada=None):
        with trava:
            if any(j["fase"] != "erro" for j in self.jobs.values()):
                raise Erro("Já tem um app sendo instalado. Espera ele terminar.", 409)
            self.jobs[chave] = {"nome": nome, "fase": "baixando", "pct": 0, "erro": ""}
        threading.Thread(target=self._rodar, args=(chave, args, entrada), daemon=True).start()

    def _rodar(self, chave, args, entrada):
        job, erro = self.jobs[chave], ""
        try:
            p = subprocess.Popen([*AJUDANTE, *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True)
            p.stdin.write(entrada or "")
            p.stdin.close()
            for linha in p.stdout:
                tipo, _, valor = linha.strip().partition(" ")
                if tipo == "FASE":
                    job["fase"] = valor
                elif tipo == "PCT":
                    job["pct"] = max(job["pct"], int(valor))
                elif tipo == "ERRO":
                    erro = valor
            if p.wait() and not erro:
                erro = "A instalação parou no meio."
        except OSError as e:
            erro = str(e)
        self.ver(True)
        with trava:
            if erro:
                job.update(fase="erro", erro=erro)
            else:
                self.jobs.pop(chave, None)


apps = Apps()


FONTE = "https://raw.githubusercontent.com"


class Atualizacao:
    """Procura versao nova a cada minuto, sem parar. Quem baixa e instala e o ajudante, so do repositorio definido no terminal."""
    def __init__(self):
        self.info, self.erro, self.instalando = {}, "", 0
        self.marca, self.quando, self.espera, self.acordar = "", 0, 60, threading.Event()

    def procurar(self):
        try:
            self.info, self.erro = json.loads(ajudante("verificar", tempo=60)), ""
        except (Erro, ValueError) as e:
            self.erro = str(e)

    def instalar(self):
        with trava:
            if time.monotonic() - self.instalando < 180 and self.instalando:
                raise Erro("A atualização já está rodando.", 409)
            self.instalando = time.monotonic()
        try:
            ajudante("atualizar-painel", tempo=120)
        except Erro:
            self.instalando = 0
            raise

    def ver(self):
        return {"repo": self.info.get("repo", ""), "nova": self.info.get("nova", ""), "tem": self.info.get("tem", False),
                "notas": self.info.get("notas", []), "erro": self.erro, "visto": bool(self.info or self.erro), "auto": bool(ler_config().get("auto", True)), "quando": self.quando}

    def mudou(self):
        """Pergunta ao GitHub se o arquivo mudou. Quase sempre a resposta e um 'nao' de poucos bytes."""
        repo = (ler("/etc/liquidos-repo") or "").strip()
        if not re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9._-]+", repo):
            return self.quando == 0
        url = f"{FONTE}/{repo}/HEAD/instalar-mv-os.sh?t={int(time.time())}"
        r = urllib.request.Request(url, headers={"If-None-Match": self.marca or '"-"', "User-Agent": "MV-OS"})
        try:
            with urllib.request.urlopen(r, timeout=20) as resp:
                self.marca = resp.headers.get("ETag") or ""
            return True
        except urllib.error.HTTPError as e:
            if e.code == 304:
                return False
            self.espera = 600 if e.code in (403, 429) else 60  # o GitHub pediu calma
            raise

    def rodar(self):
        time.sleep(3)
        while True:
            self.acordar.clear()
            self.espera = 60
            try:
                # com erro anterior, confere tudo de novo
                if self.mudou() or self.erro or not self.info:
                    self.procurar()
                self.quando = int(time.time())
            except (OSError, ValueError):
                pass  # sem internet: tenta de novo daqui a pouco
            try:
                self.sozinho()
            except (Erro, OSError, ValueError) as e:
                self.erro = str(e)
            self.acordar.wait(self.espera)

    def sozinho(self):
        nova = self.info.get("nova")
        if not self.info.get("tem") or not ler_config().get("auto", True):
            return
        if ocupados or any(j["fase"] != "erro" for j in list(apps.jobs.values())):  # nao corta envios nem instalacoes
            self.espera = 10
            return
        with trava:  # se uma versao falhar, tenta no maximo 3 vezes, com uma hora entre elas
            cfg = ler_config()
            t = cfg.get("tentou") or {}
            n = t.get("n", 0) if t.get("v") == nova else 0
            if n >= 3 or (n and time.time() - t.get("q", 0) < 3600):
                return
            cfg["tentou"] = {"v": nova, "n": n + 1, "q": int(time.time())}
            salvar_config(cfg)
        self.instalar()


atualizacao = Atualizacao()
ocupados = set()  # envios e tarefas em andamento


def guardar_sessoes():
    """Guarda so o hash das sessoes, pra ninguem precisar entrar de novo depois de uma atualizacao."""
    tmp = SESSOES + ".tmp"
    with os.fdopen(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(sessoes, f)
    os.replace(tmp, SESSOES)


def chave_sessao(t):
    return hashlib.sha256(t.encode()).hexdigest()


class Backup:
    """Dispara a copia todo dia as 4h, ou assim que der se o servidor estava desligado."""
    info = {}

    def rodar(self):
        time.sleep(20)
        while True:
            try:
                b = self.info = json.loads(ajudante("backup-ver", tempo=60))
                st, agora = b["estado"], time.localtime()
                hoje4 = time.mktime((*agora[:3], 4, 0, 0, 0, 0, -1))
                alvo = hoje4 if time.time() >= hoje4 else hoje4 - 86400
                if b["config"].get("auto") and not st.get("rodando") and (st.get("ultimo_ok") or 0) < alvo and (st.get("tentou") or 0) < time.time() - 3 * 3600:
                    ajudante("backup-iniciar", tempo=60)
            except (Erro, ValueError, KeyError):
                pass
            time.sleep(900)


copia = Backup()


def papel():
    return os.path.join(DADOS, "papel" + ("-" + usuario() if usuario() else ""))


def avatar():
    return os.path.join(DADOS, "avatar" + ("-" + usuario() if usuario() else ""))


def link_avatar():
    return f"/avatar?v={int(os.path.getmtime(avatar()) * 1000)}&b={bilhete('//avatar')}" if os.path.exists(avatar()) else ""


def gaveta(cfg):
    """Onde ficam as preferencias da conta atual."""
    return cfg["membros"][usuario()] if usuario() else cfg


def visual():
    salvo = gaveta(ler_config()).get("visual", {})
    v = {**VISUAL, **salvo}
    if salvo and salvo.get("painel") != 2:  # quem veio da 1.1 ganha os blocos novos da tela inicial
        v["blocos"] = [*v["blocos"], "recentes", "espaco", "fotos", "backup"]
        v["painel"] = 2
    return v


def validar_visual(d):
    v = visual()
    for k, x in d.items():
        if k in OPCOES and x in OPCOES[k]:
            v[k] = x
        elif k in ("nome", "saudacao", "apelido") and isinstance(x, str):
            v[k] = re.sub(r"[\x00-\x1f]", "", x).strip()[:40]
        elif k == "destaque" and COR.fullmatch(str(x)):
            v[k] = x
        elif k == "cores" and isinstance(x, list) and len(x) == 3 and all(COR.fullmatch(str(c)) for c in x):
            v[k] = x
        elif k in ("vidro", "escurecer", "cantos") and isinstance(x, int) and 0 <= x <= {"vidro": 100, "escurecer": 90, "cantos": 32}[k]:
            v[k] = x
        elif k == "painel" and x == 2:
            v[k] = 2
        elif k == "blocos" and isinstance(x, list) and len(set(map(str, x))) == len(x) and set(map(str, x)) <= set(VISUAL["blocos"]):
            v[k] = x
        elif k in ("ordem", "ocultos") and isinstance(x, list) and len(x) <= 100 and all(re.fullmatch(r"[A-Za-z0-9-]{1,45}", str(i)) for i in x):
            v[k] = x
        else:
            raise Erro("Essa opção de visual não é válida.")
    v["nome"] = v["nome"] or VISUAL["nome"]
    if v["fundo"] == "papel" and not os.path.exists(papel()):
        raise Erro("Envia uma imagem primeiro.")
    return v


class Tamanhos:
    """Calcula em segundo plano, porque medir o disco inteiro demora."""
    dados, rodando, quando = None, False, 0

    def ver(self, forcar=False, idade=900):
        with trava:
            velho = time.monotonic() - self.quando > idade or not self.quando
            if (velho or forcar) and not self.rodando:
                self.rodando = True
                threading.Thread(target=self._medir, daemon=True).start()
        return {"dados": self.dados, "medindo": self.rodando}

    def _medir(self):
        try:
            tipos, grandes = dict.fromkeys([*TIPOS, "Outros"], 0), []
            for pasta, _, nomes in os.walk(ARQUIVOS):
                for n in nomes:
                    c = os.path.join(pasta, n)
                    try:
                        t = os.lstat(c).st_size
                    except OSError:
                        continue
                    tipos[EXT.get(n.rsplit(".", 1)[-1].lower(), "Outros")] += t
                    grandes.append((t, os.path.relpath(c, ARQUIVOS)))
            grandes = sorted(grandes, reverse=True)[:8]
            tipos["Contas da família"] = tamanho_de(MEMBROS, os.path.join(RAIZ, "lixeiras"))
            lix = sum(os.lstat(os.path.join(p, n)).st_size for p, _, ns in os.walk(LIXEIRA) for n in ns)
            try:
                resto = json.loads(ajudante("tamanhos", tempo=900))
            except (Erro, ValueError):
                resto = {}
            self.dados = {"tipos": tipos, "lixeira": lix, "grandes": [{"p": p, "t": t} for t, p in grandes], **resto}
            self.quando = time.monotonic()
        except OSError:
            pass
        finally:
            self.rodando = False


tamanhos = Tamanhos()


# ---------- quem esta usando e onde ficam os arquivos dele ----------
ctx = threading.local()  # cada pedido roda numa thread propria


def usuario():
    return getattr(ctx, "uid", "")  # "" e o dono


def raiz():
    return os.path.join(MEMBROS, usuario()) if usuario() else ARQUIVOS


def lixeira_dir():
    d = os.path.join(RAIZ, "lixeiras", usuario()) if usuario() else LIXEIRA
    os.makedirs(d, exist_ok=True)
    return d


def dentro(c, pasta):
    return c == pasta or c.startswith(pasta + os.sep)


def caminho(p):
    """Transforma o caminho pedido num caminho real, sempre dentro do que a pessoa pode ver."""
    p = str(p or "").strip("/")
    if "\0" in p:
        raise Erro("Caminho inválido.")
    if usuario() and (p == COMUM or p.startswith(COMUM + "/")):
        base, real = COMPARTILHADO, os.path.realpath(os.path.join(ARQUIVOS, p))
    else:
        base = raiz()
        real = os.path.realpath(os.path.join(base, p))
    if not dentro(real, base):
        raise Erro("Caminho inválido.", 403)
    return real


def relativo(c):
    if usuario() and dentro(c, COMPARTILHADO):
        return os.path.relpath(c, ARQUIVOS)
    r = os.path.relpath(c, raiz())
    return "" if r == "." else r


def nome_ok(n):
    n = str(n or "").strip()
    if not n or n in (".", "..") or re.search(r"[/\\\x00-\x1f]", n) or len(n.encode()) > 240:
        raise Erro("Esse nome não pode ser usado.")
    return n


def livre_aqui(pasta, nome):
    """A pasta compartilhada aparece na raiz dos membros, entao esse nome fica reservado la."""
    if usuario() and pasta == raiz() and nome == COMUM:
        raise Erro("Esse nome já é da pasta compartilhada.")
    return nome


def sem_repetir(pasta, nome):
    base, ext = os.path.splitext(livre_aqui(pasta, nome))
    novo, i = nome, 2
    while os.path.lexists(os.path.join(pasta, novo)):
        novo, i = f"{base} ({i}){ext}", i + 1
    return os.path.join(pasta, novo)


def fixa(c):
    return c in (raiz(), COMPARTILHADO) or (os.path.dirname(c) == raiz() and os.path.basename(c) in PASTAS)


def item(p):
    """Um arquivo ou pasta que pode ser alterado (nao a raiz nem as pastas padrao)."""
    c = caminho(p)
    if fixa(c):
        raise Erro("Essa pasta é usada pelo sistema, então ela fica onde está.")
    if not os.path.exists(c):
        raise Erro("Esse arquivo não existe mais.", 404)
    return c


def assinar(fim, rel, uid):
    alvo = f"{fim}\n{rel}" if not uid else f"{fim}\n{uid}\0{rel}"
    return f"{fim}." + hmac.new(CHAVE, alvo.encode(), "sha256").hexdigest()


def bilhete(rel, vale=6 * 3600):
    """Link temporario, porque <img> e downloads nao mandam o cabecalho de login."""
    fim = (int(time.time()) // 3600 + 1) * 3600 + vale
    return assinar(fim, rel, usuario()) + (f"&u={usuario()}" if usuario() else "")


def bilhete_ok(rel, q):
    """Confere o link e assume a conta de quem criou."""
    b, uid = q.get("b", ""), q.get("u", "")
    fim, _, _ = b.partition(".")
    if not (fim.isdigit() and int(fim) > time.time() and hmac.compare_digest(b.encode(), assinar(fim, rel, uid).encode())):
        return False
    if uid and uid not in ler_config().get("membros", {}):
        return False
    ctx.uid = uid
    return True


def ficha(c, st=None):
    st = st or os.lstat(c)
    d, nome, r = os.path.isdir(c), os.path.basename(c), relativo(c)
    return {"nome": nome, "p": r, "pasta": d, "t": 0 if d else st.st_size, "data": st.st_mtime,
            "tipo": "Pasta" if d else EXT.get(nome.rsplit(".", 1)[-1].lower(), "Outros"), "fixa": fixa(c), "b": bilhete(r)}


def tamanho_de(*pastas):
    t = 0
    for p in pastas:
        for d, _, ns in os.walk(p):
            for n in ns:
                try:
                    t += os.lstat(os.path.join(d, n)).st_size
                except OSError:
                    pass
    return t


cotas = {}  # cache curto, porque somar os arquivos custa disco


def cota():
    """(usado, limite) da conta atual. Limite 0 quer dizer sem limite."""
    if not usuario():
        return 0, 0
    lim = ler_config()["membros"][usuario()].get("cota", 0) * 1024**3
    quando, usado = cotas.get(usuario(), (0, 0))
    if time.monotonic() - quando > 20 or not quando:
        usado = tamanho_de(raiz(), lixeira_dir())
        cotas[usuario()] = time.monotonic(), usado
    return usado, lim


def sobra():
    livre = max(0, shutil.disk_usage(ARQUIVOS).free - RESERVA)
    usado, lim = cota()
    return min(livre, max(0, lim - usado)) if lim else livre


def tem_espaco(n):
    if n > sobra():
        raise Erro("Não cabe: acabou o espaço dessa conta ou do servidor.", 507)


def listar(p):
    c = caminho(p)
    if not os.path.isdir(c):
        raise Erro("Essa pasta não existe mais.", 404)
    itens = []
    with os.scandir(c) as it:
        for e in it:
            try:
                if not e.is_symlink():
                    itens.append(ficha(e.path, e.stat(follow_symlinks=False)))
            except (OSError, UnicodeEncodeError):
                continue
    if usuario() and c == raiz():
        itens.append(ficha(COMPARTILHADO))
    itens.sort(key=lambda i: (not i["pasta"], i["nome"].lower()))
    return {"p": relativo(c), "itens": itens, "livre": sobra()}


def andar():
    """Todos os arquivos que a pessoa pode ver."""
    for base in [raiz()] + ([COMPARTILHADO] if usuario() else []):
        for d, ds, ns in os.walk(base):
            yield d, ds, ns


def simples(t):
    return "".join(c for c in unicodedata.normalize("NFD", t.lower()) if not unicodedata.combining(c))


def buscar(q):
    q = simples(str(q or "").strip())
    if len(q) < 2:
        raise Erro("Escreve pelo menos 2 letras.")
    achados = []
    for d, ds, ns in andar():
        for n in ds + ns:
            if q in simples(n):
                try:
                    achados.append(ficha(os.path.join(d, n)))
                except (OSError, UnicodeEncodeError):
                    continue
                if len(achados) >= 200:
                    return achados
    return achados


def fotos():
    l = []
    for d, _, ns in andar():
        for n in ns:
            ext = n.rsplit(".", 1)[-1].lower()
            if EXT.get(ext) in ("Fotos", "Vídeos") and ext != "svg":
                try:
                    l.append((os.lstat(os.path.join(d, n)).st_mtime, os.path.join(d, n)))
                except OSError:
                    continue
    l.sort(reverse=True)
    return {"total": len(l), "itens": [ficha(c) for _, c in l[:3000]]}


inicios = {}  # cache curto da tela inicial de cada conta


def inicio():
    quando, l = inicios.get(usuario(), (0, []))
    if time.monotonic() - quando > 30 or not quando:
        l = []
        for d, _, ns in andar():
            for n in ns:
                try:
                    st = os.lstat(os.path.join(d, n))
                    l.append((st.st_mtime, st.st_ctime, os.path.join(d, n)))
                except OSError:
                    continue
        # recentes pela hora em que chegaram aqui, fotos pela data em que foram tiradas
        rec = [c for _, _, c in sorted(l, key=lambda x: -x[1])[:7]]
        fts = [c for _, _, c in sorted(l, reverse=True) if EXT.get(c.rsplit(".", 1)[-1].lower()) == "Fotos" and not c.lower().endswith(".svg")][:10]
        l = [rec, fts]
        inicios[usuario()] = time.monotonic(), l

    def fichas(cs):
        r = []
        for c in cs:
            try:
                r.append(ficha(c))
            except OSError:
                continue
        return r
    r = {"recentes": fichas(l[0]), "fotos": fichas(l[1])}
    if not usuario():
        t = tamanhos.ver(idade=6 * 3600)
        d = shutil.disk_usage("/")
        r |= {"passado": list(medidor.passado)[-60:], "backup": copia.info, "espaco": {**t, "total": d.total, "usado": d.total - d.free, "livre": d.free}}
    return r


vez_mini = threading.Semaphore(1)  # uma miniatura por vez, pra nao pesar no processador


def miniatura(c, grande):
    try:
        from PIL import Image, ImageOps
        try:
            import pillow_heif
            pillow_heif.register_heif_opener()
        except ImportError:
            pass
    except ImportError:
        raise Erro("Falta o leitor de imagens.", 404)
    st = os.stat(c)
    chave = hashlib.sha256(f"{c}\0{st.st_mtime_ns}\0{st.st_size}\0{grande}".encode()).hexdigest()
    alvo = os.path.join(MINIS, chave + ".jpg")
    if not os.path.exists(alvo):
        with vez_mini:
            try:
                Image.MAX_IMAGE_PIXELS = 80_000_000
                with Image.open(c) as im:
                    if im.width * im.height > 80_000_000:
                        raise ValueError
                    lado = 1800 if grande else 360
                    im.draft("RGB", (lado, lado))
                    im = ImageOps.exif_transpose(im)
                    im.thumbnail((lado, lado))
                    im.convert("RGB").save(alvo + ".tmp", "JPEG", quality=84 if grande else 76)
                os.replace(alvo + ".tmp", alvo)
            except Exception:
                raise Erro("Essa imagem não abriu.", 404)
    with open(alvo, "rb") as f:
        return f.read()


def data_da_foto(c, nome):
    """O iPhone manda a foto com a data de hoje, entao vale a data gravada dentro dela."""
    if nome.rsplit(".", 1)[-1].lower() not in ("jpg", "jpeg"):
        return ""
    try:
        from PIL import Image
        with Image.open(c) as im:
            t = im.getexif().get_ifd(0x8769).get(36867)
        return str(int(time.mktime(time.strptime(t, "%Y:%m:%d %H:%M:%S"))))
    except Exception:
        return ""


TEXTOS = set("txt md csv json xml html css js ts py sh yml yaml ini conf cfg log gd properties toml srt lua sql".split())


def ler_texto(p):
    c = caminho(p)
    if not os.path.isfile(c):
        raise Erro("Esse arquivo não existe mais.", 404)
    if c.rsplit(".", 1)[-1].lower() not in TEXTOS or os.path.getsize(c) > 1_000_000:
        raise Erro("Esse arquivo não abre no editor.")
    try:
        with open(c, encoding="utf-8", newline="") as f:
            return {"texto": f.read(), "versao": str(os.stat(c).st_mtime_ns)}
    except UnicodeDecodeError:
        raise Erro("Esse arquivo não é um texto comum.")


def gravar_texto(d):
    texto, c = str(d.get("texto", "")), caminho(d.get("p"))
    dados = texto.encode()
    if len(dados) > 1_000_000 or c.rsplit(".", 1)[-1].lower() not in TEXTOS:
        raise Erro("O editor só salva textos de até 1 MB.")
    existe = os.path.isfile(c)
    if d.get("novo") and os.path.lexists(c):
        raise Erro("Já existe algo com esse nome aqui.", 409)
    if not d.get("novo") and (not existe or str(os.stat(c).st_mtime_ns) != d.get("versao")):
        raise Erro("O arquivo mudou em outro lugar. Copia seu texto, fecha e abre de novo.", 409)
    if not os.path.isdir(os.path.dirname(c)):
        raise Erro("Essa pasta não existe mais.", 404)
    tem_espaco(len(dados))
    tmp = os.path.join(TEMP, secrets.token_hex(12))
    with open(tmp, "wb") as f:
        f.write(dados)
    os.replace(tmp, c)
    return {"versao": str(os.stat(c).st_mtime_ns)}


def lixo():
    saida, base = [], lixeira_dir()
    for i in os.listdir(base):
        try:
            with open(os.path.join(base, i, "info.json"), encoding="utf-8") as f:
                saida.append({"id": i, **json.load(f)})
        except (OSError, ValueError):
            continue
    return sorted(saida, key=lambda x: -x["quando"])


def para_lixeira(p):
    c = item(p)
    d = os.path.join(lixeira_dir(), secrets.token_hex(8))
    os.mkdir(d)
    with open(os.path.join(d, "info.json"), "w", encoding="utf-8") as f:
        json.dump({"nome": os.path.basename(c), "de": relativo(os.path.dirname(c)) or ".", "quando": time.time()}, f)
    os.rename(c, os.path.join(d, "item"))


def da_lixeira(i, apagar):
    d = os.path.join(lixeira_dir(), str(i))
    if not re.fullmatch(r"[0-9a-f]{16}", str(i)) or not os.path.isdir(d):
        raise Erro("Isso não está mais na lixeira.", 404)
    if not apagar:
        with open(os.path.join(d, "info.json"), encoding="utf-8") as f:
            info = json.load(f)
        destino = caminho("" if info["de"] == "." else info["de"])
        os.makedirs(destino, exist_ok=True)
        os.rename(os.path.join(d, "item"), sem_repetir(destino, info["nome"]))
    shutil.rmtree(d)


class Tarefas:
    """Zip, extrair e baixar por link rodam em segundo plano, uma por conta."""
    def __init__(self):
        self.lista = {}

    def iniciar(self, nome, func):
        uid = usuario()
        with trava:
            if self.lista.get(uid, {}).get("fase") == "rodando":
                raise Erro("Espera a tarefa anterior terminar.", 409)
            t = self.lista[uid] = {"id": secrets.token_hex(4), "nome": nome, "fase": "rodando", "pct": 0, "erro": ""}

        def rodar():
            ctx.uid = uid
            tmp = os.path.join(TEMP, "t-" + secrets.token_hex(10))
            ocupados.add(tmp)
            try:
                func(t, tmp)
                t.update(fase="pronto", pct=100)
            except Erro as e:
                t.update(fase="erro", erro=str(e))
            except Exception as e:
                t.update(fase="erro", erro="Não deu certo: " + (getattr(e, "strerror", None) or type(e).__name__))
            finally:
                cotas.pop(uid, None)
                ocupados.discard(tmp)
                shutil.rmtree(tmp, ignore_errors=True) if os.path.isdir(tmp) else os.path.exists(tmp) and os.remove(tmp)
        threading.Thread(target=rodar, daemon=True).start()


tarefas = Tarefas()


def compactar(ps, pasta):
    cs, destino = [caminho(p) for p in ps], caminho(pasta)
    if any(c == raiz() or not os.path.exists(c) for c in cs) or not os.path.isdir(destino):
        raise Erro("Esse arquivo não existe mais.", 404)
    nome = (os.path.splitext(os.path.basename(cs[0]))[0] if len(cs) == 1 else "Arquivos") + ".zip"

    def func(t, tmp):
        arqs = []
        for c in cs:
            base = os.path.dirname(c)
            if os.path.isfile(c):
                arqs.append((c, os.path.basename(c)))
            for d, _, ns in os.walk(c):
                arqs += [(os.path.join(d, n), os.path.relpath(os.path.join(d, n), base)) for n in ns if os.path.isfile(os.path.join(d, n)) and not os.path.islink(os.path.join(d, n))]
        total, feito = sum(os.path.getsize(a) for a, _ in arqs) or 1, 0
        tem_espaco(total)
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, compresslevel=1, strict_timestamps=False) as z:
            for a, n in arqs:
                z.write(a, n)
                feito += os.path.getsize(a)
                t["pct"] = min(99, int(100 * feito / total))
        os.rename(tmp, sem_repetir(destino, nome))
    tarefas.iniciar("Compactando " + nome, func)


def extrair(p):
    c = item(p)
    if not c.lower().endswith(".zip"):
        raise Erro("Só dá pra extrair arquivos .zip.")
    destino, nome = os.path.dirname(c), os.path.splitext(os.path.basename(c))[0]

    def func(t, tmp):
        try:
            z = zipfile.ZipFile(c)
        except zipfile.BadZipFile:
            raise Erro("Esse .zip está com defeito.")
        with z:
            itens = [i for i in z.infolist() if not i.is_dir()]
            if len(itens) > 50_000:
                raise Erro("Esse .zip tem arquivos demais.")
            total, feito, limite = sum(i.file_size for i in itens) or 1, 0, sobra()
            tem_espaco(total)
            os.mkdir(tmp)
            for i in itens:
                partes = [x for x in i.filename.replace("\\", "/").split("/") if x not in ("", ".")]
                if not partes or ".." in partes or (i.external_attr >> 16) & 0o170000 == 0o120000:
                    continue  # nada de sair da pasta nem de atalhos
                if i.flag_bits & 1:
                    raise Erro("Esse .zip tem senha. Extrai no computador.")
                alvo = os.path.join(tmp, *[nome_ok(x) for x in partes])
                os.makedirs(os.path.dirname(alvo), exist_ok=True)
                with z.open(i) as de, open(alvo, "wb") as para:
                    while b := de.read(262144):
                        feito += len(b)
                        if feito > limite:
                            raise Erro("Não cabe: acabou o espaço.")
                        para.write(b)
                        t["pct"] = min(99, int(100 * feito / total))
        os.rename(tmp, sem_repetir(destino, nome))
    tarefas.iniciar("Extraindo " + os.path.basename(c), func)


def baixar_link(url, pasta):
    url, destino = str(url or "").strip(), caminho(pasta)
    try:
        ok = urlsplit(url).scheme in ("http", "https") and urlsplit(url).hostname
    except ValueError:
        ok = False
    if not ok or not os.path.isdir(destino):
        raise Erro("Cola um link que comece com http:// ou https://")

    def func(t, tmp):
        try:
            pedido = urllib.request.Request(url, headers={"User-Agent": "MV-OS"})
            with urllib.request.urlopen(pedido, timeout=60) as r, open(tmp, "wb") as f:
                nome = r.headers.get_filename() or unquote(os.path.basename(urlsplit(r.url).path)) or "arquivo"
                t["nome"] = "Baixando " + nome[:80]
                total, feito, limite = int(r.headers.get("Content-Length") or 0), 0, sobra()
                tem_espaco(total)
                while b := r.read(262144):
                    feito += len(b)
                    if feito > limite:
                        raise Erro("Não cabe: acabou o espaço.")
                    f.write(b)
                    t["pct"] = min(99, int(100 * feito / total)) if total else 0
                if total and feito != total:
                    raise Erro("O download parou no meio.")
        except (urllib.error.URLError, http.client.HTTPException, TimeoutError, ValueError) as e:
            raise Erro(f"O site respondeu com erro {e.code}." if isinstance(e, urllib.error.HTTPError) else "Não consegui baixar desse link.")
        os.rename(tmp, sem_repetir(destino, nome_ok(re.sub(r"[/\\\x00-\x1f]", "_", nome)[:150])))
    tarefas.iniciar("Baixando de " + urlsplit(url).hostname, func)


def processos():
    """Memoria usada, somada por programa."""
    soma = {}
    for pid in filter(str.isdigit, os.listdir("/proc")):
        t = ler(f"/proc/{pid}/status")
        m = re.search(r"^VmRSS:\s+(\d+)", t, re.M)
        if m:
            n = re.search(r"^Name:\s+(.+)", t, re.M)[1]
            q = soma.setdefault(n, [0, 0])
            q[0] += int(m[1]) * 1024
            q[1] += 1
    return [{"nome": n, "ram": r, "n": q} for n, (r, q) in sorted(soma.items(), key=lambda x: -x[1][0])[:10]]


def alertas(e):
    a = []
    if e["disco"]["usado"] > .92 * e["disco"]["total"]:
        a.append("O disco está quase cheio. Libera espaço em Monitor > Espaço.")
    if (e["temp"] or 0) >= 92:
        a.append(f"O processador está muito quente ({e['temp']} °C). Confere se a ventoinha não está tampada.")
    b = copia.info
    if b.get("config", {}).get("uuid"):
        st = b["estado"]
        if st.get("erro"):
            a.append("O último backup falhou: " + st["erro"])
        elif b["config"].get("auto") and time.time() - (st.get("ultimo_ok") or 0) > 3 * 86400 and not st.get("rodando"):
            a.append("Faz mais de 3 dias que não tem backup novo.")
    return a


def discos():
    try:
        r = subprocess.run(["lsblk", "-J", "-b", "-o", "NAME,SIZE,TYPE,MODEL,TRAN,ROTA,MOUNTPOINTS"], capture_output=True, text=True, timeout=10)
        return [{"nome": (d.get("model") or d["name"]).strip(), "t": d["size"], "usb": d.get("tran") == "usb",
                 "ssd": not d.get("rota")} for d in json.loads(r.stdout)["blockdevices"] if d["type"] == "disk" and d["size"]
                and not d["name"].startswith(("zram", "loop", "ram"))]
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired):
        return []


NOVIDADES = [l for l in ler(os.path.join(BASE, "novidades.txt")).splitlines() if l.strip()]


def estado_membro():
    cfg = ler_config()
    m, (usado, lim) = cfg["membros"][usuario()], cota()
    return {"versao": VERSAO, "host": socket.gethostname(), "conta": m["nome"], "visual": visual(), "tarefa": tarefas.lista.get(usuario()),
            "papel": f"/papel?v={int(os.path.getmtime(papel()))}&b={bilhete('//papel')}" if os.path.exists(papel()) else "",
            "avatar": link_avatar(), "cota": {"usado": usado, "limite": lim}, "links": cfg.get("apps", []), "apps": [a for a in apps.ver() if a["estado"] == "running"],
            "novidades": NOVIDADES, "servicos": [], "jobs": {}, "avisos": []}


def estado():
    e = estado_dono()
    e["avisos"] = alertas(e)
    return e


def estado_dono():
    mem = {l.split(":")[0]: int(l.split()[1]) * 1024 for l in ler("/proc/meminfo").splitlines() if ":" in l}
    d = shutil.disk_usage("/")
    return {
        "host": socket.gethostname(), "versao": VERSAO, "cpu": round(medidor.cpu, 1), "temp": temperatura(),
        "ram": {"usado": mem["MemTotal"] - mem.get("MemAvailable", 0), "total": mem["MemTotal"]},
        "disco": {"usado": d.total - d.free, "total": d.total},
        "rede": {"baixa": medidor.baixa, "sobe": medidor.sobe}, "ligado": float(ler("/proc/uptime", "0").split()[0]),
        "servicos": [{"id": k, "nome": s["nome"], "ok": porta_aberta(s["porta"]), "reinicia": s["reinicia"]} for k, s in SERVICOS.items()],
        "novidades": NOVIDADES, "nucleos": os.cpu_count(), "conta": "", "tarefa": tarefas.lista.get(""), "links": ler_config().get("apps", []), "apps": apps.ver(), "docker": apps.erro, "jobs": apps.jobs,
        "atualizacao": atualizacao.ver(), "visual": visual(), "avatar": link_avatar(),
        "papel": f"/papel?v={int(os.path.getmtime(papel()))}&b={bilhete('//papel')}" if os.path.exists(papel()) else "",
    }


# Tudo que um membro pode usar. O que nao esta aqui e so do dono.
LIVRES = {"/api/" + r for r in ("estado inicio arquivos lixeira enviar papel pasta renomear mover excluir compartilhar buscar fotos texto "
                                "compactar extrair tarefa visual senha sair abrir progresso avatar").split()}


class Painel(BaseHTTPRequestHandler):
    server_version = "MVOS"
    sys_version = ""
    timeout = 60

    def log_message(self, *a):
        pass

    def cabecalhos(self, status, tipo, tamanho=None, extra=(), csp=None):
        self.send_response(status)
        self.send_header("Content-Type", tipo)
        if tamanho is not None:
            self.send_header("Content-Length", str(tamanho))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        nome = re.sub(r":\d+$", "", self.headers.get("Host", "") if self.headers else "")
        molduras = f"http://{nome}:*" if re.fullmatch(r"[A-Za-z0-9.\-]+|\[[0-9A-Fa-f:.]+\]", nome) else "'none'"
        self.send_header("Content-Security-Policy", csp or f"frame-src {molduras}; default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob:; "
                         "object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'")
        for k, v in extra:
            self.send_header(k, v)
        self.end_headers()

    def enviar(self, corpo, status=200, tipo="application/json; charset=utf-8"):
        if not isinstance(corpo, bytes):
            corpo = json.dumps(corpo, ensure_ascii=False).encode()
        self.cabecalhos(status, tipo, len(corpo), [("Cache-Control", "no-store")])
        self.wfile.write(corpo)

    def logado(self, rota):
        """Confere a sessao, assume a conta dela e barra os membros fora do que e deles."""
        with trava:
            fim, uid = sessoes.get(chave_sessao(self.headers.get("X-Liquid", "")), (0, ""))
        if fim < time.time() or (uid and uid not in ler_config().get("membros", {})):
            raise Erro("login", 401)
        if fim < time.time() + DURACAO - 86400:
            with trava:
                s = sessoes.get(chave_sessao(self.headers.get("X-Liquid", "")))
                if s:  # pode ter saido neste meio tempo
                    s[0] = time.time() + DURACAO
                    guardar_sessoes()
        ctx.uid = uid
        if uid and rota not in LIVRES:
            raise Erro("Só o dono do servidor pode fazer isso.", 403)

    def tratar(self, func):
        ctx.uid = ""
        try:
            url = urlsplit(self.path)
            func(url.path, {k: v[0] for k, v in parse_qs(url.query).items()})
        except Erro as e:
            self.enviar({"erro": str(e)}, e.status)
        except (BrokenPipeError, ConnectionError, TimeoutError):
            self.close_connection = True
        except OSError as e:
            self.enviar({"erro": "O disco recusou: " + (e.strerror or "erro")}, 500)

    def do_GET(self):
        self.tratar(self.get)

    def do_POST(self):
        self.tratar(self.post)

    def do_PUT(self):
        self.tratar(self.put)

    def get(self, rota, q):
        fixos = {"/": ("index.html", "text/html"), "/app.js": ("app.js", "text/javascript"), "/enfeites.js": ("enfeites.js", "text/javascript"), "/estilo.css": ("estilo.css", "text/css")}
        if rota in fixos:
            with open(os.path.join(BASE, fixos[rota][0]), "rb") as f:
                return self.enviar(f.read(), tipo=fixos[rota][1] + "; charset=utf-8")
        if rota == "/arquivo":
            return self.arquivo(q)
        if rota == "/papel":
            if not bilhete_ok("//papel", q) or not os.path.exists(papel()):
                raise Erro("Não encontrado", 404)
            with open(papel(), "rb") as f:
                dados = f.read()
            self.cabecalhos(200, "image/jpeg", len(dados), [("Cache-Control", "private, max-age=86400")])
            return self.wfile.write(dados)
        if rota == "/avatar":
            if not bilhete_ok("//avatar", q) or not os.path.exists(avatar()):
                raise Erro("Não encontrado", 404)
            with open(avatar(), "rb") as f:
                return self.enviar(f.read(), tipo="image/jpeg")
        if rota == "/mini":
            rel = q.get("p", "")
            if not bilhete_ok(rel, q):
                raise Erro("Esse link venceu.", 403)
            dados = miniatura(caminho(rel), "g" in q)
            self.cabecalhos(200, "image/jpeg", len(dados), [("Cache-Control", "private, max-age=86400")])
            return self.wfile.write(dados)
        if rota == "/icone.png":
            with open(os.path.join(BASE, "icone.b64")) as f:
                return self.enviar(base64.b64decode(f.read()), tipo="image/png")
        self.logado(rota)
        if rota == "/api/estado":
            return self.enviar(estado_membro() if usuario() else estado())
        if rota == "/api/arquivos":
            return self.enviar(listar(q.get("p")))
        if rota == "/api/buscar":
            return self.enviar(buscar(q.get("q")))
        if rota == "/api/inicio":
            return self.enviar(inicio())
        if rota == "/api/fotos":
            return self.enviar(fotos())
        if rota == "/api/texto":
            return self.enviar(ler_texto(q.get("p")))
        if rota == "/api/progresso":
            try:
                p = json.loads(ler("/run/mvos-atualizacao.json") or "{}")
            except ValueError:
                p = {}
            p["ativo"] = bool(p) and p["pct"] < 100 and not p.get("erro") and time.time() - p.get("quando", 0) < 240
            return self.enviar({**p, "versao": VERSAO})
        if rota == "/api/monitor":
            return self.enviar({"passado": list(medidor.passado), "processos": processos()})
        if rota == "/api/contas":
            ms = []
            for i, m in ler_config().get("membros", {}).items():
                ms.append({"id": i, "nome": m["nome"], "cota": m.get("cota", 0), "usado": tamanho_de(os.path.join(MEMBROS, i), os.path.join(RAIZ, "lixeiras", i))})
            return self.enviar(ms)
        if rota == "/api/lixeira":
            return self.enviar(lixo())
        if rota == "/api/loja":
            with open(os.path.join(BASE, "catalogo.json"), "rb") as f:
                return self.enviar(f.read())
        if rota == "/api/backup":
            return self.enviar(ajudante("backup-ver", tempo=60).encode())
        if rota == "/api/registro":
            return self.enviar({"texto": ajudante("registro", q.get("id", ""))})
        if rota == "/api/armazenamento":
            d = shutil.disk_usage("/")
            return self.enviar({**tamanhos.ver(), "total": d.total, "usado": d.total - d.free, "livre": d.free, "discos": discos()})
        raise Erro("Não encontrado", 404)

    def arquivo(self, q):
        rel = q.get("p", "")
        if not bilhete_ok(rel, q):
            raise Erro("Esse link venceu. Volta no painel e abre de novo.", 403)
        c = caminho(rel)
        nome = os.path.basename(c)
        if os.path.isdir(c):
            return self.zipar(c, nome)
        if not os.path.isfile(c):
            raise Erro("Esse arquivo não existe mais.", 404)
        tipo = mimetypes.guess_type(nome)[0] or "application/octet-stream"
        # So abre no navegador o que nao consegue rodar codigo
        abrir = "ver" in q and (tipo in ("application/pdf", "text/plain") or (tipo.startswith(("image/", "video/", "audio/")) and "svg" not in tipo))
        if not abrir:
            tipo = "application/octet-stream"
        elif tipo == "text/plain":
            tipo += "; charset=utf-8"
        tam = os.path.getsize(c)
        ini, fim, status = 0, tam - 1, 200
        m = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", ""))
        if m and (m[1] or m[2]) and tam:
            if m[1]:
                ini, fim = int(m[1]), min(int(m[2]), tam - 1) if m[2] else tam - 1
            else:
                ini = max(0, tam - int(m[2]))
            if ini > fim:
                return self.cabecalhos(416, "text/plain", 0, [("Content-Range", f"bytes */{tam}")])
            status = 206
        extra = [("Accept-Ranges", "bytes"), ("Cache-Control", "private, max-age=3600"),
                 ("Content-Disposition", f"{'inline' if abrir else 'attachment'}; filename*=UTF-8''{quote(nome, safe='')}")]
        if status == 206:
            extra.append(("Content-Range", f"bytes {ini}-{fim}/{tam}"))
        resta = fim - ini + 1
        self.cabecalhos(status, tipo, resta, extra, csp="default-src 'none'; img-src 'self'; media-src 'self'; style-src 'unsafe-inline'")
        with open(c, "rb") as f:
            f.seek(ini)
            while resta > 0:
                b = f.read(min(262144, resta))
                if not b:
                    break
                self.wfile.write(b)
                resta -= len(b)

    def zipar(self, c, nome):
        self.cabecalhos(200, "application/zip", None, [("Content-Disposition", f"attachment; filename*=UTF-8''{quote(nome + '.zip', safe='')}")])
        with zipfile.ZipFile(self.wfile, "w", zipfile.ZIP_STORED, strict_timestamps=False) as z:
            for pasta, _, nomes in os.walk(c):
                for n in nomes:
                    a = os.path.join(pasta, n)
                    if os.path.isfile(a) and not os.path.islink(a):
                        z.write(a, os.path.relpath(a, os.path.dirname(c)))

    def put(self, rota, q):
        self.logado(rota)
        if rota == "/api/papel":
            n = self.headers.get("Content-Length", "")
            if not n.isdigit() or int(n) > 12_000_000:
                raise Erro("Essa imagem é grande demais.", 413)
            dados = self.rfile.read(int(n))
            if not dados.startswith(b"\xff\xd8\xff"):
                raise Erro("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")
            with open(papel() + ".tmp", "wb") as f:
                f.write(dados)
            os.replace(papel() + ".tmp", papel())
            return self.enviar(self.salvar_visual({"fundo": "papel"}))
        if rota == "/api/avatar":
            n = self.headers.get("Content-Length", "")
            if not n.isdigit() or int(n) > 1_000_000:
                raise Erro("Essa imagem é grande demais.", 413)
            dados = self.rfile.read(int(n))
            if not dados.startswith(b"\xff\xd8\xff"):
                raise Erro("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")
            with open(avatar() + ".tmp", "wb") as f:
                f.write(dados)
            os.replace(avatar() + ".tmp", avatar())
            return self.enviar({"avatar": link_avatar()})
        if rota != "/api/enviar":
            raise Erro("Não encontrado", 404)
        pasta, nome = caminho(q.get("p")), nome_ok(q.get("nome"))
        if not os.path.isdir(pasta):
            raise Erro("Essa pasta não existe mais.", 404)
        if q.get("sub"):  # envio de pasta inteira
            partes = [nome_ok(x) for x in q["sub"].split("/")]
            if len(partes) > 30:
                raise Erro("Pastas demais uma dentro da outra.")
            livre_aqui(pasta, partes[0])
            pasta = os.path.join(pasta, *partes)
            os.makedirs(pasta, exist_ok=True)
        tam = self.headers.get("Content-Length", "")
        if not tam.isdigit():
            raise Erro("Faltou o tamanho do arquivo.", 411)
        resta = int(tam)
        tem_espaco(resta)
        tmp = os.path.join(TEMP, secrets.token_hex(12))
        ocupados.add(tmp)
        try:
            with open(tmp, "xb") as f:
                while resta:
                    b = self.rfile.read(min(262144, resta))
                    if not b:
                        raise ConnectionError
                    f.write(b)
                    resta -= len(b)
            with trava:
                final = sem_repetir(pasta, nome)
                quando = data_da_foto(tmp, nome) or q.get("data", "")  # data original, pra galeria ficar em ordem
                if quando.isdigit() and 0 < int(quando) < time.time() + 86400:
                    os.utime(tmp, (int(quando), int(quando)))
                os.rename(tmp, final)
            cotas.pop(usuario(), None)
            inicios.pop(usuario(), None)
        finally:
            ocupados.discard(tmp)
            if os.path.exists(tmp):
                os.remove(tmp)
        self.enviar({"nome": os.path.basename(final)})

    def post(self, rota, q):
        if rota != "/api/entrar":
            self.logado(rota)
        n = self.headers.get("Content-Length", "0")
        if not n.isdigit() or int(n) > (3_000_000 if rota == "/api/texto" else 200_000):
            raise Erro("Pedido grande demais.", 413)
        try:
            d = json.loads(self.rfile.read(int(n)) or b"{}")
        except ValueError:
            d = None
        if not isinstance(d, dict):
            raise Erro("Pedido inválido.")
        if rota == "/api/entrar":
            return self.entrar(d)
        acao = {"/api/sair": self.sair, "/api/avatar": self.tirar_avatar, "/api/senha": self.senha, "/api/atualizar": self.atualizar, "/api/visual": self.salvar_visual, "/api/backup": self.backup,
                "/api/rede": self.rede, "/api/energia": self.energia, "/api/compartilhar": self.compartilhar,
                "/api/contas": self.contas, "/api/texto": gravar_texto, "/api/extrair": lambda d: extrair(d.get("p")),
                "/api/compactar": lambda d: compactar(self.lista_de(d), d.get("pasta")), "/api/baixar-link": lambda d: baixar_link(d.get("url"), d.get("p")),
                "/api/tarefa": self.dispensar, "/api/abrir": self.abrir, "/api/servico": self.servico, "/api/links/criar": self.criar_link,
                "/api/links/remover": self.remover_link, "/api/pasta": self.pasta, "/api/renomear": self.renomear, "/api/mover": self.mover,
                "/api/excluir": self.excluir, "/api/lixeira": self.lixeira, "/api/app": self.app, "/api/instalar": self.instalar,
                "/api/medir": lambda d: tamanhos.ver(True), "/api/limpar": lambda d: {"texto": ajudante("limpar").strip()}}.get(rota)
        if not acao:
            raise Erro("Não encontrado", 404)
        self.enviar(acao(d) or {"ok": True})

    def abrir(self, d):
        """Prepara um app do servidor pra abrir dentro do painel."""
        i = str(d.get("id", ""))
        if i == "crafty" and not usuario():
            porta, seguro = SERVICOS["crafty"]["porta"], True
        elif i == "nextcloud":
            porta, seguro = SERVICOS["nextcloud"]["porta"], False
        else:
            a = next((a for a in apps.ver() if a["id"] == i and a["estado"] == "running"), None)
            if not a:
                raise Erro("Esse app não está funcionando agora.", 404)
            porta, seguro = a["porta"], False
        try:
            p = janela.abrir(porta, seguro, PORTA)
        except OSError:
            p = None
        if not p:
            raise Erro("Esse app não abre aqui dentro. Usa o botão de abrir em outra aba.")
        return {"porta": p}

    def dispensar(self, d):
        with trava:
            if tarefas.lista.get(usuario(), {}).get("fase") != "rodando":
                tarefas.lista.pop(usuario(), None)

    def contas(self, d):
        acao, i = d.get("acao"), str(d.get("id", ""))
        senha, cota_gb = str(d.get("senha", "")), d.get("cota", 0)
        if not isinstance(cota_gb, int) or not 0 <= cota_gb <= 100_000:
            raise Erro("O espaço precisa ser um número de GB.")
        if (acao == "criar" or senha) and len(senha) < 8:
            raise Erro("A senha precisa de pelo menos 8 caracteres.")
        with trava:
            cfg = ler_config()
            ms = cfg.setdefault("membros", {})
            if acao == "criar":
                nome = re.sub(r"\s+", " ", str(d.get("nome", ""))).strip()[:24]
                if not re.fullmatch(r"[\w .-]{2,24}", nome) or nome.lower() == "dono" or any(simples(m["nome"]) == simples(nome) for m in ms.values()):
                    raise Erro("Esse nome não pode ser usado ou já existe.")
                if len(ms) >= 20:
                    raise Erro("O limite é de 20 contas.")
                i = secrets.token_hex(6)
                ms[i] = {"nome": nome}
                for p in PASTAS:
                    os.makedirs(os.path.join(MEMBROS, i, p), exist_ok=True)
            elif i not in ms:
                raise Erro("Essa conta não existe mais.", 404)
            if acao == "apagar":
                del ms[i]
                if os.path.exists(os.path.join(DADOS, "avatar-" + i)):
                    os.remove(os.path.join(DADOS, "avatar-" + i))
            elif acao in ("criar", "editar"):
                ms[i]["cota"] = cota_gb
                if senha:
                    ms[i]["sal"] = secrets.token_hex(16)
                    ms[i]["hash"] = gerar_hash(senha, ms[i]["sal"])
            else:
                raise Erro("Ação desconhecida.")
            salvar_config(cfg)
            if acao == "apagar" or senha:
                for k in [k for k, v in sessoes.items() if v[1] == i]:
                    del sessoes[k]
                guardar_sessoes()
        if acao == "apagar":  # os arquivos vao pra lixeira do dono, nada some na hora
            c = os.path.join(MEMBROS, i)
            if os.path.isdir(c):
                x = os.path.join(LIXEIRA, secrets.token_hex(8))
                os.mkdir(x)
                with open(os.path.join(x, "info.json"), "w", encoding="utf-8") as f:
                    json.dump({"nome": "Conta de " + str(d.get("nome") or i)[:24].replace("/", "_"), "de": ".", "quando": time.time()}, f)
                os.rename(c, os.path.join(x, "item"))
            shutil.rmtree(os.path.join(RAIZ, "lixeiras", i), ignore_errors=True)

    def conferir(self, senha, uid=""):
        ip, agora = self.client_address[0], time.time()
        with trava:
            recentes = [t for t in falhas.get(ip, []) if agora - t < 300]
            if len(recentes) >= 5:
                raise Erro("Muitas tentativas. Espera 5 minutos.", 429)
            falhas[ip] = recentes + [agora]  # conta antes de testar
        cfg = ler_config()
        dono = cfg.get("membros", {}).get(uid) if uid else cfg
        # conta inexistente gasta o mesmo tempo, pra ninguem descobrir os nomes
        certo = hmac.compare_digest(gerar_hash(str(senha or ""), (dono or {}).get("sal", "00" * 16)), (dono or {}).get("hash", "x"))
        if not certo:
            raise Erro("Usuário ou senha errados. Tenta de novo." if uid or cfg.get("membros") else "Senha errada. Tenta de novo.", 403)
        with trava:
            falhas.pop(ip, None)

    def entrar(self, d):
        nome, uid = simples(str(d.get("usuario", "")).strip()), ""
        if nome and nome != "dono":
            uid = next((i for i, m in ler_config().get("membros", {}).items() if simples(m["nome"]) == nome), "-")
        self.conferir(d.get("senha"), uid)
        t, agora = secrets.token_urlsafe(32), time.time()
        with trava:
            for velha in [k for k, v in sessoes.items() if v[0] < agora]:
                del sessoes[velha]
            sessoes[chave_sessao(t)] = [agora + DURACAO, uid]
            guardar_sessoes()
        self.enviar({"sessao": t})

    def sair(self, d):
        with trava:
            sessoes.pop(chave_sessao(self.headers.get("X-Liquid", "")), None)
            guardar_sessoes()

    def tirar_avatar(self, d):
        if os.path.exists(avatar()):
            os.remove(avatar())

    def senha(self, d):
        nova = str(d.get("nova", ""))
        if len(nova) < 8:
            raise Erro("A senha nova precisa de pelo menos 8 caracteres.")
        self.conferir(d.get("atual"), usuario())
        with trava:
            cfg = ler_config()
            g = gaveta(cfg)
            g["sal"] = secrets.token_hex(16)
            g["hash"] = gerar_hash(nova, g["sal"])
            salvar_config(cfg)
            minha = chave_sessao(self.headers.get("X-Liquid", ""))
            global CHAVE
            if not usuario():
                CHAVE = secrets.token_bytes(32)  # trocar a senha do dono tambem cancela os links compartilhados
                cfg["chave"] = CHAVE.hex()
                salvar_config(cfg)
            for k in [k for k, v in sessoes.items() if k != minha and v[1] == usuario()]:
                del sessoes[k]
            guardar_sessoes()

    def salvar_visual(self, d):
        with trava:
            cfg = ler_config()
            novo = gaveta(cfg)["visual"] = dict(VISUAL) if d.get("padrao") else validar_visual(d)
            salvar_config(cfg)
        return {"visual": novo}

    def backup(self, d):
        if d.get("acao") == "iniciar":
            ajudante("backup-iniciar", tempo=60)
        elif d.get("acao") == "config":
            ajudante("backup-config", entrada=json.dumps(d), tempo=60)
        else:
            raise Erro("Ação desconhecida.")

    def rede(self, d):
        if d.get("ligar"):
            ajudante("rede-ligar", entrada=str(d.get("senha", "")), tempo=600)
        else:
            ajudante("rede-desligar")

    def energia(self, d):
        if d.get("acao") not in ("reiniciar", "desligar"):
            raise Erro("Ação desconhecida.")
        self.conferir(d.get("senha"))
        ajudante("energia", d["acao"])

    def compartilhar(self, d):
        c = caminho(d.get("p"))
        dias = d.get("dias")
        if c == raiz() or not os.path.exists(c):
            raise Erro("Esse arquivo não existe mais.", 404)
        if dias not in (1, 7, 30):
            raise Erro("Escolhe por quanto tempo o link vale.")
        rel = relativo(c)
        return {"link": f"/arquivo?p={quote(rel)}&b={bilhete(rel, dias * 86400)}"}

    def atualizar(self, d):
        if d.get("acao") == "procurar":
            atualizacao.procurar()
            atualizacao.quando = int(time.time())
        elif d.get("acao") == "instalar":
            if any(j["fase"] != "erro" for j in list(apps.jobs.values())):
                raise Erro("Espera o app terminar de instalar.", 409)
            atualizacao.instalar()
        elif d.get("acao") == "auto":
            with trava:
                cfg = ler_config()
                cfg["auto"] = bool(d.get("ligado"))
                cfg.pop("tentou", None)
                salvar_config(cfg)
            atualizacao.acordar.set()  # ligou: ja procura e instala na hora
        else:
            raise Erro("Ação desconhecida.")
        return atualizacao.ver()

    def servico(self, d):
        s = SERVICOS.get(str(d.get("id")))
        if not s or not s["reinicia"]:
            raise Erro("Serviço desconhecido.")
        ajudante("servico", str(d["id"]))

    def criar_link(self, d):
        nome, url = str(d.get("nome", "")).strip()[:24], str(d.get("url", "")).strip()[:300]
        try:
            p = urlsplit(url)
            valido = p.scheme in ("http", "https") and bool(p.hostname)
        except ValueError:
            valido = False
        if not nome or not valido:
            raise Erro("Coloca um nome e um endereço que comece com http:// ou https://")
        with trava:
            cfg = ler_config()
            links = cfg.setdefault("apps", [])
            if len(links) >= 40:
                raise Erro("Limite de 40 atalhos.")
            cor = str(d.get("cor", ""))
            links.append({"id": secrets.token_hex(4), "nome": nome, "url": url, "simbolo": str(d.get("simbolo", "")).strip()[:4], "cor": cor if COR.fullmatch(cor) else ""})
            salvar_config(cfg)

    def remover_link(self, d):
        with trava:
            cfg = ler_config()
            cfg["apps"] = [a for a in cfg.get("apps", []) if a["id"] != d.get("id")]
            salvar_config(cfg)

    def pasta(self, d):
        onde = caminho(d.get("p"))
        alvo = os.path.join(onde, livre_aqui(onde, nome_ok(d.get("nome"))))
        if os.path.lexists(alvo):
            raise Erro("Já existe algo com esse nome aqui.", 409)
        os.mkdir(alvo)

    def renomear(self, d):
        c = item(d.get("p"))
        alvo = os.path.join(os.path.dirname(c), livre_aqui(os.path.dirname(c), nome_ok(d.get("nome"))))
        if alvo != c:
            if os.path.lexists(alvo):
                raise Erro("Já existe algo com esse nome aqui.", 409)
            os.rename(c, alvo)

    @staticmethod
    def lista_de(d):
        ps = d.get("itens")
        if not isinstance(ps, list) or not 0 < len(ps) <= 2000:
            raise Erro("Escolhe pelo menos um arquivo.")
        return ps

    def mover(self, d):
        destino = caminho(d.get("destino"))
        if not os.path.isdir(destino):
            raise Erro("Essa pasta não existe mais.", 404)
        cs = [item(p) for p in self.lista_de(d)]
        if any(destino == c or destino.startswith(c + os.sep) for c in cs):
            raise Erro("Não dá pra mover uma pasta pra dentro dela mesma.")
        for c in cs:
            if os.path.dirname(c) != destino:
                os.rename(c, sem_repetir(destino, os.path.basename(c)))

    def excluir(self, d):
        for p in self.lista_de(d):
            para_lixeira(p)

    def lixeira(self, d):
        if d.get("acao") == "esvaziar":
            for i in os.listdir(lixeira_dir()):
                shutil.rmtree(os.path.join(lixeira_dir(), i), ignore_errors=True)
            if not usuario():
                tamanhos.ver(True)
        elif d.get("acao") in ("restaurar", "apagar"):
            da_lixeira(d.get("id"), d["acao"] == "apagar")
        else:
            raise Erro("Ação desconhecida.")

    def app(self, d):
        acao, i = d.get("acao"), str(d.get("id", ""))
        if acao == "dispensar":
            with trava:
                if apps.jobs.get(i, {}).get("fase") == "erro":
                    del apps.jobs[i]
            return
        a = next((a for a in apps.ver() if a["id"] == i), None)
        if not a:
            raise Erro("Esse app não está instalado.", 404)
        if i in apps.jobs and apps.jobs[i]["fase"] != "erro":
            raise Erro("Espera a instalação terminar.", 409)
        if acao == "atualizar":
            apps.jobs.pop(i, None)
            return apps.iniciar(i, a["nome"], ["atualizar", i])
        if acao not in ("ligar", "parar", "reiniciar", "remover", "remover-tudo"):
            raise Erro("Ação desconhecida.")
        ajudante(acao, i)
        apps.ver(True)

    def instalar(self, d):
        if shutil.disk_usage("/").free < RESERVA + 2 * 1024**3:
            raise Erro("Falta espaço. Libera pelo menos 5 GB antes de instalar um app.", 507)
        if d.get("id"):
            with open(os.path.join(BASE, "catalogo.json"), encoding="utf-8") as f:
                a = next((a for a in json.load(f) if a["id"] == d["id"]), None)
            if not a:
                raise Erro("Esse app não está na loja.", 404)
            apps.jobs.pop(a["id"], None)
            return apps.iniciar(a["id"], a["nome"], ["instalar", a["id"]])
        chave = "x-novo"
        apps.jobs.pop(chave, None)
        apps.iniciar(chave, str(d.get("nome", ""))[:24] or "App", ["instalar-imagem"], json.dumps(d))


if __name__ == "__main__":
    if "--senha" in sys.argv:
        definir_senha()
        sys.exit()
    for p in (ARQUIVOS, LIXEIRA, TEMP, MEMBROS, MINIS, COMPARTILHADO, *(os.path.join(ARQUIVOS, x) for x in PASTAS)):
        os.makedirs(p, exist_ok=True)
    for x in os.listdir(TEMP):  # sobras de envios interrompidos
        x = os.path.join(TEMP, x)
        shutil.rmtree(x, ignore_errors=True) if os.path.isdir(x) else os.remove(x)
    for x in os.scandir(MINIS):  # miniaturas com mais de 90 dias sao refeitas se precisar
        if x.stat().st_mtime < time.time() - 90 * 86400:
            os.remove(x.path)
    try:
        antigo = os.path.join(DADOS, "sessoes.json")  # formato da 1.0
        with open(SESSOES if os.path.exists(SESSOES) else antigo) as f:
            for k, v in json.load(f).items():
                v = v if isinstance(v, list) else [v, ""]
                if v[0] > time.time():
                    sessoes[k] = v
    except (OSError, ValueError):
        pass
    threading.Thread(target=medidor.rodar, daemon=True).start()
    cfg = ler_config()
    if not cfg.get("chave"):
        cfg["chave"] = CHAVE.hex()
        salvar_config(cfg)
    CHAVE = bytes.fromhex(cfg["chave"])
    threading.Thread(target=atualizacao.rodar, daemon=True).start()
    threading.Thread(target=copia.rodar, daemon=True).start()
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("0.0.0.0", PORTA), Painel).serve_forever()
