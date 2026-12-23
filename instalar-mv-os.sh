#!/usr/bin/env bash
# MV OS 1.0 - painel para Ubuntu Server
# Novidade: Personalização completa: papel de parede, cores, modo claro, ícones e ordem dos apps
# Novidade: Backup automático em HD externo
# Novidade: Pasta de rede, links de compartilhamento e envio de pastas inteiras
# Novidade: Atualizações pela internet
#
#   Instalar:      sudo bash instalar-mv-os.sh
#   Atualizar pela rede:  sudo bash instalar-mv-os.sh --repo SEU-USUARIO/mv-os
#   Trocar senha:  sudo bash instalar-mv-os.sh --senha
#   Remover:       sudo bash instalar-mv-os.sh --remover
set -euo pipefail
PASTA=/opt/liquidos
DADOS=/var/lib/liquidos
PORTA=8090
RAIZ=/srv/liquidos
[ "$(id -u)" = 0 ] || { echo "Roda com sudo: sudo bash $0"; exit 1; }

if [ "${1:-}" = "--remover" ]; then
  systemctl disable --now liquidos 2>/dev/null || true
  if command -v docker >/dev/null; then
    docker ps -aq --filter label=liquidos=1 | xargs -r docker rm -f >/dev/null || true
  fi
  [ ! -x "$PASTA/ajudante.py" ] || "$PASTA/ajudante.py" rede-desligar >/dev/null 2>&1 || true
  rm -f /etc/liquidos-repo /etc/systemd/system/liquidos.service /etc/sudoers.d/liquidos
  rm -rf "$PASTA" "$DADOS" /var/lib/liquidos-apps /var/lib/mvos
  systemctl daemon-reload
  userdel liquidos 2>/dev/null || true
  echo "MV OS removido. O Minecraft e o Nextcloud continuam como estavam."
  echo "Seus arquivos continuam em $RAIZ e os dados dos apps continuam no Docker."
  exit 0
fi
criar_senha() {
  LIQUID_DADOS="$DADOS" python3 "$PASTA/server.py" --senha
  chown -R liquidos:liquidos "$DADOS"
}
if [ "${1:-}" = "--senha" ]; then
  criar_senha; systemctl restart liquidos; echo "Senha trocada."; exit 0
fi

if [ "${1:-}" = "--repo" ]; then
  # aceita usuario/repositorio ou o link inteiro
  REPO=$(printf '%s' "${2:-}" | sed -E 's#^https?://(www\.)?github\.com/##; s#(\.git)?/*$##')
  if ! [[ "$REPO" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]]; then
    echo "Usa assim: sudo bash $0 --repo SEU-USUARIO/mv-os"; exit 1
  fi
  printf '%s\n' "$REPO" > /etc/liquidos-repo; chmod 644 /etc/liquidos-repo
  echo "As atualizacoes vao vir de github.com/$REPO"
fi
export DEBIAN_FRONTEND=noninteractive

command -v python3 >/dev/null || { apt-get update && apt-get install -y python3; }
if ! systemctl is-active --quiet liquidos && ss -Hltn "sport = :$PORTA" | grep -q .; then
  echo "A porta $PORTA ja esta sendo usada por outro programa. Nada foi instalado."; exit 1
fi
if ! command -v docker >/dev/null; then
  echo "Instalando o Docker (usado pela loja de apps). Pode demorar alguns minutos..."
  apt-get update -qq && apt-get install -y docker.io >/dev/null
fi
command -v rsync >/dev/null || { apt-get update -qq && apt-get install -y rsync >/dev/null; }
systemctl enable --now docker >/dev/null 2>&1 || echo "Aviso: o Docker nao ligou, entao a loja de apps nao vai funcionar ainda."
id liquidos >/dev/null 2>&1 || useradd --system --no-create-home --home-dir "$DADOS" --shell /usr/sbin/nologin liquidos
rm -rf "$PASTA.antigo"; [ ! -d "$PASTA" ] || cp -a "$PASTA" "$PASTA.antigo"  # pra voltar se der errado
mkdir -p "$PASTA"
install -d -o liquidos -g liquidos -m 700 "$DADOS"
install -d -o liquidos -g liquidos -m 755 "$RAIZ"
cat > "$PASTA/server.py" <<'FIM_MVOS_ARQUIVO'
#!/usr/bin/env python3
"""MV OS - painel para Ubuntu Server. So usa a biblioteca padrao do Python."""
import getpass, hashlib, hmac, json, mimetypes, os, re, secrets, shutil, socket, subprocess, sys, threading, time, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, urlsplit

VERSAO = "1.0"
BASE = os.path.dirname(os.path.abspath(__file__))
DADOS = os.environ.get("LIQUID_DADOS", "/var/lib/liquidos")
CONFIG = os.path.join(DADOS, "config.json")
SESSOES = os.path.join(DADOS, "sessoes.json")
PORTA = int(os.environ.get("LIQUID_PORTA", "8090"))
DURACAO = 7 * 24 * 3600
trava = threading.Lock()
sessoes, falhas = {}, {}

RAIZ = os.environ.get("LIQUID_ARQUIVOS", "/srv/liquidos")
ARQUIVOS, LIXEIRA, TEMP = (os.path.join(RAIZ, p) for p in ("arquivos", "lixeira", "enviando"))
PASTAS = ("Documentos", "Fotos", "Vídeos", "Músicas", "Livros")  # usadas pelos apps: nao dá pra renomear nem apagar
RESERVA = 3 * 1024**3  # deixa 3 GB livres pro sistema e pro Minecraft
AJUDANTE = ["sudo", "-n", BASE + "/ajudante.py"]
CHAVE = secrets.token_bytes(32)  # trocada pela chave salva quando o painel liga
PAPEL = os.path.join(DADOS, "papel")
COR = re.compile(r"#[0-9a-f]{6}")
VISUAL = {"nome": "MV OS", "modo": "escuro", "fundo": "mare", "cores": ["#0e5d66", "#7d3b30", "#0a3a50"], "destaque": "#ffd3a0", "vidro": 50, "escurecer": 30,
          "cantos": 22, "icones": "m", "menu": "lado", "fonte": "padrao", "relogio": "grande", "saudacao": "", "blocos": ["relogio", "sistema", "apps", "servicos"], "ordem": [], "ocultos": []}
OPCOES = {"modo": ("escuro", "claro"), "fundo": ("mare", "brasa", "mata", "noite", "cores", "papel"), "icones": ("p", "m", "g"), "menu": ("lado", "baixo"),
          "fonte": ("padrao", "redonda", "serifa", "mono"), "relogio": ("grande", "pequeno")}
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

    def rodar(self):
        a, ra, ta = self._cpu(), self._rede(), time.monotonic()
        while True:
            time.sleep(2)
            b, rb, tb = self._cpu(), self._rede(), time.monotonic()
            total = b[0] - a[0]
            self.cpu = 100 * (1 - (b[1] - a[1]) / total) if total > 0 else 0
            self.baixa = max(0, rb[0] - ra[0]) / (tb - ta)
            self.sobe = max(0, rb[1] - ra[1]) / (tb - ta)
            a, ra, ta = b, rb, tb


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


class Atualizacao:
    """Procura versao nova a cada 6 horas. Quem baixa e instala e o ajudante, so do repositorio definido no terminal."""
    def __init__(self):
        self.info, self.erro, self.instalando = {}, "", 0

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
                "notas": self.info.get("notas", []), "erro": self.erro, "visto": bool(self.info or self.erro), "auto": bool(ler_config().get("auto"))}

    def rodar(self):
        time.sleep(3)
        while True:
            self.procurar()
            if self.info.get("tem") and ler_config().get("auto"):
                while enviando or any(j["fase"] != "erro" for j in list(apps.jobs.values())):  # nao corta envios nem instalacoes
                    time.sleep(30)
                try:
                    self.instalar()
                except Erro as e:
                    self.erro = str(e)
            time.sleep(6 * 3600)


atualizacao = Atualizacao()
enviando = set()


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
    def rodar(self):
        time.sleep(90)
        while True:
            try:
                b = json.loads(ajudante("backup-ver", tempo=60))
                st, agora = b["estado"], time.localtime()
                hoje4 = time.mktime((*agora[:3], 4, 0, 0, 0, 0, -1))
                alvo = hoje4 if time.time() >= hoje4 else hoje4 - 86400
                if b["config"].get("auto") and not st.get("rodando") and (st.get("ultimo_ok") or 0) < alvo and (st.get("tentou") or 0) < time.time() - 3 * 3600:
                    ajudante("backup-iniciar", tempo=60)
            except (Erro, ValueError, KeyError):
                pass
            time.sleep(900)


def visual():
    return {**VISUAL, **ler_config().get("visual", {})}


def validar_visual(d):
    v = visual()
    for k, x in d.items():
        if k in OPCOES and x in OPCOES[k]:
            v[k] = x
        elif k in ("nome", "saudacao") and isinstance(x, str):
            v[k] = re.sub(r"[\x00-\x1f]", "", x).strip()[:40]
        elif k == "destaque" and COR.fullmatch(str(x)):
            v[k] = x
        elif k == "cores" and isinstance(x, list) and len(x) == 3 and all(COR.fullmatch(str(c)) for c in x):
            v[k] = x
        elif k in ("vidro", "escurecer", "cantos") and isinstance(x, int) and 0 <= x <= {"vidro": 100, "escurecer": 90, "cantos": 32}[k]:
            v[k] = x
        elif k == "blocos" and isinstance(x, list) and len(set(map(str, x))) == len(x) and set(map(str, x)) <= set(VISUAL["blocos"]):
            v[k] = x
        elif k in ("ordem", "ocultos") and isinstance(x, list) and len(x) <= 100 and all(re.fullmatch(r"[A-Za-z0-9-]{1,45}", str(i)) for i in x):
            v[k] = x
        else:
            raise Erro("Essa opção de visual não é válida.")
    v["nome"] = v["nome"] or VISUAL["nome"]
    if v["fundo"] == "papel" and not os.path.exists(PAPEL):
        raise Erro("Envia uma imagem primeiro.")
    return v


class Tamanhos:
    """Calcula em segundo plano, porque medir o disco inteiro demora."""
    dados, rodando, quando = None, False, 0

    def ver(self, forcar=False):
        with trava:
            velho = time.monotonic() - self.quando > 900 or not self.quando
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


# ---------- arquivos ----------
def caminho(p):
    """Transforma o caminho pedido num caminho real, sempre dentro da pasta de arquivos."""
    p = str(p or "")
    if "\0" in p:
        raise Erro("Caminho inválido.")
    real = os.path.realpath(os.path.join(ARQUIVOS, p.strip("/")))
    if real != ARQUIVOS and not real.startswith(ARQUIVOS + os.sep):
        raise Erro("Caminho inválido.", 403)
    return real


def nome_ok(n):
    n = str(n or "").strip()
    if not n or n in (".", "..") or re.search(r"[/\\\x00-\x1f]", n) or len(n.encode()) > 240:
        raise Erro("Esse nome não pode ser usado.")
    return n


def sem_repetir(pasta, nome):
    base, ext = os.path.splitext(nome)
    novo, i = nome, 2
    while os.path.lexists(os.path.join(pasta, novo)):
        novo, i = f"{base} ({i}){ext}", i + 1
    return os.path.join(pasta, novo)


def item(p):
    """Um arquivo ou pasta que pode ser alterado (nao a raiz nem as pastas padrao)."""
    c = caminho(p)
    if c == ARQUIVOS or (os.path.dirname(c) == ARQUIVOS and os.path.basename(c) in PASTAS):
        raise Erro("Essa pasta é usada pelos apps, então ela fica onde está.")
    if not os.path.exists(c):
        raise Erro("Esse arquivo não existe mais.", 404)
    return c


def bilhete(rel, vale=6 * 3600):
    """Link temporario, porque <img> e downloads nao mandam o cabecalho de login."""
    fim = (int(time.time()) // 3600 + 1) * 3600 + vale
    return f"{fim}." + hmac.new(CHAVE, f"{fim}\n{rel}".encode(), "sha256").hexdigest()


def bilhete_ok(rel, b):
    fim, _, _ = b.partition(".")
    return fim.isdigit() and int(fim) > time.time() and hmac.compare_digest(
        b.encode(), (f"{fim}." + hmac.new(CHAVE, f"{fim}\n{rel}".encode(), "sha256").hexdigest()).encode())


def listar(p):
    c = caminho(p)
    if not os.path.isdir(c):
        raise Erro("Essa pasta não existe mais.", 404)
    itens = []
    with os.scandir(c) as it:
        for e in it:
            try:
                st, d = e.stat(follow_symlinks=False), e.is_dir(follow_symlinks=False)
                rel = os.path.relpath(e.path, ARQUIVOS)
                itens.append({"nome": e.name, "p": rel, "pasta": d, "t": 0 if d else st.st_size, "data": st.st_mtime,
                              "tipo": "Pasta" if d else EXT.get(e.name.rsplit(".", 1)[-1].lower(), "Outros"),
                              "fixa": c == ARQUIVOS and e.name in PASTAS, "b": bilhete(rel)})
            except (OSError, UnicodeEncodeError):
                continue
    itens.sort(key=lambda i: (not i["pasta"], i["nome"].lower()))
    livre = max(0, shutil.disk_usage(ARQUIVOS).free - RESERVA)
    return {"p": "" if c == ARQUIVOS else os.path.relpath(c, ARQUIVOS), "itens": itens, "livre": livre}


def lixo():
    saida = []
    for i in os.listdir(LIXEIRA):
        try:
            with open(os.path.join(LIXEIRA, i, "info.json"), encoding="utf-8") as f:
                saida.append({"id": i, **json.load(f)})
        except (OSError, ValueError):
            continue
    return sorted(saida, key=lambda x: -x["quando"])


def para_lixeira(p):
    c = item(p)
    i = secrets.token_hex(8)
    d = os.path.join(LIXEIRA, i)
    os.mkdir(d)
    with open(os.path.join(d, "info.json"), "w", encoding="utf-8") as f:
        json.dump({"nome": os.path.basename(c), "de": os.path.relpath(os.path.dirname(c), ARQUIVOS), "quando": time.time()}, f)
    os.rename(c, os.path.join(d, "item"))


def da_lixeira(i, apagar):
    if not re.fullmatch(r"[0-9a-f]{16}", str(i)) or not os.path.isdir(os.path.join(LIXEIRA, i)):
        raise Erro("Isso não está mais na lixeira.", 404)
    d = os.path.join(LIXEIRA, i)
    if not apagar:
        with open(os.path.join(d, "info.json"), encoding="utf-8") as f:
            info = json.load(f)
        destino = caminho(info["de"])
        os.makedirs(destino, exist_ok=True)
        os.rename(os.path.join(d, "item"), sem_repetir(destino, info["nome"]))
    shutil.rmtree(d)


def discos():
    try:
        r = subprocess.run(["lsblk", "-J", "-b", "-o", "NAME,SIZE,TYPE,MODEL,TRAN,ROTA,MOUNTPOINTS"], capture_output=True, text=True, timeout=10)
        return [{"nome": (d.get("model") or d["name"]).strip(), "t": d["size"], "usb": d.get("tran") == "usb",
                 "ssd": not d.get("rota")} for d in json.loads(r.stdout)["blockdevices"] if d["type"] == "disk" and d["size"]
                and not d["name"].startswith(("zram", "loop", "ram"))]
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired):
        return []


def estado():
    mem = {l.split(":")[0]: int(l.split()[1]) * 1024 for l in ler("/proc/meminfo").splitlines() if ":" in l}
    d = shutil.disk_usage("/")
    return {
        "host": socket.gethostname(), "versao": VERSAO, "cpu": round(medidor.cpu, 1), "temp": temperatura(),
        "ram": {"usado": mem["MemTotal"] - mem.get("MemAvailable", 0), "total": mem["MemTotal"]},
        "disco": {"usado": d.total - d.free, "total": d.total},
        "rede": {"baixa": medidor.baixa, "sobe": medidor.sobe}, "ligado": float(ler("/proc/uptime", "0").split()[0]),
        "servicos": [{"id": k, "nome": s["nome"], "ok": porta_aberta(s["porta"]), "reinicia": s["reinicia"]} for k, s in SERVICOS.items()],
        "nucleos": os.cpu_count(), "links": ler_config().get("apps", []), "apps": apps.ver(), "docker": apps.erro, "jobs": apps.jobs,
        "atualizacao": atualizacao.ver(), "visual": visual(),
        "papel": f"/papel?v={int(os.path.getmtime(PAPEL))}&b={bilhete('//papel')}" if os.path.exists(PAPEL) else "",
    }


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
        self.send_header("Content-Security-Policy", csp or "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob:; "
                         "object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'")
        for k, v in extra:
            self.send_header(k, v)
        self.end_headers()

    def enviar(self, corpo, status=200, tipo="application/json; charset=utf-8"):
        if not isinstance(corpo, bytes):
            corpo = json.dumps(corpo, ensure_ascii=False).encode()
        self.cabecalhos(status, tipo, len(corpo), [("Cache-Control", "no-store")])
        self.wfile.write(corpo)

    def logado(self):
        with trava:
            return sessoes.get(chave_sessao(self.headers.get("X-Liquid", "")), 0) > time.time()

    def tratar(self, func):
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
        fixos = {"/": ("index.html", "text/html"), "/app.js": ("app.js", "text/javascript"), "/estilo.css": ("estilo.css", "text/css")}
        if rota in fixos:
            with open(os.path.join(BASE, fixos[rota][0]), "rb") as f:
                return self.enviar(f.read(), tipo=fixos[rota][1] + "; charset=utf-8")
        if rota == "/arquivo":
            return self.arquivo(q)
        if rota == "/papel":
            if not bilhete_ok("//papel", q.get("b", "")) or not os.path.exists(PAPEL):
                raise Erro("Não encontrado", 404)
            with open(PAPEL, "rb") as f:
                dados = f.read()
            self.cabecalhos(200, "image/jpeg", len(dados), [("Cache-Control", "private, max-age=86400")])
            return self.wfile.write(dados)
        if not self.logado():
            raise Erro("login", 401)
        if rota == "/api/estado":
            return self.enviar(estado())
        if rota == "/api/arquivos":
            return self.enviar(listar(q.get("p")))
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
        if not bilhete_ok(rel, q.get("b", "")):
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
        self.cabecalhos(200, "application/zip", None, [("Content-Disposition", f"attachment; filename*=UTF-8''{quote((nome if c != ARQUIVOS else 'Meus arquivos') + '.zip', safe='')}")])
        with zipfile.ZipFile(self.wfile, "w", zipfile.ZIP_STORED, strict_timestamps=False) as z:
            for pasta, _, nomes in os.walk(c):
                for n in nomes:
                    a = os.path.join(pasta, n)
                    if os.path.isfile(a) and not os.path.islink(a):
                        z.write(a, os.path.relpath(a, os.path.dirname(c)))

    def put(self, rota, q):
        if not self.logado():
            raise Erro("login", 401)
        if rota == "/api/papel":
            n = self.headers.get("Content-Length", "")
            if not n.isdigit() or int(n) > 12_000_000:
                raise Erro("Essa imagem é grande demais.", 413)
            dados = self.rfile.read(int(n))
            if not dados.startswith(b"\xff\xd8\xff"):
                raise Erro("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")
            with open(PAPEL + ".tmp", "wb") as f:
                f.write(dados)
            os.replace(PAPEL + ".tmp", PAPEL)
            return self.enviar(self.salvar_visual({"fundo": "papel"}))
        if rota != "/api/enviar":
            raise Erro("Não encontrado", 404)
        pasta, nome = caminho(q.get("p")), nome_ok(q.get("nome"))
        if not os.path.isdir(pasta):
            raise Erro("Essa pasta não existe mais.", 404)
        if q.get("sub"):  # envio de pasta inteira
            partes = [nome_ok(x) for x in q["sub"].split("/")]
            if len(partes) > 30:
                raise Erro("Pastas demais uma dentro da outra.")
            pasta = os.path.join(pasta, *partes)
            os.makedirs(pasta, exist_ok=True)
        tam = self.headers.get("Content-Length", "")
        if not tam.isdigit():
            raise Erro("Faltou o tamanho do arquivo.", 411)
        resta = int(tam)
        if shutil.disk_usage(ARQUIVOS).free - resta < RESERVA:
            self.close_connection = True
            raise Erro("Não cabe: o disco precisa ficar com pelo menos 3 GB livres.", 507)
        tmp = os.path.join(TEMP, secrets.token_hex(12))
        enviando.add(tmp)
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
                os.rename(tmp, final)
        finally:
            enviando.discard(tmp)
            if os.path.exists(tmp):
                os.remove(tmp)
        self.enviar({"nome": os.path.basename(final)})

    def post(self, rota, q):
        n = self.headers.get("Content-Length", "0")
        if not n.isdigit() or int(n) > 200_000:
            raise Erro("Pedido grande demais.", 413)
        try:
            d = json.loads(self.rfile.read(int(n)) or b"{}")
        except ValueError:
            d = None
        if not isinstance(d, dict):
            raise Erro("Pedido inválido.")
        if rota == "/api/entrar":
            return self.entrar(d)
        if not self.logado():
            raise Erro("login", 401)
        acao = {"/api/sair": self.sair, "/api/senha": self.senha, "/api/atualizar": self.atualizar, "/api/visual": self.salvar_visual, "/api/backup": self.backup,
                "/api/rede": self.rede, "/api/energia": self.energia, "/api/compartilhar": self.compartilhar, "/api/servico": self.servico, "/api/links/criar": self.criar_link,
                "/api/links/remover": self.remover_link, "/api/pasta": self.pasta, "/api/renomear": self.renomear, "/api/mover": self.mover,
                "/api/excluir": self.excluir, "/api/lixeira": self.lixeira, "/api/app": self.app, "/api/instalar": self.instalar,
                "/api/medir": lambda d: tamanhos.ver(True), "/api/limpar": lambda d: {"texto": ajudante("limpar").strip()}}.get(rota)
        if not acao:
            raise Erro("Não encontrado", 404)
        self.enviar(acao(d) or {"ok": True})

    def conferir(self, senha):
        ip, agora = self.client_address[0], time.time()
        with trava:
            recentes = [t for t in falhas.get(ip, []) if agora - t < 300]
            if len(recentes) >= 5:
                raise Erro("Muitas tentativas. Espera 5 minutos.", 429)
            falhas[ip] = recentes + [agora]  # conta antes de testar
        cfg = ler_config()
        if not cfg.get("hash") or not hmac.compare_digest(gerar_hash(str(senha or ""), cfg["sal"]), cfg["hash"]):
            raise Erro("Senha errada. Tenta de novo.", 403)
        with trava:
            falhas.pop(ip, None)

    def entrar(self, d):
        self.conferir(d.get("senha"))
        t, agora = secrets.token_urlsafe(32), time.time()
        with trava:
            for velha in [k for k, v in sessoes.items() if v < agora]:
                del sessoes[velha]
            sessoes[chave_sessao(t)] = agora + DURACAO
            guardar_sessoes()
        self.enviar({"sessao": t})

    def sair(self, d):
        with trava:
            sessoes.pop(chave_sessao(self.headers.get("X-Liquid", "")), None)
            guardar_sessoes()

    def senha(self, d):
        nova = str(d.get("nova", ""))
        if len(nova) < 8:
            raise Erro("A senha nova precisa de pelo menos 8 caracteres.")
        self.conferir(d.get("atual"))
        with trava:
            cfg = ler_config()
            cfg["sal"] = secrets.token_hex(16)
            cfg["hash"] = gerar_hash(nova, cfg["sal"])
            salvar_config(cfg)
            minha = chave_sessao(self.headers.get("X-Liquid", ""))
            global CHAVE
            CHAVE = secrets.token_bytes(32)  # trocar a senha tambem cancela os links compartilhados
            cfg["chave"] = CHAVE.hex()
            salvar_config(cfg)
            for k in [k for k in sessoes if k != minha]:
                del sessoes[k]
            guardar_sessoes()

    def salvar_visual(self, d):
        with trava:
            cfg = ler_config()
            cfg["visual"] = dict(VISUAL) if d.get("padrao") else validar_visual(d)
            salvar_config(cfg)
        return {"visual": cfg["visual"]}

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
        if c == ARQUIVOS or not os.path.exists(c):
            raise Erro("Esse arquivo não existe mais.", 404)
        if dias not in (1, 7, 30):
            raise Erro("Escolhe por quanto tempo o link vale.")
        rel = os.path.relpath(c, ARQUIVOS)
        return {"link": f"/arquivo?p={quote(rel)}&b={bilhete(rel, dias * 86400)}"}

    def atualizar(self, d):
        if d.get("acao") == "procurar":
            atualizacao.procurar()
        elif d.get("acao") == "instalar":
            if any(j["fase"] != "erro" for j in list(apps.jobs.values())):
                raise Erro("Espera o app terminar de instalar.", 409)
            atualizacao.instalar()
        elif d.get("acao") == "auto":
            with trava:
                cfg = ler_config()
                cfg["auto"] = bool(d.get("ligado"))
                salvar_config(cfg)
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
        alvo = os.path.join(caminho(d.get("p")), nome_ok(d.get("nome")))
        if os.path.lexists(alvo):
            raise Erro("Já existe algo com esse nome aqui.", 409)
        os.mkdir(alvo)

    def renomear(self, d):
        c = item(d.get("p"))
        alvo = os.path.join(os.path.dirname(c), nome_ok(d.get("nome")))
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
            for i in os.listdir(LIXEIRA):
                shutil.rmtree(os.path.join(LIXEIRA, i), ignore_errors=True)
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
    for p in (ARQUIVOS, LIXEIRA, TEMP, *(os.path.join(ARQUIVOS, x) for x in PASTAS)):
        os.makedirs(p, exist_ok=True)
    for x in os.listdir(TEMP):  # sobras de envios interrompidos
        os.remove(os.path.join(TEMP, x))
    try:
        with open(SESSOES) as f:
            sessoes.update({k: v for k, v in json.load(f).items() if v > time.time()})
    except (OSError, ValueError):
        pass
    threading.Thread(target=medidor.rodar, daemon=True).start()
    cfg = ler_config()
    if not cfg.get("chave"):
        cfg["chave"] = CHAVE.hex()
        salvar_config(cfg)
    CHAVE = bytes.fromhex(cfg["chave"])
    threading.Thread(target=atualizacao.rodar, daemon=True).start()
    threading.Thread(target=Backup().rodar, daemon=True).start()
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("0.0.0.0", PORTA), Painel).serve_forever()
FIM_MVOS_ARQUIVO
cat > "$PASTA/ajudante.py" <<'FIM_MVOS_ARQUIVO'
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


def baixar_painel():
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
            dados = r.read(5_000_001)
    except urllib.error.HTTPError as e:
        falha("Não achei o instalar-mv-os.sh no GitHub. O repositório é público?" if e.code == 404 else f"O GitHub respondeu com erro {e.code}.")
    except OSError:
        falha("Não consegui falar com o GitHub. Tenta de novo daqui a pouco.")
    linhas = dados.rstrip().splitlines()
    if len(dados) > 5_000_000 or not dados.startswith(b"#!/usr/bin/env bash\n# MV OS ") or linhas[-1] != b"# FIM DO MV OS":
        falha("O arquivo no GitHub está incompleto ou não é do MV OS.")
    return repo, dados


def versao_de(texto, padrao):
    m = re.search(padrao, texto, re.M)
    return m[1] if m else "0"


def comparar():
    with open(BASE + "/server.py", encoding="utf-8") as f:
        atual = versao_de(f.read(), r'^VERSAO = "([0-9.]+)"')
    repo, dados = baixar_painel()
    topo = dados[:4000].decode("utf-8", "replace")
    nova = versao_de(topo, r"^# MV OS ([0-9]+(?:\.[0-9]+)*) ")
    partes = lambda v: [int(x) for x in v.split(".")]
    return {"repo": repo, "atual": atual, "nova": nova if repo else "", "tem": bool(repo) and partes(nova) > partes(atual),
            "notas": re.findall(r"^# Novidade: (.{1,200})$", topo, re.M)[:10]}, dados


def atualizar_painel():
    info, dados = comparar()
    if not info["tem"]:
        falha("Você já está na versão mais nova.")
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
    "arquivos": [ARQUIVOS],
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


def main():
    a = sys.argv[1:]
    acao, app = (a + ["", ""])[:2]
    if app and not ID.fullmatch(app):
        falha("App inválido.")
    simples = {"backup-ver": backup_ver, "backup-config": backup_config, "backup-iniciar": backup_iniciar, "backup-rodar": backup_rodar,
               "rede-ligar": rede_ligar, "rede-desligar": rede_desligar}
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
FIM_MVOS_ARQUIVO
cat > "$PASTA/catalogo.json" <<'FIM_MVOS_ARQUIVO'
[
 {"id": "jellyfin", "nome": "Jellyfin", "tipo": "Mídia", "icone": "filme", "cor": "#5b3f8f", "desc": "Assiste os filmes e séries da pasta Vídeos em qualquer aparelho.", "imagem": "jellyfin/jellyfin:latest", "porta": 8096, "interna": 8096, "mem": "1500m", "volumes": ["/config", "/cache"], "pastas": {"Vídeos": "/media/videos", "Músicas": "/media/musicas"}, "nota": "No seu processador, prefere vídeos que não precisem de conversão."},
 {"id": "navidrome", "nome": "Navidrome", "tipo": "Mídia", "icone": "nota", "cor": "#1f6fa8", "desc": "Seu próprio streaming de música, com o que estiver na pasta Músicas.", "imagem": "deluan/navidrome:latest", "porta": 4533, "interna": 4533, "mem": "512m", "volumes": ["/data"], "pastas": {"Músicas": "/music"}},
 {"id": "kavita", "nome": "Kavita", "tipo": "Mídia", "icone": "livro", "cor": "#2f7d52", "desc": "Lê os livros, mangás e quadrinhos da pasta Livros pelo navegador.", "imagem": "jvmilazz0/kavita:latest", "porta": 5000, "interna": 5000, "mem": "768m", "volumes": ["/kavita/config"], "pastas": {"Livros": "/books"}},
 {"id": "audiobookshelf", "nome": "Audiobookshelf", "tipo": "Mídia", "icone": "fone", "cor": "#8a5a1a", "desc": "Audiolivros e podcasts, lembrando onde você parou. Usa a pasta Livros.", "imagem": "ghcr.io/advplyr/audiobookshelf:latest", "porta": 13378, "interna": 80, "mem": "512m", "volumes": ["/config", "/metadata"], "pastas": {"Livros": "/audiobooks"}},
 {"id": "memos", "nome": "Memos", "tipo": "Produtividade", "icone": "papel", "cor": "#a86a1c", "desc": "Notas rápidas, tipo um diário só seu.", "imagem": "neosmemo/memos:stable", "porta": 5230, "interna": 5230, "mem": "256m", "volumes": ["/var/opt/memos"]},
 {"id": "freshrss", "nome": "FreshRSS", "tipo": "Produtividade", "icone": "jornal", "cor": "#a8442a", "desc": "Junta as notícias dos seus sites preferidos num lugar só.", "imagem": "freshrss/freshrss:latest", "porta": 8101, "interna": 80, "mem": "384m", "volumes": ["/var/www/FreshRSS/data", "/var/www/FreshRSS/extensions"]},
 {"id": "excalidraw", "nome": "Excalidraw", "tipo": "Criação", "icone": "lapis", "cor": "#8a3560", "desc": "Quadro branco pra desenhar ideias e fluxos de tela.", "imagem": "excalidraw/excalidraw:latest", "porta": 8102, "interna": 80, "mem": "256m", "volumes": []},
 {"id": "it-tools", "nome": "IT-Tools", "tipo": "Ferramentas", "icone": "chave", "cor": "#3d5566", "desc": "Conversores, geradores e utilidades pra quem programa.", "imagem": "corentinth/it-tools:latest", "porta": 8103, "interna": 80, "mem": "256m", "volumes": []},
 {"id": "uptime-kuma", "nome": "Uptime Kuma", "tipo": "Ferramentas", "icone": "pulso", "cor": "#17705f", "desc": "Avisa quando o Minecraft ou um site sair do ar.", "imagem": "louislam/uptime-kuma:2", "porta": 3001, "interna": 3001, "mem": "512m", "volumes": ["/app/data"]},
 {"id": "gitea", "nome": "Gitea", "tipo": "Ferramentas", "icone": "ramo", "cor": "#4c7a2c", "desc": "Guarda o código dos seus projetos, tipo um GitHub só seu.", "imagem": "gitea/gitea:latest", "porta": 3000, "interna": 3000, "mem": "512m", "volumes": ["/data"]},
 {"id": "openspeedtest", "nome": "OpenSpeedTest", "tipo": "Ferramentas", "icone": "pulso", "cor": "#33548c", "desc": "Mede a velocidade entre o seu aparelho e o servidor.", "imagem": "openspeedtest/latest:latest", "porta": 3010, "interna": 3000, "mem": "256m", "volumes": []}
]
FIM_MVOS_ARQUIVO
cat > "$PASTA/index.html" <<'FIM_MVOS_ARQUIVO'
<!DOCTYPE html>
<html lang="pt-BR" data-fundo="mare">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>MV OS</title>
<link rel="stylesheet" href="estilo.css">
</head>
<body>
<main id="login" hidden>
  <form class="vidro" id="fLogin">
    <h1 id="tituloLogin">MV OS</h1>
    <label>Senha do painel<input type="password" id="senha" autocomplete="current-password" required></label>
    <p class="erro" id="erroLogin" role="alert"></p>
    <button class="botao forte">Entrar</button>
  </form>
</main>
<div id="painel" hidden>
  <nav id="menu" class="vidro" aria-label="Seções">
    <div class="marca"><svg viewBox="0 0 26 26" fill="none" aria-hidden="true"><circle cx="13" cy="13" r="12" stroke="currentColor" stroke-width="1.6"/><path d="M5 17.500V9l4 5.500L13 9v8.500M14.500 9l3.300 8.500L21 9" stroke="currentColor" stroke-width="1.900" stroke-linecap="round" stroke-linejoin="round"/></svg><b id="marca">MV OS</b></div>
    <div id="secoes"></div>
    <p id="maquina"></p>
  </nav>
  <main id="conteudo" tabindex="-1"></main>
</div>
<div id="envios" class="solido" hidden></div>
<dialog id="caixa"></dialog>
<div id="aviso" role="status" hidden></div>
<input type="file" id="escolher" multiple hidden>
<input type="file" id="escolherPasta" webkitdirectory hidden>
<input type="file" id="escolherPapel" accept="image/*" hidden>
<script src="app.js"></script>
</body>
</html>
FIM_MVOS_ARQUIVO
cat > "$PASTA/estilo.css" <<'FIM_MVOS_ARQUIVO'
:root{color-scheme:dark;--t:255 255 255;--f:0 0 0;--inv:16 37 42;--fundo:#071d22;--a:#0e5d66;--b:#7d3b30;--c:#0a3a50;--luz:#ffd3a0;--solido:#12313a;--raio:22px;--ico:68px;--vidro:.5;--escurecer:.3}
[data-fundo=brasa]{--fundo:#1c0b0e;--a:#74202a;--b:#94501f;--c:#3b1026;--solido:#36181d}
[data-fundo=mata]{--fundo:#0a1911;--a:#235c38;--b:#6f6526;--c:#0d3c36;--solido:#17301f}
[data-fundo=noite]{--fundo:#0c0f16;--a:#222e45;--b:#343d52;--c:#141a28;--solido:#1b2130}
[data-fundo=cores]{--fundo:color-mix(in srgb,var(--c) 45%,#000);--solido:color-mix(in srgb,var(--a) 40%,#10151a)}
[data-fundo=papel]{--solido:#1b2226}
[data-modo=claro]{--t:12 28 33;--f:255 255 255;--inv:255 255 255;--fundo:#dfe9ea;--solido:#f4f8f8}
[data-modo=claro][data-fundo=mare]{--a:#a9d8da;--b:#f0c4b4;--c:#b9d9ea}
[data-modo=claro][data-fundo=brasa]{--fundo:#f3e3df;--a:#f0b9b0;--b:#f6d0a4;--c:#e8c3d2}
[data-modo=claro][data-fundo=mata]{--fundo:#e4ecdf;--a:#b4d9b8;--b:#e6dfa6;--c:#b5dcd2}
[data-modo=claro][data-fundo=noite]{--fundo:#e3e7ee;--a:#c3cde0;--b:#d8dce6;--c:#b9c4d8}
[data-modo=claro][data-fundo=cores]{--fundo:color-mix(in srgb,var(--c) 25%,#fff)}
[data-modo=claro] .erro{color:#9c2410}[data-modo=claro]{color-scheme:light}
[data-modo=claro] .barra i,[data-modo=claro] .arq>svg,[data-modo=claro] .item>svg,[data-modo=claro] .escolha svg{filter:brightness(.62) saturate(1.5)}
[data-icones=p]{--ico:54px}[data-icones=g]{--ico:88px}
[data-fonte=redonda] body{font-family:"SF Pro Rounded",ui-rounded,"Nunito","Varela Round","Arial Rounded MT Bold",system-ui,sans-serif}
[data-fonte=serifa] body{font-family:Georgia,"Iowan Old Style",serif}
[data-fonte=mono] body{font-family:ui-monospace,"Cascadia Code",Consolas,monospace;font-size:14px}
[data-fundo=papel] body::before{background:linear-gradient(rgb(var(--f)/var(--escurecer)),rgb(var(--f)/var(--escurecer))),var(--papel) center/cover no-repeat,var(--fundo)}
*{box-sizing:border-box;margin:0}
[hidden]{display:none!important}
html{background:var(--fundo);}
body{min-height:100dvh;color:rgb(var(--t));font:400 15px/1.45 "Segoe UI Variable","Segoe UI",Ubuntu,Roboto,system-ui,sans-serif}
body::before{content:"";position:fixed;inset:0;z-index:-1;background:radial-gradient(50vmax 36vmax at 92% 0,var(--b),transparent 70%),radial-gradient(60vmax 50vmax at 4% 24%,var(--a),transparent 70%),radial-gradient(60vmax 40vmax at 70% 108%,var(--c),transparent 72%),var(--fundo)}
button,input,textarea{font:inherit;color:inherit}
button{cursor:pointer}button:disabled{opacity:.5;cursor:default}
:focus-visible{outline:2px solid var(--luz);outline-offset:2px}
#conteudo:focus{outline:0}
svg{display:block;flex:none}
.vidro{background:linear-gradient(150deg,rgb(var(--t)/calc(.05 + var(--vidro)*.2)),rgb(var(--t)/calc(.03 + var(--vidro)*.07)) 60%,rgb(var(--t)/calc(.04 + var(--vidro)*.11)));border:1px solid rgb(var(--t)/0.17);border-radius:var(--raio);box-shadow:inset 0 1px 0 rgb(var(--t)/0.25),0 16px 36px -20px #000a}
#menu,#login .vidro{-webkit-backdrop-filter:blur(20px) saturate(1.4);backdrop-filter:blur(20px) saturate(1.4)}
.solido{background:var(--solido);border:1px solid rgb(var(--t)/0.2);border-radius:20px;box-shadow:0 20px 50px -12px #000c}
#painel{display:grid;grid-template-columns:224px minmax(0,1fr);gap:clamp(20px,3vw,40px);max-width:1360px;margin:auto;padding:18px clamp(18px,3vw,36px) 18px 18px}
#menu{position:sticky;top:18px;height:calc(100dvh - 36px);padding:20px 12px 16px;display:flex;flex-direction:column}
.marca{display:flex;align-items:center;gap:10px;font-size:1.08rem;padding:0 10px 22px}.marca svg{width:26px}.marca b{font-weight:600}
#secoes{display:grid;gap:4px}
#secoes a{display:flex;align-items:center;gap:12px;color:rgb(var(--t)/0.85);text-decoration:none;padding:10px 12px;border-radius:14px}
#secoes a:hover{background:rgb(var(--t)/0.08)}
#secoes a[aria-current]{background:rgb(var(--t)/0.17);font-weight:600}
#secoes svg,.botao svg{width:20px;height:20px}
#secoes a.novo svg{color:var(--luz);filter:drop-shadow(0 0 5px var(--luz))}
#secoes a.novo::after{content:"";width:9px;height:9px;border-radius:50%;background:var(--luz);margin-left:auto}
#maquina{margin-top:auto;padding:0 12px;font-size:.87rem;color:rgb(var(--t)/0.8);overflow-wrap:anywhere}
#conteudo{padding:10px 0 90px;min-width:0}
.topo{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin-bottom:20px;min-height:42px}
.topo>:first-child{margin-right:auto}
h1{font-size:1.75rem;font-weight:500;letter-spacing:-.02em;line-height:1.2}
h2{font-size:1.1rem;font-weight:600;margin:34px 0 14px}
.sub{color:rgb(var(--t)/0.8)}
.botao{display:inline-flex;align-items:center;justify-content:center;gap:8px;border:1px solid rgb(var(--t)/0.2);background:rgb(var(--t)/0.11);border-radius:12px;padding:8px 14px;min-height:40px;text-decoration:none;color:inherit;white-space:nowrap}
.botao:hover:not(:disabled){background:rgb(var(--t)/0.2)}
.botao.forte{background:rgb(var(--t));color:rgb(var(--inv));border-color:rgb(var(--t));font-weight:600}.botao.forte:hover:not(:disabled){background:rgb(var(--t)/.88)}
.botao.perigo{background:#ffb4a4;border-color:#ffb4a4;color:#3a0d05;font-weight:600}
.botao.leve{border-color:transparent;background:none}
.vazio{padding:44px 20px;text-align:center;color:rgb(var(--t)/0.87)}
.erro{color:#ffc9bc;min-height:1.4em}
label{display:grid;gap:6px}
input,textarea{width:100%;background:rgb(var(--f)/0.2);border:1px solid rgb(var(--t)/0.3);border-radius:12px;padding:10px 12px}
input::placeholder,textarea::placeholder{color:rgb(var(--t)/0.65)}
input[type=checkbox]{width:19px;height:19px;accent-color:var(--luz)}
/* inicio */
.inicio{display:grid;grid-template-columns:minmax(280px,360px) minmax(0,1fr);gap:32px;align-items:start}
.hora{font-size:4.6rem;font-weight:300;line-height:1;letter-spacing:-.04em;font-variant-numeric:tabular-nums}
.data{margin:8px 0 22px;color:rgb(var(--t)/0.87)}
.bloco{padding:20px}
.medida+.medida{margin-top:16px}
.linha{display:flex;justify-content:space-between;gap:12px;font-variant-numeric:tabular-nums}
.barra{height:8px;border-radius:8px;background:rgb(var(--f)/0.33);margin-top:7px;overflow:hidden;display:flex}
.barra i{height:100%;background:var(--luz);transition:width .5s}.barra.alta i{background:#ff8f7a}
.miudos{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-top:18px;padding-top:16px;border-top:1px solid rgb(var(--t)/0.15);font-variant-numeric:tabular-nums}
small,.miudos small{display:block;color:rgb(var(--t)/0.8);font-size:.87rem}
.inicio h2:first-child{margin-top:4px}
.apps{display:grid;grid-template-columns:repeat(auto-fill,minmax(calc(var(--ico) + 32px),1fr));gap:20px 10px}
.app{position:relative;text-align:center}
.app>a,.app>button{color:inherit;text-decoration:none;display:block;width:100%;border:0;background:none;padding:0;border-radius:18px;line-height:1.25;overflow-wrap:anywhere}
.icone{width:var(--ico);height:var(--ico);border-radius:calc(var(--raio)*.9);color:#fff;margin:0 auto 8px;display:grid;place-items:center;background:rgb(var(--t)/0.14);border:1px solid rgb(var(--t)/0.22);box-shadow:inset 0 1px 0 rgb(var(--t)/0.3);font-size:1.6rem;font-weight:600;transition:transform .16s}
.icone svg{width:50%;height:50%}.icone.p{width:46px;height:46px;border-radius:14px;margin:0;flex:none;font-size:1.1rem}.icone.p svg{width:24px;height:24px}
.app a:hover .icone,.app button:hover .icone{transform:translateY(-3px)}
.app.off .icone{opacity:.45}
.tirar{position:absolute!important;top:-10px;right:4px;width:32px!important;height:32px;border-radius:50%!important;background:#fff!important;color:#10252a!important;font-weight:700}
.lista{padding:2px 18px}
.item{display:flex;align-items:center;gap:14px;padding:12px 0;min-height:64px}
.item>svg{width:26px;height:26px;color:var(--luz)}
.item+.item{border-top:1px solid rgb(var(--t)/0.13)}
.item>.nome{margin-right:auto;min-width:0;overflow-wrap:anywhere}
.ponto{width:10px;height:10px;border-radius:50%;background:#ff8f7a;flex:none}.ponto.ok{background:#8df0b0}
.acoes{display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end}
/* arquivos */
.migalhas{display:flex;flex-wrap:wrap;align-items:center;font-size:1.25rem;min-width:0}
.migalhas button{border:0;background:none;padding:5px 6px;border-radius:8px;color:rgb(var(--t)/0.87);overflow-wrap:anywhere;text-align:left}
.migalhas button:hover{background:rgb(var(--t)/0.12)}.migalhas [aria-current]{color:inherit;font-weight:600}
.tabela{padding:6px}
.arq{display:grid;grid-template-columns:40px 30px minmax(0,1fr) 96px 104px;align-items:center;gap:8px;border-radius:12px;min-height:50px;padding-right:12px}
.arq:hover{background:rgb(var(--t)/0.08)}.arq.sel{background:rgb(var(--t)/0.15)}
.arq label{display:grid;place-items:center;height:48px}
.arq .abre{border:0;background:none;text-align:left;padding:12px 4px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;border-radius:8px}
.arq .n{text-align:right;color:rgb(var(--t)/0.8);font-size:.9rem;font-variant-numeric:tabular-nums}
.arq>svg{width:24px;height:24px;color:var(--luz)}
.cab{min-height:38px;color:rgb(var(--t)/0.8);font-size:.88rem}.cab:hover{background:none}
.selecao{position:sticky;top:12px;z-index:3;display:flex;align-items:center;gap:8px;flex-wrap:wrap;padding:8px 10px 8px 16px;margin-bottom:12px}
.selecao>span{margin-right:auto}
.soltar{outline:2px dashed var(--luz);outline-offset:6px;border-radius:var(--raio)}
#envios{position:fixed;right:20px;bottom:20px;width:min(350px,calc(100vw - 32px));padding:14px 16px;z-index:8;max-height:46vh;overflow:auto}
#envios .e+.e{margin-top:12px}#envios .linha span:first-child{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
/* armazenamento */
.pilha{height:30px;border-radius:10px;overflow:hidden;display:flex;gap:2px;background:rgb(var(--f)/0.33)}
.pilha i{min-width:3px}
.legenda{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:12px 22px;margin-top:18px}
.legenda div{display:flex;gap:10px;align-items:center}.legenda i{width:12px;height:12px;border-radius:4px;flex:none}.legenda b{margin-left:auto;font-weight:500;font-variant-numeric:tabular-nums}
.grande{font-size:2.3rem;font-weight:350;letter-spacing:-.03em;margin-bottom:2px}
/* loja */
.loja{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:14px}
.carta{padding:18px;display:grid;gap:12px;align-content:space-between}
.carta header{display:flex;gap:14px;align-items:center}
.temas{display:flex;gap:10px;flex-wrap:wrap}
.temas i{width:18px;height:18px;border-radius:50%;border:2px solid rgb(var(--t)/0.7)}.temas [aria-pressed=true]{background:rgb(var(--t)/0.25);border-color:currentColor}
.estreito{max-width:460px;display:grid;gap:14px}
/* caixas */
dialog{margin:auto;width:min(460px,calc(100vw - 28px));max-height:88dvh;overflow:auto;color:inherit;padding:24px;background:var(--solido);border:1px solid rgb(var(--t)/0.25);border-radius:var(--raio)}
dialog.larga{width:min(1000px,calc(100vw - 28px))}
dialog::backdrop{background:#000a}
dialog form,dialog .corpo{display:grid;gap:14px}dialog h2{margin:0;overflow-wrap:anywhere}
dialog .acoes{margin-top:4px}
dialog img,dialog video{max-width:100%;max-height:66dvh;margin:auto;border-radius:12px;display:block}dialog audio{width:100%}
.par{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.check{display:flex;gap:10px;align-items:center}
pre{background:rgb(var(--f)/0.4);border-radius:12px;padding:14px;max-height:56dvh;overflow:auto;font:13px/1.5 ui-monospace,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere}
.escolha{display:grid;max-height:40dvh;overflow:auto;background:rgb(var(--f)/0.2);border-radius:12px;padding:6px}
.escolha button{border:0;background:none;text-align:left;padding:11px 12px;border-radius:8px;display:flex;gap:10px;align-items:center}.escolha button:hover{background:rgb(var(--t)/0.12)}.escolha svg{width:20px;color:var(--luz)}
#aviso{position:fixed;left:50%;bottom:24px;transform:translateX(-50%);background:rgb(var(--t));color:rgb(var(--inv));box-shadow:0 10px 30px -8px #0008;padding:12px 18px;border-radius:14px;width:max-content;max-width:min(92vw,520px);z-index:9}
#login{min-height:100dvh;display:grid;place-items:center;padding:20px}
#login form{width:min(370px,100%);padding:32px 28px;display:grid;gap:16px}
@media(max-width:1080px){.inicio{grid-template-columns:1fr}}
@media(max-width:780px){
 #painel{display:block;padding:14px 16px 0}
 #menu{position:fixed;inset:auto 10px 10px;top:auto;height:auto;z-index:7;padding:6px;border-radius:20px;background:var(--solido);-webkit-backdrop-filter:none;backdrop-filter:none}
 .marca,#maquina{display:none}#secoes{grid-template-columns:repeat(5,1fr);gap:2px}
 #secoes a{flex-direction:column;gap:3px;padding:8px 2px;font-size:.74rem;text-align:center}
 #secoes a{position:relative}#secoes a.novo::after{position:absolute;top:7px;right:22%}
 #conteudo{padding-bottom:110px}#envios,#aviso{bottom:94px}#envios{right:16px}
 .arq{grid-template-columns:38px 28px minmax(0,1fr) 76px}.arq .d{display:none}
 .item{flex-wrap:wrap}.item>.nome{flex:1 1 150px}
}
@media(prefers-reduced-motion:reduce){*{transition:none!important}}

/* fundo com foto: vidro fosco de verdade nos blocos da tela inicial */
[data-fundo=papel] .vidro{-webkit-backdrop-filter:blur(calc(4px + var(--vidro)*26px));backdrop-filter:blur(calc(4px + var(--vidro)*26px));background-color:rgb(var(--f)/.28)}
[data-modo=claro] .icone:not([style]){color:rgb(var(--t))}
.relogio.pequeno .hora{font-size:2.2rem;font-weight:400}.relogio{margin-bottom:22px}.relogio .data{margin-bottom:0}
.inicio.uma{grid-template-columns:minmax(0,1fr)}.inicio.uma .bloco{max-width:560px}
.coluna>*+section{margin-top:32px}.coluna h2{margin-top:0}
.setas{display:flex;justify-content:center;gap:4px;margin-top:6px}.setas button{border:1px solid rgb(var(--t)/.25);background:rgb(var(--t)/.12);border-radius:8px;min-width:34px;height:32px;padding:0 6px}
.opcoes{display:grid;gap:20px;max-width:640px}
.opcao{display:grid;grid-template-columns:170px minmax(0,1fr);gap:8px 18px;align-items:center}
.opcao>.temas{gap:6px}.temas .botao{border-radius:10px}
input[type=color]{width:48px;height:40px;padding:3px;cursor:pointer}input[type=range]{padding:0;accent-color:var(--luz);border:0;background:none}
select{font:inherit;color:inherit;background:var(--solido);border:1px solid rgb(var(--t)/.3);border-radius:12px;padding:10px 12px;width:100%}
.abas{display:flex;gap:6px;flex-wrap:wrap;margin-bottom:24px}
.abas [aria-selected=true]{background:rgb(var(--t)/.26);font-weight:600}
.caixinha{display:grid;gap:14px;max-width:640px}
[data-menu=baixo] #painel{display:block;padding:18px clamp(18px,4vw,48px) 0}
[data-menu=baixo] #menu{position:fixed;inset:auto auto 14px 50%;transform:translateX(-50%);height:auto;z-index:7;padding:8px;width:max-content;max-width:calc(100vw - 20px)}
[data-menu=baixo] .marca,[data-menu=baixo] #maquina{display:none}[data-menu=baixo] #secoes{display:flex}
[data-menu=baixo] #conteudo{padding-bottom:120px}[data-menu=baixo] #envios,[data-menu=baixo] #aviso{bottom:100px}
@media(max-width:780px){.opcao{grid-template-columns:1fr}[data-menu=baixo] #painel{padding:14px 16px 0}
 [data-menu=baixo] #menu{inset:auto 10px 10px;transform:none;width:auto;max-width:none}[data-menu=baixo] #secoes{display:grid}[data-menu=baixo] #aviso{bottom:94px}}
.apps.org{grid-template-columns:repeat(auto-fill,minmax(168px,1fr))}
[data-modo=claro] .vidro{background:linear-gradient(150deg,rgb(255 255 255/calc(.5 + var(--vidro)*.3)),rgb(255 255 255/calc(.34 + var(--vidro)*.24)));border-color:rgb(255 255 255/.8);box-shadow:inset 0 1px 0 #fff,0 14px 30px -20px rgb(12 28 33/.5)}
[data-modo=claro] #secoes a.novo svg{color:inherit;filter:none}[data-modo=claro] #secoes a.novo::after{background:#b4531a}
[data-modo=claro] .barra{background:rgb(var(--t)/.14)}[data-modo=claro] input:not([type=range]),[data-modo=claro] textarea{background:rgb(255 255 255/.6)}
FIM_MVOS_ARQUIVO
cat > "$PASTA/app.js" <<'FIM_MVOS_ARQUIVO'
"use strict";
const $=id=>document.getElementById(id);
// el("tag.classe", {props}, filhos...) - texto sempre entra como texto, nunca como HTML
function el(t,p={},...f){const[n,...c]=t.split(".");const e=document.createElement(n||"div");if(c.length)e.className=c.join(" ");
 for(const[k,v]of Object.entries(p)){if(k.startsWith("on"))e[k]=v;else if(k==="style")Object.assign(e.style,v);else if(k in e&&!k.includes("-"))e[k]=v;else e.setAttribute(k,v)}
 e.append(...f.flat().filter(x=>x!=null&&x!==false));return e}
const D={
 inicio:'<path d="M4 11 12 4l8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1Z"/>',pasta:'<path d="M3 7a2 2 0 0 1 2-2h4l2 2.500h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>',
 loja:'<rect x="4" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="13.500" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="4" y="13.500" width="6.500" height="6.500" rx="1.500"/><path d="M16.750 13.500v6.500M13.500 16.750H20"/>',
 disco:'<rect x="3" y="13" width="18" height="6.500" rx="2"/><path d="m4 13 2.500-7.500h11L20 13M7 16.250h.01M11 16.250h6"/>',ajustes:'<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
 enviar:'<path d="M12 16V5M7.500 9 12 4.500 16.500 9M5 19.500h14"/>',mais:'<path d="M12 5v14M5 12h14"/>',lixo:'<path d="M4.500 7h15M9.500 7V4.500h5V7M6.500 7l1 12.500h9l1-12.500"/>',
 Fotos:'<rect x="3.500" y="5" width="17" height="14" rx="2"/><circle cx="9" cy="10" r="1.500"/><path d="m4 17 5-4 3.500 2.500L16 12l4.500 4"/>',"Vídeos":'<rect x="3.500" y="5" width="17" height="14" rx="2"/><path d="m10.500 9.500 4.500 2.500-4.500 2.500Z"/>',
 "Músicas":'<path d="M9 17.500V6l10-2v11.500"/><circle cx="6.500" cy="17.500" r="2.500"/><circle cx="16.500" cy="15.500" r="2.500"/>',Documentos:'<path d="M6 3.500h8l4 4V20.500H6ZM14 3.500v4h4M9 12h6M9 15.500h6"/>',Outros:'<path d="M6 3.500h8l4 4V20.500H6ZM14 3.500v4h4"/>',
 cubo:'<path d="m12 3 8 4.500v9L12 21l-8-4.500v-9ZM4 7.500l8 4.500 8-4.500M12 12v9"/>',nuvem:'<path d="M7 18.500a4.500 4.500 0 0 1-.500-9A6 6 0 0 1 18 9.500a4.500 4.500 0 0 1-.500 9Z"/>',
 livro:'<path d="M12 6.500C10 5 7 4.500 4 5v13c3-.500 6 0 8 1.500 2-1.500 5-2 8-1.500V5c-3-.500-6 0-8 1.500ZM12 6.500v13"/>',jornal:'<rect x="4" y="5" width="16" height="14" rx="2"/><path d="M7.500 9h5v4h-5ZM15 9h2M15 13h2M7.500 16h9.500"/>',
 fone:'<path d="M4.500 14v-2a7.500 7.500 0 0 1 15 0v2"/><rect x="3.500" y="13.500" width="4" height="6" rx="1.500"/><rect x="16.500" y="13.500" width="4" height="6" rx="1.500"/>',ramo:'<circle cx="7" cy="6" r="2"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="8" r="2"/><path d="M7 8v8M17 10c0 4-6 3-9.500 6.500"/>',
 lapis:'<path d="m5 19 1-4L16 5l3 3L9 18ZM14 7l3 3"/>',chave:'<path d="M14.500 6.500a4 4 0 0 0-5 5L4 17l3 3 5.500-5.500a4 4 0 0 0 5-5L15 12l-3-3Z"/>',pulso:'<path d="M3 12h4l2.500-6 4.500 12 2.500-6H21"/>'};
D.filme=D["Vídeos"];D.nota=D["Músicas"];D.papel=D.Documentos;D.Pasta=D.pasta;
function ic(n){const t=document.createElement("template");t.innerHTML=`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.700" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${D[n]||D.cubo}</svg>`;return t.content.firstChild}
const mem={ler(k){try{return localStorage.getItem(k)}catch{return null}},por(k,v){try{v==null?localStorage.removeItem(k):localStorage.setItem(k,v)}catch{}}};
let sessao=mem.ler("sessao"),E=null,catalogo=null,vista="",editando=false,relogio;
const ocupado=new Set();
/* visual: fica salvo no servidor, igual em todos os aparelhos */
let V={},papelUrl="";
function aplicar(v,papel){
 V=v;const h=document.documentElement,d=h.dataset,st=h.style;
 d.fundo=v.fundo;d.modo=v.modo;d.icones=v.icones;d.fonte=v.fonte;d.menu=v.menu;
 const p={"--luz":v.destaque,"--raio":v.cantos+"px","--vidro":v.vidro/100,"--escurecer":v.escurecer/100,"--a":v.cores[0],"--b":v.cores[1],"--c":v.cores[2]};
 for(const k in p){if(["--a","--b","--c"].includes(k)&&v.fundo!=="cores")st.removeProperty(k);else st.setProperty(k,p[k])}
 if(papel!==undefined){papelUrl=papel;papel?st.setProperty("--papel",`url("${papel}")`):st.removeProperty("--papel")}
 $("marca").textContent=$("tituloLogin").textContent=v.nome;titulo();mem.por("visual",JSON.stringify({...v,fundo:v.fundo==="papel"?"noite":v.fundo}))}
const titulo=()=>document.title=vista?`${SECOES.find(x=>x[0]===vista)[1]} · ${V.nome}`:V.nome||"MV OS";

const tam=b=>{const u=["B","KB","MB","GB","TB"];let i=0;while(b>=1024&&i<4){b/=1024;i++}return b.toLocaleString("pt-BR",{maximumFractionDigits:i>1&&b<100?1:0})+" "+u[i]};
const tempo=s=>{const d=Math.floor(s/86400),h=Math.floor(s%86400/3600),m=Math.floor(s%3600/60);return d?`${d} d ${h} h`:h?`${h} h ${m} min`:`${m} min`};
const data=s=>new Date(s*1000).toLocaleDateString("pt-BR",{day:"2-digit",month:"2-digit",year:"numeric"});
const plural=(n,a,b)=>`${n} ${n===1?a:b}`;
function avisar(t){$("aviso").textContent=t;$("aviso").hidden=false;clearTimeout(avisar.t);avisar.t=setTimeout(()=>$("aviso").hidden=true,5500)}

async function api(rota,dados){let r;
 try{r=await fetch("/api/"+rota,{headers:{"X-Liquid":sessao||"","Content-Type":"application/json"},...(dados?{method:"POST",body:JSON.stringify(dados)}:{})})}
 catch{throw new Error("Sem conexão com o servidor. Confere o Tailscale.")}
 const j=await r.json().catch(()=>({}));
 if(r.status===401){telaLogin();throw new Error("Entra de novo com a senha.")}
 if(!r.ok)throw new Error(j.erro||"Algo deu errado.");return j}
// Roda uma acao e mostra o erro, se tiver
const tentar=async(f,ok)=>{try{const r=await f();if(ok)avisar(ok);return r??true}catch(e){avisar(e.message);return null}};

/* caixas de dialogo */
const caixa=$("caixa");
function abrir(larga,...f){caixa.className=larga?"larga":"";caixa.replaceChildren(...f);if(!caixa.open)caixa.showModal()}
const fechar=()=>caixa.close();
caixa.onclose=()=>caixa.replaceChildren();
caixa.onclick=e=>{if(e.target===caixa)fechar()};
const cancelar=(t="Cancelar")=>el("button.botao",{type:"button",onclick:fechar},t);
function formulario(titulo,campos,botao,enviar,perigo){
 const erro=el("p.erro",{role:"alert"}),b=el("button.botao."+(perigo?"perigo":"forte"),{},botao);
 abrir(false,el("form",{onsubmit:async e=>{e.preventDefault();b.disabled=true;erro.textContent="";try{await enviar();fechar()}catch(x){erro.textContent=x.message}b.disabled=false}},el("h2",{},titulo),...campos,erro,el("div.acoes",{},cancelar(),b)));
 const i=caixa.querySelector("input:not([type=checkbox])");if(i){i.focus();i.select()}}
const campo=(rot,p={})=>{const i=el(p.linhas?"textarea":"input",p.linhas?{rows:p.linhas,...p}:p);const l=el("label",{},rot,i);l.campo=i;return l};

/* navegacao */
const SECOES=[["inicio","Início","inicio"],["arquivos","Arquivos","pasta"],["apps","Apps","loja"],["discos","Espaço","disco"],["ajustes","Ajustes","ajustes"]];
$("secoes").append(...SECOES.map(([k,n,i])=>el("a",{href:"#"+k,"data-k":k},ic(i),n)));
const rota=()=>{const[k,...r]=location.hash.slice(1).split("/");return[SECOES.some(s=>s[0]===k)?k:"inicio",r.map(x=>{try{return decodeURIComponent(x)}catch{return x}}).join("/")]};
const irPara=p=>location.hash="arquivos"+(p?"/"+p.split("/").map(encodeURIComponent).join("/"):"");
async function mostrar(){
 if($("painel").hidden)return;const[k,r]=rota();vista=k;editando=false;chaves={};
 document.querySelectorAll("#secoes a").forEach(a=>a.dataset.k===k?a.setAttribute("aria-current","page"):a.removeAttribute("aria-current"));
 titulo();
 await tentar(()=>({inicio:verInicio,arquivos:()=>verArquivos(r),apps:verApps,discos:verDiscos,ajustes:verAjustes})[k]())}
window.onhashchange=mostrar;
try{const v=JSON.parse(mem.ler("visual"));if(v)aplicar(v)}catch{}
const pagina=(...f)=>$("conteudo").replaceChildren(...f.flat().filter(Boolean));
let chaves={};
// So redesenha quando muda, pra nao perder o foco do teclado
function redesenhar(id,dados,f){const c=JSON.stringify(dados);if(!$(id)||chaves[id]===c)return;chaves[id]=c;$(id).replaceChildren(...[f()].flat())}

/* inicio */
const endereco=p=>`http://${location.hostname}:${p}`;
const FIXOS=[{nome:"Crafty",url:`https://${location.hostname}:8443/panel/dashboard`,icone:"cubo",cor:"#4a5a63"},{nome:"Nextcloud",url:`http://${location.hostname}`,icone:"nuvem",cor:"#1b679c"}];
const icone=(a,p)=>el("div.icone"+(p?".p":""),{style:a.cor?{background:a.cor}:{}},a.icone?ic(a.icone):a.simbolo||[...a.nome][0].toUpperCase());
const chaveApp=a=>a.id?(a.url?"l-":"a-")+a.id:"f-"+a.nome.toLowerCase();
let chaveInicio="";
function verInicio(){
 const m=(id,n)=>el("div.medida",{},el("div.linha",{},el("span",{},n),el("span",{id:"t"+id})),el("div.barra",{},el("i",{id:"b"+id})));
 const q=(id,n)=>el("div",{},el("small",{},n),el("span",{id}));
 const B={relogio:()=>el("section.relogio"+(V.relogio==="pequeno"?".pequeno":""),{},V.saudacao&&el("p",{style:{fontSize:"1.15rem",marginBottom:"8px"}},V.saudacao),el("div.hora",{id:"hora"}),el("p.data",{id:"data"})),
  sistema:()=>el("section",{"aria-label":"Sistema"},el("div.vidro.bloco",{},m("Cpu","Processador"),m("Ram","Memória"),m("Disco","Disco"),el("div.miudos",{},q("baixa","Baixando"),q("sobe","Enviando"),q("ligado","Ligado há"),q("temp","Temperatura")))),
  apps:()=>el("section",{},el("div.topo",{},el("h2",{style:{margin:"0 auto 0 0"}},"Seus apps"),el("button.botao",{id:"editar",onclick:()=>{editando=!editando;pintar()}},"Organizar")),el("div.apps",{id:"apps"})),
  servicos:()=>el("section",{},el("h2",{},"Serviços"),el("div.vidro.lista",{id:"servicos"}))};
 const esq=V.blocos.filter(b=>b==="relogio"||b==="sistema"),dir=V.blocos.filter(b=>b==="apps"||b==="servicos");
 chaveInicio=JSON.stringify([V.blocos,V.relogio,V.saudacao]);chaves={};
 pagina(el("div.inicio"+(esq.length&&dir.length?"":".uma"),{},[esq,dir].filter(l=>l.length).map(l=>el("div.coluna",{},l.map(b=>B[b]())))),!V.blocos.length&&el("div.vidro.vazio",{},"Você escondeu todos os blocos. Liga de novo em Ajustes, na aba Aparência."));
 pintar()}
function listaApps(){
 const l=[...FIXOS.map(a=>({...a,ir:a.url})),...E.apps.map(a=>({...a,ir:a.estado==="running"?endereco(a.porta):"#apps",off:a.estado!=="running"})),...E.links.map(a=>({...a,ir:a.url,link:true}))].map(a=>({...a,k:chaveApp(a)}));
 const o=k=>{const i=V.ordem.indexOf(k);return i<0?999:i};return l.sort((x,y)=>o(x.k)-o(y.k))}
async function salvarVisual(d,refazer=true){const r=await tentar(()=>api("visual",d));if(r){E.visual=r.visual;aplicar(r.visual);if(refazer)pintar()}return r}
async function andar(k,passo){const ks=listaApps().map(a=>a.k),vis=ks.filter(x=>!V.ocultos.includes(x)||editando),i=vis.indexOf(k),j=i+passo;if(j<0||j>=vis.length)return;
 [vis[i],vis[j]]=[vis[j],vis[i]];await salvarVisual({ordem:vis});document.querySelector(`[data-app="${k}"] .setas button:nth-child(${passo<0?1:3})`)?.focus()}
function pintarInicio(){
 if(chaveInicio!==JSON.stringify([V.blocos,V.relogio,V.saudacao]))return verInicio();
 const e=E,barra=(id,p,t)=>{$("t"+id).textContent=t;$("b"+id).style.width=Math.min(100,p)+"%";$("b"+id).parentNode.classList.toggle("alta",p>90)};
 if($("hora")){const n=new Date(),d=n.toLocaleDateString("pt-BR",{weekday:"long",day:"numeric",month:"long"});
  $("hora").textContent=n.toLocaleTimeString("pt-BR",{hour:"2-digit",minute:"2-digit"});$("data").textContent=d[0].toUpperCase()+d.slice(1)}
 if($("bCpu")){barra("Cpu",e.cpu,Math.round(e.cpu)+"%");barra("Ram",100*e.ram.usado/e.ram.total,`${tam(e.ram.usado)} de ${tam(e.ram.total)}`);barra("Disco",100*e.disco.usado/e.disco.total,`${tam(e.disco.usado)} de ${tam(e.disco.total)}`);
  $("baixa").textContent=tam(e.rede.baixa)+"/s";$("sobe").textContent=tam(e.rede.sobe)+"/s";$("ligado").textContent=tempo(e.ligado);$("temp").textContent=e.temp==null?"Sem sensor":e.temp+" °C"}
 if($("editar")){$("editar").textContent=editando?"Pronto":"Organizar"}
 $("apps")?.classList.toggle("org",editando);
 redesenhar("apps",[e.links,e.apps.map(a=>[a.id,a.estado,a.porta]),editando,V.ordem,V.ocultos],()=>[
  ...listaApps().filter(a=>editando||!V.ocultos.includes(a.k)).map(a=>{const c=atalho(a,a.ir,a.off||V.ocultos.includes(a.k));c.dataset.app=a.k;if(!editando)return c;
   const oc=V.ocultos.includes(a.k);c.append(el("div.setas",{},el("button",{"aria-label":"Mover "+a.nome+" pra trás",onclick:()=>andar(a.k,-1)},"←"),
    el("button",{onclick:async()=>{if(a.link){if(await tentar(()=>api("links/remover",{id:a.id})))atualizar()}else salvarVisual({ocultos:oc?V.ocultos.filter(x=>x!==a.k):[...V.ocultos,a.k]})},"aria-label":(a.link?"Remover ":oc?"Mostrar ":"Esconder ")+a.nome},a.link?"Tirar":oc?"Mostrar":"Ocultar"),
    el("button",{"aria-label":"Mover "+a.nome+" pra frente",onclick:()=>andar(a.k,1)},"→")));return c}),
  el("div.app",{},el("button",{onclick:novoLink},el("div.icone",{},ic("mais")),"Atalho"))]);
 redesenhar("servicos",[e.servicos,[...ocupado]],()=>e.servicos.map(s=>{const o=ocupado.has(s.id);return el("div.item",{},el("i.ponto"+(s.ok&&!o?".ok":"")),el("div.nome",{},s.nome,el("small",{},o?"Reiniciando…":s.ok?"Funcionando":"Parado")),s.reinicia&&el("button.botao",{disabled:o,"aria-label":"Reiniciar "+s.nome,onclick:()=>reiniciar(s)},"Reiniciar"))}))}
function atalho(a,url,off){const fora=!url.startsWith("#");return el("div.app"+(off?".off":""),{},el("a",{href:url,...(fora?{target:"_blank",rel:"noopener noreferrer"}:{})},icone(a),a.nome))}
function novoLink(){const sb=campo("Letra ou emoji (opcional)",{maxLength:4}),cr=campo("Cor",{type:"color",value:"#3d5566"}),n=campo("Nome",{maxLength:24,required:true}),u=campo("Endereço",{type:"url",placeholder:"http://192.168.0.10:8080",required:true});
 formulario("Novo atalho",[n,u,el("div.par",{},sb,cr)],"Adicionar",async()=>{await api("links/criar",{nome:n.campo.value,url:u.campo.value,simbolo:sb.campo.value,cor:cr.campo.value});await atualizar()})}
function reiniciar(s){formulario(`Reiniciar o ${s.nome}?`,[el("p",{},s.id==="crafty"?"O Minecraft roda dentro do Crafty. Quem estiver jogando vai cair.":"Os arquivos do Nextcloud ficam fora do ar por alguns instantes.")],"Reiniciar",async()=>{
 ocupado.add(s.id);pintar();api("servico",{id:s.id}).then(()=>avisar(`${s.nome} reiniciado. Pode levar um minutinho pra voltar.`),e=>avisar(e.message)).finally(()=>{ocupado.delete(s.id);atualizar()})})}

/* arquivos */
let P="",itens=[],livre=0,sel=new Set();
async function verArquivos(p){
 if(p===".lixeira")return verLixeira();
 const r=await api("arquivos?p="+encodeURIComponent(p));P=r.p;itens=r.itens;livre=r.livre;sel.clear();desenharArquivos()}
function migalhas(){const ps=P?P.split("/"):[];const f=[el("button",{onclick:()=>irPara(""),...(ps.length?{}:{"aria-current":"page"})},"Meus arquivos")];
 ps.forEach((n,i)=>f.push("/",el("button",{onclick:()=>irPara(ps.slice(0,i+1).join("/")),...(i===ps.length-1?{"aria-current":"page"}:{})},n)));return el("div.migalhas",{},f)}
function desenharArquivos(){
 const editaveis=itens.filter(i=>!i.fixa);
 pagina(el("div.topo",{},migalhas(),el("button.botao.leve",{onclick:()=>irPara(".lixeira")},ic("lixo"),"Lixeira"),el("button.botao",{onclick:novaPasta},ic("mais"),"Nova pasta"),el("button.botao",{onclick:()=>$("escolherPasta").click()},ic("pasta"),"Enviar pasta"),el("button.botao.forte",{onclick:()=>$("escolher").click()},ic("enviar"),"Enviar")),
  el("div",{id:"barraSel"}),
  itens.length?el("div.vidro.tabela",{},
   el("div.arq.cab",{},editaveis.length?el("label",{},el("input",{type:"checkbox",id:"todos","aria-label":"Selecionar tudo",onchange:e=>{sel=new Set(e.target.checked?editaveis.map(i=>i.p):[]);marcar()}})):el("span"),el("span"),el("span",{},"Nome"),el("span.n",{},"Tamanho"),el("span.n.d",{},"Alterado")),
   itens.map(i=>el("div.arq",{"data-p":i.p},i.fixa?el("span"):el("label",{},el("input",{type:"checkbox","aria-label":"Selecionar "+i.nome,onchange:e=>{e.target.checked?sel.add(i.p):sel.delete(i.p);marcar()}})),ic(i.tipo),el("button.abre",{title:i.nome,onclick:()=>i.pasta?irPara(i.p):ver(i)},i.nome),el("span.n",{},i.pasta?"":tam(i.t)),el("span.n.d",{},data(i.data)))))
  :el("div.vidro.vazio",{},el("p",{},"Essa pasta está vazia. Arrasta os arquivos pra cá ou toca em Enviar.")),
  el("p.sub",{style:{marginTop:"14px"}},`${tam(livre)} livres pra enviar`));
 marcar()}
function marcar(){
 document.querySelectorAll(".arq[data-p]").forEach(l=>{const s=sel.has(l.dataset.p);l.classList.toggle("sel",s);const c=l.querySelector("input");if(c)c.checked=s});
 const t=$("todos"),q=itens.filter(i=>!i.fixa).length;if(t){t.checked=q&&sel.size===q;t.indeterminate=sel.size>0&&sel.size<q}
 const um=sel.size===1?itens.find(i=>sel.has(i.p)):null;
 $("barraSel").replaceChildren(...(sel.size?[el("div.selecao.solido",{},el("span",{},plural(sel.size,"selecionado","selecionados")),um&&el("a.botao",{href:link(um),download:""},"Baixar"),um&&el("button.botao",{onclick:()=>compartilhar(um)},"Compartilhar"),um&&el("button.botao",{onclick:()=>renomear(um)},"Renomear"),el("button.botao",{onclick:mover},"Mover"),el("button.botao",{onclick:excluir},"Excluir"))]:[]));
 $("barraSel").style.display=sel.size?"contents":"none"}
const link=(i,ver)=>`/arquivo?p=${encodeURIComponent(i.p)}&b=${i.b}${ver?"&ver=1":""}`;
const recarregar=()=>{const[k,r]=rota();if(k==="arquivos")return verArquivos(r)};
function ver(i){
 const x=i.nome.split(".").pop().toLowerCase(),u=link(i,true);let c;
 if(["pdf","txt"].includes(x))return void window.open(u,"_blank","noopener");
 if(["jpg","jpeg","png","gif","webp","avif","bmp"].includes(x))c=el("img",{src:u,alt:i.nome});
 else if(["mp4","webm","m4v","mov"].includes(x))c=el("video",{src:u,controls:true});
 else if(["mp3","wav","ogg","m4a","flac","opus","aac"].includes(x))c=el("audio",{src:u,controls:true});
 else c=el("p",{},"Esse tipo de arquivo não abre no navegador. Baixa pra ver no seu aparelho.");
 c.onerror=()=>c.replaceWith(el("p",{},"O navegador não conseguiu abrir esse formato. Baixa pra ver no seu aparelho."));
 abrir(true,el("div.corpo",{},el("h2",{},i.nome),c,el("div.acoes",{},el("span.sub",{style:{marginRight:"auto",alignSelf:"center"}},tam(i.t)),cancelar("Fechar"),el("a.botao.forte",{href:link(i),download:""},"Baixar"))))}
function compartilhar(i){
 const d=el("select",{},[[1,"1 dia"],[7,"7 dias"],[30,"30 dias"]].map(([v,t])=>el("option",{value:v},t))),erro=el("p.erro",{role:"alert"});d.value="7";
 abrir(false,el("form",{onsubmit:async e=>{e.preventDefault();try{const r=await api("compartilhar",{p:i.p,dias:+d.value}),t=el("input",{readOnly:true,value:location.origin+r.link});
  abrir(false,el("div.corpo",{},el("h2",{},"Link pronto"),t,el("p.sub",{},"Quem tiver o link baixa sem senha, mas precisa estar na sua rede ou no seu Tailscale. Trocar a senha do painel cancela todos os links."),el("div.acoes",{},cancelar("Fechar"),el("button.botao.forte",{onclick:()=>{t.select();document.execCommand("copy");avisar("Link copiado.")}},"Copiar"))));t.select()}catch(x){erro.textContent=x.message}}},
  el("h2",{},`Compartilhar “${i.nome}”`),el("label",{},"O link vale por",d),erro,el("div.acoes",{},cancelar(),el("button.botao.forte",{},"Criar link"))))}
function novaPasta(){const n=campo("Nome da pasta",{required:true,maxLength:120});formulario("Nova pasta",[n],"Criar",async()=>{await api("pasta",{p:P,nome:n.campo.value});await recarregar()})}
function renomear(i){const n=campo("Nome",{required:true,value:i.nome});formulario("Renomear",[n],"Salvar",async()=>{await api("renomear",{p:i.p,nome:n.campo.value});await recarregar()})}
async function excluir(){const l=[...sel];if(await tentar(()=>api("excluir",{itens:l}),plural(l.length,"item foi","itens foram")+" pra lixeira."))recarregar()}
async function mover(){const l=[...sel];
 const ir=async p=>{const r=await tentar(()=>api("arquivos?p="+encodeURIComponent(p)));if(!r)return;
  const ps=r.itens.filter(i=>i.pasta&&!l.includes(i.p));
  abrir(false,el("div.corpo",{},el("h2",{},"Mover "+plural(l.length,"item","itens")),el("p.sub",{},"Destino: Meus arquivos"+(r.p?" / "+r.p.replaceAll("/"," / "):"")),
   el("div.escolha",{},r.p&&el("button",{onclick:()=>ir(r.p.split("/").slice(0,-1).join("/"))},"← Voltar"),ps.map(i=>el("button",{onclick:()=>ir(i.p)},ic("pasta"),i.nome)),!ps.length&&el("p.sub",{style:{padding:"12px"}},"Não tem pastas aqui dentro.")),
   el("div.acoes",{},cancelar(),el("button.botao.forte",{onclick:async()=>{if(await tentar(()=>api("mover",{itens:l,destino:r.p}),"Movido.")){fechar();recarregar()}}},"Mover pra cá"))))};
 ir(P)}
async function verLixeira(){
 const l=await api("lixeira");P=".lixeira";
 const acao=(i,a,t)=>async()=>{if(await tentar(()=>api("lixeira",{acao:a,id:i.id}),t))verLixeira()};
 pagina(el("div.topo",{},el("h1",{},"Lixeira"),el("button.botao",{onclick:()=>irPara("")},"Voltar"),l.length>0&&el("button.botao",{onclick:()=>formulario("Esvaziar a lixeira?",[el("p",{},plural(l.length,"item vai ser apagado","itens vão ser apagados")+" pra sempre. Não dá pra desfazer.")],"Apagar tudo",async()=>{await api("lixeira",{acao:"esvaziar"});await verLixeira()},true)},"Esvaziar")),
  l.length?el("div.vidro.lista",{},l.map(i=>el("div.item",{},el("div.nome",{},i.nome,el("small",{},`Estava em ${i.de==="."?"Meus arquivos":i.de} · ${data(i.quando)}`)),el("button.botao",{onclick:acao(i,"restaurar","Restaurado.")},"Restaurar"),el("button.botao.leve",{onclick:()=>formulario(`Apagar “${i.nome}” pra sempre?`,[el("p",{},"Não dá pra desfazer.")],"Apagar",async()=>{await api("lixeira",{acao:"apagar",id:i.id});await verLixeira()},true)},"Apagar"))))
  :el("div.vidro.vazio",{},"A lixeira está vazia."))}

/* envio de arquivos: um de cada vez, pra nao pesar no servidor */
const fila=[];let enviando=false;
function enfileirar(arqs){const p=P===".lixeira"?"":P;for(const a of arqs){const f=a.f||a,sub=a.sub??(f.webkitRelativePath||"").split("/").slice(0,-1).join("/");fila.push({f,p,sub,pct:0,st:"espera"})};desenharEnvios();proximo()}
async function proximo(){
 if(enviando)return;const t=fila.find(x=>x.st==="espera");if(!t){return}
 enviando=true;t.st="indo";
 await new Promise(ok=>{const x=t.x=new XMLHttpRequest();x.open("PUT",`/api/enviar?p=${encodeURIComponent(t.p)}&nome=${encodeURIComponent(t.f.name)}${t.sub?"&sub="+encodeURIComponent(t.sub):""}`);
  x.setRequestHeader("X-Liquid",sessao||"");x.setRequestHeader("Content-Type","application/octet-stream");
  x.upload.onprogress=e=>{t.pct=e.total?100*e.loaded/e.total:100;desenharEnvios()};
  x.onload=()=>{if(x.status===200)t.st="ok";else{t.st="erro";try{t.erro=JSON.parse(x.response).erro}catch{t.erro="Não deu pra enviar."}if(x.status===401)telaLogin()}ok()};
  x.onerror=()=>{t.st="erro";t.erro="A conexão caiu no meio do envio.";ok()};x.onabort=()=>{t.st="erro";t.erro="Cancelado.";ok()};
  if(t.f.size>livre&&livre){t.st="erro";t.erro="Não cabe no servidor.";return ok()}
  x.send(t.f)});
 enviando=false;desenharEnvios();
 if(t.st==="ok"&&t.p===P&&vista==="arquivos"&&!sel.size&&!fila.some(x=>x.st==="espera"))tentar(recarregar);
 proximo()}
function desenharEnvios(){
 const c=$("envios"),falta=fila.filter(t=>t.st==="espera"||t.st==="indo").length;c.hidden=!fila.length;if(!fila.length)return c.replaceChildren();
 const mostra=[...fila.filter(t=>t.st==="indo"||t.st==="erro"),...fila.filter(t=>t.st==="espera"),...fila.filter(t=>t.st==="ok")].slice(0,6);
 c.replaceChildren(el("div.linha",{style:{alignItems:"center",marginBottom:"8px"}},el("b",{},falta?`Enviando, ${plural(falta,"restante","restantes")}`:"Envio terminado"),
  el("button.botao.leve",{onclick:()=>{if(falta){fila.filter(t=>t.st==="espera").forEach(t=>{t.st="erro";t.erro="Cancelado."});fila.find(t=>t.st==="indo")?.x.abort()}else{fila.length=0}desenharEnvios()}},falta?"Cancelar":"Fechar")),
  ...mostra.map(t=>el("div.e",{},el("div.linha",{},el("span",{},t.f.name),el("span",{},{espera:"Na fila",indo:Math.round(t.pct)+"%",ok:"Pronto",erro:""}[t.st])),t.st==="indo"&&el("div.barra",{},el("i",{style:{width:t.pct+"%"}})),t.st==="erro"&&el("small.erro",{},t.erro))))}
$("escolher").onchange=$("escolherPasta").onchange=e=>{enfileirar([...e.target.files]);e.target.value=""};
async function abrirPasta(ent,sub){const l=[];if(ent.isFile){l.push({f:await new Promise((a,b)=>ent.file(a,b)),sub});return l}
 const lei=ent.createReader(),cam=sub?sub+"/"+ent.name:ent.name;for(;;){const x=await new Promise((a,b)=>lei.readEntries(a,b));if(!x.length)return l;for(const e of x)l.push(...await abrirPasta(e,cam))}}
const temArquivo=e=>vista==="arquivos"&&P!==".lixeira"&&[...e.dataTransfer?.types||[]].includes("Files");
addEventListener("dragover",e=>{if([...e.dataTransfer?.types||[]].includes("Files"))e.preventDefault();if(temArquivo(e))$("conteudo").classList.add("soltar")});
addEventListener("dragleave",e=>{if(!e.relatedTarget)$("conteudo").classList.remove("soltar")});
addEventListener("drop",e=>{if([...e.dataTransfer?.types||[]].includes("Files"))e.preventDefault();$("conteudo").classList.remove("soltar");if(!temArquivo(e))return;
 const ents=[...e.dataTransfer.items].filter(i=>i.kind==="file").map(i=>i.webkitGetAsEntry?.()||i.getAsFile()).filter(Boolean);
 Promise.all(ents.map(x=>x instanceof File?[x]:abrirPasta(x,""))).then(l=>enfileirar(l.flat()),()=>avisar("Não consegui ler essa pasta."))});
addEventListener("beforeunload",e=>{if(fila.some(t=>t.st==="indo"))e.preventDefault()});

/* apps */
async function verApps(){
 catalogo??=await api("loja");
 pagina(el("div.topo",{},el("h1",{},"Apps"),el("button.botao",{onclick:outraImagem},ic("mais"),"Outra imagem Docker")),el("div",{id:"docker"}),el("div",{id:"instalados"}),el("h2",{},"Loja"),el("div.loja",{id:"loja"}));pintar()}
function pintarApps(){
 redesenhar("docker",E.docker,()=>E.docker?[el("div.vidro.bloco",{style:{marginBottom:"18px"}},el("p.erro",{},E.docker))]:[]);
 const novo=E.jobs["x-novo"];
 redesenhar("instalados",[E.apps,E.jobs],()=>E.apps.length||novo?[el("h2",{style:{marginTop:"0"}},"Instalados"),el("div.vidro.lista",{},novo&&el("div.item",{},icone(novo,true),el("div.nome",{},novo.nome,andamento("x-novo",novo))),E.apps.map(a=>{const j=E.jobs[a.id],on=a.estado==="running";return el("div.item",{},icone(a,true),el("div.nome",{},a.nome,j?andamento(a.id,j):el("small",{},on?`Funcionando na porta ${a.porta}`:a.estado==="restarting"?"Com problema, tentando ligar de novo. Olha o registro.":"Parado")),!j&&el("div.acoes",{},on&&el("a.botao.forte",{href:endereco(a.porta),target:"_blank",rel:"noopener noreferrer"},"Abrir"),el("button.botao",{onclick:()=>gerenciar(a),"aria-label":"Gerenciar "+a.nome},"Gerenciar")))}))]:[]);
 redesenhar("loja",[E.apps.map(a=>a.id),E.jobs],()=>catalogo.map(a=>{const tem=E.apps.some(x=>x.id===a.id),j=E.jobs[a.id];return el("article.vidro.carta",{},el("div",{style:{display:"grid",gap:"12px"}},el("header",{},icone(a,true),el("div",{},el("b",{},a.nome),el("small",{},a.tipo))),el("p",{},a.desc),a.nota&&el("small",{},a.nota)),j&&!tem?andamento(a.id,j):el("button.botao"+(tem?"":".forte"),{disabled:tem,"aria-label":(tem?"Instalado: ":"Instalar ")+a.nome,onclick:()=>instalar(a)},tem?"Instalado":"Instalar"))}))}
function andamento(id,j){return j.fase==="erro"?el("div",{},el("p.erro",{},j.erro),el("button.botao",{onclick:async()=>{await tentar(()=>api("app",{acao:"dispensar",id}));atualizar()}},"Entendi")):
 el("div",{style:{maxWidth:"320px"}},el("small",{},j.fase==="ligando"?"Ligando…":`Baixando… ${j.pct}%`),el("div.barra",{},el("i",{style:{width:(j.fase==="ligando"?100:j.pct)+"%"}})))}
function instalar(a){const ps=Object.keys(a.pastas||{});formulario(`Instalar o ${a.nome}?`,[el("p",{},a.desc),ps.length>0&&el("p.sub",{},`Ele vai poder ler (sem alterar) ${ps.length>1?"as pastas":"a pasta"} ${ps.join(" e ")}.`),a.volumes.length>0&&el("p.sub",{},"Quando ele abrir, cria logo o seu usuário e senha, se ele pedir. Quem chegar primeiro vira o dono.")].filter(Boolean),"Instalar",async()=>{await api("instalar",{id:a.id});await atualizar()})}
function outraImagem(){const n=campo("Nome",{required:true,maxLength:24}),i=campo("Imagem",{required:true,placeholder:"nginx:latest"}),c=campo("Porta do app",{type:"number",min:1,max:65535,required:true,placeholder:"80"}),h=campo("Porta no servidor",{type:"number",min:1024,max:65000,placeholder:"Automática"}),d=campo("Pasta de dados dentro do app (se tiver)",{placeholder:"/data"}),v=campo("Variáveis, uma por linha (se tiver)",{linhas:2,placeholder:"NOME=valor"});
 formulario("Outra imagem Docker",[el("p.sub",{},"Essas informações ficam na página do app no Docker Hub. Só instala o que você confia."),n,i,el("div.par",{},c,h),d,v],"Instalar",async()=>{await api("instalar",{nome:n.campo.value,imagem:i.campo.value.trim(),interna:c.campo.value,porta:h.campo.value,dados:d.campo.value.trim(),env:v.campo.value});await atualizar()})}
function gerenciar(a){const on=a.estado==="running";
 const fazer=(acao,t)=>async e=>{e.target.disabled=true;if(await tentar(()=>api("app",{acao,id:a.id}),t))fechar();else e.target.disabled=false;atualizar()};
 abrir(false,el("div.corpo",{},el("h2",{},a.nome),el("p.sub",{style:{overflowWrap:"anywhere"}},`${a.imagem} · porta ${a.porta}`),
  el("div.acoes",{style:{justifyContent:"flex-start"}},on?el("button.botao",{onclick:fazer("parar",a.nome+" parado.")},"Parar"):el("button.botao",{onclick:fazer("ligar",a.nome+" ligado.")},"Ligar"),on&&el("button.botao",{onclick:fazer("reiniciar",a.nome+" reiniciado.")},"Reiniciar"),el("button.botao",{onclick:fazer("atualizar","Procurando a versão nova…")},"Atualizar"),
   el("button.botao",{onclick:async()=>{const r=await tentar(()=>api("registro?id="+a.id));if(r)abrir(true,el("div.corpo",{},el("h2",{},"Registro do "+a.nome),el("pre",{tabIndex:0},r.texto.trim()||"Nada registrado ainda."),el("div.acoes",{},cancelar("Fechar"))))}},"Ver registro"),
   el("button.botao",{onclick:()=>{const c=el("input",{type:"checkbox"});formulario(`Remover o ${a.nome}?`,[el("p",{},"O app sai do servidor. Seus arquivos nas pastas continuam."),el("label.check",{},c,"Apagar também os dados e configurações dele")],"Remover",async()=>{await api("app",{acao:c.checked?"remover-tudo":"remover",id:a.id});await atualizar()},true)}},"Remover")),
  el("div.acoes",{},cancelar("Fechar"))))}

/* espaco */
const CORES={Fotos:"#f2b36b","Vídeos":"#e2705c","Músicas":"#c98bd0",Documentos:"#7fb2ea",Outros:"#9fb0b8",Lixeira:"#6d7b83",Nextcloud:"#3f8fd0",Minecraft:"#74b85a","Apps Docker":"#45b5ac",Sistema:"#c9d3d6"};
async function verDiscos(){
 const r=await api("armazenamento"),d=r.dados;if(vista!=="discos")return;
 const p=[];if(d){for(const[k,v]of Object.entries(d.tipos))p.push([k,v]);p.push(["Lixeira",d.lixeira],["Nextcloud",d.nextcloud||0],["Minecraft",d.minecraft||0],["Apps Docker",d.docker||0]);const s=p.reduce((a,x)=>a+x[1],0);p.push(["Sistema",Math.max(0,r.usado-s)])}
 const v=p.filter(x=>x[1]>0);
 pagina(el("div.topo",{},el("h1",{},"Espaço"),el("button.botao",{disabled:r.medindo,onclick:async()=>{await tentar(()=>api("medir",{}));verDiscos()}},r.medindo?"Medindo…":"Medir de novo")),
  el("div.vidro.bloco",{},el("p.grande",{},tam(r.livre)+" livres"),el("p.sub",{style:{marginBottom:"18px"}},`${tam(r.usado)} usados de ${tam(r.total)}`),
   d?[el("div.pilha",{role:"img","aria-label":v.map(x=>x[0]+" "+tam(x[1])).join(", ")},v.map(([k,b])=>el("i",{style:{width:100*b/r.total+"%",background:CORES[k]}}))),el("div.legenda",{},v.map(([k,b])=>el("div",{},el("i",{style:{background:CORES[k]}}),k,el("b",{},tam(b)))))]:el("p",{},"Medindo o disco pela primeira vez. Pode levar alguns minutos.")),
  el("h2",{},"Liberar espaço"),el("div.vidro.lista",{},
   el("div.item",{},el("div.nome",{},"Lixeira",el("small",{},d?tam(d.lixeira):"")),el("button.botao",{onclick:()=>irPara(".lixeira")},"Abrir")),
   el("div.item",{},el("div.nome",{},"Sobras do Docker",el("small",{},"Versões antigas de apps que ninguém usa mais")),el("button.botao",{onclick:async e=>{e.target.disabled=true;const x=await tentar(()=>api("limpar",{}));e.target.disabled=false;if(x)avisar("Limpo. "+(x.texto||"").replace("Total reclaimed space","Espaço liberado"))}},"Limpar"))),
  d?.grandes.length>0&&[el("h2",{},"Maiores arquivos"),el("div.vidro.lista",{},d.grandes.map(g=>{const q=g.p.split("/");return el("div.item",{},el("div.nome",{},q.at(-1),el("small",{},q.slice(0,-1).join(" / ")||"Meus arquivos")),el("span",{},tam(g.t)),el("button.botao",{onclick:()=>irPara(q.slice(0,-1).join("/"))},"Ver pasta"))}))]||"",
  r.discos.length>0&&[el("h2",{},"Discos do computador"),el("div.vidro.lista",{},r.discos.map(x=>el("div.item",{},ic("disco"),el("div.nome",{},x.nome,el("small",{},x.usb?"USB externo":x.ssd?"SSD":"HD")),el("span",{},tam(x.t)))))]||"");
 if(r.medindo){clearTimeout(verDiscos.t);verDiscos.t=setTimeout(()=>{if(vista==="discos"&&!caixa.open)tentar(verDiscos)},4000)}}

/* ajustes */
const ABAS=[["visual","Aparência"],["backup","Backup"],["rede","Rede"],["sistema","Sistema"]];
let aba="visual";
async function verAjustes(){
 const c=el("div",{id:"aba"});
 pagina(el("div.topo",{},el("h1",{},"Ajustes")),el("div.abas",{role:"tablist"},ABAS.map(([k,n])=>el("button.botao",{role:"tab","aria-selected":aba===k,onclick:()=>{aba=k;tentar(verAjustes)}},n))),c);
 const f=await({visual:abaVisual,backup:abaBackup,rede:abaRede,sistema:abaSistema})[aba]();
 if($("aba")===c){chaves={};c.replaceChildren(...f.flat().filter(Boolean));if(aba==="sistema")pintarAtual()}}
const grupo=(atual,ops,ao)=>el("div.temas",{},ops.map(([k,n,cor])=>el("button.botao",{"aria-pressed":atual===k,onclick:()=>ao(k)},cor&&el("i",{style:{background:cor}}),n)));
const opcao=(n,...f)=>el("div.opcao",{},el("span",{},n),...f);
function abaVisual(){
 const por=async d=>{if(await salvarVisual(d))verAjustes()};
 const regua=(k,max,passo=1)=>{const i=el("input",{type:"range",min:0,max,step:passo,"aria-label":k});i.value=V[k];i.oninput=()=>aplicar({...V,[k]:+i.value});i.onchange=()=>salvarVisual({[k]:+i.value});return i};
 const cor=(v,rot,ao)=>{const i=el("input",{type:"color",value:v,"aria-label":rot});i.onchange=()=>ao(i.value);return i};
 const texto=(k,p)=>{const i=el("input",{value:V[k],maxLength:40,"aria-label":p,placeholder:p});i.onchange=()=>salvarVisual({[k]:i.value});return i};
 const NOMES={relogio:"Relógio",sistema:"Sistema",apps:"Seus apps",servicos:"Serviços"};
 return[el("div.opcoes",{},
  opcao("Nome do sistema",texto("nome","MV OS")),opcao("Frase na tela inicial",texto("saudacao","Tipo: Bem-vindo de volta")),
  opcao("Modo",grupo(V.modo,[["escuro","Escuro"],["claro","Claro"]],k=>por({modo:k}))),
  opcao("Fundo",grupo(V.fundo,[["mare","Maré","#0f7f86"],["brasa","Brasa","#c9402d"],["mata","Mata","#2b7a45"],["noite","Noite","#3a4a6b"],["cores","Minhas cores",V.cores[0]],["papel","Minha foto"]],k=>k==="papel"&&!papelUrl?$("escolherPapel").click():por({fundo:k}))),
  V.fundo==="cores"&&opcao("Suas três cores",el("div.temas",{},V.cores.map((c,i)=>cor(c,"Cor "+(i+1),x=>por({cores:V.cores.map((y,j)=>j===i?x:y)}))))),
  V.fundo==="papel"&&opcao("Foto de fundo",el("button.botao",{style:{justifySelf:"start"},onclick:()=>$("escolherPapel").click()},"Trocar foto")),
  V.fundo==="papel"&&opcao(V.modo==="claro"?"Clarear a foto":"Escurecer a foto",regua("escurecer",90)),
  opcao("Cor de destaque",el("div",{},cor(V.destaque,"Cor de destaque",x=>por({destaque:x})))),
  opcao("Força do vidro",regua("vidro",100)),opcao("Cantos arredondados",regua("cantos",32)),
  opcao("Tamanho dos ícones",grupo(V.icones,[["p","Pequeno"],["m","Médio"],["g","Grande"]],k=>por({icones:k}))),
  opcao("Letra",grupo(V.fonte,[["padrao","Padrão"],["redonda","Redonda"],["serifa","Serifa"],["mono","Código"]],k=>por({fonte:k}))),
  opcao("Menu",grupo(V.menu,[["lado","Do lado"],["baixo","Embaixo"]],k=>por({menu:k}))),
  opcao("Relógio",grupo(V.relogio,[["grande","Grande"],["pequeno","Pequeno"]],k=>por({relogio:k}))),
  opcao("Blocos da tela inicial",el("div",{style:{display:"grid",gap:"8px"}},[...V.blocos,...Object.keys(NOMES).filter(b=>!V.blocos.includes(b))].map(b=>{const tem=V.blocos.includes(b),i=V.blocos.indexOf(b);
   return el("div",{style:{display:"flex",gap:"8px",alignItems:"center"}},el("label.check",{style:{marginRight:"auto"}},el("input",{type:"checkbox",checked:tem,onchange:()=>por({blocos:tem?V.blocos.filter(x=>x!==b):[...V.blocos,b]})}),NOMES[b]),tem&&i>0&&el("button.botao",{"aria-label":"Subir "+NOMES[b],onclick:()=>{const l=[...V.blocos];[l[i-1],l[i]]=[l[i],l[i-1]];por({blocos:l})}},"Subir"))})))),
  el("button.botao",{style:{marginTop:"28px"},onclick:()=>formulario("Voltar ao visual original?",[el("p",{},"Suas cores, a ordem dos apps e os textos voltam ao padrão. A foto enviada continua guardada.")],"Voltar ao original",async()=>{await salvarVisual({padrao:true});verAjustes()})},"Voltar ao original")]}
$("escolherPapel").onchange=async e=>{const f=e.target.files[0];e.target.value="";if(!f)return;
 await tentar(async()=>{const im=await createImageBitmap(f).catch(()=>{throw new Error("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")}),k=Math.min(1,2560/Math.max(im.width,im.height)),c=el("canvas",{width:Math.round(im.width*k),height:Math.round(im.height*k)}),x=c.getContext("2d");x.fillStyle="#fff";x.fillRect(0,0,c.width,c.height);x.drawImage(im,0,0,c.width,c.height);
  const b=await new Promise(r=>c.toBlob(r,"image/jpeg",.86)),r=await fetch("/api/papel",{method:"PUT",headers:{"X-Liquid":sessao||""},body:b}),j=await r.json();if(!r.ok)throw new Error(j.erro);await atualizar();if(vista==="ajustes")await verAjustes()},"Foto aplicada.")};
const quando=s=>s?new Date(s*1000).toLocaleString("pt-BR",{day:"2-digit",month:"2-digit",hour:"2-digit",minute:"2-digit"}):"nunca";
async function abaBackup(){
 const r=await api("backup"),c=r.config,st=r.estado,N={arquivos:["Meus arquivos","Tudo que você enviou pelo painel"],minecraft:["Minecraft","Mundos e backups do Crafty"],nextcloud:["Nextcloud","Fotos, contas e configurações. Ele pausa por alguns minutos durante a cópia"]};
 if(st.rodando){clearTimeout(abaBackup.t);abaBackup.t=setTimeout(()=>{if(vista==="ajustes"&&aba==="backup"&&!caixa.open)tentar(verAjustes)},4000)}
 const discos=[...r.discos];if(c.uuid&&!discos.some(d=>d.uuid===c.uuid))discos.unshift({uuid:c.uuid,nome:c.nome+" (desconectado)",t:0});
 const sel=el("select",{required:true},discos.map(d=>el("option",{value:d.uuid},d.nome+(d.t?", "+tam(d.t):""))));if(c.uuid)sel.value=c.uuid;
 const cs=r.tem.map(k=>{const i=el("input",{type:"checkbox",checked:c.itens?c.itens.includes(k):true});i.k=k;return i}),auto=el("input",{type:"checkbox",checked:c.auto??true});
 return[c.uuid&&el("div.vidro.bloco.caixinha",{style:{marginBottom:"20px"}},el("div",{},el("b",{},st.rodando?"Backup rodando: "+st.etapa:st.erro?"O último backup falhou":st.ultimo_ok?"Backup em dia":"Ainda sem backup"),el("small",{},"Última cópia completa: "+quando(st.ultimo_ok)+(st.livre!=null&&!st.erro?` · ${tam(st.livre)} livres no HD`:""))),
   st.erro&&el("p.erro",{},st.erro),!st.erro&&(st.avisos||[]).map(a=>el("p",{},"Atenção: "+a)),el("div",{},el("button.botao.forte",{disabled:st.rodando,onclick:async()=>{if(await tentar(()=>api("backup",{acao:"iniciar"}),"Backup começou."))setTimeout(()=>tentar(verAjustes),1200)}},"Fazer backup agora"))),
  discos.length?el("form.vidro.bloco.caixinha",{onsubmit:async e=>{e.preventDefault();if(await tentar(()=>api("backup",{acao:"config",uuid:sel.value,itens:cs.filter(i=>i.checked).map(i=>i.k),auto:auto.checked}),"Backup configurado."))verAjustes()}},
   el("label",{},"HD externo",sel),el("div",{style:{display:"grid",gap:"12px"}},"O que copiar",cs.map(i=>el("label.check",{},i,el("span",{},N[i.k][0],el("small",{},N[i.k][1]))))),el("label.check",{},auto,"Copiar sozinho todo dia às 4h"),
   el("p.sub",{},"Nada que já está no HD é apagado fora da pasta MV OS Backup. Arquivos trocados ou excluídos ficam guardados por 30 dias em “_versoes antigas”. O HD não é criptografado, então guarda ele num lugar seguro."),el("div",{},el("button.botao.forte",{},"Salvar")))
  :el("div.vidro.vazio",{style:{maxWidth:"640px"}},el("p",{style:{marginBottom:"16px"}},"Nenhum HD externo encontrado. Liga um HD ou pendrive na entrada USB do servidor. Ele precisa estar formatado em exFAT, NTFS ou ext4."),el("button.botao",{onclick:()=>tentar(verAjustes)},"Procurar de novo"))]}
async function abaRede(){
 const r=await api("backup"),h=location.hostname,s=campo(r.rede?"Trocar a senha da pasta":"Crie uma senha pra pasta",{type:"password",required:true,minLength:8,autocomplete:"new-password"}),b=el("button.botao.forte",{},r.rede?"Trocar senha":"Ligar pasta de rede");
 return[el("div.vidro.bloco.caixinha",{},el("div",{},el("b",{},r.rede?"Pasta de rede ligada":"Pasta de rede desligada"),el("small",{},"Seus arquivos do MV OS aparecem como uma pasta normal no Windows e no iPhone.")),
   r.rede&&el("div",{style:{display:"grid",gap:"6px"}},el("p",{},"Windows, na barra do Explorador: ",el("b",{},`\\\\${h}\\MVOS`)),el("p",{},"iPhone, em Arquivos > Conectar ao Servidor: ",el("b",{},`smb://${h}/MVOS`)),el("p",{},"Usuário: ",el("b",{},"mvos"))),
   el("form",{style:{display:"grid",gap:"14px"},onsubmit:async e=>{e.preventDefault();b.disabled=true;b.textContent="Preparando, pode levar uns minutos…";if(await tentar(()=>api("rede",{ligar:true,senha:s.campo.value}),"Pasta de rede pronta."))verAjustes();else{b.disabled=false;b.textContent="Tentar de novo"}}},s,el("div.acoes",{style:{justifyContent:"flex-start"}},b,r.rede&&el("button.botao",{type:"button",onclick:async()=>{if(await tentar(()=>api("rede",{ligar:false}),"Pasta de rede desligada."))verAjustes()}},"Desligar")))),
  el("p.sub",{style:{marginTop:"16px",maxWidth:"640px"}},"Só entra quem está na sua rede de casa ou no seu Tailscale. Arquivos apagados pela pasta de rede não passam pela lixeira.")]}
function abaSistema(){
 const a=campo("Senha atual",{type:"password",required:true,autocomplete:"current-password"}),n=campo("Senha nova",{type:"password",required:true,minLength:8,autocomplete:"new-password"}),erro=el("p.erro",{role:"alert"});
 const energia=(acao,t,txt)=>()=>{const s=campo("Senha do painel",{type:"password",required:true,autocomplete:"current-password"});formulario(t,[el("p",{},txt),s],acao==="desligar"?"Desligar":"Reiniciar",async()=>{await api("energia",{acao,senha:s.campo.value});avisar(acao==="desligar"?"Desligando o servidor.":"Reiniciando. Volta em alguns minutos.")},true)};
 return[el("h2",{style:{marginTop:"0"}},"Atualizações"),el("div.vidro.bloco.estreito",{id:"atual"}),
  el("h2",{},"Trocar a senha"),el("form.vidro.bloco.estreito",{onsubmit:async e=>{e.preventDefault();erro.textContent="";try{await api("senha",{atual:a.campo.value,nova:n.campo.value});e.target.reset();avisar("Senha trocada. Os outros aparelhos vão ter que entrar de novo.")}catch(x){erro.textContent=x.message}}},a,n,erro,el("button.botao.forte",{},"Trocar senha")),
  el("h2",{},"Energia"),el("div.temas",{},el("button.botao",{onclick:energia("reiniciar","Reiniciar o servidor?","O Minecraft, o Nextcloud e os apps saem do ar por alguns minutos. Se o Acer não voltar sozinho, alguém precisa ir até ele.")},"Reiniciar servidor"),el("button.botao",{onclick:energia("desligar","Desligar o servidor?","Depois disso não dá pra ligar pela internet. Alguém precisa apertar o botão no Acer.")},"Desligar servidor")),
  el("h2",{},"Sessão"),el("button.botao",{onclick:async()=>{await tentar(()=>api("sair",{}));telaLogin()}},"Sair do painel"),el("p.sub",{style:{marginTop:"28px"}},`MV OS ${E.versao} em ${E.host}`)]}
let atualizando=false;
function pintarAtual(){const u=E.atualizacao;redesenhar("atual",[u,atualizando,E.versao],()=>{
 if(atualizando)return[el("p",{},"Atualizando o painel…"),el("p.sub",{},"Leva cerca de um minuto. A página recarrega sozinha. O Minecraft e os apps continuam ligados.")];
 if(u.visto&&!u.repo&&!u.erro)return[el("p",{},"Falta dizer de qual GitHub vêm as atualizações."),el("p.sub",{},"Isso é feito uma vez só, no terminal do servidor, com a opção --repo do instalador.")];
 return[el("div",{},el("b",{},u.tem?`Versão ${u.nova} disponível`:u.erro?"Não deu pra procurar":!u.visto?"Procurando…":"Você está na versão mais nova"),el("small",{},`Instalada: ${E.versao}${u.repo?" · "+u.repo:""}`)),
  u.erro&&el("p.erro",{},u.erro),u.tem&&u.notas.length>0&&el("ul",{style:{paddingLeft:"20px"}},u.notas.map(n=>el("li",{},n))),
  el("div.acoes",{style:{justifyContent:"flex-start"}},u.tem&&el("button.botao.forte",{onclick:atualizarPainel},"Atualizar agora"),el("button.botao",{onclick:async e=>{e.target.disabled=true;const r=await tentar(()=>api("atualizar",{acao:"procurar"}));e.target.disabled=false;if(r){E.atualizacao=r;pintar();if(!r.tem&&!r.erro)avisar("Você está na versão mais nova.")}}},"Procurar agora")),
  el("label.check",{},el("input",{type:"checkbox",checked:u.auto,onchange:async e=>{const r=await tentar(()=>api("atualizar",{acao:"auto",ligado:e.target.checked}),e.target.checked?"O painel vai se atualizar sozinho.":"Atualização automática desligada.");if(r)E.atualizacao=r}}),"Atualizar sozinho quando sair versão nova")].filter(Boolean)})}
async function atualizarPainel(){
 if(fila.some(t=>t.st==="indo"||t.st==="espera"))return avisar("Espera os envios terminarem antes de atualizar.");
 const antes=E.versao;if(!await tentar(()=>api("atualizar",{acao:"instalar"})))return;atualizando=true;pintarAtual();
 for(let i=0;i<60;i++){await new Promise(r=>setTimeout(r,3000));try{const r=await fetch("/api/estado",{headers:{"X-Liquid":sessao||""}});if(r.status===401)return location.reload();if((await r.json()).versao!==antes)return location.reload()}catch{}}
 atualizando=false;pintarAtual();avisar("A atualização não terminou, então a versão antiga continua funcionando.")}

/* ciclo */
function pintar(){if(!E||$("painel").hidden)return;$("maquina").textContent=`${E.host} · versão ${E.versao}`;if(vista==="inicio"&&$("hora"))pintarInicio();if(vista==="apps"&&$("loja"))pintarApps();if(vista==="ajustes"&&$("atual"))pintarAtual();
 const a=document.querySelector("#secoes [data-k=ajustes]");a.classList.toggle("novo",E.atualizacao.tem);E.atualizacao.tem?a.setAttribute("aria-label","Ajustes, tem atualização"):a.removeAttribute("aria-label")}
function chegou(e){E=e;const v=JSON.stringify(e.visual),mexendo=document.activeElement?.type==="range";if(!mexendo&&(v!==JSON.stringify(V)||e.papel.split("&")[0]!==papelUrl.split("&")[0]))aplicar(e.visual,e.papel)}
async function atualizar(){chegou(await api("estado"));pintar()}
function telaLogin(){clearInterval(relogio);sessao=null;mem.por("sessao",null);if(caixa.open)fechar();$("painel").hidden=true;$("login").hidden=false;$("senha").focus()}
async function comecar(){chegou(await api("estado"));$("login").hidden=true;$("painel").hidden=false;await mostrar();let falhou=0;clearInterval(relogio);
 relogio=setInterval(()=>{if(document.hidden||atualizando||!["inicio","apps","ajustes"].includes(vista))return;atualizar().then(()=>falhou=0,()=>{if(++falhou===3&&!$("painel").hidden)avisar("Sem conexão com o servidor. Tentando de novo…")})},3000)}
if(!V.nome)V={nome:"MV OS"};
$("fLogin").onsubmit=async ev=>{ev.preventDefault();$("erroLogin").textContent="";
 try{const r=await fetch("/api/entrar",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({senha:$("senha").value})}),j=await r.json();if(!r.ok)throw new Error(j.erro);
  sessao=j.sessao;mem.por("sessao",sessao);$("senha").value="";await comecar()}catch(e){$("erroLogin").textContent=e.message||"Não deu pra entrar.";$("senha").select()}};
sessao?comecar().catch(()=>telaLogin()):telaLogin();
FIM_MVOS_ARQUIVO
chown -R root:root "$PASTA"; chmod 755 "$PASTA"; chmod 644 "$PASTA"/*; chmod 755 "$PASTA/ajudante.py"

# O painel so consegue pedir coisas de root por este ajudante, que confere cada pedido
TMP=$(mktemp)
cat > "$TMP" <<'FIM'
liquidos ALL=(root) NOPASSWD: /opt/liquidos/ajudante.py
FIM
visudo -cf "$TMP" >/dev/null
install -m 440 -o root -g root "$TMP" /etc/sudoers.d/liquidos
rm -f "$TMP"

cat > /etc/systemd/system/liquidos.service <<FIM
[Unit]
Description=MV OS (painel)
After=network.target docker.service

[Service]
User=liquidos
Environment=LIQUID_DADOS=$DADOS LIQUID_PORTA=$PORTA
ExecStart=/usr/bin/python3 $PASTA/server.py
Restart=on-failure
RestartSec=3
MemoryMax=600M
PrivateTmp=true

[Install]
WantedBy=multi-user.target
FIM

[ -f "$DADOS/config.json" ] || criar_senha
systemctl daemon-reload
systemctl enable liquidos >/dev/null 2>&1
systemctl restart liquidos
responde() {
  for _ in $(seq 15); do
    sleep 1
    python3 -c "import urllib.request as u; u.build_opener(u.ProxyHandler({})).open('http://127.0.0.1:$PORTA/', timeout=3)" 2>/dev/null && return 0
  done
  return 1
}
if ! responde; then
  echo "O painel nao ligou. Manda o que aparecer aqui embaixo:"
  journalctl -u liquidos -n 20 --no-pager
  if [ -d "$PASTA.antigo" ]; then
    rm -rf "$PASTA"; mv "$PASTA.antigo" "$PASTA"; systemctl restart liquidos
    echo "Voltei pra versao que estava funcionando."
  fi
  exit 1
fi
rm -rf "$PASTA.antigo"
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  echo "O firewall esta ligado. Libera o painel com: sudo ufw allow $PORTA/tcp"
fi
echo
echo "MV OS instalado! Abre no navegador:"
TS=$(tailscale ip -4 2>/dev/null | head -n1 || true)
[ -z "$TS" ] || echo "  De qualquer lugar (Tailscale):  http://$TS:$PORTA"
for ip in $(hostname -I); do case $ip in 192.168.*|10.*) echo "  Em casa:                        http://$ip:$PORTA";; esac; done
# FIM DO MV OS
