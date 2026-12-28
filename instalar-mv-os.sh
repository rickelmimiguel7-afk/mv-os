#!/usr/bin/env bash
# MV OS 2.3.0 - painel para Ubuntu Server
# Novidade: PS Move: parear pelo Bluetooth direto no painel
# Novidade: Bateria em % (em degraus) e calibração, com teste dos sensores
#
#   Instalar:      sudo bash instalar-mv-os.sh
#   Atualizar pela rede:  sudo bash instalar-mv-os.sh --repo SEU-USUARIO/mv-os
#   Experimentar sem mexer no seu:  bash instalar-mv-os.sh --testar
#   Trocar senha:  sudo bash instalar-mv-os.sh --senha
#   Remover:       sudo bash instalar-mv-os.sh --remover
set -euo pipefail
PASTA=/opt/liquidos
DADOS=/var/lib/liquidos
PORTA=8090
RAIZ=/srv/liquidos
TESTE=""
if [ "${1:-}" = "--testar" ]; then  # copia separada, sem sudo, com pastas e senha proprias
  TESTE=sim; T="$HOME/mvos-teste"; PASTA="$T/painel"; PORTA=8091
  command -v python3 >/dev/null || { echo "Falta o python3."; exit 1; }
fi
[ -n "$TESTE" ] || [ "$(id -u)" = 0 ] || { echo "Roda com sudo: sudo bash $0"; exit 1; }

if [ "${1:-}" = "--remover" ]; then
  systemctl disable --now liquidos 2>/dev/null || true
  if command -v docker >/dev/null; then
    docker ps -aq --filter label=liquidos=1 | xargs -r docker rm -f >/dev/null || true
  fi
  [ ! -x "$PASTA/ajudante.py" ] || "$PASTA/ajudante.py" rede-desligar >/dev/null 2>&1 || true
  [ ! -f /etc/bluetooth/input.conf.antes-do-mvos ] || "$PASTA/ajudante.py" psmove-esquecer >/dev/null 2>&1 || true
  rm -f /etc/liquidos-repo /etc/systemd/system/liquidos.service /etc/sudoers.d/liquidos /etc/udev/rules.d/99-mvos-psmove.rules
  rm -rf "$PASTA" "$DADOS" /var/lib/liquidos-apps /var/lib/mvos "$PASTA.anterior"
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
if [ -z "$TESTE" ]; then
export DEBIAN_FRONTEND=noninteractive

# Conta pro painel em que ponto a atualizacao esta
AUTO=""; [ "${1:-}" != "--auto" ] || AUTO=sim
prog() {
  [ -n "$AUTO" ] || return 0
  printf '{"pct": %d, "etapa": "%s", "erro": "%s", "quando": %d}' "$1" "$2" "${3:-}" "$(date +%s)" > /run/mvos-atualizacao.tmp
  chmod 644 /run/mvos-atualizacao.tmp; mv /run/mvos-atualizacao.tmp /run/mvos-atualizacao.json
}
FIM_OK=""
trap '[ -n "$FIM_OK" ] || prog 100 "Parou" "A atualização não terminou. O painel continua na versão que estava funcionando."' EXIT
prog 32 "Preparando o servidor"

command -v python3 >/dev/null || { apt-get update && apt-get install -y python3; }
if ! systemctl is-active --quiet liquidos && ss -Hltn "sport = :$PORTA" | grep -q .; then
  echo "A porta $PORTA ja esta sendo usada por outro programa. Nada foi instalado."; exit 1
fi
if ! command -v docker >/dev/null; then
  echo "Instalando o Docker (usado pela loja de apps). Pode demorar alguns minutos..."
  apt-get update -qq && apt-get install -y docker.io >/dev/null
fi
command -v rsync >/dev/null || { apt-get update -qq && apt-get install -y rsync >/dev/null; }
# Leitor de imagens da galeria. Se nao instalar, o resto continua funcionando
python3 -c "import PIL" 2>/dev/null || { apt-get -o DPkg::Lock::Timeout=60 update -qq && apt-get -o DPkg::Lock::Timeout=60 install -y python3-pil; } >/dev/null 2>&1 || echo "Aviso: a galeria vai ficar sem miniaturas."
python3 -c "import pillow_heif" 2>/dev/null || apt-get -o DPkg::Lock::Timeout=60 install -y python3-pillow-heif >/dev/null 2>&1 || true
prog 50 "Guardando a versão atual"
systemctl enable --now docker >/dev/null 2>&1 || echo "Aviso: o Docker nao ligou, entao a loja de apps nao vai funcionar ainda."
id liquidos >/dev/null 2>&1 || useradd --system --no-create-home --home-dir "$DADOS" --shell /usr/sbin/nologin liquidos
rm -rf "$PASTA.antigo"; [ ! -d "$PASTA" ] || cp -a "$PASTA" "$PASTA.antigo"  # pra voltar se der errado
prog 60 "Instalando os arquivos novos"
mkdir -p "$PASTA"
install -d -o liquidos -g liquidos -m 700 "$DADOS"
install -d -o liquidos -g liquidos -m 755 "$RAIZ"
fi
mkdir -p "$PASTA"
cat > "$PASTA/novidades.txt" <<'FIM_MVOS_ARQUIVO'
PS Move: parear pelo Bluetooth direto no painel
Bateria em % (em degraus) e calibração, com teste dos sensores
FIM_MVOS_ARQUIVO
cat > "$PASTA/server.py" <<'FIM_MVOS_ARQUIVO'
#!/usr/bin/env python3
"""MV OS - painel para Ubuntu Server. So usa a biblioteca padrao do Python."""
import base64, collections, getpass, hashlib, hmac, http.client, json, mimetypes, os, re, secrets, shutil, socket, subprocess, sys, threading, time, unicodedata, urllib.error, urllib.request, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, unquote, urlsplit

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import janela
import psmove
import terminal

VERSAO = "2.3.0"
BASE = os.path.dirname(os.path.abspath(__file__))
DADOS = os.environ.get("LIQUID_DADOS", "/var/lib/liquidos")
CONFIG = os.path.join(DADOS, "config.json")
SESSOES = os.path.join(DADOS, "sessoes2.json")  # {chave: [validade, conta]}
PORTA = int(os.environ.get("LIQUID_PORTA", "8090"))
DURACAO = 30 * 24 * 3600  # renovada a cada dia de uso, entao so vence num aparelho parado
TESTE = os.environ.get("LIQUID_TESTE") == "1"  # copia separada pra experimentar uma versao: nao mexe no servidor
PECAS = os.path.join(DADOS, "pecas")  # desenhos dos temas trocados pelo dono
mimetypes.add_type("audio/ogg", ".opus")
mimetypes.add_type("audio/flac", ".flac")
mimetypes.add_type("audio/mp4", ".m4a")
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
          "cantos": 22, "icones": "m", "menu": "lado", "fonte": "padrao", "relogio": "grande", "saudacao": "", "frase": "auto", "apelido": "", "epoca": "auto", "hora": "auto", "enfeites": "muito", "blocos": ["relogio", "sistema", "notas", "apps", "servicos", "recentes", "espaco", "fotos", "backup"], "painel": 2, "ordem": [], "ocultos": []}
OPCOES = {"modo": ("escuro", "claro"), "fundo": ("mare", "brasa", "mata", "noite", "cores", "papel"), "icones": ("p", "m", "g"), "menu": ("lado", "baixo"),
          "fonte": ("padrao", "redonda", "serifa", "mono"), "relogio": ("grande", "pequeno"), "frase": ("auto", "minha"),
          "enfeites": ("muito", "pouco"), "hora": ("auto", "desligado"), "epoca": ("auto", "desligado", "natal", "anonovo", "carnaval", "pascoa", "maes", "namorados", "junina", "orgulho", "pais", "independencia", "criancas", "bruxas", "consciencia", "verao")}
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
    if TESTE:
        if args[0] == "lista":
            return "[]"
        raise Erro("Essa é a versão de teste, então ela não mexe no servidor de verdade.")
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
    if salvo and not salvo.get("v2"):  # quem veio da 1.x ganha o bloco de notas uma vez so
        b = [x for x in v["blocos"] if x != "notas"]
        i = b.index("sistema") + 1 if "sistema" in b else min(1, len(b))
        v["blocos"] = [*b[:i], "notas", *b[i:]]
    v["v2"] = True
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
        elif k in ("painel", "v2"):
            pass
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


def musicas():
    l = []
    for d, _, ns in andar():
        for n in ns:
            if EXT.get(n.rsplit(".", 1)[-1].lower()) == "Músicas":
                try:
                    l.append(ficha(os.path.join(d, n)))
                except (OSError, UnicodeEncodeError):
                    continue
    l.sort(key=lambda i: simples(i["p"]))
    return {"total": len(l), "itens": l[:3000]}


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
            "novidades": NOVIDADES, "servicos": [], "jobs": {}, "avisos": [], "notas": resumo_notas(), "pecas": ler_pecas(), "pecaB": bilhete("//peca")}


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
        "atualizacao": atualizacao.ver(), "visual": visual(), "avatar": link_avatar(), "notas": resumo_notas(), "pecas": ler_pecas(), "pecaB": bilhete("//peca"), "anterior": versao_anterior(), "teste": TESTE,
        "papel": f"/papel?v={int(os.path.getmtime(papel()))}&b={bilhete('//papel')}" if os.path.exists(papel()) else "",
    }


# ---------- notas e lembretes ----------
def arq_notas(uid=None):
    uid = usuario() if uid is None else uid
    return os.path.join(DADOS, "notas" + ("-" + uid if uid else "") + ".json")


def ler_notas():
    try:
        with open(arq_notas(), encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return []


def salvar_notas(l):
    tmp = arq_notas() + ".tmp"
    with os.fdopen(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as f:
        json.dump(l, f, ensure_ascii=False)
    os.replace(tmp, arq_notas())


def ordem_notas(l):
    return sorted(l, key=lambda n: (not n["fixa"], -n["quando"]))


def resumo_notas():
    """O que aparece na tela inicial: as primeiras notas e os lembretes que ja venceram."""
    try:
        l = ordem_notas(ler_notas())
    except ValueError:
        return {"notas": [], "lembretes": [], "total": 0}
    agora = time.time()
    return {"total": len(l), "lembretes": [{"id": n["id"], "t": n["titulo"] or n["texto"][:60] or "Lembrete"} for n in l if n["lembrete"] and n["lembrete"] <= agora][:10],
            "notas": [{**n, "texto": n["texto"][:160], "itens": n["itens"][:5], "feitos": sum(i["f"] for i in n["itens"]), "n": len(n["itens"])} for n in l[:4]]}


def mudar_nota(d):
    acao = d.get("acao")
    with trava:
        l = ler_notas()
        n = next((x for x in l if x["id"] == d.get("id")), None)
        if acao != "salvar" and not n:
            raise Erro("Essa nota não existe mais.", 404)
        if acao == "apagar":
            l.remove(n)
        elif acao == "marcar":
            i = d.get("i")
            if not isinstance(i, int) or not 0 <= i < len(n["itens"]) or n["itens"][i]["t"] != d.get("t"):
                raise Erro("Essa lista mudou em outro lugar. Abre a nota de novo.", 409)
            n["itens"][i]["f"] = bool(d.get("f"))
            n["v"] += 1
        elif acao == "avisado":
            n["lembrete"] = 0
            n["v"] += 1
        elif acao == "salvar":
            if d.get("id") and (not n or n["v"] != d.get("v")):
                raise Erro("Essa nota mudou em outro aparelho. Copia seu texto, fecha e abre de novo.", 409)
            itens, lemb = d.get("itens") or [], d.get("lembrete") or 0
            if not isinstance(itens, list) or len(itens) > 200 or not all(isinstance(i, dict) for i in itens) or type(lemb) is not int or not 0 <= lemb < 1 << 36:
                raise Erro("Essa nota não é válida.")
            novo = {"titulo": str(d.get("titulo", "")).strip()[:120], "texto": str(d.get("texto", ""))[:20000], "itens": [{"t": str(i.get("t", ""))[:300], "f": bool(i.get("f"))} for i in itens if str(i.get("t", "")).strip()],
                    "lista": bool(d.get("lista")), "cor": d["cor"] if COR.fullmatch(str(d.get("cor", ""))) else "", "fixa": bool(d.get("fixa")), "lembrete": lemb, "quando": int(time.time())}
            if not (novo["titulo"] or novo["texto"].strip() or novo["itens"]):
                raise Erro("Escreve alguma coisa na nota.")
            if n:
                n.update(novo, v=n["v"] + 1)
            elif len(l) >= 500:
                raise Erro("O limite é de 500 notas. Apaga alguma antes.")
            else:
                l.append({"id": secrets.token_hex(6), "v": 1, **novo})
        else:
            raise Erro("Ação desconhecida.")
        salvar_notas(l)
    return {"notas": ordem_notas(l)}


# ---------- desenhos dos temas ----------
def ler_pecas():
    try:
        with open(PECAS + ".json", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def salvar_pecas(p):
    with open(PECAS + ".tmp", "w", encoding="utf-8") as f:
        json.dump(p, f)
    os.replace(PECAS + ".tmp", PECAS + ".json")


def mudar_peca(d):
    with trava:
        p = ler_pecas()
        nomes = list(p) if d.get("acao") == "tirar-todas" else [str(d.get("nome"))]
        for n in nomes:
            if p.pop(n, None):
                try:
                    os.remove(os.path.join(PECAS, n + ".png"))
                except FileNotFoundError:
                    pass
        salvar_pecas(p)


# ---------- rotinas: o servidor faz sozinho na hora marcada ----------
ROTINAS = ("app", "servico", "imagens", "lixeira")


def agora_em(fuso):
    """Hora de onde a pessoa mora, mesmo que o servidor esteja no horario de Londres."""
    try:
        import datetime, zoneinfo
        return datetime.datetime.now(zoneinfo.ZoneInfo(fuso)).timetuple()
    except Exception:
        return time.localtime()


def limpar_lixeira(dias=30):
    n = 0
    for i in os.listdir(LIXEIRA):
        try:
            with open(os.path.join(LIXEIRA, i, "info.json"), encoding="utf-8") as f:
                velho = json.load(f)["quando"] < time.time() - dias * 86400
        except (OSError, ValueError, KeyError):
            continue
        if velho:
            shutil.rmtree(os.path.join(LIXEIRA, i), ignore_errors=True)
            n += 1
    return n


def fazer_rotina(r):
    if r["acao"] == "app":
        if any(a["id"] == r["alvo"] for a in apps.ver(True)):
            ajudante("reiniciar", r["alvo"])
            return "App reiniciado."
        raise Erro("Esse app não está mais instalado.")
    if r["acao"] == "servico":
        ajudante("servico", r["alvo"])
        return "Serviço reiniciado."
    if r["acao"] == "imagens":
        return ajudante("limpar").strip() or "Limpeza feita."
    n = limpar_lixeira()
    return f"{n} {'item apagado' if n == 1 else 'itens apagados'}."


def marcar_rotina(i, **k):
    with trava:
        cfg = ler_config()
        for r in cfg.get("rotinas", []):
            if r["id"] == i:
                r.update(k)
        salvar_config(cfg)


def rodar_rotina(r):
    try:
        marcar_rotina(r["id"], quando=int(time.time()), ok=True, texto=fazer_rotina(r))
    except (Erro, OSError) as e:
        marcar_rotina(r["id"], quando=int(time.time()), ok=False, texto=str(e))


def rotinas():
    while True:
        time.sleep(20)
        try:
            for r in ler_config().get("rotinas", []):
                t = agora_em(r["fuso"])
                dia, minuto = time.strftime("%Y-%m-%d", t), t.tm_hour * 60 + t.tm_min
                h, m = map(int, r["hora"].split(":"))
                # se o servidor estava desligado, ainda vale ate uma hora depois
                if r["ligada"] and t.tm_wday in r["dias"] and r.get("dia") != dia and 0 <= minuto - h * 60 - m < 60:
                    marcar_rotina(r["id"], dia=dia)
                    rodar_rotina(r)
        except (Erro, OSError, ValueError, KeyError) as e:
            print("rotinas:", e, file=sys.stderr, flush=True)


def mudar_rotina(d):
    acao = d.get("acao")
    with trava:
        cfg = ler_config()
        l = cfg.setdefault("rotinas", [])
        r = next((x for x in l if x["id"] == d.get("id")), None)
        if acao == "criar":
            oque, alvo, hora, dias, fuso = str(d.get("oque")), str(d.get("alvo") or ""), str(d.get("hora")), d.get("dias"), str(d.get("fuso", ""))[:60]
            if oque not in ROTINAS or not re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", hora) or not isinstance(dias, list) or not dias or not all(type(x) is int and 0 <= x <= 6 for x in dias):
                raise Erro("Escolhe o que fazer, a hora e pelo menos um dia.")
            if oque == "servico" and not SERVICOS.get(alvo, {}).get("reinicia") or oque == "app" and not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,39}", alvo):
                raise Erro("Escolhe o que reiniciar.")
            if len(l) >= 30:
                raise Erro("O limite é de 30 rotinas.")
            if not re.fullmatch(r"[A-Za-z_+-]+(/[A-Za-z0-9_+-]+){0,2}", fuso):
                fuso = ""
            t = agora_em(fuso)
            h, m = map(int, hora.split(":"))
            passou = t.tm_hour * 60 + t.tm_min >= h * 60 + m  # criada depois da hora: comeca no proximo dia
            l.append({"id": secrets.token_hex(4), "acao": oque, "alvo": alvo, "nome": str(d.get("nome", ""))[:40], "hora": hora, "dias": sorted(set(dias)), "fuso": fuso, "ligada": True, "dia": time.strftime("%Y-%m-%d", t) if passou else ""})
        elif not r:
            raise Erro("Essa rotina não existe mais.", 404)
        elif acao == "apagar":
            l.remove(r)
        elif acao == "ligar":
            r["ligada"] = bool(d.get("ligada"))
        elif acao != "agora":
            raise Erro("Ação desconhecida.")
        salvar_config(cfg)
    if acao == "agora":
        rodar_rotina(r)
    return {"rotinas": ler_config().get("rotinas", [])}


# ---------- relatorio de problemas ----------
ANTERIOR = BASE + ".anterior"


def versao_anterior():
    m = re.search(r'^VERSAO = "([0-9.]+)"', ler(ANTERIOR + "/server.py"), re.M)
    return m[1] if m else ""


def diagnostico():
    """Confere o servidor inteiro e monta um texto pra colar numa conversa. Nao leva senha, arquivo nem endereco."""
    e, l = estado(), []

    def por(nome, ok, info):
        l.append({"nome": nome, "ok": ok, "info": info})
    gb = lambda b: f"{b / 1024**3:.1f} GB"
    livre = e["disco"]["total"] - e["disco"]["usado"]
    por("Disco", livre > .08 * e["disco"]["total"], f"{gb(livre)} livres de {gb(e['disco']['total'])}")
    pr = e["ram"]["usado"] / e["ram"]["total"]
    por("Memória", pr < .92, f"{pr:.0%} em uso de {gb(e['ram']['total'])}")
    if e["temp"] is not None:
        por("Temperatura", e["temp"] < 88, f"{e['temp']} °C")
    por("Docker", not e["docker"], e["docker"] or "Funcionando")
    for s in e["servicos"]:
        por(s["nome"], s["ok"], "Funcionando" if s["ok"] else "Parado")
    for a in e["apps"]:
        por(a["nome"], a["estado"] == "running" or None if a["estado"] != "restarting" else False, {"running": "Funcionando", "restarting": "Reiniciando sem parar"}.get(a["estado"], "Parado"))
    u = e["atualizacao"]
    por("Atualizações", not u["erro"], u["erro"] or ("Versão " + u["nova"] + " disponível" if u["tem"] else "Em dia"))
    b = copia.info
    tem = bool(b.get("config", {}).get("uuid"))
    por("Backup", None if not tem else not b["estado"].get("erro"), "Não configurado" if not tem else b["estado"].get("erro") or "Configurado")
    for r in ler_config().get("rotinas", []):
        if r.get("ok") is False:
            por("Rotina das " + r["hora"], False, r.get("texto", ""))
    try:
        registro = ajudante("registro-painel", tempo=30).strip()
    except Erro as x:
        registro = str(x)
    so = re.search(r'^PRETTY_NAME="(.+)"', ler("/etc/os-release"), re.M)
    texto = [f"MV OS {VERSAO} (anterior: {versao_anterior() or 'nenhuma'})", f"Sistema: {so[1] if so else '?'}, Python {sys.version.split()[0]}", f"Ligado há {e['ligado'] / 3600:.0f} h", ""]
    texto += [f"[{'ok' if i['ok'] else 'ERRO' if i['ok'] is False else '--'}] {i['nome']}: {i['info']}" for i in l]
    return {"itens": l, "texto": "\n".join([*texto, "", "Registro do painel:", registro[-6000:] or "(vazio)"])}


# Tudo que um membro pode usar. O que nao esta aqui e so do dono.
LIVRES = {"/api/" + r for r in ("estado inicio arquivos lixeira enviar papel pasta renomear mover excluir compartilhar buscar fotos texto "
                                "compactar extrair tarefa visual senha sair abrir progresso avatar notas musicas").split()}


# ---------- pasta raiz do servidor (so o dono, com a senha) ----------
raiz_aberta = {}  # sessao -> validade


def raiz_liberada(chave):
    if raiz_aberta.get(chave, 0) < time.time():
        raise Erro("Confirma a senha de novo pra mexer na pasta raiz.", 423)


def raiz_gravar(pasta, nome, tam, origem):
    """Manda o arquivo pro ajudante, que grava como root sem nunca passar por cima de outro."""
    if TESTE:
        raise Erro("Essa é a versão de teste, então ela não mexe no servidor de verdade.")
    p = subprocess.Popen([*AJUDANTE, "raiz-gravar"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        try:
            p.stdin.write((json.dumps({"pasta": pasta, "nome": nome, "tam": tam}) + "\n").encode())
            while tam:
                b = origem.read(min(262144, tam))
                if not b:
                    raise ConnectionError
                p.stdin.write(b)
                tam -= len(b)
        except BrokenPipeError:
            pass  # o ajudante recusou antes do fim: a resposta dele diz o motivo
        saida, _ = p.communicate(timeout=120)
    finally:
        if p.poll() is None:
            p.kill()
    texto = saida.decode(errors="replace")
    if p.returncode:
        m = re.search(r"^ERRO (.+)", texto, re.M)
        raise Erro(m[1] if m else "Não deu pra gravar.", 500)
    return json.loads(texto)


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
        fixos = {"/": ("index.html", "text/html"), "/app.js": ("app.js", "text/javascript"), "/enfeites.js": ("enfeites.js", "text/javascript"), "/extras.js": ("extras.js", "text/javascript"), "/estilo.css": ("estilo.css", "text/css"),
                 "/terminal.js": ("terminal.js", "text/javascript"), "/psmove.js": ("psmove.js", "text/javascript"), "/xterm.js": ("xterm.js", "text/javascript"), "/xterm-fit.js": ("xterm-fit.js", "text/javascript"), "/xterm.css": ("xterm.css", "text/css")}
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
        if rota == "/peca":
            n = q.get("n", "")
            if not bilhete_ok("//peca", q) or not re.fullmatch(r"[a-z0-9]{2,30}", n) or n not in ler_pecas():
                raise Erro("Não encontrado", 404)
            with open(os.path.join(PECAS, n + ".png"), "rb") as f:
                dados = f.read()
            self.cabecalhos(200, "image/png", len(dados), [("Cache-Control", "private, max-age=86400")])
            return self.wfile.write(dados)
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
        if rota == "/api/musicas":
            return self.enviar(musicas())
        if rota == "/api/psmove":
            return self.enviar(psmove.ver())
        if rota == "/api/raiz":
            raiz_liberada(chave_sessao(self.headers.get("X-Liquid", "")))
            return self.enviar(ajudante("raiz-listar", entrada=json.dumps({"pasta": q.get("p", "/")}), tempo=60).encode())
        if rota == "/api/notas":
            return self.enviar({"notas": ordem_notas(ler_notas())})
        if rota == "/api/terminal":
            t = terminal.pegar(chave_sessao(self.headers.get("X-Liquid", "")), q.get("id", ""))
            if not t or not q.get("n", "").isdigit():
                raise Erro("Esse terminal fechou.", 404)
            return self.enviar(t.saida(int(q["n"])))
        if rota == "/api/rotinas":
            return self.enviar({"rotinas": ler_config().get("rotinas", [])})
        if rota == "/api/diagnostico":
            return self.enviar(diagnostico())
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
        if rota == "/api/peca":
            n, nome, r = self.headers.get("Content-Length", ""), q.get("n", ""), q.get("r", "")
            if not n.isdigit() or int(n) > 3_000_000:
                raise Erro("Esse desenho é grande demais.", 413)
            dados = self.rfile.read(int(n))
            if not re.fullmatch(r"[a-z0-9]{2,30}", nome) or not re.fullmatch(r"\d(\.\d{1,4})?", r) or not .2 <= float(r) <= 5 or not dados.startswith(b"\x89PNG\r\n\x1a\n"):
                raise Erro("Esse desenho não abriu. Tenta um PNG com fundo transparente.")
            with trava:
                os.makedirs(PECAS, exist_ok=True)
                with open(os.path.join(PECAS, nome + ".tmp"), "wb") as f:
                    f.write(dados)
                os.replace(os.path.join(PECAS, nome + ".tmp"), os.path.join(PECAS, nome + ".png"))
                p = ler_pecas()
                if len(p) >= 200 and nome not in p:
                    raise Erro("O limite é de 200 desenhos.")
                p[nome] = {"r": float(r), "v": int(time.time() * 1000)}
                salvar_pecas(p)
            return self.enviar({"ok": True})
        if rota == "/api/raiz":
            raiz_liberada(chave_sessao(self.headers.get("X-Liquid", "")))
            n = self.headers.get("Content-Length", "")
            if not n.isdigit():
                raise Erro("Faltou o tamanho do arquivo.", 411)
            return self.enviar(raiz_gravar(q.get("p", "/"), nome_ok(q.get("nome")), int(n), self.rfile))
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
                "/api/notas": mudar_nota, "/api/terminal": self.terminal, "/api/peca": mudar_peca, "/api/rotinas": mudar_rotina,
                "/api/tarefa": self.dispensar, "/api/abrir": self.abrir, "/api/servico": self.servico, "/api/links/criar": self.criar_link,
                "/api/links/remover": self.remover_link, "/api/pasta": self.pasta, "/api/renomear": self.renomear, "/api/mover": self.mover,
                "/api/excluir": self.excluir, "/api/lixeira": self.lixeira, "/api/app": self.app, "/api/instalar": self.instalar,
                "/api/psmove": self.mexer_psmove, "/api/raiz": self.abrir_raiz,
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
                for x in ("avatar-" + i, "papel-" + i, f"notas-{i}.json"):
                    if os.path.exists(os.path.join(DADOS, x)):
                        os.remove(os.path.join(DADOS, x))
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

    def mexer_psmove(self, d):
        try:
            if d.get("acao") == "calibrar":
                return psmove.calibrar(str(d.get("id", "")))
            if d.get("acao") == "testar":
                return psmove.testar(str(d.get("id", "")))
            if d.get("acao") == "apagar-calibracao":
                return psmove.apagar_calibracao(str(d.get("id", "")))
            if d.get("acao") in ("parear", "esquecer"):
                self.conferir(d.get("senha"))  # mexe na seguranca do Bluetooth
                ajudante("psmove-" + d["acao"], tempo=900)
                return
            erro = psmove.mudar(d)
        except ValueError as e:
            raise Erro(str(e))
        if erro:
            raise Erro(erro, 500)

    def abrir_raiz(self, d):
        self.conferir(d.get("senha"))
        raiz_aberta[chave_sessao(self.headers.get("X-Liquid", ""))] = time.time() + 15 * 60

    def terminal(self, d):
        dono, i, acao = chave_sessao(self.headers.get("X-Liquid", "")), str(d.get("id", "")), d.get("acao")
        try:
            if acao == "abrir":
                return {"id": terminal.abrir(dono, str(d.get("usuario", "")), DADOS)}
            t = terminal.pegar(dono, i)
            if not t:
                raise Erro("Esse terminal fechou.", 404)
            if acao == "tecla":
                terminal.escrever(t, str(d.get("d", "")))
            elif acao == "tamanho":
                terminal.tamanho(t, int(d.get("c", 80)), int(d.get("l", 24)))
            elif acao == "fechar":
                terminal.fechar(i)
            else:
                raise Erro("Ação desconhecida.")
        except (ValueError, TypeError) as e:
            raise Erro(str(e))

    def sair(self, d):
        terminal.fechar_dono(chave_sessao(self.headers.get("X-Liquid", "")))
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
        elif d.get("acao") == "voltar":
            if not versao_anterior():
                raise Erro("Não tem versão anterior guardada.")
            if any(j["fase"] != "erro" for j in list(apps.jobs.values())) or ocupados:
                raise Erro("Espera os envios e as instalações terminarem.", 409)
            ajudante("voltar-versao", tempo=60)
            with trava:  # sem isso, a versao nova se instalava de novo em um minuto
                cfg = ler_config()
                cfg["auto"] = False
                for g in (cfg, *cfg.get("membros", {}).values()):  # a 1.x nao conhece o bloco de notas
                    if g.get("visual", {}).pop("v2", None):
                        g["visual"]["blocos"] = [b for b in g["visual"].get("blocos", []) if b != "notas"]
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
    psmove.iniciar(DADOS)
    cfg = ler_config()
    if not cfg.get("chave"):
        cfg["chave"] = CHAVE.hex()
        salvar_config(cfg)
    CHAVE = bytes.fromhex(cfg["chave"])
    if TESTE and not cfg.get("hash"):
        s = secrets.token_hex(4)
        cfg["sal"] = secrets.token_hex(16)
        cfg["hash"] = gerar_hash(s, cfg["sal"])
        salvar_config(cfg)
        with open(os.path.join(DADOS, "senha-de-teste.txt"), "w") as f:
            f.write(s)
    if not TESTE:
        for f in (atualizacao.rodar, copia.rodar, rotinas):
            threading.Thread(target=f, daemon=True).start()
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("0.0.0.0", PORTA), Painel).serve_forever()
FIM_MVOS_ARQUIVO
cat > "$PASTA/janela.py" <<'FIM_MVOS_ARQUIVO'
"""Ponte do navegador do MV OS.

Crafty, Nextcloud e varios apps pedem pro navegador nunca abrir a pagina deles dentro de outra.
Cada app ganha aqui uma porta propria (20000 + porta dele) que repassa tudo e troca so esse pedido:
passa a valer "so dentro do painel do MV OS". O login continua sendo o do proprio app."""
import re
import select
import socket
import ssl
import threading

BASE_PORTA = 20000
PREFIXO = "mvjan_"  # o Crafty marca os cookies como "so https", e eles brigariam com os da ponte
LIMITE = 65536

# Faz a pagina do Crafty (feita pra https) funcionar pela ponte, que e http
CALCO = b"""<script>(()=>{const p="mvjan_",d=Object.getOwnPropertyDescriptor(Document.prototype,"cookie");
Object.defineProperty(document,"cookie",{configurable:true,get(){return d.get.call(document).split("; ").filter(c=>c.startsWith(p)).map(c=>c.slice(p.length)).join("; ")},
set(v){d.set.call(document,p+String(v).replace(/;\\s*secure/ig,"").replace(/samesite=none/ig,"SameSite=Lax"))}});
const W=window.WebSocket;window.WebSocket=new Proxy(W,{construct(T,a){const u=String(a[0]);if(u.startsWith("wss://"+location.host))a=["ws"+u.slice(3),...a.slice(1)];return Reflect.construct(T,a)}})})()</script>"""


def ler_cabeca(s, resto=b""):
    while b"\r\n\r\n" not in resto:
        if len(resto) > LIMITE:
            raise ValueError
        b = s.recv(16384)
        if not b:
            raise ConnectionError
        resto += b
    cabeca, _, corpo = resto.partition(b"\r\n\r\n")
    linhas = cabeca.decode("latin-1").split("\r\n")
    return linhas[0], [tuple(x.strip() for x in l.split(":", 1)) for l in linhas[1:] if ":" in l], corpo


def valor(cab, nome):
    return next((v for k, v in cab if k.lower() == nome), "")


def montar(linha, cab):
    return (linha + "\r\n" + "".join(f"{k}: {v}\r\n" for k, v in cab) + "\r\n").encode("latin-1")


def limpar_csp(v):
    fora = ("frame-ancestors", "upgrade-insecure-requests", "block-all-mixed-content")
    return "; ".join(d.strip() for d in v.split(";") if d.strip() and not d.strip().lower().startswith(fora))


def trocar_cookie(v, seguro):
    v = re.sub(r";\s*secure(?=;|$)", "", v, flags=re.I)
    v = re.sub(r"samesite=none", "SameSite=Lax", v, flags=re.I)
    return (PREFIXO if seguro else "") + v


def pegar(s):
    """Le sem travar. None quer dizer que ainda nao tem dado (o https manda avisos proprios no meio)."""
    if not isinstance(s, ssl.SSLSocket):
        return s.recv(65536)
    espera = s.gettimeout()
    s.settimeout(0)
    try:
        return s.recv(65536)
    except (ssl.SSLWantReadError, ssl.SSLWantWriteError):
        return None
    finally:
        s.settimeout(espera)


def passar(a, b):
    """Leva os dados nos dois sentidos ate um lado fechar."""
    outro = {a: b, b: a}
    while True:
        prontos = [s for s in (a, b) if isinstance(s, ssl.SSLSocket) and s.pending()]
        if not prontos:
            prontos, _, _ = select.select([a, b], [], [], 300)
        if not prontos:
            return
        for s in prontos:
            d = pegar(s)
            if d is None:
                continue
            if not d:
                return
            outro[s].sendall(d)


def ler_corpo(s, cab, corpo, limite=8_000_000):
    """Corpo inteiro de uma pagina, juntando os pedacos se vier em partes."""
    def mais():
        nonlocal corpo
        b = s.recv(65536)
        if not b:
            return False
        corpo += b
        if len(corpo) > limite:
            raise ValueError
        return True
    if "chunked" in valor(cab, "transfer-encoding").lower():
        saida = b""
        while True:
            while b"\r\n" not in corpo:
                if not mais():
                    return saida
            t, _, corpo = corpo.partition(b"\r\n")
            n = int(t.split(b";")[0], 16)
            if n == 0:
                return saida
            while len(corpo) < n + 2:
                if not mais():
                    return saida + corpo
            saida, corpo = saida + corpo[:n], corpo[n + 2:]
    n = valor(cab, "content-length")
    while (len(corpo) < int(n)) if n.isdigit() else True:
        if not mais():
            break
    return corpo


class Ponte:
    def __init__(self, porta, seguro, painel):
        self.alvo, self.seguro, self.painel = porta, seguro, painel
        self.porta = BASE_PORTA + porta
        self.escuta = socket.create_server(("0.0.0.0", self.porta), backlog=64)
        self.vagas = threading.BoundedSemaphore(120)
        threading.Thread(target=self._aceitar, daemon=True).start()

    def _aceitar(self):
        while True:
            try:
                c, _ = self.escuta.accept()
            except OSError:
                return
            if not self.vagas.acquire(blocking=False):
                c.close()
                continue
            threading.Thread(target=self._atender, args=(c,), daemon=True).start()

    def _ligar(self):
        s = socket.create_connection(("127.0.0.1", self.alvo), timeout=10)
        s.settimeout(300)
        if self.seguro:  # certificado proprio do Crafty; a conversa nao sai deste computador
            ctx = ssl.create_default_context()
            ctx.check_hostname = False
            ctx.verify_mode = ssl.CERT_NONE
            s = ctx.wrap_socket(s, server_hostname="localhost")
        return s

    def _atender(self, c):
        s = None
        try:
            c.settimeout(60)
            linha, cab, corpo = ler_cabeca(c)
            c.settimeout(300)
            host = valor(cab, "host")
            nome = re.sub(r":\d+$", "", host)
            if not re.fullmatch(r"[A-Za-z0-9.\-]+|\[[0-9A-Fa-f:.]+\]", nome):
                raise ValueError
            try:
                s = self._ligar()
            except OSError:
                return self._fora_do_ar(c, nome)
            troca = "upgrade" in valor(cab, "connection").lower()
            novo = []
            for k, v in cab:
                b = k.lower()
                if b in ("connection", "keep-alive", "proxy-connection", "expect") or (b == "accept-encoding" and self.seguro):
                    continue
                if b == "cookie" and self.seguro:
                    v = "; ".join(x[len(PREFIXO):] for x in v.split("; ") if x.startswith(PREFIXO))
                    if not v:
                        continue
                novo.append((k, v))
            novo.append(("Connection", "Upgrade" if troca else "close"))
            s.sendall(montar(linha, novo) + corpo)
            n = valor(cab, "content-length")
            falta = int(n) - len(corpo) if n.isdigit() else float("inf") if valor(cab, "transfer-encoding") else 0
            if falta > 0 and valor(cab, "expect"):
                c.sendall(b"HTTP/1.1 100 Continue\r\n\r\n")
            sobra = b"" if troca else self._subir(c, s, falta)
            self._responder(c, s, nome, host, linha.split(" ")[0], sobra)
        except (OSError, ValueError, ConnectionError):
            pass
        finally:
            for x in (s, c):
                try:
                    x and x.close()
                except OSError:
                    pass
            self.vagas.release()

    @staticmethod
    def _subir(c, s, falta):
        """Repassa o que o navegador envia, ate acabar ou o app responder antes."""
        while falta > 0:
            prontos = [s] if isinstance(s, ssl.SSLSocket) and s.pending() else select.select([c, s], [], [], 300)[0]
            if not prontos:
                raise ConnectionError
            if s in prontos:
                d = pegar(s)
                if d is not None:
                    return d
            if c in prontos:
                d = c.recv(65536)
                if not d:
                    raise ConnectionError
                s.sendall(d)
                falta -= len(d)
        return b""

    def _responder(self, c, s, nome, host, metodo, sobra):
        while True:
            linha, cab, corpo = ler_cabeca(s, sobra)
            status = int(linha.split(" ")[1])
            if status >= 200 or status == 101:
                break
            sobra = corpo
        if status == 101:
            c.sendall(montar(linha, cab) + corpo)
            return passar(c, s)
        novo = []
        for k, v in cab:
            b = k.lower()
            if b in ("x-frame-options", "strict-transport-security", "connection", "keep-alive", "alt-svc", "cross-origin-opener-policy"):
                continue
            if b.startswith("content-security-policy"):
                v = "" if self.seguro else limpar_csp(v)
                if not v:
                    continue
            elif b == "set-cookie":
                v = trocar_cookie(v, self.seguro)
            elif b == "location":
                v = re.sub(rf"^https?://{re.escape(nome)}(:({self.alvo}|{self.porta}))?(?=/|$)", "http://" + host, v, flags=re.I)
            novo.append((k, v))
        novo += [("Content-Security-Policy", f"frame-ancestors http://{nome}:{self.painel}"), ("Connection", "close")]
        pagina = self.seguro and metodo == "GET" and valor(cab, "content-type").lower().startswith("text/html") and not valor(cab, "content-encoding")
        if pagina and status not in (204, 304):
            corpo = ler_corpo(s, cab, corpo)
            m = re.search(rb"<head[^>]*>", corpo[:20000], re.I)
            i = m.end() if m else 0
            corpo = corpo[:i] + CALCO + corpo[i:]
            novo = [(k, v) for k, v in novo if k.lower() not in ("content-length", "transfer-encoding", "etag")] + [("Content-Length", str(len(corpo)))]
            return c.sendall(montar(linha, novo) + corpo)
        c.sendall(montar(linha, novo) + corpo)
        passar(c, s)

    def _fora_do_ar(self, c, nome):
        corpo = ("<!DOCTYPE html><meta charset=utf-8><meta http-equiv=refresh content=5><style>body{font:17px system-ui;color:#dfe9ea;background:#0b2228;display:grid;"
                 "place-content:center;text-align:center;height:100vh;margin:0}</style><p>Esse app está parado ou ainda está ligando.<br>Vou tentar de novo sozinho.</p>").encode()
        c.sendall(montar("HTTP/1.1 502 Bad Gateway", [("Content-Type", "text/html; charset=utf-8"), ("Content-Length", str(len(corpo))),
                         ("Content-Security-Policy", f"frame-ancestors http://{nome}:{self.painel}"), ("Connection", "close")]) + corpo)


pontes, trava = {}, threading.Lock()


def abrir(porta, seguro, painel):
    """Liga a ponte de um app na primeira vez que ele e aberto. Devolve a porta dela."""
    if not 1 <= porta <= 45000:
        return None
    with trava:
        if porta not in pontes:
            pontes[porta] = Ponte(porta, seguro, painel)
        return pontes[porta].porta
FIM_MVOS_ARQUIVO
cat > "$PASTA/psmove.py" <<'FIM_MVOS_ARQUIVO'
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
FIM_MVOS_ARQUIVO
cat > "$PASTA/terminal.py" <<'FIM_MVOS_ARQUIVO'
"""Terminal do MV OS. Roda como a conta comum do painel: pra entrar tem que digitar a senha do usuario do Ubuntu."""
import base64, fcntl, os, pty, re, secrets, shutil, signal, socket, struct, subprocess, termios, threading, time

USUARIO = re.compile(r"[a-z_][a-z0-9_-]{0,31}")
GUARDA = 200_000  # quanto da tela fica guardado pra reconectar
PARADO = 30 * 60  # sem ninguem olhando por esse tempo, fecha
MAXIMO = 3
abertos, trava = {}, threading.Lock()


def comando(nome, dados):
    """Pelo SSH do proprio servidor o terminal fica fora do painel (uma atualizacao nao mata o que esta rodando)."""
    try:
        socket.create_connection(("127.0.0.1", 22), timeout=1).close()
        if shutil.which("ssh"):
            return ["ssh", "-tt", "-F", "/dev/null", "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=" + os.path.join(dados, "ssh_hosts"),
                    "-o", "PubkeyAuthentication=no", "-o", "NumberOfPasswordPrompts=3", "-l", nome, "127.0.0.1"]
    except OSError:
        pass
    return ["su", "-l", nome]


class Terminal:
    def __init__(self, dono, nome, dados):
        self.dono, self.buf, self.inicio, self.fim = dono, bytearray(), 0, False
        self.visto, self.novo = time.monotonic(), threading.Condition()
        self.mestre, escravo = pty.openpty()
        try:
            self.proc = subprocess.Popen(["setsid", "-c", *comando(nome, dados)], stdin=escravo, stdout=escravo, stderr=escravo, close_fds=True, cwd="/",
                                         env={"TERM": "xterm-256color", "LANG": "C.UTF-8", "PATH": "/usr/local/bin:/usr/bin:/bin"})
        except OSError:
            os.close(self.mestre)
            raise
        finally:
            os.close(escravo)
        threading.Thread(target=self.ler, daemon=True).start()

    def ler(self):
        while True:
            try:
                d = os.read(self.mestre, 65536)
            except OSError:
                d = b""
            with self.novo:
                if not d:
                    self.fim = True
                    self.novo.notify_all()
                    break
                self.buf += d
                sobra = len(self.buf) - GUARDA
                if sobra > 0:
                    del self.buf[:sobra]
                    self.inicio += sobra
                self.novo.notify_all()
        self.proc.wait()

    def saida(self, n, espera=20):
        self.visto = time.monotonic()
        with self.novo:
            self.novo.wait_for(lambda: self.fim or self.inicio + len(self.buf) != n, espera)
            total = self.inicio + len(self.buf)
            de = n - self.inicio if self.inicio <= n <= total else 0
            return {"d": base64.b64encode(bytes(self.buf[de:])).decode(), "n": total, "fim": self.fim}

    def fechar(self):
        if self.proc.poll() is None:
            try:
                os.killpg(self.proc.pid, signal.SIGHUP)
                self.proc.wait(2)
            except (OSError, subprocess.TimeoutExpired):
                self.proc.kill()
        with trava:
            if self.mestre >= 0:
                os.close(self.mestre)
                self.mestre = -1


def abrir(dono, nome, dados):
    if not USUARIO.fullmatch(nome):
        raise ValueError("Esse nome de usuário não é válido.")
    with trava:
        if len(abertos) >= MAXIMO:
            raise ValueError("Já tem 3 terminais abertos. Fecha um deles.")
        i = secrets.token_urlsafe(12)
        abertos[i] = Terminal(dono, nome, dados)
    return i


def pegar(dono, i):
    t = abertos.get(i)
    return t if t and t.dono == dono else None


def escrever(t, texto):
    d = texto.encode()
    while d and not t.fim:
        d = d[os.write(t.mestre, d):]


def tamanho(t, colunas, linhas):
    if not t.fim:
        fcntl.ioctl(t.mestre, termios.TIOCSWINSZ, struct.pack("HHHH", min(max(linhas, 5), 200), min(max(colunas, 20), 500), 0, 0))


def fechar(i):
    t = abertos.pop(i, None)
    if t:
        t.fechar()


def fechar_dono(dono):
    for i, t in list(abertos.items()):
        if t.dono == dono:
            fechar(i)


def vigiar():
    while True:
        time.sleep(60)
        for i, t in list(abertos.items()):
            if time.monotonic() - t.visto > PARADO:
                fechar(i)


threading.Thread(target=vigiar, daemon=True).start()
FIM_MVOS_ARQUIVO
cat > "$PASTA/xterm.js" <<'FIM_MVOS_ARQUIVO'
/* xterm.js 5.5.0 e addon-fit 0.10.0 - (c) The xterm.js authors - licenca MIT - github.com/xtermjs/xterm.js */
!function(e,t){if("object"==typeof exports&&"object"==typeof module)module.exports=t();else if("function"==typeof define&&define.amd)define([],t);else{var i=t();for(var s in i)("object"==typeof exports?exports:e)[s]=i[s]}}(globalThis,(()=>(()=>{"use strict";var e={4567:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.AccessibilityManager=void 0;const n=i(9042),o=i(9924),a=i(844),h=i(4725),c=i(2585),l=i(3656);let d=t.AccessibilityManager=class extends a.Disposable{constructor(e,t,i,s){super(),this._terminal=e,this._coreBrowserService=i,this._renderService=s,this._rowColumns=new WeakMap,this._liveRegionLineCount=0,this._charsToConsume=[],this._charsToAnnounce="",this._accessibilityContainer=this._coreBrowserService.mainDocument.createElement("div"),this._accessibilityContainer.classList.add("xterm-accessibility"),this._rowContainer=this._coreBrowserService.mainDocument.createElement("div"),this._rowContainer.setAttribute("role","list"),this._rowContainer.classList.add("xterm-accessibility-tree"),this._rowElements=[];for(let e=0;e<this._terminal.rows;e++)this._rowElements[e]=this._createAccessibilityTreeNode(),this._rowContainer.appendChild(this._rowElements[e]);if(this._topBoundaryFocusListener=e=>this._handleBoundaryFocus(e,0),this._bottomBoundaryFocusListener=e=>this._handleBoundaryFocus(e,1),this._rowElements[0].addEventListener("focus",this._topBoundaryFocusListener),this._rowElements[this._rowElements.length-1].addEventListener("focus",this._bottomBoundaryFocusListener),this._refreshRowsDimensions(),this._accessibilityContainer.appendChild(this._rowContainer),this._liveRegion=this._coreBrowserService.mainDocument.createElement("div"),this._liveRegion.classList.add("live-region"),this._liveRegion.setAttribute("aria-live","assertive"),this._accessibilityContainer.appendChild(this._liveRegion),this._liveRegionDebouncer=this.register(new o.TimeBasedDebouncer(this._renderRows.bind(this))),!this._terminal.element)throw new Error("Cannot enable accessibility before Terminal.open");this._terminal.element.insertAdjacentElement("afterbegin",this._accessibilityContainer),this.register(this._terminal.onResize((e=>this._handleResize(e.rows)))),this.register(this._terminal.onRender((e=>this._refreshRows(e.start,e.end)))),this.register(this._terminal.onScroll((()=>this._refreshRows()))),this.register(this._terminal.onA11yChar((e=>this._handleChar(e)))),this.register(this._terminal.onLineFeed((()=>this._handleChar("\n")))),this.register(this._terminal.onA11yTab((e=>this._handleTab(e)))),this.register(this._terminal.onKey((e=>this._handleKey(e.key)))),this.register(this._terminal.onBlur((()=>this._clearLiveRegion()))),this.register(this._renderService.onDimensionsChange((()=>this._refreshRowsDimensions()))),this.register((0,l.addDisposableDomListener)(document,"selectionchange",(()=>this._handleSelectionChange()))),this.register(this._coreBrowserService.onDprChange((()=>this._refreshRowsDimensions()))),this._refreshRows(),this.register((0,a.toDisposable)((()=>{this._accessibilityContainer.remove(),this._rowElements.length=0})))}_handleTab(e){for(let t=0;t<e;t++)this._handleChar(" ")}_handleChar(e){this._liveRegionLineCount<21&&(this._charsToConsume.length>0?this._charsToConsume.shift()!==e&&(this._charsToAnnounce+=e):this._charsToAnnounce+=e,"\n"===e&&(this._liveRegionLineCount++,21===this._liveRegionLineCount&&(this._liveRegion.textContent+=n.tooMuchOutput)))}_clearLiveRegion(){this._liveRegion.textContent="",this._liveRegionLineCount=0}_handleKey(e){this._clearLiveRegion(),/\p{Control}/u.test(e)||this._charsToConsume.push(e)}_refreshRows(e,t){this._liveRegionDebouncer.refresh(e,t,this._terminal.rows)}_renderRows(e,t){const i=this._terminal.buffer,s=i.lines.length.toString();for(let r=e;r<=t;r++){const e=i.lines.get(i.ydisp+r),t=[],n=e?.translateToString(!0,void 0,void 0,t)||"",o=(i.ydisp+r+1).toString(),a=this._rowElements[r];a&&(0===n.length?(a.innerText=" ",this._rowColumns.set(a,[0,1])):(a.textContent=n,this._rowColumns.set(a,t)),a.setAttribute("aria-posinset",o),a.setAttribute("aria-setsize",s))}this._announceCharacters()}_announceCharacters(){0!==this._charsToAnnounce.length&&(this._liveRegion.textContent+=this._charsToAnnounce,this._charsToAnnounce="")}_handleBoundaryFocus(e,t){const i=e.target,s=this._rowElements[0===t?1:this._rowElements.length-2];if(i.getAttribute("aria-posinset")===(0===t?"1":`${this._terminal.buffer.lines.length}`))return;if(e.relatedTarget!==s)return;let r,n;if(0===t?(r=i,n=this._rowElements.pop(),this._rowContainer.removeChild(n)):(r=this._rowElements.shift(),n=i,this._rowContainer.removeChild(r)),r.removeEventListener("focus",this._topBoundaryFocusListener),n.removeEventListener("focus",this._bottomBoundaryFocusListener),0===t){const e=this._createAccessibilityTreeNode();this._rowElements.unshift(e),this._rowContainer.insertAdjacentElement("afterbegin",e)}else{const e=this._createAccessibilityTreeNode();this._rowElements.push(e),this._rowContainer.appendChild(e)}this._rowElements[0].addEventListener("focus",this._topBoundaryFocusListener),this._rowElements[this._rowElements.length-1].addEventListener("focus",this._bottomBoundaryFocusListener),this._terminal.scrollLines(0===t?-1:1),this._rowElements[0===t?1:this._rowElements.length-2].focus(),e.preventDefault(),e.stopImmediatePropagation()}_handleSelectionChange(){if(0===this._rowElements.length)return;const e=document.getSelection();if(!e)return;if(e.isCollapsed)return void(this._rowContainer.contains(e.anchorNode)&&this._terminal.clearSelection());if(!e.anchorNode||!e.focusNode)return void console.error("anchorNode and/or focusNode are null");let t={node:e.anchorNode,offset:e.anchorOffset},i={node:e.focusNode,offset:e.focusOffset};if((t.node.compareDocumentPosition(i.node)&Node.DOCUMENT_POSITION_PRECEDING||t.node===i.node&&t.offset>i.offset)&&([t,i]=[i,t]),t.node.compareDocumentPosition(this._rowElements[0])&(Node.DOCUMENT_POSITION_CONTAINED_BY|Node.DOCUMENT_POSITION_FOLLOWING)&&(t={node:this._rowElements[0].childNodes[0],offset:0}),!this._rowContainer.contains(t.node))return;const s=this._rowElements.slice(-1)[0];if(i.node.compareDocumentPosition(s)&(Node.DOCUMENT_POSITION_CONTAINED_BY|Node.DOCUMENT_POSITION_PRECEDING)&&(i={node:s,offset:s.textContent?.length??0}),!this._rowContainer.contains(i.node))return;const r=({node:e,offset:t})=>{const i=e instanceof Text?e.parentNode:e;let s=parseInt(i?.getAttribute("aria-posinset"),10)-1;if(isNaN(s))return console.warn("row is invalid. Race condition?"),null;const r=this._rowColumns.get(i);if(!r)return console.warn("columns is null. Race condition?"),null;let n=t<r.length?r[t]:r.slice(-1)[0]+1;return n>=this._terminal.cols&&(++s,n=0),{row:s,column:n}},n=r(t),o=r(i);if(n&&o){if(n.row>o.row||n.row===o.row&&n.column>=o.column)throw new Error("invalid range");this._terminal.select(n.column,n.row,(o.row-n.row)*this._terminal.cols-n.column+o.column)}}_handleResize(e){this._rowElements[this._rowElements.length-1].removeEventListener("focus",this._bottomBoundaryFocusListener);for(let e=this._rowContainer.children.length;e<this._terminal.rows;e++)this._rowElements[e]=this._createAccessibilityTreeNode(),this._rowContainer.appendChild(this._rowElements[e]);for(;this._rowElements.length>e;)this._rowContainer.removeChild(this._rowElements.pop());this._rowElements[this._rowElements.length-1].addEventListener("focus",this._bottomBoundaryFocusListener),this._refreshRowsDimensions()}_createAccessibilityTreeNode(){const e=this._coreBrowserService.mainDocument.createElement("div");return e.setAttribute("role","listitem"),e.tabIndex=-1,this._refreshRowDimensions(e),e}_refreshRowsDimensions(){if(this._renderService.dimensions.css.cell.height){this._accessibilityContainer.style.width=`${this._renderService.dimensions.css.canvas.width}px`,this._rowElements.length!==this._terminal.rows&&this._handleResize(this._terminal.rows);for(let e=0;e<this._terminal.rows;e++)this._refreshRowDimensions(this._rowElements[e])}}_refreshRowDimensions(e){e.style.height=`${this._renderService.dimensions.css.cell.height}px`}};t.AccessibilityManager=d=s([r(1,c.IInstantiationService),r(2,h.ICoreBrowserService),r(3,h.IRenderService)],d)},3614:(e,t)=>{function i(e){return e.replace(/\r?\n/g,"\r")}function s(e,t){return t?"[200~"+e+"[201~":e}function r(e,t,r,n){e=s(e=i(e),r.decPrivateModes.bracketedPasteMode&&!0!==n.rawOptions.ignoreBracketedPasteMode),r.triggerDataEvent(e,!0),t.value=""}function n(e,t,i){const s=i.getBoundingClientRect(),r=e.clientX-s.left-10,n=e.clientY-s.top-10;t.style.width="20px",t.style.height="20px",t.style.left=`${r}px`,t.style.top=`${n}px`,t.style.zIndex="1000",t.focus()}Object.defineProperty(t,"__esModule",{value:!0}),t.rightClickHandler=t.moveTextAreaUnderMouseCursor=t.paste=t.handlePasteEvent=t.copyHandler=t.bracketTextForPaste=t.prepareTextForTerminal=void 0,t.prepareTextForTerminal=i,t.bracketTextForPaste=s,t.copyHandler=function(e,t){e.clipboardData&&e.clipboardData.setData("text/plain",t.selectionText),e.preventDefault()},t.handlePasteEvent=function(e,t,i,s){e.stopPropagation(),e.clipboardData&&r(e.clipboardData.getData("text/plain"),t,i,s)},t.paste=r,t.moveTextAreaUnderMouseCursor=n,t.rightClickHandler=function(e,t,i,s,r){n(e,t,i),r&&s.rightClickSelect(e),t.value=s.selectionText,t.select()}},7239:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.ColorContrastCache=void 0;const s=i(1505);t.ColorContrastCache=class{constructor(){this._color=new s.TwoKeyMap,this._css=new s.TwoKeyMap}setCss(e,t,i){this._css.set(e,t,i)}getCss(e,t){return this._css.get(e,t)}setColor(e,t,i){this._color.set(e,t,i)}getColor(e,t){return this._color.get(e,t)}clear(){this._color.clear(),this._css.clear()}}},3656:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.addDisposableDomListener=void 0,t.addDisposableDomListener=function(e,t,i,s){e.addEventListener(t,i,s);let r=!1;return{dispose:()=>{r||(r=!0,e.removeEventListener(t,i,s))}}}},3551:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.Linkifier=void 0;const n=i(3656),o=i(8460),a=i(844),h=i(2585),c=i(4725);let l=t.Linkifier=class extends a.Disposable{get currentLink(){return this._currentLink}constructor(e,t,i,s,r){super(),this._element=e,this._mouseService=t,this._renderService=i,this._bufferService=s,this._linkProviderService=r,this._linkCacheDisposables=[],this._isMouseOut=!0,this._wasResized=!1,this._activeLine=-1,this._onShowLinkUnderline=this.register(new o.EventEmitter),this.onShowLinkUnderline=this._onShowLinkUnderline.event,this._onHideLinkUnderline=this.register(new o.EventEmitter),this.onHideLinkUnderline=this._onHideLinkUnderline.event,this.register((0,a.getDisposeArrayDisposable)(this._linkCacheDisposables)),this.register((0,a.toDisposable)((()=>{this._lastMouseEvent=void 0,this._activeProviderReplies?.clear()}))),this.register(this._bufferService.onResize((()=>{this._clearCurrentLink(),this._wasResized=!0}))),this.register((0,n.addDisposableDomListener)(this._element,"mouseleave",(()=>{this._isMouseOut=!0,this._clearCurrentLink()}))),this.register((0,n.addDisposableDomListener)(this._element,"mousemove",this._handleMouseMove.bind(this))),this.register((0,n.addDisposableDomListener)(this._element,"mousedown",this._handleMouseDown.bind(this))),this.register((0,n.addDisposableDomListener)(this._element,"mouseup",this._handleMouseUp.bind(this)))}_handleMouseMove(e){this._lastMouseEvent=e;const t=this._positionFromMouseEvent(e,this._element,this._mouseService);if(!t)return;this._isMouseOut=!1;const i=e.composedPath();for(let e=0;e<i.length;e++){const t=i[e];if(t.classList.contains("xterm"))break;if(t.classList.contains("xterm-hover"))return}this._lastBufferCell&&t.x===this._lastBufferCell.x&&t.y===this._lastBufferCell.y||(this._handleHover(t),this._lastBufferCell=t)}_handleHover(e){if(this._activeLine!==e.y||this._wasResized)return this._clearCurrentLink(),this._askForLink(e,!1),void(this._wasResized=!1);this._currentLink&&this._linkAtPosition(this._currentLink.link,e)||(this._clearCurrentLink(),this._askForLink(e,!0))}_askForLink(e,t){this._activeProviderReplies&&t||(this._activeProviderReplies?.forEach((e=>{e?.forEach((e=>{e.link.dispose&&e.link.dispose()}))})),this._activeProviderReplies=new Map,this._activeLine=e.y);let i=!1;for(const[s,r]of this._linkProviderService.linkProviders.entries())if(t){const t=this._activeProviderReplies?.get(s);t&&(i=this._checkLinkProviderResult(s,e,i))}else r.provideLinks(e.y,(t=>{if(this._isMouseOut)return;const r=t?.map((e=>({link:e})));this._activeProviderReplies?.set(s,r),i=this._checkLinkProviderResult(s,e,i),this._activeProviderReplies?.size===this._linkProviderService.linkProviders.length&&this._removeIntersectingLinks(e.y,this._activeProviderReplies)}))}_removeIntersectingLinks(e,t){const i=new Set;for(let s=0;s<t.size;s++){const r=t.get(s);if(r)for(let t=0;t<r.length;t++){const s=r[t],n=s.link.range.start.y<e?0:s.link.range.start.x,o=s.link.range.end.y>e?this._bufferService.cols:s.link.range.end.x;for(let e=n;e<=o;e++){if(i.has(e)){r.splice(t--,1);break}i.add(e)}}}}_checkLinkProviderResult(e,t,i){if(!this._activeProviderReplies)return i;const s=this._activeProviderReplies.get(e);let r=!1;for(let t=0;t<e;t++)this._activeProviderReplies.has(t)&&!this._activeProviderReplies.get(t)||(r=!0);if(!r&&s){const e=s.find((e=>this._linkAtPosition(e.link,t)));e&&(i=!0,this._handleNewLink(e))}if(this._activeProviderReplies.size===this._linkProviderService.linkProviders.length&&!i)for(let e=0;e<this._activeProviderReplies.size;e++){const s=this._activeProviderReplies.get(e)?.find((e=>this._linkAtPosition(e.link,t)));if(s){i=!0,this._handleNewLink(s);break}}return i}_handleMouseDown(){this._mouseDownLink=this._currentLink}_handleMouseUp(e){if(!this._currentLink)return;const t=this._positionFromMouseEvent(e,this._element,this._mouseService);t&&this._mouseDownLink===this._currentLink&&this._linkAtPosition(this._currentLink.link,t)&&this._currentLink.link.activate(e,this._currentLink.link.text)}_clearCurrentLink(e,t){this._currentLink&&this._lastMouseEvent&&(!e||!t||this._currentLink.link.range.start.y>=e&&this._currentLink.link.range.end.y<=t)&&(this._linkLeave(this._element,this._currentLink.link,this._lastMouseEvent),this._currentLink=void 0,(0,a.disposeArray)(this._linkCacheDisposables))}_handleNewLink(e){if(!this._lastMouseEvent)return;const t=this._positionFromMouseEvent(this._lastMouseEvent,this._element,this._mouseService);t&&this._linkAtPosition(e.link,t)&&(this._currentLink=e,this._currentLink.state={decorations:{underline:void 0===e.link.decorations||e.link.decorations.underline,pointerCursor:void 0===e.link.decorations||e.link.decorations.pointerCursor},isHovered:!0},this._linkHover(this._element,e.link,this._lastMouseEvent),e.link.decorations={},Object.defineProperties(e.link.decorations,{pointerCursor:{get:()=>this._currentLink?.state?.decorations.pointerCursor,set:e=>{this._currentLink?.state&&this._currentLink.state.decorations.pointerCursor!==e&&(this._currentLink.state.decorations.pointerCursor=e,this._currentLink.state.isHovered&&this._element.classList.toggle("xterm-cursor-pointer",e))}},underline:{get:()=>this._currentLink?.state?.decorations.underline,set:t=>{this._currentLink?.state&&this._currentLink?.state?.decorations.underline!==t&&(this._currentLink.state.decorations.underline=t,this._currentLink.state.isHovered&&this._fireUnderlineEvent(e.link,t))}}}),this._linkCacheDisposables.push(this._renderService.onRenderedViewportChange((e=>{if(!this._currentLink)return;const t=0===e.start?0:e.start+1+this._bufferService.buffer.ydisp,i=this._bufferService.buffer.ydisp+1+e.end;if(this._currentLink.link.range.start.y>=t&&this._currentLink.link.range.end.y<=i&&(this._clearCurrentLink(t,i),this._lastMouseEvent)){const e=this._positionFromMouseEvent(this._lastMouseEvent,this._element,this._mouseService);e&&this._askForLink(e,!1)}}))))}_linkHover(e,t,i){this._currentLink?.state&&(this._currentLink.state.isHovered=!0,this._currentLink.state.decorations.underline&&this._fireUnderlineEvent(t,!0),this._currentLink.state.decorations.pointerCursor&&e.classList.add("xterm-cursor-pointer")),t.hover&&t.hover(i,t.text)}_fireUnderlineEvent(e,t){const i=e.range,s=this._bufferService.buffer.ydisp,r=this._createLinkUnderlineEvent(i.start.x-1,i.start.y-s-1,i.end.x,i.end.y-s-1,void 0);(t?this._onShowLinkUnderline:this._onHideLinkUnderline).fire(r)}_linkLeave(e,t,i){this._currentLink?.state&&(this._currentLink.state.isHovered=!1,this._currentLink.state.decorations.underline&&this._fireUnderlineEvent(t,!1),this._currentLink.state.decorations.pointerCursor&&e.classList.remove("xterm-cursor-pointer")),t.leave&&t.leave(i,t.text)}_linkAtPosition(e,t){const i=e.range.start.y*this._bufferService.cols+e.range.start.x,s=e.range.end.y*this._bufferService.cols+e.range.end.x,r=t.y*this._bufferService.cols+t.x;return i<=r&&r<=s}_positionFromMouseEvent(e,t,i){const s=i.getCoords(e,t,this._bufferService.cols,this._bufferService.rows);if(s)return{x:s[0],y:s[1]+this._bufferService.buffer.ydisp}}_createLinkUnderlineEvent(e,t,i,s,r){return{x1:e,y1:t,x2:i,y2:s,cols:this._bufferService.cols,fg:r}}};t.Linkifier=l=s([r(1,c.IMouseService),r(2,c.IRenderService),r(3,h.IBufferService),r(4,c.ILinkProviderService)],l)},9042:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.tooMuchOutput=t.promptLabel=void 0,t.promptLabel="Terminal input",t.tooMuchOutput="Too much output to announce, navigate to rows manually to read"},3730:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.OscLinkProvider=void 0;const n=i(511),o=i(2585);let a=t.OscLinkProvider=class{constructor(e,t,i){this._bufferService=e,this._optionsService=t,this._oscLinkService=i}provideLinks(e,t){const i=this._bufferService.buffer.lines.get(e-1);if(!i)return void t(void 0);const s=[],r=this._optionsService.rawOptions.linkHandler,o=new n.CellData,a=i.getTrimmedLength();let c=-1,l=-1,d=!1;for(let t=0;t<a;t++)if(-1!==l||i.hasContent(t)){if(i.loadCell(t,o),o.hasExtendedAttrs()&&o.extended.urlId){if(-1===l){l=t,c=o.extended.urlId;continue}d=o.extended.urlId!==c}else-1!==l&&(d=!0);if(d||-1!==l&&t===a-1){const i=this._oscLinkService.getLinkData(c)?.uri;if(i){const n={start:{x:l+1,y:e},end:{x:t+(d||t!==a-1?0:1),y:e}};let o=!1;if(!r?.allowNonHttpProtocols)try{const e=new URL(i);["http:","https:"].includes(e.protocol)||(o=!0)}catch(e){o=!0}o||s.push({text:i,range:n,activate:(e,t)=>r?r.activate(e,t,n):h(0,t),hover:(e,t)=>r?.hover?.(e,t,n),leave:(e,t)=>r?.leave?.(e,t,n)})}d=!1,o.hasExtendedAttrs()&&o.extended.urlId?(l=t,c=o.extended.urlId):(l=-1,c=-1)}}t(s)}};function h(e,t){if(confirm(`Do you want to navigate to ${t}?\n\nWARNING: This link could potentially be dangerous`)){const e=window.open();if(e){try{e.opener=null}catch{}e.location.href=t}else console.warn("Opening link blocked as opener could not be cleared")}}t.OscLinkProvider=a=s([r(0,o.IBufferService),r(1,o.IOptionsService),r(2,o.IOscLinkService)],a)},6193:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.RenderDebouncer=void 0,t.RenderDebouncer=class{constructor(e,t){this._renderCallback=e,this._coreBrowserService=t,this._refreshCallbacks=[]}dispose(){this._animationFrame&&(this._coreBrowserService.window.cancelAnimationFrame(this._animationFrame),this._animationFrame=void 0)}addRefreshCallback(e){return this._refreshCallbacks.push(e),this._animationFrame||(this._animationFrame=this._coreBrowserService.window.requestAnimationFrame((()=>this._innerRefresh()))),this._animationFrame}refresh(e,t,i){this._rowCount=i,e=void 0!==e?e:0,t=void 0!==t?t:this._rowCount-1,this._rowStart=void 0!==this._rowStart?Math.min(this._rowStart,e):e,this._rowEnd=void 0!==this._rowEnd?Math.max(this._rowEnd,t):t,this._animationFrame||(this._animationFrame=this._coreBrowserService.window.requestAnimationFrame((()=>this._innerRefresh())))}_innerRefresh(){if(this._animationFrame=void 0,void 0===this._rowStart||void 0===this._rowEnd||void 0===this._rowCount)return void this._runRefreshCallbacks();const e=Math.max(this._rowStart,0),t=Math.min(this._rowEnd,this._rowCount-1);this._rowStart=void 0,this._rowEnd=void 0,this._renderCallback(e,t),this._runRefreshCallbacks()}_runRefreshCallbacks(){for(const e of this._refreshCallbacks)e(0);this._refreshCallbacks=[]}}},3236:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.Terminal=void 0;const s=i(3614),r=i(3656),n=i(3551),o=i(9042),a=i(3730),h=i(1680),c=i(3107),l=i(5744),d=i(2950),_=i(1296),u=i(428),f=i(4269),v=i(5114),p=i(8934),g=i(3230),m=i(9312),S=i(4725),C=i(6731),b=i(8055),w=i(8969),y=i(8460),E=i(844),k=i(6114),L=i(8437),D=i(2584),R=i(7399),x=i(5941),A=i(9074),B=i(2585),T=i(5435),M=i(4567),O=i(779);class P extends w.CoreTerminal{get onFocus(){return this._onFocus.event}get onBlur(){return this._onBlur.event}get onA11yChar(){return this._onA11yCharEmitter.event}get onA11yTab(){return this._onA11yTabEmitter.event}get onWillOpen(){return this._onWillOpen.event}constructor(e={}){super(e),this.browser=k,this._keyDownHandled=!1,this._keyDownSeen=!1,this._keyPressHandled=!1,this._unprocessedDeadKey=!1,this._accessibilityManager=this.register(new E.MutableDisposable),this._onCursorMove=this.register(new y.EventEmitter),this.onCursorMove=this._onCursorMove.event,this._onKey=this.register(new y.EventEmitter),this.onKey=this._onKey.event,this._onRender=this.register(new y.EventEmitter),this.onRender=this._onRender.event,this._onSelectionChange=this.register(new y.EventEmitter),this.onSelectionChange=this._onSelectionChange.event,this._onTitleChange=this.register(new y.EventEmitter),this.onTitleChange=this._onTitleChange.event,this._onBell=this.register(new y.EventEmitter),this.onBell=this._onBell.event,this._onFocus=this.register(new y.EventEmitter),this._onBlur=this.register(new y.EventEmitter),this._onA11yCharEmitter=this.register(new y.EventEmitter),this._onA11yTabEmitter=this.register(new y.EventEmitter),this._onWillOpen=this.register(new y.EventEmitter),this._setup(),this._decorationService=this._instantiationService.createInstance(A.DecorationService),this._instantiationService.setService(B.IDecorationService,this._decorationService),this._linkProviderService=this._instantiationService.createInstance(O.LinkProviderService),this._instantiationService.setService(S.ILinkProviderService,this._linkProviderService),this._linkProviderService.registerLinkProvider(this._instantiationService.createInstance(a.OscLinkProvider)),this.register(this._inputHandler.onRequestBell((()=>this._onBell.fire()))),this.register(this._inputHandler.onRequestRefreshRows(((e,t)=>this.refresh(e,t)))),this.register(this._inputHandler.onRequestSendFocus((()=>this._reportFocus()))),this.register(this._inputHandler.onRequestReset((()=>this.reset()))),this.register(this._inputHandler.onRequestWindowsOptionsReport((e=>this._reportWindowsOptions(e)))),this.register(this._inputHandler.onColor((e=>this._handleColorEvent(e)))),this.register((0,y.forwardEvent)(this._inputHandler.onCursorMove,this._onCursorMove)),this.register((0,y.forwardEvent)(this._inputHandler.onTitleChange,this._onTitleChange)),this.register((0,y.forwardEvent)(this._inputHandler.onA11yChar,this._onA11yCharEmitter)),this.register((0,y.forwardEvent)(this._inputHandler.onA11yTab,this._onA11yTabEmitter)),this.register(this._bufferService.onResize((e=>this._afterResize(e.cols,e.rows)))),this.register((0,E.toDisposable)((()=>{this._customKeyEventHandler=void 0,this.element?.parentNode?.removeChild(this.element)})))}_handleColorEvent(e){if(this._themeService)for(const t of e){let e,i="";switch(t.index){case 256:e="foreground",i="10";break;case 257:e="background",i="11";break;case 258:e="cursor",i="12";break;default:e="ansi",i="4;"+t.index}switch(t.type){case 0:const s=b.color.toColorRGB("ansi"===e?this._themeService.colors.ansi[t.index]:this._themeService.colors[e]);this.coreService.triggerDataEvent(`${D.C0.ESC}]${i};${(0,x.toRgbString)(s)}${D.C1_ESCAPED.ST}`);break;case 1:if("ansi"===e)this._themeService.modifyColors((e=>e.ansi[t.index]=b.channels.toColor(...t.color)));else{const i=e;this._themeService.modifyColors((e=>e[i]=b.channels.toColor(...t.color)))}break;case 2:this._themeService.restoreColor(t.index)}}}_setup(){super._setup(),this._customKeyEventHandler=void 0}get buffer(){return this.buffers.active}focus(){this.textarea&&this.textarea.focus({preventScroll:!0})}_handleScreenReaderModeOptionChange(e){e?!this._accessibilityManager.value&&this._renderService&&(this._accessibilityManager.value=this._instantiationService.createInstance(M.AccessibilityManager,this)):this._accessibilityManager.clear()}_handleTextAreaFocus(e){this.coreService.decPrivateModes.sendFocus&&this.coreService.triggerDataEvent(D.C0.ESC+"[I"),this.element.classList.add("focus"),this._showCursor(),this._onFocus.fire()}blur(){return this.textarea?.blur()}_handleTextAreaBlur(){this.textarea.value="",this.refresh(this.buffer.y,this.buffer.y),this.coreService.decPrivateModes.sendFocus&&this.coreService.triggerDataEvent(D.C0.ESC+"[O"),this.element.classList.remove("focus"),this._onBlur.fire()}_syncTextArea(){if(!this.textarea||!this.buffer.isCursorInViewport||this._compositionHelper.isComposing||!this._renderService)return;const e=this.buffer.ybase+this.buffer.y,t=this.buffer.lines.get(e);if(!t)return;const i=Math.min(this.buffer.x,this.cols-1),s=this._renderService.dimensions.css.cell.height,r=t.getWidth(i),n=this._renderService.dimensions.css.cell.width*r,o=this.buffer.y*this._renderService.dimensions.css.cell.height,a=i*this._renderService.dimensions.css.cell.width;this.textarea.style.left=a+"px",this.textarea.style.top=o+"px",this.textarea.style.width=n+"px",this.textarea.style.height=s+"px",this.textarea.style.lineHeight=s+"px",this.textarea.style.zIndex="-5"}_initGlobal(){this._bindKeys(),this.register((0,r.addDisposableDomListener)(this.element,"copy",(e=>{this.hasSelection()&&(0,s.copyHandler)(e,this._selectionService)})));const e=e=>(0,s.handlePasteEvent)(e,this.textarea,this.coreService,this.optionsService);this.register((0,r.addDisposableDomListener)(this.textarea,"paste",e)),this.register((0,r.addDisposableDomListener)(this.element,"paste",e)),k.isFirefox?this.register((0,r.addDisposableDomListener)(this.element,"mousedown",(e=>{2===e.button&&(0,s.rightClickHandler)(e,this.textarea,this.screenElement,this._selectionService,this.options.rightClickSelectsWord)}))):this.register((0,r.addDisposableDomListener)(this.element,"contextmenu",(e=>{(0,s.rightClickHandler)(e,this.textarea,this.screenElement,this._selectionService,this.options.rightClickSelectsWord)}))),k.isLinux&&this.register((0,r.addDisposableDomListener)(this.element,"auxclick",(e=>{1===e.button&&(0,s.moveTextAreaUnderMouseCursor)(e,this.textarea,this.screenElement)})))}_bindKeys(){this.register((0,r.addDisposableDomListener)(this.textarea,"keyup",(e=>this._keyUp(e)),!0)),this.register((0,r.addDisposableDomListener)(this.textarea,"keydown",(e=>this._keyDown(e)),!0)),this.register((0,r.addDisposableDomListener)(this.textarea,"keypress",(e=>this._keyPress(e)),!0)),this.register((0,r.addDisposableDomListener)(this.textarea,"compositionstart",(()=>this._compositionHelper.compositionstart()))),this.register((0,r.addDisposableDomListener)(this.textarea,"compositionupdate",(e=>this._compositionHelper.compositionupdate(e)))),this.register((0,r.addDisposableDomListener)(this.textarea,"compositionend",(()=>this._compositionHelper.compositionend()))),this.register((0,r.addDisposableDomListener)(this.textarea,"input",(e=>this._inputEvent(e)),!0)),this.register(this.onRender((()=>this._compositionHelper.updateCompositionElements())))}open(e){if(!e)throw new Error("Terminal requires a parent element.");if(e.isConnected||this._logService.debug("Terminal.open was called on an element that was not attached to the DOM"),this.element?.ownerDocument.defaultView&&this._coreBrowserService)return void(this.element.ownerDocument.defaultView!==this._coreBrowserService.window&&(this._coreBrowserService.window=this.element.ownerDocument.defaultView));this._document=e.ownerDocument,this.options.documentOverride&&this.options.documentOverride instanceof Document&&(this._document=this.optionsService.rawOptions.documentOverride),this.element=this._document.createElement("div"),this.element.dir="ltr",this.element.classList.add("terminal"),this.element.classList.add("xterm"),e.appendChild(this.element);const t=this._document.createDocumentFragment();this._viewportElement=this._document.createElement("div"),this._viewportElement.classList.add("xterm-viewport"),t.appendChild(this._viewportElement),this._viewportScrollArea=this._document.createElement("div"),this._viewportScrollArea.classList.add("xterm-scroll-area"),this._viewportElement.appendChild(this._viewportScrollArea),this.screenElement=this._document.createElement("div"),this.screenElement.classList.add("xterm-screen"),this.register((0,r.addDisposableDomListener)(this.screenElement,"mousemove",(e=>this.updateCursorStyle(e)))),this._helperContainer=this._document.createElement("div"),this._helperContainer.classList.add("xterm-helpers"),this.screenElement.appendChild(this._helperContainer),t.appendChild(this.screenElement),this.textarea=this._document.createElement("textarea"),this.textarea.classList.add("xterm-helper-textarea"),this.textarea.setAttribute("aria-label",o.promptLabel),k.isChromeOS||this.textarea.setAttribute("aria-multiline","false"),this.textarea.setAttribute("autocorrect","off"),this.textarea.setAttribute("autocapitalize","off"),this.textarea.setAttribute("spellcheck","false"),this.textarea.tabIndex=0,this._coreBrowserService=this.register(this._instantiationService.createInstance(v.CoreBrowserService,this.textarea,e.ownerDocument.defaultView??window,this._document??"undefined"!=typeof window?window.document:null)),this._instantiationService.setService(S.ICoreBrowserService,this._coreBrowserService),this.register((0,r.addDisposableDomListener)(this.textarea,"focus",(e=>this._handleTextAreaFocus(e)))),this.register((0,r.addDisposableDomListener)(this.textarea,"blur",(()=>this._handleTextAreaBlur()))),this._helperContainer.appendChild(this.textarea),this._charSizeService=this._instantiationService.createInstance(u.CharSizeService,this._document,this._helperContainer),this._instantiationService.setService(S.ICharSizeService,this._charSizeService),this._themeService=this._instantiationService.createInstance(C.ThemeService),this._instantiationService.setService(S.IThemeService,this._themeService),this._characterJoinerService=this._instantiationService.createInstance(f.CharacterJoinerService),this._instantiationService.setService(S.ICharacterJoinerService,this._characterJoinerService),this._renderService=this.register(this._instantiationService.createInstance(g.RenderService,this.rows,this.screenElement)),this._instantiationService.setService(S.IRenderService,this._renderService),this.register(this._renderService.onRenderedViewportChange((e=>this._onRender.fire(e)))),this.onResize((e=>this._renderService.resize(e.cols,e.rows))),this._compositionView=this._document.createElement("div"),this._compositionView.classList.add("composition-view"),this._compositionHelper=this._instantiationService.createInstance(d.CompositionHelper,this.textarea,this._compositionView),this._helperContainer.appendChild(this._compositionView),this._mouseService=this._instantiationService.createInstance(p.MouseService),this._instantiationService.setService(S.IMouseService,this._mouseService),this.linkifier=this.register(this._instantiationService.createInstance(n.Linkifier,this.screenElement)),this.element.appendChild(t);try{this._onWillOpen.fire(this.element)}catch{}this._renderService.hasRenderer()||this._renderService.setRenderer(this._createRenderer()),this.viewport=this._instantiationService.createInstance(h.Viewport,this._viewportElement,this._viewportScrollArea),this.viewport.onRequestScrollLines((e=>this.scrollLines(e.amount,e.suppressScrollEvent,1))),this.register(this._inputHandler.onRequestSyncScrollBar((()=>this.viewport.syncScrollArea()))),this.register(this.viewport),this.register(this.onCursorMove((()=>{this._renderService.handleCursorMove(),this._syncTextArea()}))),this.register(this.onResize((()=>this._renderService.handleResize(this.cols,this.rows)))),this.register(this.onBlur((()=>this._renderService.handleBlur()))),this.register(this.onFocus((()=>this._renderService.handleFocus()))),this.register(this._renderService.onDimensionsChange((()=>this.viewport.syncScrollArea()))),this._selectionService=this.register(this._instantiationService.createInstance(m.SelectionService,this.element,this.screenElement,this.linkifier)),this._instantiationService.setService(S.ISelectionService,this._selectionService),this.register(this._selectionService.onRequestScrollLines((e=>this.scrollLines(e.amount,e.suppressScrollEvent)))),this.register(this._selectionService.onSelectionChange((()=>this._onSelectionChange.fire()))),this.register(this._selectionService.onRequestRedraw((e=>this._renderService.handleSelectionChanged(e.start,e.end,e.columnSelectMode)))),this.register(this._selectionService.onLinuxMouseSelection((e=>{this.textarea.value=e,this.textarea.focus(),this.textarea.select()}))),this.register(this._onScroll.event((e=>{this.viewport.syncScrollArea(),this._selectionService.refresh()}))),this.register((0,r.addDisposableDomListener)(this._viewportElement,"scroll",(()=>this._selectionService.refresh()))),this.register(this._instantiationService.createInstance(c.BufferDecorationRenderer,this.screenElement)),this.register((0,r.addDisposableDomListener)(this.element,"mousedown",(e=>this._selectionService.handleMouseDown(e)))),this.coreMouseService.areMouseEventsActive?(this._selectionService.disable(),this.element.classList.add("enable-mouse-events")):this._selectionService.enable(),this.options.screenReaderMode&&(this._accessibilityManager.value=this._instantiationService.createInstance(M.AccessibilityManager,this)),this.register(this.optionsService.onSpecificOptionChange("screenReaderMode",(e=>this._handleScreenReaderModeOptionChange(e)))),this.options.overviewRulerWidth&&(this._overviewRulerRenderer=this.register(this._instantiationService.createInstance(l.OverviewRulerRenderer,this._viewportElement,this.screenElement))),this.optionsService.onSpecificOptionChange("overviewRulerWidth",(e=>{!this._overviewRulerRenderer&&e&&this._viewportElement&&this.screenElement&&(this._overviewRulerRenderer=this.register(this._instantiationService.createInstance(l.OverviewRulerRenderer,this._viewportElement,this.screenElement)))})),this._charSizeService.measure(),this.refresh(0,this.rows-1),this._initGlobal(),this.bindMouse()}_createRenderer(){return this._instantiationService.createInstance(_.DomRenderer,this,this._document,this.element,this.screenElement,this._viewportElement,this._helperContainer,this.linkifier)}bindMouse(){const e=this,t=this.element;function i(t){const i=e._mouseService.getMouseReportCoords(t,e.screenElement);if(!i)return!1;let s,r;switch(t.overrideType||t.type){case"mousemove":r=32,void 0===t.buttons?(s=3,void 0!==t.button&&(s=t.button<3?t.button:3)):s=1&t.buttons?0:4&t.buttons?1:2&t.buttons?2:3;break;case"mouseup":r=0,s=t.button<3?t.button:3;break;case"mousedown":r=1,s=t.button<3?t.button:3;break;case"wheel":if(e._customWheelEventHandler&&!1===e._customWheelEventHandler(t))return!1;if(0===e.viewport.getLinesScrolled(t))return!1;r=t.deltaY<0?0:1,s=4;break;default:return!1}return!(void 0===r||void 0===s||s>4)&&e.coreMouseService.triggerMouseEvent({col:i.col,row:i.row,x:i.x,y:i.y,button:s,action:r,ctrl:t.ctrlKey,alt:t.altKey,shift:t.shiftKey})}const s={mouseup:null,wheel:null,mousedrag:null,mousemove:null},n={mouseup:e=>(i(e),e.buttons||(this._document.removeEventListener("mouseup",s.mouseup),s.mousedrag&&this._document.removeEventListener("mousemove",s.mousedrag)),this.cancel(e)),wheel:e=>(i(e),this.cancel(e,!0)),mousedrag:e=>{e.buttons&&i(e)},mousemove:e=>{e.buttons||i(e)}};this.register(this.coreMouseService.onProtocolChange((e=>{e?("debug"===this.optionsService.rawOptions.logLevel&&this._logService.debug("Binding to mouse events:",this.coreMouseService.explainEvents(e)),this.element.classList.add("enable-mouse-events"),this._selectionService.disable()):(this._logService.debug("Unbinding from mouse events."),this.element.classList.remove("enable-mouse-events"),this._selectionService.enable()),8&e?s.mousemove||(t.addEventListener("mousemove",n.mousemove),s.mousemove=n.mousemove):(t.removeEventListener("mousemove",s.mousemove),s.mousemove=null),16&e?s.wheel||(t.addEventListener("wheel",n.wheel,{passive:!1}),s.wheel=n.wheel):(t.removeEventListener("wheel",s.wheel),s.wheel=null),2&e?s.mouseup||(s.mouseup=n.mouseup):(this._document.removeEventListener("mouseup",s.mouseup),s.mouseup=null),4&e?s.mousedrag||(s.mousedrag=n.mousedrag):(this._document.removeEventListener("mousemove",s.mousedrag),s.mousedrag=null)}))),this.coreMouseService.activeProtocol=this.coreMouseService.activeProtocol,this.register((0,r.addDisposableDomListener)(t,"mousedown",(e=>{if(e.preventDefault(),this.focus(),this.coreMouseService.areMouseEventsActive&&!this._selectionService.shouldForceSelection(e))return i(e),s.mouseup&&this._document.addEventListener("mouseup",s.mouseup),s.mousedrag&&this._document.addEventListener("mousemove",s.mousedrag),this.cancel(e)}))),this.register((0,r.addDisposableDomListener)(t,"wheel",(e=>{if(!s.wheel){if(this._customWheelEventHandler&&!1===this._customWheelEventHandler(e))return!1;if(!this.buffer.hasScrollback){const t=this.viewport.getLinesScrolled(e);if(0===t)return;const i=D.C0.ESC+(this.coreService.decPrivateModes.applicationCursorKeys?"O":"[")+(e.deltaY<0?"A":"B");let s="";for(let e=0;e<Math.abs(t);e++)s+=i;return this.coreService.triggerDataEvent(s,!0),this.cancel(e,!0)}return this.viewport.handleWheel(e)?this.cancel(e):void 0}}),{passive:!1})),this.register((0,r.addDisposableDomListener)(t,"touchstart",(e=>{if(!this.coreMouseService.areMouseEventsActive)return this.viewport.handleTouchStart(e),this.cancel(e)}),{passive:!0})),this.register((0,r.addDisposableDomListener)(t,"touchmove",(e=>{if(!this.coreMouseService.areMouseEventsActive)return this.viewport.handleTouchMove(e)?void 0:this.cancel(e)}),{passive:!1}))}refresh(e,t){this._renderService?.refreshRows(e,t)}updateCursorStyle(e){this._selectionService?.shouldColumnSelect(e)?this.element.classList.add("column-select"):this.element.classList.remove("column-select")}_showCursor(){this.coreService.isCursorInitialized||(this.coreService.isCursorInitialized=!0,this.refresh(this.buffer.y,this.buffer.y))}scrollLines(e,t,i=0){1===i?(super.scrollLines(e,t,i),this.refresh(0,this.rows-1)):this.viewport?.scrollLines(e)}paste(e){(0,s.paste)(e,this.textarea,this.coreService,this.optionsService)}attachCustomKeyEventHandler(e){this._customKeyEventHandler=e}attachCustomWheelEventHandler(e){this._customWheelEventHandler=e}registerLinkProvider(e){return this._linkProviderService.registerLinkProvider(e)}registerCharacterJoiner(e){if(!this._characterJoinerService)throw new Error("Terminal must be opened first");const t=this._characterJoinerService.register(e);return this.refresh(0,this.rows-1),t}deregisterCharacterJoiner(e){if(!this._characterJoinerService)throw new Error("Terminal must be opened first");this._characterJoinerService.deregister(e)&&this.refresh(0,this.rows-1)}get markers(){return this.buffer.markers}registerMarker(e){return this.buffer.addMarker(this.buffer.ybase+this.buffer.y+e)}registerDecoration(e){return this._decorationService.registerDecoration(e)}hasSelection(){return!!this._selectionService&&this._selectionService.hasSelection}select(e,t,i){this._selectionService.setSelection(e,t,i)}getSelection(){return this._selectionService?this._selectionService.selectionText:""}getSelectionPosition(){if(this._selectionService&&this._selectionService.hasSelection)return{start:{x:this._selectionService.selectionStart[0],y:this._selectionService.selectionStart[1]},end:{x:this._selectionService.selectionEnd[0],y:this._selectionService.selectionEnd[1]}}}clearSelection(){this._selectionService?.clearSelection()}selectAll(){this._selectionService?.selectAll()}selectLines(e,t){this._selectionService?.selectLines(e,t)}_keyDown(e){if(this._keyDownHandled=!1,this._keyDownSeen=!0,this._customKeyEventHandler&&!1===this._customKeyEventHandler(e))return!1;const t=this.browser.isMac&&this.options.macOptionIsMeta&&e.altKey;if(!t&&!this._compositionHelper.keydown(e))return this.options.scrollOnUserInput&&this.buffer.ybase!==this.buffer.ydisp&&this.scrollToBottom(),!1;t||"Dead"!==e.key&&"AltGraph"!==e.key||(this._unprocessedDeadKey=!0);const i=(0,R.evaluateKeyboardEvent)(e,this.coreService.decPrivateModes.applicationCursorKeys,this.browser.isMac,this.options.macOptionIsMeta);if(this.updateCursorStyle(e),3===i.type||2===i.type){const t=this.rows-1;return this.scrollLines(2===i.type?-t:t),this.cancel(e,!0)}return 1===i.type&&this.selectAll(),!!this._isThirdLevelShift(this.browser,e)||(i.cancel&&this.cancel(e,!0),!i.key||!!(e.key&&!e.ctrlKey&&!e.altKey&&!e.metaKey&&1===e.key.length&&e.key.charCodeAt(0)>=65&&e.key.charCodeAt(0)<=90)||(this._unprocessedDeadKey?(this._unprocessedDeadKey=!1,!0):(i.key!==D.C0.ETX&&i.key!==D.C0.CR||(this.textarea.value=""),this._onKey.fire({key:i.key,domEvent:e}),this._showCursor(),this.coreService.triggerDataEvent(i.key,!0),!this.optionsService.rawOptions.screenReaderMode||e.altKey||e.ctrlKey?this.cancel(e,!0):void(this._keyDownHandled=!0))))}_isThirdLevelShift(e,t){const i=e.isMac&&!this.options.macOptionIsMeta&&t.altKey&&!t.ctrlKey&&!t.metaKey||e.isWindows&&t.altKey&&t.ctrlKey&&!t.metaKey||e.isWindows&&t.getModifierState("AltGraph");return"keypress"===t.type?i:i&&(!t.keyCode||t.keyCode>47)}_keyUp(e){this._keyDownSeen=!1,this._customKeyEventHandler&&!1===this._customKeyEventHandler(e)||(function(e){return 16===e.keyCode||17===e.keyCode||18===e.keyCode}(e)||this.focus(),this.updateCursorStyle(e),this._keyPressHandled=!1)}_keyPress(e){let t;if(this._keyPressHandled=!1,this._keyDownHandled)return!1;if(this._customKeyEventHandler&&!1===this._customKeyEventHandler(e))return!1;if(this.cancel(e),e.charCode)t=e.charCode;else if(null===e.which||void 0===e.which)t=e.keyCode;else{if(0===e.which||0===e.charCode)return!1;t=e.which}return!(!t||(e.altKey||e.ctrlKey||e.metaKey)&&!this._isThirdLevelShift(this.browser,e)||(t=String.fromCharCode(t),this._onKey.fire({key:t,domEvent:e}),this._showCursor(),this.coreService.triggerDataEvent(t,!0),this._keyPressHandled=!0,this._unprocessedDeadKey=!1,0))}_inputEvent(e){if(e.data&&"insertText"===e.inputType&&(!e.composed||!this._keyDownSeen)&&!this.optionsService.rawOptions.screenReaderMode){if(this._keyPressHandled)return!1;this._unprocessedDeadKey=!1;const t=e.data;return this.coreService.triggerDataEvent(t,!0),this.cancel(e),!0}return!1}resize(e,t){e!==this.cols||t!==this.rows?super.resize(e,t):this._charSizeService&&!this._charSizeService.hasValidSize&&this._charSizeService.measure()}_afterResize(e,t){this._charSizeService?.measure(),this.viewport?.syncScrollArea(!0)}clear(){if(0!==this.buffer.ybase||0!==this.buffer.y){this.buffer.clearAllMarkers(),this.buffer.lines.set(0,this.buffer.lines.get(this.buffer.ybase+this.buffer.y)),this.buffer.lines.length=1,this.buffer.ydisp=0,this.buffer.ybase=0,this.buffer.y=0;for(let e=1;e<this.rows;e++)this.buffer.lines.push(this.buffer.getBlankLine(L.DEFAULT_ATTR_DATA));this._onScroll.fire({position:this.buffer.ydisp,source:0}),this.viewport?.reset(),this.refresh(0,this.rows-1)}}reset(){this.options.rows=this.rows,this.options.cols=this.cols;const e=this._customKeyEventHandler;this._setup(),super.reset(),this._selectionService?.reset(),this._decorationService.reset(),this.viewport?.reset(),this._customKeyEventHandler=e,this.refresh(0,this.rows-1)}clearTextureAtlas(){this._renderService?.clearTextureAtlas()}_reportFocus(){this.element?.classList.contains("focus")?this.coreService.triggerDataEvent(D.C0.ESC+"[I"):this.coreService.triggerDataEvent(D.C0.ESC+"[O")}_reportWindowsOptions(e){if(this._renderService)switch(e){case T.WindowsOptionsReportType.GET_WIN_SIZE_PIXELS:const e=this._renderService.dimensions.css.canvas.width.toFixed(0),t=this._renderService.dimensions.css.canvas.height.toFixed(0);this.coreService.triggerDataEvent(`${D.C0.ESC}[4;${t};${e}t`);break;case T.WindowsOptionsReportType.GET_CELL_SIZE_PIXELS:const i=this._renderService.dimensions.css.cell.width.toFixed(0),s=this._renderService.dimensions.css.cell.height.toFixed(0);this.coreService.triggerDataEvent(`${D.C0.ESC}[6;${s};${i}t`)}}cancel(e,t){if(this.options.cancelEvents||t)return e.preventDefault(),e.stopPropagation(),!1}}t.Terminal=P},9924:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.TimeBasedDebouncer=void 0,t.TimeBasedDebouncer=class{constructor(e,t=1e3){this._renderCallback=e,this._debounceThresholdMS=t,this._lastRefreshMs=0,this._additionalRefreshRequested=!1}dispose(){this._refreshTimeoutID&&clearTimeout(this._refreshTimeoutID)}refresh(e,t,i){this._rowCount=i,e=void 0!==e?e:0,t=void 0!==t?t:this._rowCount-1,this._rowStart=void 0!==this._rowStart?Math.min(this._rowStart,e):e,this._rowEnd=void 0!==this._rowEnd?Math.max(this._rowEnd,t):t;const s=Date.now();if(s-this._lastRefreshMs>=this._debounceThresholdMS)this._lastRefreshMs=s,this._innerRefresh();else if(!this._additionalRefreshRequested){const e=s-this._lastRefreshMs,t=this._debounceThresholdMS-e;this._additionalRefreshRequested=!0,this._refreshTimeoutID=window.setTimeout((()=>{this._lastRefreshMs=Date.now(),this._innerRefresh(),this._additionalRefreshRequested=!1,this._refreshTimeoutID=void 0}),t)}}_innerRefresh(){if(void 0===this._rowStart||void 0===this._rowEnd||void 0===this._rowCount)return;const e=Math.max(this._rowStart,0),t=Math.min(this._rowEnd,this._rowCount-1);this._rowStart=void 0,this._rowEnd=void 0,this._renderCallback(e,t)}}},1680:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.Viewport=void 0;const n=i(3656),o=i(4725),a=i(8460),h=i(844),c=i(2585);let l=t.Viewport=class extends h.Disposable{constructor(e,t,i,s,r,o,h,c){super(),this._viewportElement=e,this._scrollArea=t,this._bufferService=i,this._optionsService=s,this._charSizeService=r,this._renderService=o,this._coreBrowserService=h,this.scrollBarWidth=0,this._currentRowHeight=0,this._currentDeviceCellHeight=0,this._lastRecordedBufferLength=0,this._lastRecordedViewportHeight=0,this._lastRecordedBufferHeight=0,this._lastTouchY=0,this._lastScrollTop=0,this._wheelPartialScroll=0,this._refreshAnimationFrame=null,this._ignoreNextScrollEvent=!1,this._smoothScrollState={startTime:0,origin:-1,target:-1},this._onRequestScrollLines=this.register(new a.EventEmitter),this.onRequestScrollLines=this._onRequestScrollLines.event,this.scrollBarWidth=this._viewportElement.offsetWidth-this._scrollArea.offsetWidth||15,this.register((0,n.addDisposableDomListener)(this._viewportElement,"scroll",this._handleScroll.bind(this))),this._activeBuffer=this._bufferService.buffer,this.register(this._bufferService.buffers.onBufferActivate((e=>this._activeBuffer=e.activeBuffer))),this._renderDimensions=this._renderService.dimensions,this.register(this._renderService.onDimensionsChange((e=>this._renderDimensions=e))),this._handleThemeChange(c.colors),this.register(c.onChangeColors((e=>this._handleThemeChange(e)))),this.register(this._optionsService.onSpecificOptionChange("scrollback",(()=>this.syncScrollArea()))),setTimeout((()=>this.syncScrollArea()))}_handleThemeChange(e){this._viewportElement.style.backgroundColor=e.background.css}reset(){this._currentRowHeight=0,this._currentDeviceCellHeight=0,this._lastRecordedBufferLength=0,this._lastRecordedViewportHeight=0,this._lastRecordedBufferHeight=0,this._lastTouchY=0,this._lastScrollTop=0,this._coreBrowserService.window.requestAnimationFrame((()=>this.syncScrollArea()))}_refresh(e){if(e)return this._innerRefresh(),void(null!==this._refreshAnimationFrame&&this._coreBrowserService.window.cancelAnimationFrame(this._refreshAnimationFrame));null===this._refreshAnimationFrame&&(this._refreshAnimationFrame=this._coreBrowserService.window.requestAnimationFrame((()=>this._innerRefresh())))}_innerRefresh(){if(this._charSizeService.height>0){this._currentRowHeight=this._renderDimensions.device.cell.height/this._coreBrowserService.dpr,this._currentDeviceCellHeight=this._renderDimensions.device.cell.height,this._lastRecordedViewportHeight=this._viewportElement.offsetHeight;const e=Math.round(this._currentRowHeight*this._lastRecordedBufferLength)+(this._lastRecordedViewportHeight-this._renderDimensions.css.canvas.height);this._lastRecordedBufferHeight!==e&&(this._lastRecordedBufferHeight=e,this._scrollArea.style.height=this._lastRecordedBufferHeight+"px")}const e=this._bufferService.buffer.ydisp*this._currentRowHeight;this._viewportElement.scrollTop!==e&&(this._ignoreNextScrollEvent=!0,this._viewportElement.scrollTop=e),this._refreshAnimationFrame=null}syncScrollArea(e=!1){if(this._lastRecordedBufferLength!==this._bufferService.buffer.lines.length)return this._lastRecordedBufferLength=this._bufferService.buffer.lines.length,void this._refresh(e);this._lastRecordedViewportHeight===this._renderService.dimensions.css.canvas.height&&this._lastScrollTop===this._activeBuffer.ydisp*this._currentRowHeight&&this._renderDimensions.device.cell.height===this._currentDeviceCellHeight||this._refresh(e)}_handleScroll(e){if(this._lastScrollTop=this._viewportElement.scrollTop,!this._viewportElement.offsetParent)return;if(this._ignoreNextScrollEvent)return this._ignoreNextScrollEvent=!1,void this._onRequestScrollLines.fire({amount:0,suppressScrollEvent:!0});const t=Math.round(this._lastScrollTop/this._currentRowHeight)-this._bufferService.buffer.ydisp;this._onRequestScrollLines.fire({amount:t,suppressScrollEvent:!0})}_smoothScroll(){if(this._isDisposed||-1===this._smoothScrollState.origin||-1===this._smoothScrollState.target)return;const e=this._smoothScrollPercent();this._viewportElement.scrollTop=this._smoothScrollState.origin+Math.round(e*(this._smoothScrollState.target-this._smoothScrollState.origin)),e<1?this._coreBrowserService.window.requestAnimationFrame((()=>this._smoothScroll())):this._clearSmoothScrollState()}_smoothScrollPercent(){return this._optionsService.rawOptions.smoothScrollDuration&&this._smoothScrollState.startTime?Math.max(Math.min((Date.now()-this._smoothScrollState.startTime)/this._optionsService.rawOptions.smoothScrollDuration,1),0):1}_clearSmoothScrollState(){this._smoothScrollState.startTime=0,this._smoothScrollState.origin=-1,this._smoothScrollState.target=-1}_bubbleScroll(e,t){const i=this._viewportElement.scrollTop+this._lastRecordedViewportHeight;return!(t<0&&0!==this._viewportElement.scrollTop||t>0&&i<this._lastRecordedBufferHeight)||(e.cancelable&&e.preventDefault(),!1)}handleWheel(e){const t=this._getPixelsScrolled(e);return 0!==t&&(this._optionsService.rawOptions.smoothScrollDuration?(this._smoothScrollState.startTime=Date.now(),this._smoothScrollPercent()<1?(this._smoothScrollState.origin=this._viewportElement.scrollTop,-1===this._smoothScrollState.target?this._smoothScrollState.target=this._viewportElement.scrollTop+t:this._smoothScrollState.target+=t,this._smoothScrollState.target=Math.max(Math.min(this._smoothScrollState.target,this._viewportElement.scrollHeight),0),this._smoothScroll()):this._clearSmoothScrollState()):this._viewportElement.scrollTop+=t,this._bubbleScroll(e,t))}scrollLines(e){if(0!==e)if(this._optionsService.rawOptions.smoothScrollDuration){const t=e*this._currentRowHeight;this._smoothScrollState.startTime=Date.now(),this._smoothScrollPercent()<1?(this._smoothScrollState.origin=this._viewportElement.scrollTop,this._smoothScrollState.target=this._smoothScrollState.origin+t,this._smoothScrollState.target=Math.max(Math.min(this._smoothScrollState.target,this._viewportElement.scrollHeight),0),this._smoothScroll()):this._clearSmoothScrollState()}else this._onRequestScrollLines.fire({amount:e,suppressScrollEvent:!1})}_getPixelsScrolled(e){if(0===e.deltaY||e.shiftKey)return 0;let t=this._applyScrollModifier(e.deltaY,e);return e.deltaMode===WheelEvent.DOM_DELTA_LINE?t*=this._currentRowHeight:e.deltaMode===WheelEvent.DOM_DELTA_PAGE&&(t*=this._currentRowHeight*this._bufferService.rows),t}getBufferElements(e,t){let i,s="";const r=[],n=t??this._bufferService.buffer.lines.length,o=this._bufferService.buffer.lines;for(let t=e;t<n;t++){const e=o.get(t);if(!e)continue;const n=o.get(t+1)?.isWrapped;if(s+=e.translateToString(!n),!n||t===o.length-1){const e=document.createElement("div");e.textContent=s,r.push(e),s.length>0&&(i=e),s=""}}return{bufferElements:r,cursorElement:i}}getLinesScrolled(e){if(0===e.deltaY||e.shiftKey)return 0;let t=this._applyScrollModifier(e.deltaY,e);return e.deltaMode===WheelEvent.DOM_DELTA_PIXEL?(t/=this._currentRowHeight+0,this._wheelPartialScroll+=t,t=Math.floor(Math.abs(this._wheelPartialScroll))*(this._wheelPartialScroll>0?1:-1),this._wheelPartialScroll%=1):e.deltaMode===WheelEvent.DOM_DELTA_PAGE&&(t*=this._bufferService.rows),t}_applyScrollModifier(e,t){const i=this._optionsService.rawOptions.fastScrollModifier;return"alt"===i&&t.altKey||"ctrl"===i&&t.ctrlKey||"shift"===i&&t.shiftKey?e*this._optionsService.rawOptions.fastScrollSensitivity*this._optionsService.rawOptions.scrollSensitivity:e*this._optionsService.rawOptions.scrollSensitivity}handleTouchStart(e){this._lastTouchY=e.touches[0].pageY}handleTouchMove(e){const t=this._lastTouchY-e.touches[0].pageY;return this._lastTouchY=e.touches[0].pageY,0!==t&&(this._viewportElement.scrollTop+=t,this._bubbleScroll(e,t))}};t.Viewport=l=s([r(2,c.IBufferService),r(3,c.IOptionsService),r(4,o.ICharSizeService),r(5,o.IRenderService),r(6,o.ICoreBrowserService),r(7,o.IThemeService)],l)},3107:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.BufferDecorationRenderer=void 0;const n=i(4725),o=i(844),a=i(2585);let h=t.BufferDecorationRenderer=class extends o.Disposable{constructor(e,t,i,s,r){super(),this._screenElement=e,this._bufferService=t,this._coreBrowserService=i,this._decorationService=s,this._renderService=r,this._decorationElements=new Map,this._altBufferIsActive=!1,this._dimensionsChanged=!1,this._container=document.createElement("div"),this._container.classList.add("xterm-decoration-container"),this._screenElement.appendChild(this._container),this.register(this._renderService.onRenderedViewportChange((()=>this._doRefreshDecorations()))),this.register(this._renderService.onDimensionsChange((()=>{this._dimensionsChanged=!0,this._queueRefresh()}))),this.register(this._coreBrowserService.onDprChange((()=>this._queueRefresh()))),this.register(this._bufferService.buffers.onBufferActivate((()=>{this._altBufferIsActive=this._bufferService.buffer===this._bufferService.buffers.alt}))),this.register(this._decorationService.onDecorationRegistered((()=>this._queueRefresh()))),this.register(this._decorationService.onDecorationRemoved((e=>this._removeDecoration(e)))),this.register((0,o.toDisposable)((()=>{this._container.remove(),this._decorationElements.clear()})))}_queueRefresh(){void 0===this._animationFrame&&(this._animationFrame=this._renderService.addRefreshCallback((()=>{this._doRefreshDecorations(),this._animationFrame=void 0})))}_doRefreshDecorations(){for(const e of this._decorationService.decorations)this._renderDecoration(e);this._dimensionsChanged=!1}_renderDecoration(e){this._refreshStyle(e),this._dimensionsChanged&&this._refreshXPosition(e)}_createElement(e){const t=this._coreBrowserService.mainDocument.createElement("div");t.classList.add("xterm-decoration"),t.classList.toggle("xterm-decoration-top-layer","top"===e?.options?.layer),t.style.width=`${Math.round((e.options.width||1)*this._renderService.dimensions.css.cell.width)}px`,t.style.height=(e.options.height||1)*this._renderService.dimensions.css.cell.height+"px",t.style.top=(e.marker.line-this._bufferService.buffers.active.ydisp)*this._renderService.dimensions.css.cell.height+"px",t.style.lineHeight=`${this._renderService.dimensions.css.cell.height}px`;const i=e.options.x??0;return i&&i>this._bufferService.cols&&(t.style.display="none"),this._refreshXPosition(e,t),t}_refreshStyle(e){const t=e.marker.line-this._bufferService.buffers.active.ydisp;if(t<0||t>=this._bufferService.rows)e.element&&(e.element.style.display="none",e.onRenderEmitter.fire(e.element));else{let i=this._decorationElements.get(e);i||(i=this._createElement(e),e.element=i,this._decorationElements.set(e,i),this._container.appendChild(i),e.onDispose((()=>{this._decorationElements.delete(e),i.remove()}))),i.style.top=t*this._renderService.dimensions.css.cell.height+"px",i.style.display=this._altBufferIsActive?"none":"block",e.onRenderEmitter.fire(i)}}_refreshXPosition(e,t=e.element){if(!t)return;const i=e.options.x??0;"right"===(e.options.anchor||"left")?t.style.right=i?i*this._renderService.dimensions.css.cell.width+"px":"":t.style.left=i?i*this._renderService.dimensions.css.cell.width+"px":""}_removeDecoration(e){this._decorationElements.get(e)?.remove(),this._decorationElements.delete(e),e.dispose()}};t.BufferDecorationRenderer=h=s([r(1,a.IBufferService),r(2,n.ICoreBrowserService),r(3,a.IDecorationService),r(4,n.IRenderService)],h)},5871:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.ColorZoneStore=void 0,t.ColorZoneStore=class{constructor(){this._zones=[],this._zonePool=[],this._zonePoolIndex=0,this._linePadding={full:0,left:0,center:0,right:0}}get zones(){return this._zonePool.length=Math.min(this._zonePool.length,this._zones.length),this._zones}clear(){this._zones.length=0,this._zonePoolIndex=0}addDecoration(e){if(e.options.overviewRulerOptions){for(const t of this._zones)if(t.color===e.options.overviewRulerOptions.color&&t.position===e.options.overviewRulerOptions.position){if(this._lineIntersectsZone(t,e.marker.line))return;if(this._lineAdjacentToZone(t,e.marker.line,e.options.overviewRulerOptions.position))return void this._addLineToZone(t,e.marker.line)}if(this._zonePoolIndex<this._zonePool.length)return this._zonePool[this._zonePoolIndex].color=e.options.overviewRulerOptions.color,this._zonePool[this._zonePoolIndex].position=e.options.overviewRulerOptions.position,this._zonePool[this._zonePoolIndex].startBufferLine=e.marker.line,this._zonePool[this._zonePoolIndex].endBufferLine=e.marker.line,void this._zones.push(this._zonePool[this._zonePoolIndex++]);this._zones.push({color:e.options.overviewRulerOptions.color,position:e.options.overviewRulerOptions.position,startBufferLine:e.marker.line,endBufferLine:e.marker.line}),this._zonePool.push(this._zones[this._zones.length-1]),this._zonePoolIndex++}}setPadding(e){this._linePadding=e}_lineIntersectsZone(e,t){return t>=e.startBufferLine&&t<=e.endBufferLine}_lineAdjacentToZone(e,t,i){return t>=e.startBufferLine-this._linePadding[i||"full"]&&t<=e.endBufferLine+this._linePadding[i||"full"]}_addLineToZone(e,t){e.startBufferLine=Math.min(e.startBufferLine,t),e.endBufferLine=Math.max(e.endBufferLine,t)}}},5744:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.OverviewRulerRenderer=void 0;const n=i(5871),o=i(4725),a=i(844),h=i(2585),c={full:0,left:0,center:0,right:0},l={full:0,left:0,center:0,right:0},d={full:0,left:0,center:0,right:0};let _=t.OverviewRulerRenderer=class extends a.Disposable{get _width(){return this._optionsService.options.overviewRulerWidth||0}constructor(e,t,i,s,r,o,h){super(),this._viewportElement=e,this._screenElement=t,this._bufferService=i,this._decorationService=s,this._renderService=r,this._optionsService=o,this._coreBrowserService=h,this._colorZoneStore=new n.ColorZoneStore,this._shouldUpdateDimensions=!0,this._shouldUpdateAnchor=!0,this._lastKnownBufferLength=0,this._canvas=this._coreBrowserService.mainDocument.createElement("canvas"),this._canvas.classList.add("xterm-decoration-overview-ruler"),this._refreshCanvasDimensions(),this._viewportElement.parentElement?.insertBefore(this._canvas,this._viewportElement);const c=this._canvas.getContext("2d");if(!c)throw new Error("Ctx cannot be null");this._ctx=c,this._registerDecorationListeners(),this._registerBufferChangeListeners(),this._registerDimensionChangeListeners(),this.register((0,a.toDisposable)((()=>{this._canvas?.remove()})))}_registerDecorationListeners(){this.register(this._decorationService.onDecorationRegistered((()=>this._queueRefresh(void 0,!0)))),this.register(this._decorationService.onDecorationRemoved((()=>this._queueRefresh(void 0,!0))))}_registerBufferChangeListeners(){this.register(this._renderService.onRenderedViewportChange((()=>this._queueRefresh()))),this.register(this._bufferService.buffers.onBufferActivate((()=>{this._canvas.style.display=this._bufferService.buffer===this._bufferService.buffers.alt?"none":"block"}))),this.register(this._bufferService.onScroll((()=>{this._lastKnownBufferLength!==this._bufferService.buffers.normal.lines.length&&(this._refreshDrawHeightConstants(),this._refreshColorZonePadding())})))}_registerDimensionChangeListeners(){this.register(this._renderService.onRender((()=>{this._containerHeight&&this._containerHeight===this._screenElement.clientHeight||(this._queueRefresh(!0),this._containerHeight=this._screenElement.clientHeight)}))),this.register(this._optionsService.onSpecificOptionChange("overviewRulerWidth",(()=>this._queueRefresh(!0)))),this.register(this._coreBrowserService.onDprChange((()=>this._queueRefresh(!0)))),this._queueRefresh(!0)}_refreshDrawConstants(){const e=Math.floor(this._canvas.width/3),t=Math.ceil(this._canvas.width/3);l.full=this._canvas.width,l.left=e,l.center=t,l.right=e,this._refreshDrawHeightConstants(),d.full=0,d.left=0,d.center=l.left,d.right=l.left+l.center}_refreshDrawHeightConstants(){c.full=Math.round(2*this._coreBrowserService.dpr);const e=this._canvas.height/this._bufferService.buffer.lines.length,t=Math.round(Math.max(Math.min(e,12),6)*this._coreBrowserService.dpr);c.left=t,c.center=t,c.right=t}_refreshColorZonePadding(){this._colorZoneStore.setPadding({full:Math.floor(this._bufferService.buffers.active.lines.length/(this._canvas.height-1)*c.full),left:Math.floor(this._bufferService.buffers.active.lines.length/(this._canvas.height-1)*c.left),center:Math.floor(this._bufferService.buffers.active.lines.length/(this._canvas.height-1)*c.center),right:Math.floor(this._bufferService.buffers.active.lines.length/(this._canvas.height-1)*c.right)}),this._lastKnownBufferLength=this._bufferService.buffers.normal.lines.length}_refreshCanvasDimensions(){this._canvas.style.width=`${this._width}px`,this._canvas.width=Math.round(this._width*this._coreBrowserService.dpr),this._canvas.style.height=`${this._screenElement.clientHeight}px`,this._canvas.height=Math.round(this._screenElement.clientHeight*this._coreBrowserService.dpr),this._refreshDrawConstants(),this._refreshColorZonePadding()}_refreshDecorations(){this._shouldUpdateDimensions&&this._refreshCanvasDimensions(),this._ctx.clearRect(0,0,this._canvas.width,this._canvas.height),this._colorZoneStore.clear();for(const e of this._decorationService.decorations)this._colorZoneStore.addDecoration(e);this._ctx.lineWidth=1;const e=this._colorZoneStore.zones;for(const t of e)"full"!==t.position&&this._renderColorZone(t);for(const t of e)"full"===t.position&&this._renderColorZone(t);this._shouldUpdateDimensions=!1,this._shouldUpdateAnchor=!1}_renderColorZone(e){this._ctx.fillStyle=e.color,this._ctx.fillRect(d[e.position||"full"],Math.round((this._canvas.height-1)*(e.startBufferLine/this._bufferService.buffers.active.lines.length)-c[e.position||"full"]/2),l[e.position||"full"],Math.round((this._canvas.height-1)*((e.endBufferLine-e.startBufferLine)/this._bufferService.buffers.active.lines.length)+c[e.position||"full"]))}_queueRefresh(e,t){this._shouldUpdateDimensions=e||this._shouldUpdateDimensions,this._shouldUpdateAnchor=t||this._shouldUpdateAnchor,void 0===this._animationFrame&&(this._animationFrame=this._coreBrowserService.window.requestAnimationFrame((()=>{this._refreshDecorations(),this._animationFrame=void 0})))}};t.OverviewRulerRenderer=_=s([r(2,h.IBufferService),r(3,h.IDecorationService),r(4,o.IRenderService),r(5,h.IOptionsService),r(6,o.ICoreBrowserService)],_)},2950:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.CompositionHelper=void 0;const n=i(4725),o=i(2585),a=i(2584);let h=t.CompositionHelper=class{get isComposing(){return this._isComposing}constructor(e,t,i,s,r,n){this._textarea=e,this._compositionView=t,this._bufferService=i,this._optionsService=s,this._coreService=r,this._renderService=n,this._isComposing=!1,this._isSendingComposition=!1,this._compositionPosition={start:0,end:0},this._dataAlreadySent=""}compositionstart(){this._isComposing=!0,this._compositionPosition.start=this._textarea.value.length,this._compositionView.textContent="",this._dataAlreadySent="",this._compositionView.classList.add("active")}compositionupdate(e){this._compositionView.textContent=e.data,this.updateCompositionElements(),setTimeout((()=>{this._compositionPosition.end=this._textarea.value.length}),0)}compositionend(){this._finalizeComposition(!0)}keydown(e){if(this._isComposing||this._isSendingComposition){if(229===e.keyCode)return!1;if(16===e.keyCode||17===e.keyCode||18===e.keyCode)return!1;this._finalizeComposition(!1)}return 229!==e.keyCode||(this._handleAnyTextareaChanges(),!1)}_finalizeComposition(e){if(this._compositionView.classList.remove("active"),this._isComposing=!1,e){const e={start:this._compositionPosition.start,end:this._compositionPosition.end};this._isSendingComposition=!0,setTimeout((()=>{if(this._isSendingComposition){let t;this._isSendingComposition=!1,e.start+=this._dataAlreadySent.length,t=this._isComposing?this._textarea.value.substring(e.start,e.end):this._textarea.value.substring(e.start),t.length>0&&this._coreService.triggerDataEvent(t,!0)}}),0)}else{this._isSendingComposition=!1;const e=this._textarea.value.substring(this._compositionPosition.start,this._compositionPosition.end);this._coreService.triggerDataEvent(e,!0)}}_handleAnyTextareaChanges(){const e=this._textarea.value;setTimeout((()=>{if(!this._isComposing){const t=this._textarea.value,i=t.replace(e,"");this._dataAlreadySent=i,t.length>e.length?this._coreService.triggerDataEvent(i,!0):t.length<e.length?this._coreService.triggerDataEvent(`${a.C0.DEL}`,!0):t.length===e.length&&t!==e&&this._coreService.triggerDataEvent(t,!0)}}),0)}updateCompositionElements(e){if(this._isComposing){if(this._bufferService.buffer.isCursorInViewport){const e=Math.min(this._bufferService.buffer.x,this._bufferService.cols-1),t=this._renderService.dimensions.css.cell.height,i=this._bufferService.buffer.y*this._renderService.dimensions.css.cell.height,s=e*this._renderService.dimensions.css.cell.width;this._compositionView.style.left=s+"px",this._compositionView.style.top=i+"px",this._compositionView.style.height=t+"px",this._compositionView.style.lineHeight=t+"px",this._compositionView.style.fontFamily=this._optionsService.rawOptions.fontFamily,this._compositionView.style.fontSize=this._optionsService.rawOptions.fontSize+"px";const r=this._compositionView.getBoundingClientRect();this._textarea.style.left=s+"px",this._textarea.style.top=i+"px",this._textarea.style.width=Math.max(r.width,1)+"px",this._textarea.style.height=Math.max(r.height,1)+"px",this._textarea.style.lineHeight=r.height+"px"}e||setTimeout((()=>this.updateCompositionElements(!0)),0)}}};t.CompositionHelper=h=s([r(2,o.IBufferService),r(3,o.IOptionsService),r(4,o.ICoreService),r(5,n.IRenderService)],h)},9806:(e,t)=>{function i(e,t,i){const s=i.getBoundingClientRect(),r=e.getComputedStyle(i),n=parseInt(r.getPropertyValue("padding-left")),o=parseInt(r.getPropertyValue("padding-top"));return[t.clientX-s.left-n,t.clientY-s.top-o]}Object.defineProperty(t,"__esModule",{value:!0}),t.getCoords=t.getCoordsRelativeToElement=void 0,t.getCoordsRelativeToElement=i,t.getCoords=function(e,t,s,r,n,o,a,h,c){if(!o)return;const l=i(e,t,s);return l?(l[0]=Math.ceil((l[0]+(c?a/2:0))/a),l[1]=Math.ceil(l[1]/h),l[0]=Math.min(Math.max(l[0],1),r+(c?1:0)),l[1]=Math.min(Math.max(l[1],1),n),l):void 0}},9504:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.moveToCellSequence=void 0;const s=i(2584);function r(e,t,i,s){const r=e-n(e,i),a=t-n(t,i),l=Math.abs(r-a)-function(e,t,i){let s=0;const r=e-n(e,i),a=t-n(t,i);for(let n=0;n<Math.abs(r-a);n++){const a="A"===o(e,t)?-1:1,h=i.buffer.lines.get(r+a*n);h?.isWrapped&&s++}return s}(e,t,i);return c(l,h(o(e,t),s))}function n(e,t){let i=0,s=t.buffer.lines.get(e),r=s?.isWrapped;for(;r&&e>=0&&e<t.rows;)i++,s=t.buffer.lines.get(--e),r=s?.isWrapped;return i}function o(e,t){return e>t?"A":"B"}function a(e,t,i,s,r,n){let o=e,a=t,h="";for(;o!==i||a!==s;)o+=r?1:-1,r&&o>n.cols-1?(h+=n.buffer.translateBufferLineToString(a,!1,e,o),o=0,e=0,a++):!r&&o<0&&(h+=n.buffer.translateBufferLineToString(a,!1,0,e+1),o=n.cols-1,e=o,a--);return h+n.buffer.translateBufferLineToString(a,!1,e,o)}function h(e,t){const i=t?"O":"[";return s.C0.ESC+i+e}function c(e,t){e=Math.floor(e);let i="";for(let s=0;s<e;s++)i+=t;return i}t.moveToCellSequence=function(e,t,i,s){const o=i.buffer.x,l=i.buffer.y;if(!i.buffer.hasScrollback)return function(e,t,i,s,o,l){return 0===r(t,s,o,l).length?"":c(a(e,t,e,t-n(t,o),!1,o).length,h("D",l))}(o,l,0,t,i,s)+r(l,t,i,s)+function(e,t,i,s,o,l){let d;d=r(t,s,o,l).length>0?s-n(s,o):t;const _=s,u=function(e,t,i,s,o,a){let h;return h=r(i,s,o,a).length>0?s-n(s,o):t,e<i&&h<=s||e>=i&&h<s?"C":"D"}(e,t,i,s,o,l);return c(a(e,d,i,_,"C"===u,o).length,h(u,l))}(o,l,e,t,i,s);let d;if(l===t)return d=o>e?"D":"C",c(Math.abs(o-e),h(d,s));d=l>t?"D":"C";const _=Math.abs(l-t);return c(function(e,t){return t.cols-e}(l>t?e:o,i)+(_-1)*i.cols+1+((l>t?o:e)-1),h(d,s))}},1296:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.DomRenderer=void 0;const n=i(3787),o=i(2550),a=i(2223),h=i(6171),c=i(6052),l=i(4725),d=i(8055),_=i(8460),u=i(844),f=i(2585),v="xterm-dom-renderer-owner-",p="xterm-rows",g="xterm-fg-",m="xterm-bg-",S="xterm-focus",C="xterm-selection";let b=1,w=t.DomRenderer=class extends u.Disposable{constructor(e,t,i,s,r,a,l,d,f,g,m,S,w){super(),this._terminal=e,this._document=t,this._element=i,this._screenElement=s,this._viewportElement=r,this._helperContainer=a,this._linkifier2=l,this._charSizeService=f,this._optionsService=g,this._bufferService=m,this._coreBrowserService=S,this._themeService=w,this._terminalClass=b++,this._rowElements=[],this._selectionRenderModel=(0,c.createSelectionRenderModel)(),this.onRequestRedraw=this.register(new _.EventEmitter).event,this._rowContainer=this._document.createElement("div"),this._rowContainer.classList.add(p),this._rowContainer.style.lineHeight="normal",this._rowContainer.setAttribute("aria-hidden","true"),this._refreshRowElements(this._bufferService.cols,this._bufferService.rows),this._selectionContainer=this._document.createElement("div"),this._selectionContainer.classList.add(C),this._selectionContainer.setAttribute("aria-hidden","true"),this.dimensions=(0,h.createRenderDimensions)(),this._updateDimensions(),this.register(this._optionsService.onOptionChange((()=>this._handleOptionsChanged()))),this.register(this._themeService.onChangeColors((e=>this._injectCss(e)))),this._injectCss(this._themeService.colors),this._rowFactory=d.createInstance(n.DomRendererRowFactory,document),this._element.classList.add(v+this._terminalClass),this._screenElement.appendChild(this._rowContainer),this._screenElement.appendChild(this._selectionContainer),this.register(this._linkifier2.onShowLinkUnderline((e=>this._handleLinkHover(e)))),this.register(this._linkifier2.onHideLinkUnderline((e=>this._handleLinkLeave(e)))),this.register((0,u.toDisposable)((()=>{this._element.classList.remove(v+this._terminalClass),this._rowContainer.remove(),this._selectionContainer.remove(),this._widthCache.dispose(),this._themeStyleElement.remove(),this._dimensionsStyleElement.remove()}))),this._widthCache=new o.WidthCache(this._document,this._helperContainer),this._widthCache.setFont(this._optionsService.rawOptions.fontFamily,this._optionsService.rawOptions.fontSize,this._optionsService.rawOptions.fontWeight,this._optionsService.rawOptions.fontWeightBold),this._setDefaultSpacing()}_updateDimensions(){const e=this._coreBrowserService.dpr;this.dimensions.device.char.width=this._charSizeService.width*e,this.dimensions.device.char.height=Math.ceil(this._charSizeService.height*e),this.dimensions.device.cell.width=this.dimensions.device.char.width+Math.round(this._optionsService.rawOptions.letterSpacing),this.dimensions.device.cell.height=Math.floor(this.dimensions.device.char.height*this._optionsService.rawOptions.lineHeight),this.dimensions.device.char.left=0,this.dimensions.device.char.top=0,this.dimensions.device.canvas.width=this.dimensions.device.cell.width*this._bufferService.cols,this.dimensions.device.canvas.height=this.dimensions.device.cell.height*this._bufferService.rows,this.dimensions.css.canvas.width=Math.round(this.dimensions.device.canvas.width/e),this.dimensions.css.canvas.height=Math.round(this.dimensions.device.canvas.height/e),this.dimensions.css.cell.width=this.dimensions.css.canvas.width/this._bufferService.cols,this.dimensions.css.cell.height=this.dimensions.css.canvas.height/this._bufferService.rows;for(const e of this._rowElements)e.style.width=`${this.dimensions.css.canvas.width}px`,e.style.height=`${this.dimensions.css.cell.height}px`,e.style.lineHeight=`${this.dimensions.css.cell.height}px`,e.style.overflow="hidden";this._dimensionsStyleElement||(this._dimensionsStyleElement=this._document.createElement("style"),this._screenElement.appendChild(this._dimensionsStyleElement));const t=`${this._terminalSelector} .${p} span { display: inline-block; height: 100%; vertical-align: top;}`;this._dimensionsStyleElement.textContent=t,this._selectionContainer.style.height=this._viewportElement.style.height,this._screenElement.style.width=`${this.dimensions.css.canvas.width}px`,this._screenElement.style.height=`${this.dimensions.css.canvas.height}px`}_injectCss(e){this._themeStyleElement||(this._themeStyleElement=this._document.createElement("style"),this._screenElement.appendChild(this._themeStyleElement));let t=`${this._terminalSelector} .${p} { color: ${e.foreground.css}; font-family: ${this._optionsService.rawOptions.fontFamily}; font-size: ${this._optionsService.rawOptions.fontSize}px; font-kerning: none; white-space: pre}`;t+=`${this._terminalSelector} .${p} .xterm-dim { color: ${d.color.multiplyOpacity(e.foreground,.5).css};}`,t+=`${this._terminalSelector} span:not(.xterm-bold) { font-weight: ${this._optionsService.rawOptions.fontWeight};}${this._terminalSelector} span.xterm-bold { font-weight: ${this._optionsService.rawOptions.fontWeightBold};}${this._terminalSelector} span.xterm-italic { font-style: italic;}`;const i=`blink_underline_${this._terminalClass}`,s=`blink_bar_${this._terminalClass}`,r=`blink_block_${this._terminalClass}`;t+=`@keyframes ${i} { 50% {  border-bottom-style: hidden; }}`,t+=`@keyframes ${s} { 50% {  box-shadow: none; }}`,t+=`@keyframes ${r} { 0% {  background-color: ${e.cursor.css};  color: ${e.cursorAccent.css}; } 50% {  background-color: inherit;  color: ${e.cursor.css}; }}`,t+=`${this._terminalSelector} .${p}.${S} .xterm-cursor.xterm-cursor-blink.xterm-cursor-underline { animation: ${i} 1s step-end infinite;}${this._terminalSelector} .${p}.${S} .xterm-cursor.xterm-cursor-blink.xterm-cursor-bar { animation: ${s} 1s step-end infinite;}${this._terminalSelector} .${p}.${S} .xterm-cursor.xterm-cursor-blink.xterm-cursor-block { animation: ${r} 1s step-end infinite;}${this._terminalSelector} .${p} .xterm-cursor.xterm-cursor-block { background-color: ${e.cursor.css}; color: ${e.cursorAccent.css};}${this._terminalSelector} .${p} .xterm-cursor.xterm-cursor-block:not(.xterm-cursor-blink) { background-color: ${e.cursor.css} !important; color: ${e.cursorAccent.css} !important;}${this._terminalSelector} .${p} .xterm-cursor.xterm-cursor-outline { outline: 1px solid ${e.cursor.css}; outline-offset: -1px;}${this._terminalSelector} .${p} .xterm-cursor.xterm-cursor-bar { box-shadow: ${this._optionsService.rawOptions.cursorWidth}px 0 0 ${e.cursor.css} inset;}${this._terminalSelector} .${p} .xterm-cursor.xterm-cursor-underline { border-bottom: 1px ${e.cursor.css}; border-bottom-style: solid; height: calc(100% - 1px);}`,t+=`${this._terminalSelector} .${C} { position: absolute; top: 0; left: 0; z-index: 1; pointer-events: none;}${this._terminalSelector}.focus .${C} div { position: absolute; background-color: ${e.selectionBackgroundOpaque.css};}${this._terminalSelector} .${C} div { position: absolute; background-color: ${e.selectionInactiveBackgroundOpaque.css};}`;for(const[i,s]of e.ansi.entries())t+=`${this._terminalSelector} .${g}${i} { color: ${s.css}; }${this._terminalSelector} .${g}${i}.xterm-dim { color: ${d.color.multiplyOpacity(s,.5).css}; }${this._terminalSelector} .${m}${i} { background-color: ${s.css}; }`;t+=`${this._terminalSelector} .${g}${a.INVERTED_DEFAULT_COLOR} { color: ${d.color.opaque(e.background).css}; }${this._terminalSelector} .${g}${a.INVERTED_DEFAULT_COLOR}.xterm-dim { color: ${d.color.multiplyOpacity(d.color.opaque(e.background),.5).css}; }${this._terminalSelector} .${m}${a.INVERTED_DEFAULT_COLOR} { background-color: ${e.foreground.css}; }`,this._themeStyleElement.textContent=t}_setDefaultSpacing(){const e=this.dimensions.css.cell.width-this._widthCache.get("W",!1,!1);this._rowContainer.style.letterSpacing=`${e}px`,this._rowFactory.defaultSpacing=e}handleDevicePixelRatioChange(){this._updateDimensions(),this._widthCache.clear(),this._setDefaultSpacing()}_refreshRowElements(e,t){for(let e=this._rowElements.length;e<=t;e++){const e=this._document.createElement("div");this._rowContainer.appendChild(e),this._rowElements.push(e)}for(;this._rowElements.length>t;)this._rowContainer.removeChild(this._rowElements.pop())}handleResize(e,t){this._refreshRowElements(e,t),this._updateDimensions(),this.handleSelectionChanged(this._selectionRenderModel.selectionStart,this._selectionRenderModel.selectionEnd,this._selectionRenderModel.columnSelectMode)}handleCharSizeChanged(){this._updateDimensions(),this._widthCache.clear(),this._setDefaultSpacing()}handleBlur(){this._rowContainer.classList.remove(S),this.renderRows(0,this._bufferService.rows-1)}handleFocus(){this._rowContainer.classList.add(S),this.renderRows(this._bufferService.buffer.y,this._bufferService.buffer.y)}handleSelectionChanged(e,t,i){if(this._selectionContainer.replaceChildren(),this._rowFactory.handleSelectionChanged(e,t,i),this.renderRows(0,this._bufferService.rows-1),!e||!t)return;this._selectionRenderModel.update(this._terminal,e,t,i);const s=this._selectionRenderModel.viewportStartRow,r=this._selectionRenderModel.viewportEndRow,n=this._selectionRenderModel.viewportCappedStartRow,o=this._selectionRenderModel.viewportCappedEndRow;if(n>=this._bufferService.rows||o<0)return;const a=this._document.createDocumentFragment();if(i){const i=e[0]>t[0];a.appendChild(this._createSelectionElement(n,i?t[0]:e[0],i?e[0]:t[0],o-n+1))}else{const i=s===n?e[0]:0,h=n===r?t[0]:this._bufferService.cols;a.appendChild(this._createSelectionElement(n,i,h));const c=o-n-1;if(a.appendChild(this._createSelectionElement(n+1,0,this._bufferService.cols,c)),n!==o){const e=r===o?t[0]:this._bufferService.cols;a.appendChild(this._createSelectionElement(o,0,e))}}this._selectionContainer.appendChild(a)}_createSelectionElement(e,t,i,s=1){const r=this._document.createElement("div"),n=t*this.dimensions.css.cell.width;let o=this.dimensions.css.cell.width*(i-t);return n+o>this.dimensions.css.canvas.width&&(o=this.dimensions.css.canvas.width-n),r.style.height=s*this.dimensions.css.cell.height+"px",r.style.top=e*this.dimensions.css.cell.height+"px",r.style.left=`${n}px`,r.style.width=`${o}px`,r}handleCursorMove(){}_handleOptionsChanged(){this._updateDimensions(),this._injectCss(this._themeService.colors),this._widthCache.setFont(this._optionsService.rawOptions.fontFamily,this._optionsService.rawOptions.fontSize,this._optionsService.rawOptions.fontWeight,this._optionsService.rawOptions.fontWeightBold),this._setDefaultSpacing()}clear(){for(const e of this._rowElements)e.replaceChildren()}renderRows(e,t){const i=this._bufferService.buffer,s=i.ybase+i.y,r=Math.min(i.x,this._bufferService.cols-1),n=this._optionsService.rawOptions.cursorBlink,o=this._optionsService.rawOptions.cursorStyle,a=this._optionsService.rawOptions.cursorInactiveStyle;for(let h=e;h<=t;h++){const e=h+i.ydisp,t=this._rowElements[h],c=i.lines.get(e);if(!t||!c)break;t.replaceChildren(...this._rowFactory.createRow(c,e,e===s,o,a,r,n,this.dimensions.css.cell.width,this._widthCache,-1,-1))}}get _terminalSelector(){return`.${v}${this._terminalClass}`}_handleLinkHover(e){this._setCellUnderline(e.x1,e.x2,e.y1,e.y2,e.cols,!0)}_handleLinkLeave(e){this._setCellUnderline(e.x1,e.x2,e.y1,e.y2,e.cols,!1)}_setCellUnderline(e,t,i,s,r,n){i<0&&(e=0),s<0&&(t=0);const o=this._bufferService.rows-1;i=Math.max(Math.min(i,o),0),s=Math.max(Math.min(s,o),0),r=Math.min(r,this._bufferService.cols);const a=this._bufferService.buffer,h=a.ybase+a.y,c=Math.min(a.x,r-1),l=this._optionsService.rawOptions.cursorBlink,d=this._optionsService.rawOptions.cursorStyle,_=this._optionsService.rawOptions.cursorInactiveStyle;for(let o=i;o<=s;++o){const u=o+a.ydisp,f=this._rowElements[o],v=a.lines.get(u);if(!f||!v)break;f.replaceChildren(...this._rowFactory.createRow(v,u,u===h,d,_,c,l,this.dimensions.css.cell.width,this._widthCache,n?o===i?e:0:-1,n?(o===s?t:r)-1:-1))}}};t.DomRenderer=w=s([r(7,f.IInstantiationService),r(8,l.ICharSizeService),r(9,f.IOptionsService),r(10,f.IBufferService),r(11,l.ICoreBrowserService),r(12,l.IThemeService)],w)},3787:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.DomRendererRowFactory=void 0;const n=i(2223),o=i(643),a=i(511),h=i(2585),c=i(8055),l=i(4725),d=i(4269),_=i(6171),u=i(3734);let f=t.DomRendererRowFactory=class{constructor(e,t,i,s,r,n,o){this._document=e,this._characterJoinerService=t,this._optionsService=i,this._coreBrowserService=s,this._coreService=r,this._decorationService=n,this._themeService=o,this._workCell=new a.CellData,this._columnSelectMode=!1,this.defaultSpacing=0}handleSelectionChanged(e,t,i){this._selectionStart=e,this._selectionEnd=t,this._columnSelectMode=i}createRow(e,t,i,s,r,a,h,l,_,f,p){const g=[],m=this._characterJoinerService.getJoinedCharacters(t),S=this._themeService.colors;let C,b=e.getNoBgTrimmedLength();i&&b<a+1&&(b=a+1);let w=0,y="",E=0,k=0,L=0,D=!1,R=0,x=!1,A=0;const B=[],T=-1!==f&&-1!==p;for(let M=0;M<b;M++){e.loadCell(M,this._workCell);let b=this._workCell.getWidth();if(0===b)continue;let O=!1,P=M,I=this._workCell;if(m.length>0&&M===m[0][0]){O=!0;const t=m.shift();I=new d.JoinedCellData(this._workCell,e.translateToString(!0,t[0],t[1]),t[1]-t[0]),P=t[1]-1,b=I.getWidth()}const H=this._isCellInSelection(M,t),F=i&&M===a,W=T&&M>=f&&M<=p;let U=!1;this._decorationService.forEachDecorationAtCell(M,t,void 0,(e=>{U=!0}));let N=I.getChars()||o.WHITESPACE_CELL_CHAR;if(" "===N&&(I.isUnderline()||I.isOverline())&&(N=" "),A=b*l-_.get(N,I.isBold(),I.isItalic()),C){if(w&&(H&&x||!H&&!x&&I.bg===E)&&(H&&x&&S.selectionForeground||I.fg===k)&&I.extended.ext===L&&W===D&&A===R&&!F&&!O&&!U){I.isInvisible()?y+=o.WHITESPACE_CELL_CHAR:y+=N,w++;continue}w&&(C.textContent=y),C=this._document.createElement("span"),w=0,y=""}else C=this._document.createElement("span");if(E=I.bg,k=I.fg,L=I.extended.ext,D=W,R=A,x=H,O&&a>=M&&a<=P&&(a=M),!this._coreService.isCursorHidden&&F&&this._coreService.isCursorInitialized)if(B.push("xterm-cursor"),this._coreBrowserService.isFocused)h&&B.push("xterm-cursor-blink"),B.push("bar"===s?"xterm-cursor-bar":"underline"===s?"xterm-cursor-underline":"xterm-cursor-block");else if(r)switch(r){case"outline":B.push("xterm-cursor-outline");break;case"block":B.push("xterm-cursor-block");break;case"bar":B.push("xterm-cursor-bar");break;case"underline":B.push("xterm-cursor-underline")}if(I.isBold()&&B.push("xterm-bold"),I.isItalic()&&B.push("xterm-italic"),I.isDim()&&B.push("xterm-dim"),y=I.isInvisible()?o.WHITESPACE_CELL_CHAR:I.getChars()||o.WHITESPACE_CELL_CHAR,I.isUnderline()&&(B.push(`xterm-underline-${I.extended.underlineStyle}`)," "===y&&(y=" "),!I.isUnderlineColorDefault()))if(I.isUnderlineColorRGB())C.style.textDecorationColor=`rgb(${u.AttributeData.toColorRGB(I.getUnderlineColor()).join(",")})`;else{let e=I.getUnderlineColor();this._optionsService.rawOptions.drawBoldTextInBrightColors&&I.isBold()&&e<8&&(e+=8),C.style.textDecorationColor=S.ansi[e].css}I.isOverline()&&(B.push("xterm-overline")," "===y&&(y=" ")),I.isStrikethrough()&&B.push("xterm-strikethrough"),W&&(C.style.textDecoration="underline");let $=I.getFgColor(),j=I.getFgColorMode(),z=I.getBgColor(),K=I.getBgColorMode();const q=!!I.isInverse();if(q){const e=$;$=z,z=e;const t=j;j=K,K=t}let V,G,X,J=!1;switch(this._decorationService.forEachDecorationAtCell(M,t,void 0,(e=>{"top"!==e.options.layer&&J||(e.backgroundColorRGB&&(K=50331648,z=e.backgroundColorRGB.rgba>>8&16777215,V=e.backgroundColorRGB),e.foregroundColorRGB&&(j=50331648,$=e.foregroundColorRGB.rgba>>8&16777215,G=e.foregroundColorRGB),J="top"===e.options.layer)})),!J&&H&&(V=this._coreBrowserService.isFocused?S.selectionBackgroundOpaque:S.selectionInactiveBackgroundOpaque,z=V.rgba>>8&16777215,K=50331648,J=!0,S.selectionForeground&&(j=50331648,$=S.selectionForeground.rgba>>8&16777215,G=S.selectionForeground)),J&&B.push("xterm-decoration-top"),K){case 16777216:case 33554432:X=S.ansi[z],B.push(`xterm-bg-${z}`);break;case 50331648:X=c.channels.toColor(z>>16,z>>8&255,255&z),this._addStyle(C,`background-color:#${v((z>>>0).toString(16),"0",6)}`);break;default:q?(X=S.foreground,B.push(`xterm-bg-${n.INVERTED_DEFAULT_COLOR}`)):X=S.background}switch(V||I.isDim()&&(V=c.color.multiplyOpacity(X,.5)),j){case 16777216:case 33554432:I.isBold()&&$<8&&this._optionsService.rawOptions.drawBoldTextInBrightColors&&($+=8),this._applyMinimumContrast(C,X,S.ansi[$],I,V,void 0)||B.push(`xterm-fg-${$}`);break;case 50331648:const e=c.channels.toColor($>>16&255,$>>8&255,255&$);this._applyMinimumContrast(C,X,e,I,V,G)||this._addStyle(C,`color:#${v($.toString(16),"0",6)}`);break;default:this._applyMinimumContrast(C,X,S.foreground,I,V,G)||q&&B.push(`xterm-fg-${n.INVERTED_DEFAULT_COLOR}`)}B.length&&(C.className=B.join(" "),B.length=0),F||O||U?C.textContent=y:w++,A!==this.defaultSpacing&&(C.style.letterSpacing=`${A}px`),g.push(C),M=P}return C&&w&&(C.textContent=y),g}_applyMinimumContrast(e,t,i,s,r,n){if(1===this._optionsService.rawOptions.minimumContrastRatio||(0,_.treatGlyphAsBackgroundColor)(s.getCode()))return!1;const o=this._getContrastCache(s);let a;if(r||n||(a=o.getColor(t.rgba,i.rgba)),void 0===a){const e=this._optionsService.rawOptions.minimumContrastRatio/(s.isDim()?2:1);a=c.color.ensureContrastRatio(r||t,n||i,e),o.setColor((r||t).rgba,(n||i).rgba,a??null)}return!!a&&(this._addStyle(e,`color:${a.css}`),!0)}_getContrastCache(e){return e.isDim()?this._themeService.colors.halfContrastCache:this._themeService.colors.contrastCache}_addStyle(e,t){e.setAttribute("style",`${e.getAttribute("style")||""}${t};`)}_isCellInSelection(e,t){const i=this._selectionStart,s=this._selectionEnd;return!(!i||!s)&&(this._columnSelectMode?i[0]<=s[0]?e>=i[0]&&t>=i[1]&&e<s[0]&&t<=s[1]:e<i[0]&&t>=i[1]&&e>=s[0]&&t<=s[1]:t>i[1]&&t<s[1]||i[1]===s[1]&&t===i[1]&&e>=i[0]&&e<s[0]||i[1]<s[1]&&t===s[1]&&e<s[0]||i[1]<s[1]&&t===i[1]&&e>=i[0])}};function v(e,t,i){for(;e.length<i;)e=t+e;return e}t.DomRendererRowFactory=f=s([r(1,l.ICharacterJoinerService),r(2,h.IOptionsService),r(3,l.ICoreBrowserService),r(4,h.ICoreService),r(5,h.IDecorationService),r(6,l.IThemeService)],f)},2550:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.WidthCache=void 0,t.WidthCache=class{constructor(e,t){this._flat=new Float32Array(256),this._font="",this._fontSize=0,this._weight="normal",this._weightBold="bold",this._measureElements=[],this._container=e.createElement("div"),this._container.classList.add("xterm-width-cache-measure-container"),this._container.setAttribute("aria-hidden","true"),this._container.style.whiteSpace="pre",this._container.style.fontKerning="none";const i=e.createElement("span");i.classList.add("xterm-char-measure-element");const s=e.createElement("span");s.classList.add("xterm-char-measure-element"),s.style.fontWeight="bold";const r=e.createElement("span");r.classList.add("xterm-char-measure-element"),r.style.fontStyle="italic";const n=e.createElement("span");n.classList.add("xterm-char-measure-element"),n.style.fontWeight="bold",n.style.fontStyle="italic",this._measureElements=[i,s,r,n],this._container.appendChild(i),this._container.appendChild(s),this._container.appendChild(r),this._container.appendChild(n),t.appendChild(this._container),this.clear()}dispose(){this._container.remove(),this._measureElements.length=0,this._holey=void 0}clear(){this._flat.fill(-9999),this._holey=new Map}setFont(e,t,i,s){e===this._font&&t===this._fontSize&&i===this._weight&&s===this._weightBold||(this._font=e,this._fontSize=t,this._weight=i,this._weightBold=s,this._container.style.fontFamily=this._font,this._container.style.fontSize=`${this._fontSize}px`,this._measureElements[0].style.fontWeight=`${i}`,this._measureElements[1].style.fontWeight=`${s}`,this._measureElements[2].style.fontWeight=`${i}`,this._measureElements[3].style.fontWeight=`${s}`,this.clear())}get(e,t,i){let s=0;if(!t&&!i&&1===e.length&&(s=e.charCodeAt(0))<256){if(-9999!==this._flat[s])return this._flat[s];const t=this._measure(e,0);return t>0&&(this._flat[s]=t),t}let r=e;t&&(r+="B"),i&&(r+="I");let n=this._holey.get(r);if(void 0===n){let s=0;t&&(s|=1),i&&(s|=2),n=this._measure(e,s),n>0&&this._holey.set(r,n)}return n}_measure(e,t){const i=this._measureElements[t];return i.textContent=e.repeat(32),i.offsetWidth/32}}},2223:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.TEXT_BASELINE=t.DIM_OPACITY=t.INVERTED_DEFAULT_COLOR=void 0;const s=i(6114);t.INVERTED_DEFAULT_COLOR=257,t.DIM_OPACITY=.5,t.TEXT_BASELINE=s.isFirefox||s.isLegacyEdge?"bottom":"ideographic"},6171:(e,t)=>{function i(e){return 57508<=e&&e<=57558}function s(e){return e>=128512&&e<=128591||e>=127744&&e<=128511||e>=128640&&e<=128767||e>=9728&&e<=9983||e>=9984&&e<=10175||e>=65024&&e<=65039||e>=129280&&e<=129535||e>=127462&&e<=127487}Object.defineProperty(t,"__esModule",{value:!0}),t.computeNextVariantOffset=t.createRenderDimensions=t.treatGlyphAsBackgroundColor=t.allowRescaling=t.isEmoji=t.isRestrictedPowerlineGlyph=t.isPowerlineGlyph=t.throwIfFalsy=void 0,t.throwIfFalsy=function(e){if(!e)throw new Error("value must not be falsy");return e},t.isPowerlineGlyph=i,t.isRestrictedPowerlineGlyph=function(e){return 57520<=e&&e<=57527},t.isEmoji=s,t.allowRescaling=function(e,t,r,n){return 1===t&&r>Math.ceil(1.5*n)&&void 0!==e&&e>255&&!s(e)&&!i(e)&&!function(e){return 57344<=e&&e<=63743}(e)},t.treatGlyphAsBackgroundColor=function(e){return i(e)||function(e){return 9472<=e&&e<=9631}(e)},t.createRenderDimensions=function(){return{css:{canvas:{width:0,height:0},cell:{width:0,height:0}},device:{canvas:{width:0,height:0},cell:{width:0,height:0},char:{width:0,height:0,left:0,top:0}}}},t.computeNextVariantOffset=function(e,t,i=0){return(e-(2*Math.round(t)-i))%(2*Math.round(t))}},6052:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.createSelectionRenderModel=void 0;class i{constructor(){this.clear()}clear(){this.hasSelection=!1,this.columnSelectMode=!1,this.viewportStartRow=0,this.viewportEndRow=0,this.viewportCappedStartRow=0,this.viewportCappedEndRow=0,this.startCol=0,this.endCol=0,this.selectionStart=void 0,this.selectionEnd=void 0}update(e,t,i,s=!1){if(this.selectionStart=t,this.selectionEnd=i,!t||!i||t[0]===i[0]&&t[1]===i[1])return void this.clear();const r=e.buffers.active.ydisp,n=t[1]-r,o=i[1]-r,a=Math.max(n,0),h=Math.min(o,e.rows-1);a>=e.rows||h<0?this.clear():(this.hasSelection=!0,this.columnSelectMode=s,this.viewportStartRow=n,this.viewportEndRow=o,this.viewportCappedStartRow=a,this.viewportCappedEndRow=h,this.startCol=t[0],this.endCol=i[0])}isCellSelected(e,t,i){return!!this.hasSelection&&(i-=e.buffer.active.viewportY,this.columnSelectMode?this.startCol<=this.endCol?t>=this.startCol&&i>=this.viewportCappedStartRow&&t<this.endCol&&i<=this.viewportCappedEndRow:t<this.startCol&&i>=this.viewportCappedStartRow&&t>=this.endCol&&i<=this.viewportCappedEndRow:i>this.viewportStartRow&&i<this.viewportEndRow||this.viewportStartRow===this.viewportEndRow&&i===this.viewportStartRow&&t>=this.startCol&&t<this.endCol||this.viewportStartRow<this.viewportEndRow&&i===this.viewportEndRow&&t<this.endCol||this.viewportStartRow<this.viewportEndRow&&i===this.viewportStartRow&&t>=this.startCol)}}t.createSelectionRenderModel=function(){return new i}},456:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.SelectionModel=void 0,t.SelectionModel=class{constructor(e){this._bufferService=e,this.isSelectAllActive=!1,this.selectionStartLength=0}clearSelection(){this.selectionStart=void 0,this.selectionEnd=void 0,this.isSelectAllActive=!1,this.selectionStartLength=0}get finalSelectionStart(){return this.isSelectAllActive?[0,0]:this.selectionEnd&&this.selectionStart&&this.areSelectionValuesReversed()?this.selectionEnd:this.selectionStart}get finalSelectionEnd(){if(this.isSelectAllActive)return[this._bufferService.cols,this._bufferService.buffer.ybase+this._bufferService.rows-1];if(this.selectionStart){if(!this.selectionEnd||this.areSelectionValuesReversed()){const e=this.selectionStart[0]+this.selectionStartLength;return e>this._bufferService.cols?e%this._bufferService.cols==0?[this._bufferService.cols,this.selectionStart[1]+Math.floor(e/this._bufferService.cols)-1]:[e%this._bufferService.cols,this.selectionStart[1]+Math.floor(e/this._bufferService.cols)]:[e,this.selectionStart[1]]}if(this.selectionStartLength&&this.selectionEnd[1]===this.selectionStart[1]){const e=this.selectionStart[0]+this.selectionStartLength;return e>this._bufferService.cols?[e%this._bufferService.cols,this.selectionStart[1]+Math.floor(e/this._bufferService.cols)]:[Math.max(e,this.selectionEnd[0]),this.selectionEnd[1]]}return this.selectionEnd}}areSelectionValuesReversed(){const e=this.selectionStart,t=this.selectionEnd;return!(!e||!t)&&(e[1]>t[1]||e[1]===t[1]&&e[0]>t[0])}handleTrim(e){return this.selectionStart&&(this.selectionStart[1]-=e),this.selectionEnd&&(this.selectionEnd[1]-=e),this.selectionEnd&&this.selectionEnd[1]<0?(this.clearSelection(),!0):(this.selectionStart&&this.selectionStart[1]<0&&(this.selectionStart[1]=0),!1)}}},428:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.CharSizeService=void 0;const n=i(2585),o=i(8460),a=i(844);let h=t.CharSizeService=class extends a.Disposable{get hasValidSize(){return this.width>0&&this.height>0}constructor(e,t,i){super(),this._optionsService=i,this.width=0,this.height=0,this._onCharSizeChange=this.register(new o.EventEmitter),this.onCharSizeChange=this._onCharSizeChange.event;try{this._measureStrategy=this.register(new d(this._optionsService))}catch{this._measureStrategy=this.register(new l(e,t,this._optionsService))}this.register(this._optionsService.onMultipleOptionChange(["fontFamily","fontSize"],(()=>this.measure())))}measure(){const e=this._measureStrategy.measure();e.width===this.width&&e.height===this.height||(this.width=e.width,this.height=e.height,this._onCharSizeChange.fire())}};t.CharSizeService=h=s([r(2,n.IOptionsService)],h);class c extends a.Disposable{constructor(){super(...arguments),this._result={width:0,height:0}}_validateAndSet(e,t){void 0!==e&&e>0&&void 0!==t&&t>0&&(this._result.width=e,this._result.height=t)}}class l extends c{constructor(e,t,i){super(),this._document=e,this._parentElement=t,this._optionsService=i,this._measureElement=this._document.createElement("span"),this._measureElement.classList.add("xterm-char-measure-element"),this._measureElement.textContent="W".repeat(32),this._measureElement.setAttribute("aria-hidden","true"),this._measureElement.style.whiteSpace="pre",this._measureElement.style.fontKerning="none",this._parentElement.appendChild(this._measureElement)}measure(){return this._measureElement.style.fontFamily=this._optionsService.rawOptions.fontFamily,this._measureElement.style.fontSize=`${this._optionsService.rawOptions.fontSize}px`,this._validateAndSet(Number(this._measureElement.offsetWidth)/32,Number(this._measureElement.offsetHeight)),this._result}}class d extends c{constructor(e){super(),this._optionsService=e,this._canvas=new OffscreenCanvas(100,100),this._ctx=this._canvas.getContext("2d");const t=this._ctx.measureText("W");if(!("width"in t&&"fontBoundingBoxAscent"in t&&"fontBoundingBoxDescent"in t))throw new Error("Required font metrics not supported")}measure(){this._ctx.font=`${this._optionsService.rawOptions.fontSize}px ${this._optionsService.rawOptions.fontFamily}`;const e=this._ctx.measureText("W");return this._validateAndSet(e.width,e.fontBoundingBoxAscent+e.fontBoundingBoxDescent),this._result}}},4269:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.CharacterJoinerService=t.JoinedCellData=void 0;const n=i(3734),o=i(643),a=i(511),h=i(2585);class c extends n.AttributeData{constructor(e,t,i){super(),this.content=0,this.combinedData="",this.fg=e.fg,this.bg=e.bg,this.combinedData=t,this._width=i}isCombined(){return 2097152}getWidth(){return this._width}getChars(){return this.combinedData}getCode(){return 2097151}setFromCharData(e){throw new Error("not implemented")}getAsCharData(){return[this.fg,this.getChars(),this.getWidth(),this.getCode()]}}t.JoinedCellData=c;let l=t.CharacterJoinerService=class e{constructor(e){this._bufferService=e,this._characterJoiners=[],this._nextCharacterJoinerId=0,this._workCell=new a.CellData}register(e){const t={id:this._nextCharacterJoinerId++,handler:e};return this._characterJoiners.push(t),t.id}deregister(e){for(let t=0;t<this._characterJoiners.length;t++)if(this._characterJoiners[t].id===e)return this._characterJoiners.splice(t,1),!0;return!1}getJoinedCharacters(e){if(0===this._characterJoiners.length)return[];const t=this._bufferService.buffer.lines.get(e);if(!t||0===t.length)return[];const i=[],s=t.translateToString(!0);let r=0,n=0,a=0,h=t.getFg(0),c=t.getBg(0);for(let e=0;e<t.getTrimmedLength();e++)if(t.loadCell(e,this._workCell),0!==this._workCell.getWidth()){if(this._workCell.fg!==h||this._workCell.bg!==c){if(e-r>1){const e=this._getJoinedRanges(s,a,n,t,r);for(let t=0;t<e.length;t++)i.push(e[t])}r=e,a=n,h=this._workCell.fg,c=this._workCell.bg}n+=this._workCell.getChars().length||o.WHITESPACE_CELL_CHAR.length}if(this._bufferService.cols-r>1){const e=this._getJoinedRanges(s,a,n,t,r);for(let t=0;t<e.length;t++)i.push(e[t])}return i}_getJoinedRanges(t,i,s,r,n){const o=t.substring(i,s);let a=[];try{a=this._characterJoiners[0].handler(o)}catch(e){console.error(e)}for(let t=1;t<this._characterJoiners.length;t++)try{const i=this._characterJoiners[t].handler(o);for(let t=0;t<i.length;t++)e._mergeRanges(a,i[t])}catch(e){console.error(e)}return this._stringRangesToCellRanges(a,r,n),a}_stringRangesToCellRanges(e,t,i){let s=0,r=!1,n=0,a=e[s];if(a){for(let h=i;h<this._bufferService.cols;h++){const i=t.getWidth(h),c=t.getString(h).length||o.WHITESPACE_CELL_CHAR.length;if(0!==i){if(!r&&a[0]<=n&&(a[0]=h,r=!0),a[1]<=n){if(a[1]=h,a=e[++s],!a)break;a[0]<=n?(a[0]=h,r=!0):r=!1}n+=c}}a&&(a[1]=this._bufferService.cols)}}static _mergeRanges(e,t){let i=!1;for(let s=0;s<e.length;s++){const r=e[s];if(i){if(t[1]<=r[0])return e[s-1][1]=t[1],e;if(t[1]<=r[1])return e[s-1][1]=Math.max(t[1],r[1]),e.splice(s,1),e;e.splice(s,1),s--}else{if(t[1]<=r[0])return e.splice(s,0,t),e;if(t[1]<=r[1])return r[0]=Math.min(t[0],r[0]),e;t[0]<r[1]&&(r[0]=Math.min(t[0],r[0]),i=!0)}}return i?e[e.length-1][1]=t[1]:e.push(t),e}};t.CharacterJoinerService=l=s([r(0,h.IBufferService)],l)},5114:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.CoreBrowserService=void 0;const s=i(844),r=i(8460),n=i(3656);class o extends s.Disposable{constructor(e,t,i){super(),this._textarea=e,this._window=t,this.mainDocument=i,this._isFocused=!1,this._cachedIsFocused=void 0,this._screenDprMonitor=new a(this._window),this._onDprChange=this.register(new r.EventEmitter),this.onDprChange=this._onDprChange.event,this._onWindowChange=this.register(new r.EventEmitter),this.onWindowChange=this._onWindowChange.event,this.register(this.onWindowChange((e=>this._screenDprMonitor.setWindow(e)))),this.register((0,r.forwardEvent)(this._screenDprMonitor.onDprChange,this._onDprChange)),this._textarea.addEventListener("focus",(()=>this._isFocused=!0)),this._textarea.addEventListener("blur",(()=>this._isFocused=!1))}get window(){return this._window}set window(e){this._window!==e&&(this._window=e,this._onWindowChange.fire(this._window))}get dpr(){return this.window.devicePixelRatio}get isFocused(){return void 0===this._cachedIsFocused&&(this._cachedIsFocused=this._isFocused&&this._textarea.ownerDocument.hasFocus(),queueMicrotask((()=>this._cachedIsFocused=void 0))),this._cachedIsFocused}}t.CoreBrowserService=o;class a extends s.Disposable{constructor(e){super(),this._parentWindow=e,this._windowResizeListener=this.register(new s.MutableDisposable),this._onDprChange=this.register(new r.EventEmitter),this.onDprChange=this._onDprChange.event,this._outerListener=()=>this._setDprAndFireIfDiffers(),this._currentDevicePixelRatio=this._parentWindow.devicePixelRatio,this._updateDpr(),this._setWindowResizeListener(),this.register((0,s.toDisposable)((()=>this.clearListener())))}setWindow(e){this._parentWindow=e,this._setWindowResizeListener(),this._setDprAndFireIfDiffers()}_setWindowResizeListener(){this._windowResizeListener.value=(0,n.addDisposableDomListener)(this._parentWindow,"resize",(()=>this._setDprAndFireIfDiffers()))}_setDprAndFireIfDiffers(){this._parentWindow.devicePixelRatio!==this._currentDevicePixelRatio&&this._onDprChange.fire(this._parentWindow.devicePixelRatio),this._updateDpr()}_updateDpr(){this._outerListener&&(this._resolutionMediaMatchList?.removeListener(this._outerListener),this._currentDevicePixelRatio=this._parentWindow.devicePixelRatio,this._resolutionMediaMatchList=this._parentWindow.matchMedia(`screen and (resolution: ${this._parentWindow.devicePixelRatio}dppx)`),this._resolutionMediaMatchList.addListener(this._outerListener))}clearListener(){this._resolutionMediaMatchList&&this._outerListener&&(this._resolutionMediaMatchList.removeListener(this._outerListener),this._resolutionMediaMatchList=void 0,this._outerListener=void 0)}}},779:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.LinkProviderService=void 0;const s=i(844);class r extends s.Disposable{constructor(){super(),this.linkProviders=[],this.register((0,s.toDisposable)((()=>this.linkProviders.length=0)))}registerLinkProvider(e){return this.linkProviders.push(e),{dispose:()=>{const t=this.linkProviders.indexOf(e);-1!==t&&this.linkProviders.splice(t,1)}}}}t.LinkProviderService=r},8934:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.MouseService=void 0;const n=i(4725),o=i(9806);let a=t.MouseService=class{constructor(e,t){this._renderService=e,this._charSizeService=t}getCoords(e,t,i,s,r){return(0,o.getCoords)(window,e,t,i,s,this._charSizeService.hasValidSize,this._renderService.dimensions.css.cell.width,this._renderService.dimensions.css.cell.height,r)}getMouseReportCoords(e,t){const i=(0,o.getCoordsRelativeToElement)(window,e,t);if(this._charSizeService.hasValidSize)return i[0]=Math.min(Math.max(i[0],0),this._renderService.dimensions.css.canvas.width-1),i[1]=Math.min(Math.max(i[1],0),this._renderService.dimensions.css.canvas.height-1),{col:Math.floor(i[0]/this._renderService.dimensions.css.cell.width),row:Math.floor(i[1]/this._renderService.dimensions.css.cell.height),x:Math.floor(i[0]),y:Math.floor(i[1])}}};t.MouseService=a=s([r(0,n.IRenderService),r(1,n.ICharSizeService)],a)},3230:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.RenderService=void 0;const n=i(6193),o=i(4725),a=i(8460),h=i(844),c=i(7226),l=i(2585);let d=t.RenderService=class extends h.Disposable{get dimensions(){return this._renderer.value.dimensions}constructor(e,t,i,s,r,o,l,d){super(),this._rowCount=e,this._charSizeService=s,this._renderer=this.register(new h.MutableDisposable),this._pausedResizeTask=new c.DebouncedIdleTask,this._observerDisposable=this.register(new h.MutableDisposable),this._isPaused=!1,this._needsFullRefresh=!1,this._isNextRenderRedrawOnly=!0,this._needsSelectionRefresh=!1,this._canvasWidth=0,this._canvasHeight=0,this._selectionState={start:void 0,end:void 0,columnSelectMode:!1},this._onDimensionsChange=this.register(new a.EventEmitter),this.onDimensionsChange=this._onDimensionsChange.event,this._onRenderedViewportChange=this.register(new a.EventEmitter),this.onRenderedViewportChange=this._onRenderedViewportChange.event,this._onRender=this.register(new a.EventEmitter),this.onRender=this._onRender.event,this._onRefreshRequest=this.register(new a.EventEmitter),this.onRefreshRequest=this._onRefreshRequest.event,this._renderDebouncer=new n.RenderDebouncer(((e,t)=>this._renderRows(e,t)),l),this.register(this._renderDebouncer),this.register(l.onDprChange((()=>this.handleDevicePixelRatioChange()))),this.register(o.onResize((()=>this._fullRefresh()))),this.register(o.buffers.onBufferActivate((()=>this._renderer.value?.clear()))),this.register(i.onOptionChange((()=>this._handleOptionsChanged()))),this.register(this._charSizeService.onCharSizeChange((()=>this.handleCharSizeChanged()))),this.register(r.onDecorationRegistered((()=>this._fullRefresh()))),this.register(r.onDecorationRemoved((()=>this._fullRefresh()))),this.register(i.onMultipleOptionChange(["customGlyphs","drawBoldTextInBrightColors","letterSpacing","lineHeight","fontFamily","fontSize","fontWeight","fontWeightBold","minimumContrastRatio","rescaleOverlappingGlyphs"],(()=>{this.clear(),this.handleResize(o.cols,o.rows),this._fullRefresh()}))),this.register(i.onMultipleOptionChange(["cursorBlink","cursorStyle"],(()=>this.refreshRows(o.buffer.y,o.buffer.y,!0)))),this.register(d.onChangeColors((()=>this._fullRefresh()))),this._registerIntersectionObserver(l.window,t),this.register(l.onWindowChange((e=>this._registerIntersectionObserver(e,t))))}_registerIntersectionObserver(e,t){if("IntersectionObserver"in e){const i=new e.IntersectionObserver((e=>this._handleIntersectionChange(e[e.length-1])),{threshold:0});i.observe(t),this._observerDisposable.value=(0,h.toDisposable)((()=>i.disconnect()))}}_handleIntersectionChange(e){this._isPaused=void 0===e.isIntersecting?0===e.intersectionRatio:!e.isIntersecting,this._isPaused||this._charSizeService.hasValidSize||this._charSizeService.measure(),!this._isPaused&&this._needsFullRefresh&&(this._pausedResizeTask.flush(),this.refreshRows(0,this._rowCount-1),this._needsFullRefresh=!1)}refreshRows(e,t,i=!1){this._isPaused?this._needsFullRefresh=!0:(i||(this._isNextRenderRedrawOnly=!1),this._renderDebouncer.refresh(e,t,this._rowCount))}_renderRows(e,t){this._renderer.value&&(e=Math.min(e,this._rowCount-1),t=Math.min(t,this._rowCount-1),this._renderer.value.renderRows(e,t),this._needsSelectionRefresh&&(this._renderer.value.handleSelectionChanged(this._selectionState.start,this._selectionState.end,this._selectionState.columnSelectMode),this._needsSelectionRefresh=!1),this._isNextRenderRedrawOnly||this._onRenderedViewportChange.fire({start:e,end:t}),this._onRender.fire({start:e,end:t}),this._isNextRenderRedrawOnly=!0)}resize(e,t){this._rowCount=t,this._fireOnCanvasResize()}_handleOptionsChanged(){this._renderer.value&&(this.refreshRows(0,this._rowCount-1),this._fireOnCanvasResize())}_fireOnCanvasResize(){this._renderer.value&&(this._renderer.value.dimensions.css.canvas.width===this._canvasWidth&&this._renderer.value.dimensions.css.canvas.height===this._canvasHeight||this._onDimensionsChange.fire(this._renderer.value.dimensions))}hasRenderer(){return!!this._renderer.value}setRenderer(e){this._renderer.value=e,this._renderer.value&&(this._renderer.value.onRequestRedraw((e=>this.refreshRows(e.start,e.end,!0))),this._needsSelectionRefresh=!0,this._fullRefresh())}addRefreshCallback(e){return this._renderDebouncer.addRefreshCallback(e)}_fullRefresh(){this._isPaused?this._needsFullRefresh=!0:this.refreshRows(0,this._rowCount-1)}clearTextureAtlas(){this._renderer.value&&(this._renderer.value.clearTextureAtlas?.(),this._fullRefresh())}handleDevicePixelRatioChange(){this._charSizeService.measure(),this._renderer.value&&(this._renderer.value.handleDevicePixelRatioChange(),this.refreshRows(0,this._rowCount-1))}handleResize(e,t){this._renderer.value&&(this._isPaused?this._pausedResizeTask.set((()=>this._renderer.value?.handleResize(e,t))):this._renderer.value.handleResize(e,t),this._fullRefresh())}handleCharSizeChanged(){this._renderer.value?.handleCharSizeChanged()}handleBlur(){this._renderer.value?.handleBlur()}handleFocus(){this._renderer.value?.handleFocus()}handleSelectionChanged(e,t,i){this._selectionState.start=e,this._selectionState.end=t,this._selectionState.columnSelectMode=i,this._renderer.value?.handleSelectionChanged(e,t,i)}handleCursorMove(){this._renderer.value?.handleCursorMove()}clear(){this._renderer.value?.clear()}};t.RenderService=d=s([r(2,l.IOptionsService),r(3,o.ICharSizeService),r(4,l.IDecorationService),r(5,l.IBufferService),r(6,o.ICoreBrowserService),r(7,o.IThemeService)],d)},9312:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.SelectionService=void 0;const n=i(9806),o=i(9504),a=i(456),h=i(4725),c=i(8460),l=i(844),d=i(6114),_=i(4841),u=i(511),f=i(2585),v=String.fromCharCode(160),p=new RegExp(v,"g");let g=t.SelectionService=class extends l.Disposable{constructor(e,t,i,s,r,n,o,h,d){super(),this._element=e,this._screenElement=t,this._linkifier=i,this._bufferService=s,this._coreService=r,this._mouseService=n,this._optionsService=o,this._renderService=h,this._coreBrowserService=d,this._dragScrollAmount=0,this._enabled=!0,this._workCell=new u.CellData,this._mouseDownTimeStamp=0,this._oldHasSelection=!1,this._oldSelectionStart=void 0,this._oldSelectionEnd=void 0,this._onLinuxMouseSelection=this.register(new c.EventEmitter),this.onLinuxMouseSelection=this._onLinuxMouseSelection.event,this._onRedrawRequest=this.register(new c.EventEmitter),this.onRequestRedraw=this._onRedrawRequest.event,this._onSelectionChange=this.register(new c.EventEmitter),this.onSelectionChange=this._onSelectionChange.event,this._onRequestScrollLines=this.register(new c.EventEmitter),this.onRequestScrollLines=this._onRequestScrollLines.event,this._mouseMoveListener=e=>this._handleMouseMove(e),this._mouseUpListener=e=>this._handleMouseUp(e),this._coreService.onUserInput((()=>{this.hasSelection&&this.clearSelection()})),this._trimListener=this._bufferService.buffer.lines.onTrim((e=>this._handleTrim(e))),this.register(this._bufferService.buffers.onBufferActivate((e=>this._handleBufferActivate(e)))),this.enable(),this._model=new a.SelectionModel(this._bufferService),this._activeSelectionMode=0,this.register((0,l.toDisposable)((()=>{this._removeMouseDownListeners()})))}reset(){this.clearSelection()}disable(){this.clearSelection(),this._enabled=!1}enable(){this._enabled=!0}get selectionStart(){return this._model.finalSelectionStart}get selectionEnd(){return this._model.finalSelectionEnd}get hasSelection(){const e=this._model.finalSelectionStart,t=this._model.finalSelectionEnd;return!(!e||!t||e[0]===t[0]&&e[1]===t[1])}get selectionText(){const e=this._model.finalSelectionStart,t=this._model.finalSelectionEnd;if(!e||!t)return"";const i=this._bufferService.buffer,s=[];if(3===this._activeSelectionMode){if(e[0]===t[0])return"";const r=e[0]<t[0]?e[0]:t[0],n=e[0]<t[0]?t[0]:e[0];for(let o=e[1];o<=t[1];o++){const e=i.translateBufferLineToString(o,!0,r,n);s.push(e)}}else{const r=e[1]===t[1]?t[0]:void 0;s.push(i.translateBufferLineToString(e[1],!0,e[0],r));for(let r=e[1]+1;r<=t[1]-1;r++){const e=i.lines.get(r),t=i.translateBufferLineToString(r,!0);e?.isWrapped?s[s.length-1]+=t:s.push(t)}if(e[1]!==t[1]){const e=i.lines.get(t[1]),r=i.translateBufferLineToString(t[1],!0,0,t[0]);e&&e.isWrapped?s[s.length-1]+=r:s.push(r)}}return s.map((e=>e.replace(p," "))).join(d.isWindows?"\r\n":"\n")}clearSelection(){this._model.clearSelection(),this._removeMouseDownListeners(),this.refresh(),this._onSelectionChange.fire()}refresh(e){this._refreshAnimationFrame||(this._refreshAnimationFrame=this._coreBrowserService.window.requestAnimationFrame((()=>this._refresh()))),d.isLinux&&e&&this.selectionText.length&&this._onLinuxMouseSelection.fire(this.selectionText)}_refresh(){this._refreshAnimationFrame=void 0,this._onRedrawRequest.fire({start:this._model.finalSelectionStart,end:this._model.finalSelectionEnd,columnSelectMode:3===this._activeSelectionMode})}_isClickInSelection(e){const t=this._getMouseBufferCoords(e),i=this._model.finalSelectionStart,s=this._model.finalSelectionEnd;return!!(i&&s&&t)&&this._areCoordsInSelection(t,i,s)}isCellInSelection(e,t){const i=this._model.finalSelectionStart,s=this._model.finalSelectionEnd;return!(!i||!s)&&this._areCoordsInSelection([e,t],i,s)}_areCoordsInSelection(e,t,i){return e[1]>t[1]&&e[1]<i[1]||t[1]===i[1]&&e[1]===t[1]&&e[0]>=t[0]&&e[0]<i[0]||t[1]<i[1]&&e[1]===i[1]&&e[0]<i[0]||t[1]<i[1]&&e[1]===t[1]&&e[0]>=t[0]}_selectWordAtCursor(e,t){const i=this._linkifier.currentLink?.link?.range;if(i)return this._model.selectionStart=[i.start.x-1,i.start.y-1],this._model.selectionStartLength=(0,_.getRangeLength)(i,this._bufferService.cols),this._model.selectionEnd=void 0,!0;const s=this._getMouseBufferCoords(e);return!!s&&(this._selectWordAt(s,t),this._model.selectionEnd=void 0,!0)}selectAll(){this._model.isSelectAllActive=!0,this.refresh(),this._onSelectionChange.fire()}selectLines(e,t){this._model.clearSelection(),e=Math.max(e,0),t=Math.min(t,this._bufferService.buffer.lines.length-1),this._model.selectionStart=[0,e],this._model.selectionEnd=[this._bufferService.cols,t],this.refresh(),this._onSelectionChange.fire()}_handleTrim(e){this._model.handleTrim(e)&&this.refresh()}_getMouseBufferCoords(e){const t=this._mouseService.getCoords(e,this._screenElement,this._bufferService.cols,this._bufferService.rows,!0);if(t)return t[0]--,t[1]--,t[1]+=this._bufferService.buffer.ydisp,t}_getMouseEventScrollAmount(e){let t=(0,n.getCoordsRelativeToElement)(this._coreBrowserService.window,e,this._screenElement)[1];const i=this._renderService.dimensions.css.canvas.height;return t>=0&&t<=i?0:(t>i&&(t-=i),t=Math.min(Math.max(t,-50),50),t/=50,t/Math.abs(t)+Math.round(14*t))}shouldForceSelection(e){return d.isMac?e.altKey&&this._optionsService.rawOptions.macOptionClickForcesSelection:e.shiftKey}handleMouseDown(e){if(this._mouseDownTimeStamp=e.timeStamp,(2!==e.button||!this.hasSelection)&&0===e.button){if(!this._enabled){if(!this.shouldForceSelection(e))return;e.stopPropagation()}e.preventDefault(),this._dragScrollAmount=0,this._enabled&&e.shiftKey?this._handleIncrementalClick(e):1===e.detail?this._handleSingleClick(e):2===e.detail?this._handleDoubleClick(e):3===e.detail&&this._handleTripleClick(e),this._addMouseDownListeners(),this.refresh(!0)}}_addMouseDownListeners(){this._screenElement.ownerDocument&&(this._screenElement.ownerDocument.addEventListener("mousemove",this._mouseMoveListener),this._screenElement.ownerDocument.addEventListener("mouseup",this._mouseUpListener)),this._dragScrollIntervalTimer=this._coreBrowserService.window.setInterval((()=>this._dragScroll()),50)}_removeMouseDownListeners(){this._screenElement.ownerDocument&&(this._screenElement.ownerDocument.removeEventListener("mousemove",this._mouseMoveListener),this._screenElement.ownerDocument.removeEventListener("mouseup",this._mouseUpListener)),this._coreBrowserService.window.clearInterval(this._dragScrollIntervalTimer),this._dragScrollIntervalTimer=void 0}_handleIncrementalClick(e){this._model.selectionStart&&(this._model.selectionEnd=this._getMouseBufferCoords(e))}_handleSingleClick(e){if(this._model.selectionStartLength=0,this._model.isSelectAllActive=!1,this._activeSelectionMode=this.shouldColumnSelect(e)?3:0,this._model.selectionStart=this._getMouseBufferCoords(e),!this._model.selectionStart)return;this._model.selectionEnd=void 0;const t=this._bufferService.buffer.lines.get(this._model.selectionStart[1]);t&&t.length!==this._model.selectionStart[0]&&0===t.hasWidth(this._model.selectionStart[0])&&this._model.selectionStart[0]++}_handleDoubleClick(e){this._selectWordAtCursor(e,!0)&&(this._activeSelectionMode=1)}_handleTripleClick(e){const t=this._getMouseBufferCoords(e);t&&(this._activeSelectionMode=2,this._selectLineAt(t[1]))}shouldColumnSelect(e){return e.altKey&&!(d.isMac&&this._optionsService.rawOptions.macOptionClickForcesSelection)}_handleMouseMove(e){if(e.stopImmediatePropagation(),!this._model.selectionStart)return;const t=this._model.selectionEnd?[this._model.selectionEnd[0],this._model.selectionEnd[1]]:null;if(this._model.selectionEnd=this._getMouseBufferCoords(e),!this._model.selectionEnd)return void this.refresh(!0);2===this._activeSelectionMode?this._model.selectionEnd[1]<this._model.selectionStart[1]?this._model.selectionEnd[0]=0:this._model.selectionEnd[0]=this._bufferService.cols:1===this._activeSelectionMode&&this._selectToWordAt(this._model.selectionEnd),this._dragScrollAmount=this._getMouseEventScrollAmount(e),3!==this._activeSelectionMode&&(this._dragScrollAmount>0?this._model.selectionEnd[0]=this._bufferService.cols:this._dragScrollAmount<0&&(this._model.selectionEnd[0]=0));const i=this._bufferService.buffer;if(this._model.selectionEnd[1]<i.lines.length){const e=i.lines.get(this._model.selectionEnd[1]);e&&0===e.hasWidth(this._model.selectionEnd[0])&&this._model.selectionEnd[0]<this._bufferService.cols&&this._model.selectionEnd[0]++}t&&t[0]===this._model.selectionEnd[0]&&t[1]===this._model.selectionEnd[1]||this.refresh(!0)}_dragScroll(){if(this._model.selectionEnd&&this._model.selectionStart&&this._dragScrollAmount){this._onRequestScrollLines.fire({amount:this._dragScrollAmount,suppressScrollEvent:!1});const e=this._bufferService.buffer;this._dragScrollAmount>0?(3!==this._activeSelectionMode&&(this._model.selectionEnd[0]=this._bufferService.cols),this._model.selectionEnd[1]=Math.min(e.ydisp+this._bufferService.rows,e.lines.length-1)):(3!==this._activeSelectionMode&&(this._model.selectionEnd[0]=0),this._model.selectionEnd[1]=e.ydisp),this.refresh()}}_handleMouseUp(e){const t=e.timeStamp-this._mouseDownTimeStamp;if(this._removeMouseDownListeners(),this.selectionText.length<=1&&t<500&&e.altKey&&this._optionsService.rawOptions.altClickMovesCursor){if(this._bufferService.buffer.ybase===this._bufferService.buffer.ydisp){const t=this._mouseService.getCoords(e,this._element,this._bufferService.cols,this._bufferService.rows,!1);if(t&&void 0!==t[0]&&void 0!==t[1]){const e=(0,o.moveToCellSequence)(t[0]-1,t[1]-1,this._bufferService,this._coreService.decPrivateModes.applicationCursorKeys);this._coreService.triggerDataEvent(e,!0)}}}else this._fireEventIfSelectionChanged()}_fireEventIfSelectionChanged(){const e=this._model.finalSelectionStart,t=this._model.finalSelectionEnd,i=!(!e||!t||e[0]===t[0]&&e[1]===t[1]);i?e&&t&&(this._oldSelectionStart&&this._oldSelectionEnd&&e[0]===this._oldSelectionStart[0]&&e[1]===this._oldSelectionStart[1]&&t[0]===this._oldSelectionEnd[0]&&t[1]===this._oldSelectionEnd[1]||this._fireOnSelectionChange(e,t,i)):this._oldHasSelection&&this._fireOnSelectionChange(e,t,i)}_fireOnSelectionChange(e,t,i){this._oldSelectionStart=e,this._oldSelectionEnd=t,this._oldHasSelection=i,this._onSelectionChange.fire()}_handleBufferActivate(e){this.clearSelection(),this._trimListener.dispose(),this._trimListener=e.activeBuffer.lines.onTrim((e=>this._handleTrim(e)))}_convertViewportColToCharacterIndex(e,t){let i=t;for(let s=0;t>=s;s++){const r=e.loadCell(s,this._workCell).getChars().length;0===this._workCell.getWidth()?i--:r>1&&t!==s&&(i+=r-1)}return i}setSelection(e,t,i){this._model.clearSelection(),this._removeMouseDownListeners(),this._model.selectionStart=[e,t],this._model.selectionStartLength=i,this.refresh(),this._fireEventIfSelectionChanged()}rightClickSelect(e){this._isClickInSelection(e)||(this._selectWordAtCursor(e,!1)&&this.refresh(!0),this._fireEventIfSelectionChanged())}_getWordAt(e,t,i=!0,s=!0){if(e[0]>=this._bufferService.cols)return;const r=this._bufferService.buffer,n=r.lines.get(e[1]);if(!n)return;const o=r.translateBufferLineToString(e[1],!1);let a=this._convertViewportColToCharacterIndex(n,e[0]),h=a;const c=e[0]-a;let l=0,d=0,_=0,u=0;if(" "===o.charAt(a)){for(;a>0&&" "===o.charAt(a-1);)a--;for(;h<o.length&&" "===o.charAt(h+1);)h++}else{let t=e[0],i=e[0];0===n.getWidth(t)&&(l++,t--),2===n.getWidth(i)&&(d++,i++);const s=n.getString(i).length;for(s>1&&(u+=s-1,h+=s-1);t>0&&a>0&&!this._isCharWordSeparator(n.loadCell(t-1,this._workCell));){n.loadCell(t-1,this._workCell);const e=this._workCell.getChars().length;0===this._workCell.getWidth()?(l++,t--):e>1&&(_+=e-1,a-=e-1),a--,t--}for(;i<n.length&&h+1<o.length&&!this._isCharWordSeparator(n.loadCell(i+1,this._workCell));){n.loadCell(i+1,this._workCell);const e=this._workCell.getChars().length;2===this._workCell.getWidth()?(d++,i++):e>1&&(u+=e-1,h+=e-1),h++,i++}}h++;let f=a+c-l+_,v=Math.min(this._bufferService.cols,h-a+l+d-_-u);if(t||""!==o.slice(a,h).trim()){if(i&&0===f&&32!==n.getCodePoint(0)){const t=r.lines.get(e[1]-1);if(t&&n.isWrapped&&32!==t.getCodePoint(this._bufferService.cols-1)){const t=this._getWordAt([this._bufferService.cols-1,e[1]-1],!1,!0,!1);if(t){const e=this._bufferService.cols-t.start;f-=e,v+=e}}}if(s&&f+v===this._bufferService.cols&&32!==n.getCodePoint(this._bufferService.cols-1)){const t=r.lines.get(e[1]+1);if(t?.isWrapped&&32!==t.getCodePoint(0)){const t=this._getWordAt([0,e[1]+1],!1,!1,!0);t&&(v+=t.length)}}return{start:f,length:v}}}_selectWordAt(e,t){const i=this._getWordAt(e,t);if(i){for(;i.start<0;)i.start+=this._bufferService.cols,e[1]--;this._model.selectionStart=[i.start,e[1]],this._model.selectionStartLength=i.length}}_selectToWordAt(e){const t=this._getWordAt(e,!0);if(t){let i=e[1];for(;t.start<0;)t.start+=this._bufferService.cols,i--;if(!this._model.areSelectionValuesReversed())for(;t.start+t.length>this._bufferService.cols;)t.length-=this._bufferService.cols,i++;this._model.selectionEnd=[this._model.areSelectionValuesReversed()?t.start:t.start+t.length,i]}}_isCharWordSeparator(e){return 0!==e.getWidth()&&this._optionsService.rawOptions.wordSeparator.indexOf(e.getChars())>=0}_selectLineAt(e){const t=this._bufferService.buffer.getWrappedRangeForLine(e),i={start:{x:0,y:t.first},end:{x:this._bufferService.cols-1,y:t.last}};this._model.selectionStart=[0,t.first],this._model.selectionEnd=void 0,this._model.selectionStartLength=(0,_.getRangeLength)(i,this._bufferService.cols)}};t.SelectionService=g=s([r(3,f.IBufferService),r(4,f.ICoreService),r(5,h.IMouseService),r(6,f.IOptionsService),r(7,h.IRenderService),r(8,h.ICoreBrowserService)],g)},4725:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.ILinkProviderService=t.IThemeService=t.ICharacterJoinerService=t.ISelectionService=t.IRenderService=t.IMouseService=t.ICoreBrowserService=t.ICharSizeService=void 0;const s=i(8343);t.ICharSizeService=(0,s.createDecorator)("CharSizeService"),t.ICoreBrowserService=(0,s.createDecorator)("CoreBrowserService"),t.IMouseService=(0,s.createDecorator)("MouseService"),t.IRenderService=(0,s.createDecorator)("RenderService"),t.ISelectionService=(0,s.createDecorator)("SelectionService"),t.ICharacterJoinerService=(0,s.createDecorator)("CharacterJoinerService"),t.IThemeService=(0,s.createDecorator)("ThemeService"),t.ILinkProviderService=(0,s.createDecorator)("LinkProviderService")},6731:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.ThemeService=t.DEFAULT_ANSI_COLORS=void 0;const n=i(7239),o=i(8055),a=i(8460),h=i(844),c=i(2585),l=o.css.toColor("#ffffff"),d=o.css.toColor("#000000"),_=o.css.toColor("#ffffff"),u=o.css.toColor("#000000"),f={css:"rgba(255, 255, 255, 0.3)",rgba:4294967117};t.DEFAULT_ANSI_COLORS=Object.freeze((()=>{const e=[o.css.toColor("#2e3436"),o.css.toColor("#cc0000"),o.css.toColor("#4e9a06"),o.css.toColor("#c4a000"),o.css.toColor("#3465a4"),o.css.toColor("#75507b"),o.css.toColor("#06989a"),o.css.toColor("#d3d7cf"),o.css.toColor("#555753"),o.css.toColor("#ef2929"),o.css.toColor("#8ae234"),o.css.toColor("#fce94f"),o.css.toColor("#729fcf"),o.css.toColor("#ad7fa8"),o.css.toColor("#34e2e2"),o.css.toColor("#eeeeec")],t=[0,95,135,175,215,255];for(let i=0;i<216;i++){const s=t[i/36%6|0],r=t[i/6%6|0],n=t[i%6];e.push({css:o.channels.toCss(s,r,n),rgba:o.channels.toRgba(s,r,n)})}for(let t=0;t<24;t++){const i=8+10*t;e.push({css:o.channels.toCss(i,i,i),rgba:o.channels.toRgba(i,i,i)})}return e})());let v=t.ThemeService=class extends h.Disposable{get colors(){return this._colors}constructor(e){super(),this._optionsService=e,this._contrastCache=new n.ColorContrastCache,this._halfContrastCache=new n.ColorContrastCache,this._onChangeColors=this.register(new a.EventEmitter),this.onChangeColors=this._onChangeColors.event,this._colors={foreground:l,background:d,cursor:_,cursorAccent:u,selectionForeground:void 0,selectionBackgroundTransparent:f,selectionBackgroundOpaque:o.color.blend(d,f),selectionInactiveBackgroundTransparent:f,selectionInactiveBackgroundOpaque:o.color.blend(d,f),ansi:t.DEFAULT_ANSI_COLORS.slice(),contrastCache:this._contrastCache,halfContrastCache:this._halfContrastCache},this._updateRestoreColors(),this._setTheme(this._optionsService.rawOptions.theme),this.register(this._optionsService.onSpecificOptionChange("minimumContrastRatio",(()=>this._contrastCache.clear()))),this.register(this._optionsService.onSpecificOptionChange("theme",(()=>this._setTheme(this._optionsService.rawOptions.theme))))}_setTheme(e={}){const i=this._colors;if(i.foreground=p(e.foreground,l),i.background=p(e.background,d),i.cursor=p(e.cursor,_),i.cursorAccent=p(e.cursorAccent,u),i.selectionBackgroundTransparent=p(e.selectionBackground,f),i.selectionBackgroundOpaque=o.color.blend(i.background,i.selectionBackgroundTransparent),i.selectionInactiveBackgroundTransparent=p(e.selectionInactiveBackground,i.selectionBackgroundTransparent),i.selectionInactiveBackgroundOpaque=o.color.blend(i.background,i.selectionInactiveBackgroundTransparent),i.selectionForeground=e.selectionForeground?p(e.selectionForeground,o.NULL_COLOR):void 0,i.selectionForeground===o.NULL_COLOR&&(i.selectionForeground=void 0),o.color.isOpaque(i.selectionBackgroundTransparent)){const e=.3;i.selectionBackgroundTransparent=o.color.opacity(i.selectionBackgroundTransparent,e)}if(o.color.isOpaque(i.selectionInactiveBackgroundTransparent)){const e=.3;i.selectionInactiveBackgroundTransparent=o.color.opacity(i.selectionInactiveBackgroundTransparent,e)}if(i.ansi=t.DEFAULT_ANSI_COLORS.slice(),i.ansi[0]=p(e.black,t.DEFAULT_ANSI_COLORS[0]),i.ansi[1]=p(e.red,t.DEFAULT_ANSI_COLORS[1]),i.ansi[2]=p(e.green,t.DEFAULT_ANSI_COLORS[2]),i.ansi[3]=p(e.yellow,t.DEFAULT_ANSI_COLORS[3]),i.ansi[4]=p(e.blue,t.DEFAULT_ANSI_COLORS[4]),i.ansi[5]=p(e.magenta,t.DEFAULT_ANSI_COLORS[5]),i.ansi[6]=p(e.cyan,t.DEFAULT_ANSI_COLORS[6]),i.ansi[7]=p(e.white,t.DEFAULT_ANSI_COLORS[7]),i.ansi[8]=p(e.brightBlack,t.DEFAULT_ANSI_COLORS[8]),i.ansi[9]=p(e.brightRed,t.DEFAULT_ANSI_COLORS[9]),i.ansi[10]=p(e.brightGreen,t.DEFAULT_ANSI_COLORS[10]),i.ansi[11]=p(e.brightYellow,t.DEFAULT_ANSI_COLORS[11]),i.ansi[12]=p(e.brightBlue,t.DEFAULT_ANSI_COLORS[12]),i.ansi[13]=p(e.brightMagenta,t.DEFAULT_ANSI_COLORS[13]),i.ansi[14]=p(e.brightCyan,t.DEFAULT_ANSI_COLORS[14]),i.ansi[15]=p(e.brightWhite,t.DEFAULT_ANSI_COLORS[15]),e.extendedAnsi){const s=Math.min(i.ansi.length-16,e.extendedAnsi.length);for(let r=0;r<s;r++)i.ansi[r+16]=p(e.extendedAnsi[r],t.DEFAULT_ANSI_COLORS[r+16])}this._contrastCache.clear(),this._halfContrastCache.clear(),this._updateRestoreColors(),this._onChangeColors.fire(this.colors)}restoreColor(e){this._restoreColor(e),this._onChangeColors.fire(this.colors)}_restoreColor(e){if(void 0!==e)switch(e){case 256:this._colors.foreground=this._restoreColors.foreground;break;case 257:this._colors.background=this._restoreColors.background;break;case 258:this._colors.cursor=this._restoreColors.cursor;break;default:this._colors.ansi[e]=this._restoreColors.ansi[e]}else for(let e=0;e<this._restoreColors.ansi.length;++e)this._colors.ansi[e]=this._restoreColors.ansi[e]}modifyColors(e){e(this._colors),this._onChangeColors.fire(this.colors)}_updateRestoreColors(){this._restoreColors={foreground:this._colors.foreground,background:this._colors.background,cursor:this._colors.cursor,ansi:this._colors.ansi.slice()}}};function p(e,t){if(void 0!==e)try{return o.css.toColor(e)}catch{}return t}t.ThemeService=v=s([r(0,c.IOptionsService)],v)},6349:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.CircularList=void 0;const s=i(8460),r=i(844);class n extends r.Disposable{constructor(e){super(),this._maxLength=e,this.onDeleteEmitter=this.register(new s.EventEmitter),this.onDelete=this.onDeleteEmitter.event,this.onInsertEmitter=this.register(new s.EventEmitter),this.onInsert=this.onInsertEmitter.event,this.onTrimEmitter=this.register(new s.EventEmitter),this.onTrim=this.onTrimEmitter.event,this._array=new Array(this._maxLength),this._startIndex=0,this._length=0}get maxLength(){return this._maxLength}set maxLength(e){if(this._maxLength===e)return;const t=new Array(e);for(let i=0;i<Math.min(e,this.length);i++)t[i]=this._array[this._getCyclicIndex(i)];this._array=t,this._maxLength=e,this._startIndex=0}get length(){return this._length}set length(e){if(e>this._length)for(let t=this._length;t<e;t++)this._array[t]=void 0;this._length=e}get(e){return this._array[this._getCyclicIndex(e)]}set(e,t){this._array[this._getCyclicIndex(e)]=t}push(e){this._array[this._getCyclicIndex(this._length)]=e,this._length===this._maxLength?(this._startIndex=++this._startIndex%this._maxLength,this.onTrimEmitter.fire(1)):this._length++}recycle(){if(this._length!==this._maxLength)throw new Error("Can only recycle when the buffer is full");return this._startIndex=++this._startIndex%this._maxLength,this.onTrimEmitter.fire(1),this._array[this._getCyclicIndex(this._length-1)]}get isFull(){return this._length===this._maxLength}pop(){return this._array[this._getCyclicIndex(this._length---1)]}splice(e,t,...i){if(t){for(let i=e;i<this._length-t;i++)this._array[this._getCyclicIndex(i)]=this._array[this._getCyclicIndex(i+t)];this._length-=t,this.onDeleteEmitter.fire({index:e,amount:t})}for(let t=this._length-1;t>=e;t--)this._array[this._getCyclicIndex(t+i.length)]=this._array[this._getCyclicIndex(t)];for(let t=0;t<i.length;t++)this._array[this._getCyclicIndex(e+t)]=i[t];if(i.length&&this.onInsertEmitter.fire({index:e,amount:i.length}),this._length+i.length>this._maxLength){const e=this._length+i.length-this._maxLength;this._startIndex+=e,this._length=this._maxLength,this.onTrimEmitter.fire(e)}else this._length+=i.length}trimStart(e){e>this._length&&(e=this._length),this._startIndex+=e,this._length-=e,this.onTrimEmitter.fire(e)}shiftElements(e,t,i){if(!(t<=0)){if(e<0||e>=this._length)throw new Error("start argument out of range");if(e+i<0)throw new Error("Cannot shift elements in list beyond index 0");if(i>0){for(let s=t-1;s>=0;s--)this.set(e+s+i,this.get(e+s));const s=e+t+i-this._length;if(s>0)for(this._length+=s;this._length>this._maxLength;)this._length--,this._startIndex++,this.onTrimEmitter.fire(1)}else for(let s=0;s<t;s++)this.set(e+s+i,this.get(e+s))}}_getCyclicIndex(e){return(this._startIndex+e)%this._maxLength}}t.CircularList=n},1439:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.clone=void 0,t.clone=function e(t,i=5){if("object"!=typeof t)return t;const s=Array.isArray(t)?[]:{};for(const r in t)s[r]=i<=1?t[r]:t[r]&&e(t[r],i-1);return s}},8055:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.contrastRatio=t.toPaddedHex=t.rgba=t.rgb=t.css=t.color=t.channels=t.NULL_COLOR=void 0;let i=0,s=0,r=0,n=0;var o,a,h,c,l;function d(e){const t=e.toString(16);return t.length<2?"0"+t:t}function _(e,t){return e<t?(t+.05)/(e+.05):(e+.05)/(t+.05)}t.NULL_COLOR={css:"#00000000",rgba:0},function(e){e.toCss=function(e,t,i,s){return void 0!==s?`#${d(e)}${d(t)}${d(i)}${d(s)}`:`#${d(e)}${d(t)}${d(i)}`},e.toRgba=function(e,t,i,s=255){return(e<<24|t<<16|i<<8|s)>>>0},e.toColor=function(t,i,s,r){return{css:e.toCss(t,i,s,r),rgba:e.toRgba(t,i,s,r)}}}(o||(t.channels=o={})),function(e){function t(e,t){return n=Math.round(255*t),[i,s,r]=l.toChannels(e.rgba),{css:o.toCss(i,s,r,n),rgba:o.toRgba(i,s,r,n)}}e.blend=function(e,t){if(n=(255&t.rgba)/255,1===n)return{css:t.css,rgba:t.rgba};const a=t.rgba>>24&255,h=t.rgba>>16&255,c=t.rgba>>8&255,l=e.rgba>>24&255,d=e.rgba>>16&255,_=e.rgba>>8&255;return i=l+Math.round((a-l)*n),s=d+Math.round((h-d)*n),r=_+Math.round((c-_)*n),{css:o.toCss(i,s,r),rgba:o.toRgba(i,s,r)}},e.isOpaque=function(e){return 255==(255&e.rgba)},e.ensureContrastRatio=function(e,t,i){const s=l.ensureContrastRatio(e.rgba,t.rgba,i);if(s)return o.toColor(s>>24&255,s>>16&255,s>>8&255)},e.opaque=function(e){const t=(255|e.rgba)>>>0;return[i,s,r]=l.toChannels(t),{css:o.toCss(i,s,r),rgba:t}},e.opacity=t,e.multiplyOpacity=function(e,i){return n=255&e.rgba,t(e,n*i/255)},e.toColorRGB=function(e){return[e.rgba>>24&255,e.rgba>>16&255,e.rgba>>8&255]}}(a||(t.color=a={})),function(e){let t,a;try{const e=document.createElement("canvas");e.width=1,e.height=1;const i=e.getContext("2d",{willReadFrequently:!0});i&&(t=i,t.globalCompositeOperation="copy",a=t.createLinearGradient(0,0,1,1))}catch{}e.toColor=function(e){if(e.match(/#[\da-f]{3,8}/i))switch(e.length){case 4:return i=parseInt(e.slice(1,2).repeat(2),16),s=parseInt(e.slice(2,3).repeat(2),16),r=parseInt(e.slice(3,4).repeat(2),16),o.toColor(i,s,r);case 5:return i=parseInt(e.slice(1,2).repeat(2),16),s=parseInt(e.slice(2,3).repeat(2),16),r=parseInt(e.slice(3,4).repeat(2),16),n=parseInt(e.slice(4,5).repeat(2),16),o.toColor(i,s,r,n);case 7:return{css:e,rgba:(parseInt(e.slice(1),16)<<8|255)>>>0};case 9:return{css:e,rgba:parseInt(e.slice(1),16)>>>0}}const h=e.match(/rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*(,\s*(0|1|\d?\.(\d+))\s*)?\)/);if(h)return i=parseInt(h[1]),s=parseInt(h[2]),r=parseInt(h[3]),n=Math.round(255*(void 0===h[5]?1:parseFloat(h[5]))),o.toColor(i,s,r,n);if(!t||!a)throw new Error("css.toColor: Unsupported css format");if(t.fillStyle=a,t.fillStyle=e,"string"!=typeof t.fillStyle)throw new Error("css.toColor: Unsupported css format");if(t.fillRect(0,0,1,1),[i,s,r,n]=t.getImageData(0,0,1,1).data,255!==n)throw new Error("css.toColor: Unsupported css format");return{rgba:o.toRgba(i,s,r,n),css:e}}}(h||(t.css=h={})),function(e){function t(e,t,i){const s=e/255,r=t/255,n=i/255;return.2126*(s<=.03928?s/12.92:Math.pow((s+.055)/1.055,2.4))+.7152*(r<=.03928?r/12.92:Math.pow((r+.055)/1.055,2.4))+.0722*(n<=.03928?n/12.92:Math.pow((n+.055)/1.055,2.4))}e.relativeLuminance=function(e){return t(e>>16&255,e>>8&255,255&e)},e.relativeLuminance2=t}(c||(t.rgb=c={})),function(e){function t(e,t,i){const s=e>>24&255,r=e>>16&255,n=e>>8&255;let o=t>>24&255,a=t>>16&255,h=t>>8&255,l=_(c.relativeLuminance2(o,a,h),c.relativeLuminance2(s,r,n));for(;l<i&&(o>0||a>0||h>0);)o-=Math.max(0,Math.ceil(.1*o)),a-=Math.max(0,Math.ceil(.1*a)),h-=Math.max(0,Math.ceil(.1*h)),l=_(c.relativeLuminance2(o,a,h),c.relativeLuminance2(s,r,n));return(o<<24|a<<16|h<<8|255)>>>0}function a(e,t,i){const s=e>>24&255,r=e>>16&255,n=e>>8&255;let o=t>>24&255,a=t>>16&255,h=t>>8&255,l=_(c.relativeLuminance2(o,a,h),c.relativeLuminance2(s,r,n));for(;l<i&&(o<255||a<255||h<255);)o=Math.min(255,o+Math.ceil(.1*(255-o))),a=Math.min(255,a+Math.ceil(.1*(255-a))),h=Math.min(255,h+Math.ceil(.1*(255-h))),l=_(c.relativeLuminance2(o,a,h),c.relativeLuminance2(s,r,n));return(o<<24|a<<16|h<<8|255)>>>0}e.blend=function(e,t){if(n=(255&t)/255,1===n)return t;const a=t>>24&255,h=t>>16&255,c=t>>8&255,l=e>>24&255,d=e>>16&255,_=e>>8&255;return i=l+Math.round((a-l)*n),s=d+Math.round((h-d)*n),r=_+Math.round((c-_)*n),o.toRgba(i,s,r)},e.ensureContrastRatio=function(e,i,s){const r=c.relativeLuminance(e>>8),n=c.relativeLuminance(i>>8);if(_(r,n)<s){if(n<r){const n=t(e,i,s),o=_(r,c.relativeLuminance(n>>8));if(o<s){const t=a(e,i,s);return o>_(r,c.relativeLuminance(t>>8))?n:t}return n}const o=a(e,i,s),h=_(r,c.relativeLuminance(o>>8));if(h<s){const n=t(e,i,s);return h>_(r,c.relativeLuminance(n>>8))?o:n}return o}},e.reduceLuminance=t,e.increaseLuminance=a,e.toChannels=function(e){return[e>>24&255,e>>16&255,e>>8&255,255&e]}}(l||(t.rgba=l={})),t.toPaddedHex=d,t.contrastRatio=_},8969:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.CoreTerminal=void 0;const s=i(844),r=i(2585),n=i(4348),o=i(7866),a=i(744),h=i(7302),c=i(6975),l=i(8460),d=i(1753),_=i(1480),u=i(7994),f=i(9282),v=i(5435),p=i(5981),g=i(2660);let m=!1;class S extends s.Disposable{get onScroll(){return this._onScrollApi||(this._onScrollApi=this.register(new l.EventEmitter),this._onScroll.event((e=>{this._onScrollApi?.fire(e.position)}))),this._onScrollApi.event}get cols(){return this._bufferService.cols}get rows(){return this._bufferService.rows}get buffers(){return this._bufferService.buffers}get options(){return this.optionsService.options}set options(e){for(const t in e)this.optionsService.options[t]=e[t]}constructor(e){super(),this._windowsWrappingHeuristics=this.register(new s.MutableDisposable),this._onBinary=this.register(new l.EventEmitter),this.onBinary=this._onBinary.event,this._onData=this.register(new l.EventEmitter),this.onData=this._onData.event,this._onLineFeed=this.register(new l.EventEmitter),this.onLineFeed=this._onLineFeed.event,this._onResize=this.register(new l.EventEmitter),this.onResize=this._onResize.event,this._onWriteParsed=this.register(new l.EventEmitter),this.onWriteParsed=this._onWriteParsed.event,this._onScroll=this.register(new l.EventEmitter),this._instantiationService=new n.InstantiationService,this.optionsService=this.register(new h.OptionsService(e)),this._instantiationService.setService(r.IOptionsService,this.optionsService),this._bufferService=this.register(this._instantiationService.createInstance(a.BufferService)),this._instantiationService.setService(r.IBufferService,this._bufferService),this._logService=this.register(this._instantiationService.createInstance(o.LogService)),this._instantiationService.setService(r.ILogService,this._logService),this.coreService=this.register(this._instantiationService.createInstance(c.CoreService)),this._instantiationService.setService(r.ICoreService,this.coreService),this.coreMouseService=this.register(this._instantiationService.createInstance(d.CoreMouseService)),this._instantiationService.setService(r.ICoreMouseService,this.coreMouseService),this.unicodeService=this.register(this._instantiationService.createInstance(_.UnicodeService)),this._instantiationService.setService(r.IUnicodeService,this.unicodeService),this._charsetService=this._instantiationService.createInstance(u.CharsetService),this._instantiationService.setService(r.ICharsetService,this._charsetService),this._oscLinkService=this._instantiationService.createInstance(g.OscLinkService),this._instantiationService.setService(r.IOscLinkService,this._oscLinkService),this._inputHandler=this.register(new v.InputHandler(this._bufferService,this._charsetService,this.coreService,this._logService,this.optionsService,this._oscLinkService,this.coreMouseService,this.unicodeService)),this.register((0,l.forwardEvent)(this._inputHandler.onLineFeed,this._onLineFeed)),this.register(this._inputHandler),this.register((0,l.forwardEvent)(this._bufferService.onResize,this._onResize)),this.register((0,l.forwardEvent)(this.coreService.onData,this._onData)),this.register((0,l.forwardEvent)(this.coreService.onBinary,this._onBinary)),this.register(this.coreService.onRequestScrollToBottom((()=>this.scrollToBottom()))),this.register(this.coreService.onUserInput((()=>this._writeBuffer.handleUserInput()))),this.register(this.optionsService.onMultipleOptionChange(["windowsMode","windowsPty"],(()=>this._handleWindowsPtyOptionChange()))),this.register(this._bufferService.onScroll((e=>{this._onScroll.fire({position:this._bufferService.buffer.ydisp,source:0}),this._inputHandler.markRangeDirty(this._bufferService.buffer.scrollTop,this._bufferService.buffer.scrollBottom)}))),this.register(this._inputHandler.onScroll((e=>{this._onScroll.fire({position:this._bufferService.buffer.ydisp,source:0}),this._inputHandler.markRangeDirty(this._bufferService.buffer.scrollTop,this._bufferService.buffer.scrollBottom)}))),this._writeBuffer=this.register(new p.WriteBuffer(((e,t)=>this._inputHandler.parse(e,t)))),this.register((0,l.forwardEvent)(this._writeBuffer.onWriteParsed,this._onWriteParsed))}write(e,t){this._writeBuffer.write(e,t)}writeSync(e,t){this._logService.logLevel<=r.LogLevelEnum.WARN&&!m&&(this._logService.warn("writeSync is unreliable and will be removed soon."),m=!0),this._writeBuffer.writeSync(e,t)}input(e,t=!0){this.coreService.triggerDataEvent(e,t)}resize(e,t){isNaN(e)||isNaN(t)||(e=Math.max(e,a.MINIMUM_COLS),t=Math.max(t,a.MINIMUM_ROWS),this._bufferService.resize(e,t))}scroll(e,t=!1){this._bufferService.scroll(e,t)}scrollLines(e,t,i){this._bufferService.scrollLines(e,t,i)}scrollPages(e){this.scrollLines(e*(this.rows-1))}scrollToTop(){this.scrollLines(-this._bufferService.buffer.ydisp)}scrollToBottom(){this.scrollLines(this._bufferService.buffer.ybase-this._bufferService.buffer.ydisp)}scrollToLine(e){const t=e-this._bufferService.buffer.ydisp;0!==t&&this.scrollLines(t)}registerEscHandler(e,t){return this._inputHandler.registerEscHandler(e,t)}registerDcsHandler(e,t){return this._inputHandler.registerDcsHandler(e,t)}registerCsiHandler(e,t){return this._inputHandler.registerCsiHandler(e,t)}registerOscHandler(e,t){return this._inputHandler.registerOscHandler(e,t)}_setup(){this._handleWindowsPtyOptionChange()}reset(){this._inputHandler.reset(),this._bufferService.reset(),this._charsetService.reset(),this.coreService.reset(),this.coreMouseService.reset()}_handleWindowsPtyOptionChange(){let e=!1;const t=this.optionsService.rawOptions.windowsPty;t&&void 0!==t.buildNumber&&void 0!==t.buildNumber?e=!!("conpty"===t.backend&&t.buildNumber<21376):this.optionsService.rawOptions.windowsMode&&(e=!0),e?this._enableWindowsWrappingHeuristics():this._windowsWrappingHeuristics.clear()}_enableWindowsWrappingHeuristics(){if(!this._windowsWrappingHeuristics.value){const e=[];e.push(this.onLineFeed(f.updateWindowsModeWrappedState.bind(null,this._bufferService))),e.push(this.registerCsiHandler({final:"H"},(()=>((0,f.updateWindowsModeWrappedState)(this._bufferService),!1)))),this._windowsWrappingHeuristics.value=(0,s.toDisposable)((()=>{for(const t of e)t.dispose()}))}}}t.CoreTerminal=S},8460:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.runAndSubscribe=t.forwardEvent=t.EventEmitter=void 0,t.EventEmitter=class{constructor(){this._listeners=[],this._disposed=!1}get event(){return this._event||(this._event=e=>(this._listeners.push(e),{dispose:()=>{if(!this._disposed)for(let t=0;t<this._listeners.length;t++)if(this._listeners[t]===e)return void this._listeners.splice(t,1)}})),this._event}fire(e,t){const i=[];for(let e=0;e<this._listeners.length;e++)i.push(this._listeners[e]);for(let s=0;s<i.length;s++)i[s].call(void 0,e,t)}dispose(){this.clearListeners(),this._disposed=!0}clearListeners(){this._listeners&&(this._listeners.length=0)}},t.forwardEvent=function(e,t){return e((e=>t.fire(e)))},t.runAndSubscribe=function(e,t){return t(void 0),e((e=>t(e)))}},5435:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.InputHandler=t.WindowsOptionsReportType=void 0;const n=i(2584),o=i(7116),a=i(2015),h=i(844),c=i(482),l=i(8437),d=i(8460),_=i(643),u=i(511),f=i(3734),v=i(2585),p=i(1480),g=i(6242),m=i(6351),S=i(5941),C={"(":0,")":1,"*":2,"+":3,"-":1,".":2},b=131072;function w(e,t){if(e>24)return t.setWinLines||!1;switch(e){case 1:return!!t.restoreWin;case 2:return!!t.minimizeWin;case 3:return!!t.setWinPosition;case 4:return!!t.setWinSizePixels;case 5:return!!t.raiseWin;case 6:return!!t.lowerWin;case 7:return!!t.refreshWin;case 8:return!!t.setWinSizeChars;case 9:return!!t.maximizeWin;case 10:return!!t.fullscreenWin;case 11:return!!t.getWinState;case 13:return!!t.getWinPosition;case 14:return!!t.getWinSizePixels;case 15:return!!t.getScreenSizePixels;case 16:return!!t.getCellSizePixels;case 18:return!!t.getWinSizeChars;case 19:return!!t.getScreenSizeChars;case 20:return!!t.getIconTitle;case 21:return!!t.getWinTitle;case 22:return!!t.pushTitle;case 23:return!!t.popTitle;case 24:return!!t.setWinLines}return!1}var y;!function(e){e[e.GET_WIN_SIZE_PIXELS=0]="GET_WIN_SIZE_PIXELS",e[e.GET_CELL_SIZE_PIXELS=1]="GET_CELL_SIZE_PIXELS"}(y||(t.WindowsOptionsReportType=y={}));let E=0;class k extends h.Disposable{getAttrData(){return this._curAttrData}constructor(e,t,i,s,r,h,_,f,v=new a.EscapeSequenceParser){super(),this._bufferService=e,this._charsetService=t,this._coreService=i,this._logService=s,this._optionsService=r,this._oscLinkService=h,this._coreMouseService=_,this._unicodeService=f,this._parser=v,this._parseBuffer=new Uint32Array(4096),this._stringDecoder=new c.StringToUtf32,this._utf8Decoder=new c.Utf8ToUtf32,this._workCell=new u.CellData,this._windowTitle="",this._iconName="",this._windowTitleStack=[],this._iconNameStack=[],this._curAttrData=l.DEFAULT_ATTR_DATA.clone(),this._eraseAttrDataInternal=l.DEFAULT_ATTR_DATA.clone(),this._onRequestBell=this.register(new d.EventEmitter),this.onRequestBell=this._onRequestBell.event,this._onRequestRefreshRows=this.register(new d.EventEmitter),this.onRequestRefreshRows=this._onRequestRefreshRows.event,this._onRequestReset=this.register(new d.EventEmitter),this.onRequestReset=this._onRequestReset.event,this._onRequestSendFocus=this.register(new d.EventEmitter),this.onRequestSendFocus=this._onRequestSendFocus.event,this._onRequestSyncScrollBar=this.register(new d.EventEmitter),this.onRequestSyncScrollBar=this._onRequestSyncScrollBar.event,this._onRequestWindowsOptionsReport=this.register(new d.EventEmitter),this.onRequestWindowsOptionsReport=this._onRequestWindowsOptionsReport.event,this._onA11yChar=this.register(new d.EventEmitter),this.onA11yChar=this._onA11yChar.event,this._onA11yTab=this.register(new d.EventEmitter),this.onA11yTab=this._onA11yTab.event,this._onCursorMove=this.register(new d.EventEmitter),this.onCursorMove=this._onCursorMove.event,this._onLineFeed=this.register(new d.EventEmitter),this.onLineFeed=this._onLineFeed.event,this._onScroll=this.register(new d.EventEmitter),this.onScroll=this._onScroll.event,this._onTitleChange=this.register(new d.EventEmitter),this.onTitleChange=this._onTitleChange.event,this._onColor=this.register(new d.EventEmitter),this.onColor=this._onColor.event,this._parseStack={paused:!1,cursorStartX:0,cursorStartY:0,decodedLength:0,position:0},this._specialColors=[256,257,258],this.register(this._parser),this._dirtyRowTracker=new L(this._bufferService),this._activeBuffer=this._bufferService.buffer,this.register(this._bufferService.buffers.onBufferActivate((e=>this._activeBuffer=e.activeBuffer))),this._parser.setCsiHandlerFallback(((e,t)=>{this._logService.debug("Unknown CSI code: ",{identifier:this._parser.identToString(e),params:t.toArray()})})),this._parser.setEscHandlerFallback((e=>{this._logService.debug("Unknown ESC code: ",{identifier:this._parser.identToString(e)})})),this._parser.setExecuteHandlerFallback((e=>{this._logService.debug("Unknown EXECUTE code: ",{code:e})})),this._parser.setOscHandlerFallback(((e,t,i)=>{this._logService.debug("Unknown OSC code: ",{identifier:e,action:t,data:i})})),this._parser.setDcsHandlerFallback(((e,t,i)=>{"HOOK"===t&&(i=i.toArray()),this._logService.debug("Unknown DCS code: ",{identifier:this._parser.identToString(e),action:t,payload:i})})),this._parser.setPrintHandler(((e,t,i)=>this.print(e,t,i))),this._parser.registerCsiHandler({final:"@"},(e=>this.insertChars(e))),this._parser.registerCsiHandler({intermediates:" ",final:"@"},(e=>this.scrollLeft(e))),this._parser.registerCsiHandler({final:"A"},(e=>this.cursorUp(e))),this._parser.registerCsiHandler({intermediates:" ",final:"A"},(e=>this.scrollRight(e))),this._parser.registerCsiHandler({final:"B"},(e=>this.cursorDown(e))),this._parser.registerCsiHandler({final:"C"},(e=>this.cursorForward(e))),this._parser.registerCsiHandler({final:"D"},(e=>this.cursorBackward(e))),this._parser.registerCsiHandler({final:"E"},(e=>this.cursorNextLine(e))),this._parser.registerCsiHandler({final:"F"},(e=>this.cursorPrecedingLine(e))),this._parser.registerCsiHandler({final:"G"},(e=>this.cursorCharAbsolute(e))),this._parser.registerCsiHandler({final:"H"},(e=>this.cursorPosition(e))),this._parser.registerCsiHandler({final:"I"},(e=>this.cursorForwardTab(e))),this._parser.registerCsiHandler({final:"J"},(e=>this.eraseInDisplay(e,!1))),this._parser.registerCsiHandler({prefix:"?",final:"J"},(e=>this.eraseInDisplay(e,!0))),this._parser.registerCsiHandler({final:"K"},(e=>this.eraseInLine(e,!1))),this._parser.registerCsiHandler({prefix:"?",final:"K"},(e=>this.eraseInLine(e,!0))),this._parser.registerCsiHandler({final:"L"},(e=>this.insertLines(e))),this._parser.registerCsiHandler({final:"M"},(e=>this.deleteLines(e))),this._parser.registerCsiHandler({final:"P"},(e=>this.deleteChars(e))),this._parser.registerCsiHandler({final:"S"},(e=>this.scrollUp(e))),this._parser.registerCsiHandler({final:"T"},(e=>this.scrollDown(e))),this._parser.registerCsiHandler({final:"X"},(e=>this.eraseChars(e))),this._parser.registerCsiHandler({final:"Z"},(e=>this.cursorBackwardTab(e))),this._parser.registerCsiHandler({final:"`"},(e=>this.charPosAbsolute(e))),this._parser.registerCsiHandler({final:"a"},(e=>this.hPositionRelative(e))),this._parser.registerCsiHandler({final:"b"},(e=>this.repeatPrecedingCharacter(e))),this._parser.registerCsiHandler({final:"c"},(e=>this.sendDeviceAttributesPrimary(e))),this._parser.registerCsiHandler({prefix:">",final:"c"},(e=>this.sendDeviceAttributesSecondary(e))),this._parser.registerCsiHandler({final:"d"},(e=>this.linePosAbsolute(e))),this._parser.registerCsiHandler({final:"e"},(e=>this.vPositionRelative(e))),this._parser.registerCsiHandler({final:"f"},(e=>this.hVPosition(e))),this._parser.registerCsiHandler({final:"g"},(e=>this.tabClear(e))),this._parser.registerCsiHandler({final:"h"},(e=>this.setMode(e))),this._parser.registerCsiHandler({prefix:"?",final:"h"},(e=>this.setModePrivate(e))),this._parser.registerCsiHandler({final:"l"},(e=>this.resetMode(e))),this._parser.registerCsiHandler({prefix:"?",final:"l"},(e=>this.resetModePrivate(e))),this._parser.registerCsiHandler({final:"m"},(e=>this.charAttributes(e))),this._parser.registerCsiHandler({final:"n"},(e=>this.deviceStatus(e))),this._parser.registerCsiHandler({prefix:"?",final:"n"},(e=>this.deviceStatusPrivate(e))),this._parser.registerCsiHandler({intermediates:"!",final:"p"},(e=>this.softReset(e))),this._parser.registerCsiHandler({intermediates:" ",final:"q"},(e=>this.setCursorStyle(e))),this._parser.registerCsiHandler({final:"r"},(e=>this.setScrollRegion(e))),this._parser.registerCsiHandler({final:"s"},(e=>this.saveCursor(e))),this._parser.registerCsiHandler({final:"t"},(e=>this.windowOptions(e))),this._parser.registerCsiHandler({final:"u"},(e=>this.restoreCursor(e))),this._parser.registerCsiHandler({intermediates:"'",final:"}"},(e=>this.insertColumns(e))),this._parser.registerCsiHandler({intermediates:"'",final:"~"},(e=>this.deleteColumns(e))),this._parser.registerCsiHandler({intermediates:'"',final:"q"},(e=>this.selectProtected(e))),this._parser.registerCsiHandler({intermediates:"$",final:"p"},(e=>this.requestMode(e,!0))),this._parser.registerCsiHandler({prefix:"?",intermediates:"$",final:"p"},(e=>this.requestMode(e,!1))),this._parser.setExecuteHandler(n.C0.BEL,(()=>this.bell())),this._parser.setExecuteHandler(n.C0.LF,(()=>this.lineFeed())),this._parser.setExecuteHandler(n.C0.VT,(()=>this.lineFeed())),this._parser.setExecuteHandler(n.C0.FF,(()=>this.lineFeed())),this._parser.setExecuteHandler(n.C0.CR,(()=>this.carriageReturn())),this._parser.setExecuteHandler(n.C0.BS,(()=>this.backspace())),this._parser.setExecuteHandler(n.C0.HT,(()=>this.tab())),this._parser.setExecuteHandler(n.C0.SO,(()=>this.shiftOut())),this._parser.setExecuteHandler(n.C0.SI,(()=>this.shiftIn())),this._parser.setExecuteHandler(n.C1.IND,(()=>this.index())),this._parser.setExecuteHandler(n.C1.NEL,(()=>this.nextLine())),this._parser.setExecuteHandler(n.C1.HTS,(()=>this.tabSet())),this._parser.registerOscHandler(0,new g.OscHandler((e=>(this.setTitle(e),this.setIconName(e),!0)))),this._parser.registerOscHandler(1,new g.OscHandler((e=>this.setIconName(e)))),this._parser.registerOscHandler(2,new g.OscHandler((e=>this.setTitle(e)))),this._parser.registerOscHandler(4,new g.OscHandler((e=>this.setOrReportIndexedColor(e)))),this._parser.registerOscHandler(8,new g.OscHandler((e=>this.setHyperlink(e)))),this._parser.registerOscHandler(10,new g.OscHandler((e=>this.setOrReportFgColor(e)))),this._parser.registerOscHandler(11,new g.OscHandler((e=>this.setOrReportBgColor(e)))),this._parser.registerOscHandler(12,new g.OscHandler((e=>this.setOrReportCursorColor(e)))),this._parser.registerOscHandler(104,new g.OscHandler((e=>this.restoreIndexedColor(e)))),this._parser.registerOscHandler(110,new g.OscHandler((e=>this.restoreFgColor(e)))),this._parser.registerOscHandler(111,new g.OscHandler((e=>this.restoreBgColor(e)))),this._parser.registerOscHandler(112,new g.OscHandler((e=>this.restoreCursorColor(e)))),this._parser.registerEscHandler({final:"7"},(()=>this.saveCursor())),this._parser.registerEscHandler({final:"8"},(()=>this.restoreCursor())),this._parser.registerEscHandler({final:"D"},(()=>this.index())),this._parser.registerEscHandler({final:"E"},(()=>this.nextLine())),this._parser.registerEscHandler({final:"H"},(()=>this.tabSet())),this._parser.registerEscHandler({final:"M"},(()=>this.reverseIndex())),this._parser.registerEscHandler({final:"="},(()=>this.keypadApplicationMode())),this._parser.registerEscHandler({final:">"},(()=>this.keypadNumericMode())),this._parser.registerEscHandler({final:"c"},(()=>this.fullReset())),this._parser.registerEscHandler({final:"n"},(()=>this.setgLevel(2))),this._parser.registerEscHandler({final:"o"},(()=>this.setgLevel(3))),this._parser.registerEscHandler({final:"|"},(()=>this.setgLevel(3))),this._parser.registerEscHandler({final:"}"},(()=>this.setgLevel(2))),this._parser.registerEscHandler({final:"~"},(()=>this.setgLevel(1))),this._parser.registerEscHandler({intermediates:"%",final:"@"},(()=>this.selectDefaultCharset())),this._parser.registerEscHandler({intermediates:"%",final:"G"},(()=>this.selectDefaultCharset()));for(const e in o.CHARSETS)this._parser.registerEscHandler({intermediates:"(",final:e},(()=>this.selectCharset("("+e))),this._parser.registerEscHandler({intermediates:")",final:e},(()=>this.selectCharset(")"+e))),this._parser.registerEscHandler({intermediates:"*",final:e},(()=>this.selectCharset("*"+e))),this._parser.registerEscHandler({intermediates:"+",final:e},(()=>this.selectCharset("+"+e))),this._parser.registerEscHandler({intermediates:"-",final:e},(()=>this.selectCharset("-"+e))),this._parser.registerEscHandler({intermediates:".",final:e},(()=>this.selectCharset("."+e))),this._parser.registerEscHandler({intermediates:"/",final:e},(()=>this.selectCharset("/"+e)));this._parser.registerEscHandler({intermediates:"#",final:"8"},(()=>this.screenAlignmentPattern())),this._parser.setErrorHandler((e=>(this._logService.error("Parsing error: ",e),e))),this._parser.registerDcsHandler({intermediates:"$",final:"q"},new m.DcsHandler(((e,t)=>this.requestStatusString(e,t))))}_preserveStack(e,t,i,s){this._parseStack.paused=!0,this._parseStack.cursorStartX=e,this._parseStack.cursorStartY=t,this._parseStack.decodedLength=i,this._parseStack.position=s}_logSlowResolvingAsync(e){this._logService.logLevel<=v.LogLevelEnum.WARN&&Promise.race([e,new Promise(((e,t)=>setTimeout((()=>t("#SLOW_TIMEOUT")),5e3)))]).catch((e=>{if("#SLOW_TIMEOUT"!==e)throw e;console.warn("async parser handler taking longer than 5000 ms")}))}_getCurrentLinkId(){return this._curAttrData.extended.urlId}parse(e,t){let i,s=this._activeBuffer.x,r=this._activeBuffer.y,n=0;const o=this._parseStack.paused;if(o){if(i=this._parser.parse(this._parseBuffer,this._parseStack.decodedLength,t))return this._logSlowResolvingAsync(i),i;s=this._parseStack.cursorStartX,r=this._parseStack.cursorStartY,this._parseStack.paused=!1,e.length>b&&(n=this._parseStack.position+b)}if(this._logService.logLevel<=v.LogLevelEnum.DEBUG&&this._logService.debug("parsing data"+("string"==typeof e?` "${e}"`:` "${Array.prototype.map.call(e,(e=>String.fromCharCode(e))).join("")}"`),"string"==typeof e?e.split("").map((e=>e.charCodeAt(0))):e),this._parseBuffer.length<e.length&&this._parseBuffer.length<b&&(this._parseBuffer=new Uint32Array(Math.min(e.length,b))),o||this._dirtyRowTracker.clearRange(),e.length>b)for(let t=n;t<e.length;t+=b){const n=t+b<e.length?t+b:e.length,o="string"==typeof e?this._stringDecoder.decode(e.substring(t,n),this._parseBuffer):this._utf8Decoder.decode(e.subarray(t,n),this._parseBuffer);if(i=this._parser.parse(this._parseBuffer,o))return this._preserveStack(s,r,o,t),this._logSlowResolvingAsync(i),i}else if(!o){const t="string"==typeof e?this._stringDecoder.decode(e,this._parseBuffer):this._utf8Decoder.decode(e,this._parseBuffer);if(i=this._parser.parse(this._parseBuffer,t))return this._preserveStack(s,r,t,0),this._logSlowResolvingAsync(i),i}this._activeBuffer.x===s&&this._activeBuffer.y===r||this._onCursorMove.fire();const a=this._dirtyRowTracker.end+(this._bufferService.buffer.ybase-this._bufferService.buffer.ydisp),h=this._dirtyRowTracker.start+(this._bufferService.buffer.ybase-this._bufferService.buffer.ydisp);h<this._bufferService.rows&&this._onRequestRefreshRows.fire(Math.min(h,this._bufferService.rows-1),Math.min(a,this._bufferService.rows-1))}print(e,t,i){let s,r;const n=this._charsetService.charset,o=this._optionsService.rawOptions.screenReaderMode,a=this._bufferService.cols,h=this._coreService.decPrivateModes.wraparound,d=this._coreService.modes.insertMode,u=this._curAttrData;let f=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y);this._dirtyRowTracker.markDirty(this._activeBuffer.y),this._activeBuffer.x&&i-t>0&&2===f.getWidth(this._activeBuffer.x-1)&&f.setCellFromCodepoint(this._activeBuffer.x-1,0,1,u);let v=this._parser.precedingJoinState;for(let g=t;g<i;++g){if(s=e[g],s<127&&n){const e=n[String.fromCharCode(s)];e&&(s=e.charCodeAt(0))}const t=this._unicodeService.charProperties(s,v);r=p.UnicodeService.extractWidth(t);const i=p.UnicodeService.extractShouldJoin(t),m=i?p.UnicodeService.extractWidth(v):0;if(v=t,o&&this._onA11yChar.fire((0,c.stringFromCodePoint)(s)),this._getCurrentLinkId()&&this._oscLinkService.addLineToLink(this._getCurrentLinkId(),this._activeBuffer.ybase+this._activeBuffer.y),this._activeBuffer.x+r-m>a)if(h){const e=f;let t=this._activeBuffer.x-m;for(this._activeBuffer.x=m,this._activeBuffer.y++,this._activeBuffer.y===this._activeBuffer.scrollBottom+1?(this._activeBuffer.y--,this._bufferService.scroll(this._eraseAttrData(),!0)):(this._activeBuffer.y>=this._bufferService.rows&&(this._activeBuffer.y=this._bufferService.rows-1),this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y).isWrapped=!0),f=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y),m>0&&f instanceof l.BufferLine&&f.copyCellsFrom(e,t,0,m,!1);t<a;)e.setCellFromCodepoint(t++,0,1,u)}else if(this._activeBuffer.x=a-1,2===r)continue;if(i&&this._activeBuffer.x){const e=f.getWidth(this._activeBuffer.x-1)?1:2;f.addCodepointToCell(this._activeBuffer.x-e,s,r);for(let e=r-m;--e>=0;)f.setCellFromCodepoint(this._activeBuffer.x++,0,0,u)}else if(d&&(f.insertCells(this._activeBuffer.x,r-m,this._activeBuffer.getNullCell(u)),2===f.getWidth(a-1)&&f.setCellFromCodepoint(a-1,_.NULL_CELL_CODE,_.NULL_CELL_WIDTH,u)),f.setCellFromCodepoint(this._activeBuffer.x++,s,r,u),r>0)for(;--r;)f.setCellFromCodepoint(this._activeBuffer.x++,0,0,u)}this._parser.precedingJoinState=v,this._activeBuffer.x<a&&i-t>0&&0===f.getWidth(this._activeBuffer.x)&&!f.hasContent(this._activeBuffer.x)&&f.setCellFromCodepoint(this._activeBuffer.x,0,1,u),this._dirtyRowTracker.markDirty(this._activeBuffer.y)}registerCsiHandler(e,t){return"t"!==e.final||e.prefix||e.intermediates?this._parser.registerCsiHandler(e,t):this._parser.registerCsiHandler(e,(e=>!w(e.params[0],this._optionsService.rawOptions.windowOptions)||t(e)))}registerDcsHandler(e,t){return this._parser.registerDcsHandler(e,new m.DcsHandler(t))}registerEscHandler(e,t){return this._parser.registerEscHandler(e,t)}registerOscHandler(e,t){return this._parser.registerOscHandler(e,new g.OscHandler(t))}bell(){return this._onRequestBell.fire(),!0}lineFeed(){return this._dirtyRowTracker.markDirty(this._activeBuffer.y),this._optionsService.rawOptions.convertEol&&(this._activeBuffer.x=0),this._activeBuffer.y++,this._activeBuffer.y===this._activeBuffer.scrollBottom+1?(this._activeBuffer.y--,this._bufferService.scroll(this._eraseAttrData())):this._activeBuffer.y>=this._bufferService.rows?this._activeBuffer.y=this._bufferService.rows-1:this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y).isWrapped=!1,this._activeBuffer.x>=this._bufferService.cols&&this._activeBuffer.x--,this._dirtyRowTracker.markDirty(this._activeBuffer.y),this._onLineFeed.fire(),!0}carriageReturn(){return this._activeBuffer.x=0,!0}backspace(){if(!this._coreService.decPrivateModes.reverseWraparound)return this._restrictCursor(),this._activeBuffer.x>0&&this._activeBuffer.x--,!0;if(this._restrictCursor(this._bufferService.cols),this._activeBuffer.x>0)this._activeBuffer.x--;else if(0===this._activeBuffer.x&&this._activeBuffer.y>this._activeBuffer.scrollTop&&this._activeBuffer.y<=this._activeBuffer.scrollBottom&&this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y)?.isWrapped){this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y).isWrapped=!1,this._activeBuffer.y--,this._activeBuffer.x=this._bufferService.cols-1;const e=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y);e.hasWidth(this._activeBuffer.x)&&!e.hasContent(this._activeBuffer.x)&&this._activeBuffer.x--}return this._restrictCursor(),!0}tab(){if(this._activeBuffer.x>=this._bufferService.cols)return!0;const e=this._activeBuffer.x;return this._activeBuffer.x=this._activeBuffer.nextStop(),this._optionsService.rawOptions.screenReaderMode&&this._onA11yTab.fire(this._activeBuffer.x-e),!0}shiftOut(){return this._charsetService.setgLevel(1),!0}shiftIn(){return this._charsetService.setgLevel(0),!0}_restrictCursor(e=this._bufferService.cols-1){this._activeBuffer.x=Math.min(e,Math.max(0,this._activeBuffer.x)),this._activeBuffer.y=this._coreService.decPrivateModes.origin?Math.min(this._activeBuffer.scrollBottom,Math.max(this._activeBuffer.scrollTop,this._activeBuffer.y)):Math.min(this._bufferService.rows-1,Math.max(0,this._activeBuffer.y)),this._dirtyRowTracker.markDirty(this._activeBuffer.y)}_setCursor(e,t){this._dirtyRowTracker.markDirty(this._activeBuffer.y),this._coreService.decPrivateModes.origin?(this._activeBuffer.x=e,this._activeBuffer.y=this._activeBuffer.scrollTop+t):(this._activeBuffer.x=e,this._activeBuffer.y=t),this._restrictCursor(),this._dirtyRowTracker.markDirty(this._activeBuffer.y)}_moveCursor(e,t){this._restrictCursor(),this._setCursor(this._activeBuffer.x+e,this._activeBuffer.y+t)}cursorUp(e){const t=this._activeBuffer.y-this._activeBuffer.scrollTop;return t>=0?this._moveCursor(0,-Math.min(t,e.params[0]||1)):this._moveCursor(0,-(e.params[0]||1)),!0}cursorDown(e){const t=this._activeBuffer.scrollBottom-this._activeBuffer.y;return t>=0?this._moveCursor(0,Math.min(t,e.params[0]||1)):this._moveCursor(0,e.params[0]||1),!0}cursorForward(e){return this._moveCursor(e.params[0]||1,0),!0}cursorBackward(e){return this._moveCursor(-(e.params[0]||1),0),!0}cursorNextLine(e){return this.cursorDown(e),this._activeBuffer.x=0,!0}cursorPrecedingLine(e){return this.cursorUp(e),this._activeBuffer.x=0,!0}cursorCharAbsolute(e){return this._setCursor((e.params[0]||1)-1,this._activeBuffer.y),!0}cursorPosition(e){return this._setCursor(e.length>=2?(e.params[1]||1)-1:0,(e.params[0]||1)-1),!0}charPosAbsolute(e){return this._setCursor((e.params[0]||1)-1,this._activeBuffer.y),!0}hPositionRelative(e){return this._moveCursor(e.params[0]||1,0),!0}linePosAbsolute(e){return this._setCursor(this._activeBuffer.x,(e.params[0]||1)-1),!0}vPositionRelative(e){return this._moveCursor(0,e.params[0]||1),!0}hVPosition(e){return this.cursorPosition(e),!0}tabClear(e){const t=e.params[0];return 0===t?delete this._activeBuffer.tabs[this._activeBuffer.x]:3===t&&(this._activeBuffer.tabs={}),!0}cursorForwardTab(e){if(this._activeBuffer.x>=this._bufferService.cols)return!0;let t=e.params[0]||1;for(;t--;)this._activeBuffer.x=this._activeBuffer.nextStop();return!0}cursorBackwardTab(e){if(this._activeBuffer.x>=this._bufferService.cols)return!0;let t=e.params[0]||1;for(;t--;)this._activeBuffer.x=this._activeBuffer.prevStop();return!0}selectProtected(e){const t=e.params[0];return 1===t&&(this._curAttrData.bg|=536870912),2!==t&&0!==t||(this._curAttrData.bg&=-536870913),!0}_eraseInBufferLine(e,t,i,s=!1,r=!1){const n=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);n.replaceCells(t,i,this._activeBuffer.getNullCell(this._eraseAttrData()),r),s&&(n.isWrapped=!1)}_resetBufferLine(e,t=!1){const i=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);i&&(i.fill(this._activeBuffer.getNullCell(this._eraseAttrData()),t),this._bufferService.buffer.clearMarkers(this._activeBuffer.ybase+e),i.isWrapped=!1)}eraseInDisplay(e,t=!1){let i;switch(this._restrictCursor(this._bufferService.cols),e.params[0]){case 0:for(i=this._activeBuffer.y,this._dirtyRowTracker.markDirty(i),this._eraseInBufferLine(i++,this._activeBuffer.x,this._bufferService.cols,0===this._activeBuffer.x,t);i<this._bufferService.rows;i++)this._resetBufferLine(i,t);this._dirtyRowTracker.markDirty(i);break;case 1:for(i=this._activeBuffer.y,this._dirtyRowTracker.markDirty(i),this._eraseInBufferLine(i,0,this._activeBuffer.x+1,!0,t),this._activeBuffer.x+1>=this._bufferService.cols&&(this._activeBuffer.lines.get(i+1).isWrapped=!1);i--;)this._resetBufferLine(i,t);this._dirtyRowTracker.markDirty(0);break;case 2:for(i=this._bufferService.rows,this._dirtyRowTracker.markDirty(i-1);i--;)this._resetBufferLine(i,t);this._dirtyRowTracker.markDirty(0);break;case 3:const e=this._activeBuffer.lines.length-this._bufferService.rows;e>0&&(this._activeBuffer.lines.trimStart(e),this._activeBuffer.ybase=Math.max(this._activeBuffer.ybase-e,0),this._activeBuffer.ydisp=Math.max(this._activeBuffer.ydisp-e,0),this._onScroll.fire(0))}return!0}eraseInLine(e,t=!1){switch(this._restrictCursor(this._bufferService.cols),e.params[0]){case 0:this._eraseInBufferLine(this._activeBuffer.y,this._activeBuffer.x,this._bufferService.cols,0===this._activeBuffer.x,t);break;case 1:this._eraseInBufferLine(this._activeBuffer.y,0,this._activeBuffer.x+1,!1,t);break;case 2:this._eraseInBufferLine(this._activeBuffer.y,0,this._bufferService.cols,!0,t)}return this._dirtyRowTracker.markDirty(this._activeBuffer.y),!0}insertLines(e){this._restrictCursor();let t=e.params[0]||1;if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const i=this._activeBuffer.ybase+this._activeBuffer.y,s=this._bufferService.rows-1-this._activeBuffer.scrollBottom,r=this._bufferService.rows-1+this._activeBuffer.ybase-s+1;for(;t--;)this._activeBuffer.lines.splice(r-1,1),this._activeBuffer.lines.splice(i,0,this._activeBuffer.getBlankLine(this._eraseAttrData()));return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.y,this._activeBuffer.scrollBottom),this._activeBuffer.x=0,!0}deleteLines(e){this._restrictCursor();let t=e.params[0]||1;if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const i=this._activeBuffer.ybase+this._activeBuffer.y;let s;for(s=this._bufferService.rows-1-this._activeBuffer.scrollBottom,s=this._bufferService.rows-1+this._activeBuffer.ybase-s;t--;)this._activeBuffer.lines.splice(i,1),this._activeBuffer.lines.splice(s,0,this._activeBuffer.getBlankLine(this._eraseAttrData()));return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.y,this._activeBuffer.scrollBottom),this._activeBuffer.x=0,!0}insertChars(e){this._restrictCursor();const t=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y);return t&&(t.insertCells(this._activeBuffer.x,e.params[0]||1,this._activeBuffer.getNullCell(this._eraseAttrData())),this._dirtyRowTracker.markDirty(this._activeBuffer.y)),!0}deleteChars(e){this._restrictCursor();const t=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y);return t&&(t.deleteCells(this._activeBuffer.x,e.params[0]||1,this._activeBuffer.getNullCell(this._eraseAttrData())),this._dirtyRowTracker.markDirty(this._activeBuffer.y)),!0}scrollUp(e){let t=e.params[0]||1;for(;t--;)this._activeBuffer.lines.splice(this._activeBuffer.ybase+this._activeBuffer.scrollTop,1),this._activeBuffer.lines.splice(this._activeBuffer.ybase+this._activeBuffer.scrollBottom,0,this._activeBuffer.getBlankLine(this._eraseAttrData()));return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}scrollDown(e){let t=e.params[0]||1;for(;t--;)this._activeBuffer.lines.splice(this._activeBuffer.ybase+this._activeBuffer.scrollBottom,1),this._activeBuffer.lines.splice(this._activeBuffer.ybase+this._activeBuffer.scrollTop,0,this._activeBuffer.getBlankLine(l.DEFAULT_ATTR_DATA));return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}scrollLeft(e){if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const t=e.params[0]||1;for(let e=this._activeBuffer.scrollTop;e<=this._activeBuffer.scrollBottom;++e){const i=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);i.deleteCells(0,t,this._activeBuffer.getNullCell(this._eraseAttrData())),i.isWrapped=!1}return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}scrollRight(e){if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const t=e.params[0]||1;for(let e=this._activeBuffer.scrollTop;e<=this._activeBuffer.scrollBottom;++e){const i=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);i.insertCells(0,t,this._activeBuffer.getNullCell(this._eraseAttrData())),i.isWrapped=!1}return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}insertColumns(e){if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const t=e.params[0]||1;for(let e=this._activeBuffer.scrollTop;e<=this._activeBuffer.scrollBottom;++e){const i=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);i.insertCells(this._activeBuffer.x,t,this._activeBuffer.getNullCell(this._eraseAttrData())),i.isWrapped=!1}return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}deleteColumns(e){if(this._activeBuffer.y>this._activeBuffer.scrollBottom||this._activeBuffer.y<this._activeBuffer.scrollTop)return!0;const t=e.params[0]||1;for(let e=this._activeBuffer.scrollTop;e<=this._activeBuffer.scrollBottom;++e){const i=this._activeBuffer.lines.get(this._activeBuffer.ybase+e);i.deleteCells(this._activeBuffer.x,t,this._activeBuffer.getNullCell(this._eraseAttrData())),i.isWrapped=!1}return this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom),!0}eraseChars(e){this._restrictCursor();const t=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y);return t&&(t.replaceCells(this._activeBuffer.x,this._activeBuffer.x+(e.params[0]||1),this._activeBuffer.getNullCell(this._eraseAttrData())),this._dirtyRowTracker.markDirty(this._activeBuffer.y)),!0}repeatPrecedingCharacter(e){const t=this._parser.precedingJoinState;if(!t)return!0;const i=e.params[0]||1,s=p.UnicodeService.extractWidth(t),r=this._activeBuffer.x-s,n=this._activeBuffer.lines.get(this._activeBuffer.ybase+this._activeBuffer.y).getString(r),o=new Uint32Array(n.length*i);let a=0;for(let e=0;e<n.length;){const t=n.codePointAt(e)||0;o[a++]=t,e+=t>65535?2:1}let h=a;for(let e=1;e<i;++e)o.copyWithin(h,0,a),h+=a;return this.print(o,0,h),!0}sendDeviceAttributesPrimary(e){return e.params[0]>0||(this._is("xterm")||this._is("rxvt-unicode")||this._is("screen")?this._coreService.triggerDataEvent(n.C0.ESC+"[?1;2c"):this._is("linux")&&this._coreService.triggerDataEvent(n.C0.ESC+"[?6c")),!0}sendDeviceAttributesSecondary(e){return e.params[0]>0||(this._is("xterm")?this._coreService.triggerDataEvent(n.C0.ESC+"[>0;276;0c"):this._is("rxvt-unicode")?this._coreService.triggerDataEvent(n.C0.ESC+"[>85;95;0c"):this._is("linux")?this._coreService.triggerDataEvent(e.params[0]+"c"):this._is("screen")&&this._coreService.triggerDataEvent(n.C0.ESC+"[>83;40003;0c")),!0}_is(e){return 0===(this._optionsService.rawOptions.termName+"").indexOf(e)}setMode(e){for(let t=0;t<e.length;t++)switch(e.params[t]){case 4:this._coreService.modes.insertMode=!0;break;case 20:this._optionsService.options.convertEol=!0}return!0}setModePrivate(e){for(let t=0;t<e.length;t++)switch(e.params[t]){case 1:this._coreService.decPrivateModes.applicationCursorKeys=!0;break;case 2:this._charsetService.setgCharset(0,o.DEFAULT_CHARSET),this._charsetService.setgCharset(1,o.DEFAULT_CHARSET),this._charsetService.setgCharset(2,o.DEFAULT_CHARSET),this._charsetService.setgCharset(3,o.DEFAULT_CHARSET);break;case 3:this._optionsService.rawOptions.windowOptions.setWinLines&&(this._bufferService.resize(132,this._bufferService.rows),this._onRequestReset.fire());break;case 6:this._coreService.decPrivateModes.origin=!0,this._setCursor(0,0);break;case 7:this._coreService.decPrivateModes.wraparound=!0;break;case 12:this._optionsService.options.cursorBlink=!0;break;case 45:this._coreService.decPrivateModes.reverseWraparound=!0;break;case 66:this._logService.debug("Serial port requested application keypad."),this._coreService.decPrivateModes.applicationKeypad=!0,this._onRequestSyncScrollBar.fire();break;case 9:this._coreMouseService.activeProtocol="X10";break;case 1e3:this._coreMouseService.activeProtocol="VT200";break;case 1002:this._coreMouseService.activeProtocol="DRAG";break;case 1003:this._coreMouseService.activeProtocol="ANY";break;case 1004:this._coreService.decPrivateModes.sendFocus=!0,this._onRequestSendFocus.fire();break;case 1005:this._logService.debug("DECSET 1005 not supported (see #2507)");break;case 1006:this._coreMouseService.activeEncoding="SGR";break;case 1015:this._logService.debug("DECSET 1015 not supported (see #2507)");break;case 1016:this._coreMouseService.activeEncoding="SGR_PIXELS";break;case 25:this._coreService.isCursorHidden=!1;break;case 1048:this.saveCursor();break;case 1049:this.saveCursor();case 47:case 1047:this._bufferService.buffers.activateAltBuffer(this._eraseAttrData()),this._coreService.isCursorInitialized=!0,this._onRequestRefreshRows.fire(0,this._bufferService.rows-1),this._onRequestSyncScrollBar.fire();break;case 2004:this._coreService.decPrivateModes.bracketedPasteMode=!0}return!0}resetMode(e){for(let t=0;t<e.length;t++)switch(e.params[t]){case 4:this._coreService.modes.insertMode=!1;break;case 20:this._optionsService.options.convertEol=!1}return!0}resetModePrivate(e){for(let t=0;t<e.length;t++)switch(e.params[t]){case 1:this._coreService.decPrivateModes.applicationCursorKeys=!1;break;case 3:this._optionsService.rawOptions.windowOptions.setWinLines&&(this._bufferService.resize(80,this._bufferService.rows),this._onRequestReset.fire());break;case 6:this._coreService.decPrivateModes.origin=!1,this._setCursor(0,0);break;case 7:this._coreService.decPrivateModes.wraparound=!1;break;case 12:this._optionsService.options.cursorBlink=!1;break;case 45:this._coreService.decPrivateModes.reverseWraparound=!1;break;case 66:this._logService.debug("Switching back to normal keypad."),this._coreService.decPrivateModes.applicationKeypad=!1,this._onRequestSyncScrollBar.fire();break;case 9:case 1e3:case 1002:case 1003:this._coreMouseService.activeProtocol="NONE";break;case 1004:this._coreService.decPrivateModes.sendFocus=!1;break;case 1005:this._logService.debug("DECRST 1005 not supported (see #2507)");break;case 1006:case 1016:this._coreMouseService.activeEncoding="DEFAULT";break;case 1015:this._logService.debug("DECRST 1015 not supported (see #2507)");break;case 25:this._coreService.isCursorHidden=!0;break;case 1048:this.restoreCursor();break;case 1049:case 47:case 1047:this._bufferService.buffers.activateNormalBuffer(),1049===e.params[t]&&this.restoreCursor(),this._coreService.isCursorInitialized=!0,this._onRequestRefreshRows.fire(0,this._bufferService.rows-1),this._onRequestSyncScrollBar.fire();break;case 2004:this._coreService.decPrivateModes.bracketedPasteMode=!1}return!0}requestMode(e,t){const i=this._coreService.decPrivateModes,{activeProtocol:s,activeEncoding:r}=this._coreMouseService,o=this._coreService,{buffers:a,cols:h}=this._bufferService,{active:c,alt:l}=a,d=this._optionsService.rawOptions,_=e=>e?1:2,u=e.params[0];return f=u,v=t?2===u?4:4===u?_(o.modes.insertMode):12===u?3:20===u?_(d.convertEol):0:1===u?_(i.applicationCursorKeys):3===u?d.windowOptions.setWinLines?80===h?2:132===h?1:0:0:6===u?_(i.origin):7===u?_(i.wraparound):8===u?3:9===u?_("X10"===s):12===u?_(d.cursorBlink):25===u?_(!o.isCursorHidden):45===u?_(i.reverseWraparound):66===u?_(i.applicationKeypad):67===u?4:1e3===u?_("VT200"===s):1002===u?_("DRAG"===s):1003===u?_("ANY"===s):1004===u?_(i.sendFocus):1005===u?4:1006===u?_("SGR"===r):1015===u?4:1016===u?_("SGR_PIXELS"===r):1048===u?1:47===u||1047===u||1049===u?_(c===l):2004===u?_(i.bracketedPasteMode):0,o.triggerDataEvent(`${n.C0.ESC}[${t?"":"?"}${f};${v}$y`),!0;var f,v}_updateAttrColor(e,t,i,s,r){return 2===t?(e|=50331648,e&=-16777216,e|=f.AttributeData.fromColorRGB([i,s,r])):5===t&&(e&=-50331904,e|=33554432|255&i),e}_extractColor(e,t,i){const s=[0,0,-1,0,0,0];let r=0,n=0;do{if(s[n+r]=e.params[t+n],e.hasSubParams(t+n)){const i=e.getSubParams(t+n);let o=0;do{5===s[1]&&(r=1),s[n+o+1+r]=i[o]}while(++o<i.length&&o+n+1+r<s.length);break}if(5===s[1]&&n+r>=2||2===s[1]&&n+r>=5)break;s[1]&&(r=1)}while(++n+t<e.length&&n+r<s.length);for(let e=2;e<s.length;++e)-1===s[e]&&(s[e]=0);switch(s[0]){case 38:i.fg=this._updateAttrColor(i.fg,s[1],s[3],s[4],s[5]);break;case 48:i.bg=this._updateAttrColor(i.bg,s[1],s[3],s[4],s[5]);break;case 58:i.extended=i.extended.clone(),i.extended.underlineColor=this._updateAttrColor(i.extended.underlineColor,s[1],s[3],s[4],s[5])}return n}_processUnderline(e,t){t.extended=t.extended.clone(),(!~e||e>5)&&(e=1),t.extended.underlineStyle=e,t.fg|=268435456,0===e&&(t.fg&=-268435457),t.updateExtended()}_processSGR0(e){e.fg=l.DEFAULT_ATTR_DATA.fg,e.bg=l.DEFAULT_ATTR_DATA.bg,e.extended=e.extended.clone(),e.extended.underlineStyle=0,e.extended.underlineColor&=-67108864,e.updateExtended()}charAttributes(e){if(1===e.length&&0===e.params[0])return this._processSGR0(this._curAttrData),!0;const t=e.length;let i;const s=this._curAttrData;for(let r=0;r<t;r++)i=e.params[r],i>=30&&i<=37?(s.fg&=-50331904,s.fg|=16777216|i-30):i>=40&&i<=47?(s.bg&=-50331904,s.bg|=16777216|i-40):i>=90&&i<=97?(s.fg&=-50331904,s.fg|=16777224|i-90):i>=100&&i<=107?(s.bg&=-50331904,s.bg|=16777224|i-100):0===i?this._processSGR0(s):1===i?s.fg|=134217728:3===i?s.bg|=67108864:4===i?(s.fg|=268435456,this._processUnderline(e.hasSubParams(r)?e.getSubParams(r)[0]:1,s)):5===i?s.fg|=536870912:7===i?s.fg|=67108864:8===i?s.fg|=1073741824:9===i?s.fg|=2147483648:2===i?s.bg|=134217728:21===i?this._processUnderline(2,s):22===i?(s.fg&=-134217729,s.bg&=-134217729):23===i?s.bg&=-67108865:24===i?(s.fg&=-268435457,this._processUnderline(0,s)):25===i?s.fg&=-536870913:27===i?s.fg&=-67108865:28===i?s.fg&=-1073741825:29===i?s.fg&=2147483647:39===i?(s.fg&=-67108864,s.fg|=16777215&l.DEFAULT_ATTR_DATA.fg):49===i?(s.bg&=-67108864,s.bg|=16777215&l.DEFAULT_ATTR_DATA.bg):38===i||48===i||58===i?r+=this._extractColor(e,r,s):53===i?s.bg|=1073741824:55===i?s.bg&=-1073741825:59===i?(s.extended=s.extended.clone(),s.extended.underlineColor=-1,s.updateExtended()):100===i?(s.fg&=-67108864,s.fg|=16777215&l.DEFAULT_ATTR_DATA.fg,s.bg&=-67108864,s.bg|=16777215&l.DEFAULT_ATTR_DATA.bg):this._logService.debug("Unknown SGR attribute: %d.",i);return!0}deviceStatus(e){switch(e.params[0]){case 5:this._coreService.triggerDataEvent(`${n.C0.ESC}[0n`);break;case 6:const e=this._activeBuffer.y+1,t=this._activeBuffer.x+1;this._coreService.triggerDataEvent(`${n.C0.ESC}[${e};${t}R`)}return!0}deviceStatusPrivate(e){if(6===e.params[0]){const e=this._activeBuffer.y+1,t=this._activeBuffer.x+1;this._coreService.triggerDataEvent(`${n.C0.ESC}[?${e};${t}R`)}return!0}softReset(e){return this._coreService.isCursorHidden=!1,this._onRequestSyncScrollBar.fire(),this._activeBuffer.scrollTop=0,this._activeBuffer.scrollBottom=this._bufferService.rows-1,this._curAttrData=l.DEFAULT_ATTR_DATA.clone(),this._coreService.reset(),this._charsetService.reset(),this._activeBuffer.savedX=0,this._activeBuffer.savedY=this._activeBuffer.ybase,this._activeBuffer.savedCurAttrData.fg=this._curAttrData.fg,this._activeBuffer.savedCurAttrData.bg=this._curAttrData.bg,this._activeBuffer.savedCharset=this._charsetService.charset,this._coreService.decPrivateModes.origin=!1,!0}setCursorStyle(e){const t=e.params[0]||1;switch(t){case 1:case 2:this._optionsService.options.cursorStyle="block";break;case 3:case 4:this._optionsService.options.cursorStyle="underline";break;case 5:case 6:this._optionsService.options.cursorStyle="bar"}const i=t%2==1;return this._optionsService.options.cursorBlink=i,!0}setScrollRegion(e){const t=e.params[0]||1;let i;return(e.length<2||(i=e.params[1])>this._bufferService.rows||0===i)&&(i=this._bufferService.rows),i>t&&(this._activeBuffer.scrollTop=t-1,this._activeBuffer.scrollBottom=i-1,this._setCursor(0,0)),!0}windowOptions(e){if(!w(e.params[0],this._optionsService.rawOptions.windowOptions))return!0;const t=e.length>1?e.params[1]:0;switch(e.params[0]){case 14:2!==t&&this._onRequestWindowsOptionsReport.fire(y.GET_WIN_SIZE_PIXELS);break;case 16:this._onRequestWindowsOptionsReport.fire(y.GET_CELL_SIZE_PIXELS);break;case 18:this._bufferService&&this._coreService.triggerDataEvent(`${n.C0.ESC}[8;${this._bufferService.rows};${this._bufferService.cols}t`);break;case 22:0!==t&&2!==t||(this._windowTitleStack.push(this._windowTitle),this._windowTitleStack.length>10&&this._windowTitleStack.shift()),0!==t&&1!==t||(this._iconNameStack.push(this._iconName),this._iconNameStack.length>10&&this._iconNameStack.shift());break;case 23:0!==t&&2!==t||this._windowTitleStack.length&&this.setTitle(this._windowTitleStack.pop()),0!==t&&1!==t||this._iconNameStack.length&&this.setIconName(this._iconNameStack.pop())}return!0}saveCursor(e){return this._activeBuffer.savedX=this._activeBuffer.x,this._activeBuffer.savedY=this._activeBuffer.ybase+this._activeBuffer.y,this._activeBuffer.savedCurAttrData.fg=this._curAttrData.fg,this._activeBuffer.savedCurAttrData.bg=this._curAttrData.bg,this._activeBuffer.savedCharset=this._charsetService.charset,!0}restoreCursor(e){return this._activeBuffer.x=this._activeBuffer.savedX||0,this._activeBuffer.y=Math.max(this._activeBuffer.savedY-this._activeBuffer.ybase,0),this._curAttrData.fg=this._activeBuffer.savedCurAttrData.fg,this._curAttrData.bg=this._activeBuffer.savedCurAttrData.bg,this._charsetService.charset=this._savedCharset,this._activeBuffer.savedCharset&&(this._charsetService.charset=this._activeBuffer.savedCharset),this._restrictCursor(),!0}setTitle(e){return this._windowTitle=e,this._onTitleChange.fire(e),!0}setIconName(e){return this._iconName=e,!0}setOrReportIndexedColor(e){const t=[],i=e.split(";");for(;i.length>1;){const e=i.shift(),s=i.shift();if(/^\d+$/.exec(e)){const i=parseInt(e);if(D(i))if("?"===s)t.push({type:0,index:i});else{const e=(0,S.parseColor)(s);e&&t.push({type:1,index:i,color:e})}}}return t.length&&this._onColor.fire(t),!0}setHyperlink(e){const t=e.split(";");return!(t.length<2)&&(t[1]?this._createHyperlink(t[0],t[1]):!t[0]&&this._finishHyperlink())}_createHyperlink(e,t){this._getCurrentLinkId()&&this._finishHyperlink();const i=e.split(":");let s;const r=i.findIndex((e=>e.startsWith("id=")));return-1!==r&&(s=i[r].slice(3)||void 0),this._curAttrData.extended=this._curAttrData.extended.clone(),this._curAttrData.extended.urlId=this._oscLinkService.registerLink({id:s,uri:t}),this._curAttrData.updateExtended(),!0}_finishHyperlink(){return this._curAttrData.extended=this._curAttrData.extended.clone(),this._curAttrData.extended.urlId=0,this._curAttrData.updateExtended(),!0}_setOrReportSpecialColor(e,t){const i=e.split(";");for(let e=0;e<i.length&&!(t>=this._specialColors.length);++e,++t)if("?"===i[e])this._onColor.fire([{type:0,index:this._specialColors[t]}]);else{const s=(0,S.parseColor)(i[e]);s&&this._onColor.fire([{type:1,index:this._specialColors[t],color:s}])}return!0}setOrReportFgColor(e){return this._setOrReportSpecialColor(e,0)}setOrReportBgColor(e){return this._setOrReportSpecialColor(e,1)}setOrReportCursorColor(e){return this._setOrReportSpecialColor(e,2)}restoreIndexedColor(e){if(!e)return this._onColor.fire([{type:2}]),!0;const t=[],i=e.split(";");for(let e=0;e<i.length;++e)if(/^\d+$/.exec(i[e])){const s=parseInt(i[e]);D(s)&&t.push({type:2,index:s})}return t.length&&this._onColor.fire(t),!0}restoreFgColor(e){return this._onColor.fire([{type:2,index:256}]),!0}restoreBgColor(e){return this._onColor.fire([{type:2,index:257}]),!0}restoreCursorColor(e){return this._onColor.fire([{type:2,index:258}]),!0}nextLine(){return this._activeBuffer.x=0,this.index(),!0}keypadApplicationMode(){return this._logService.debug("Serial port requested application keypad."),this._coreService.decPrivateModes.applicationKeypad=!0,this._onRequestSyncScrollBar.fire(),!0}keypadNumericMode(){return this._logService.debug("Switching back to normal keypad."),this._coreService.decPrivateModes.applicationKeypad=!1,this._onRequestSyncScrollBar.fire(),!0}selectDefaultCharset(){return this._charsetService.setgLevel(0),this._charsetService.setgCharset(0,o.DEFAULT_CHARSET),!0}selectCharset(e){return 2!==e.length?(this.selectDefaultCharset(),!0):("/"===e[0]||this._charsetService.setgCharset(C[e[0]],o.CHARSETS[e[1]]||o.DEFAULT_CHARSET),!0)}index(){return this._restrictCursor(),this._activeBuffer.y++,this._activeBuffer.y===this._activeBuffer.scrollBottom+1?(this._activeBuffer.y--,this._bufferService.scroll(this._eraseAttrData())):this._activeBuffer.y>=this._bufferService.rows&&(this._activeBuffer.y=this._bufferService.rows-1),this._restrictCursor(),!0}tabSet(){return this._activeBuffer.tabs[this._activeBuffer.x]=!0,!0}reverseIndex(){if(this._restrictCursor(),this._activeBuffer.y===this._activeBuffer.scrollTop){const e=this._activeBuffer.scrollBottom-this._activeBuffer.scrollTop;this._activeBuffer.lines.shiftElements(this._activeBuffer.ybase+this._activeBuffer.y,e,1),this._activeBuffer.lines.set(this._activeBuffer.ybase+this._activeBuffer.y,this._activeBuffer.getBlankLine(this._eraseAttrData())),this._dirtyRowTracker.markRangeDirty(this._activeBuffer.scrollTop,this._activeBuffer.scrollBottom)}else this._activeBuffer.y--,this._restrictCursor();return!0}fullReset(){return this._parser.reset(),this._onRequestReset.fire(),!0}reset(){this._curAttrData=l.DEFAULT_ATTR_DATA.clone(),this._eraseAttrDataInternal=l.DEFAULT_ATTR_DATA.clone()}_eraseAttrData(){return this._eraseAttrDataInternal.bg&=-67108864,this._eraseAttrDataInternal.bg|=67108863&this._curAttrData.bg,this._eraseAttrDataInternal}setgLevel(e){return this._charsetService.setgLevel(e),!0}screenAlignmentPattern(){const e=new u.CellData;e.content=1<<22|"E".charCodeAt(0),e.fg=this._curAttrData.fg,e.bg=this._curAttrData.bg,this._setCursor(0,0);for(let t=0;t<this._bufferService.rows;++t){const i=this._activeBuffer.ybase+this._activeBuffer.y+t,s=this._activeBuffer.lines.get(i);s&&(s.fill(e),s.isWrapped=!1)}return this._dirtyRowTracker.markAllDirty(),this._setCursor(0,0),!0}requestStatusString(e,t){const i=this._bufferService.buffer,s=this._optionsService.rawOptions;return(e=>(this._coreService.triggerDataEvent(`${n.C0.ESC}${e}${n.C0.ESC}\\`),!0))('"q'===e?`P1$r${this._curAttrData.isProtected()?1:0}"q`:'"p'===e?'P1$r61;1"p':"r"===e?`P1$r${i.scrollTop+1};${i.scrollBottom+1}r`:"m"===e?"P1$r0m":" q"===e?`P1$r${{block:2,underline:4,bar:6}[s.cursorStyle]-(s.cursorBlink?1:0)} q`:"P0$r")}markRangeDirty(e,t){this._dirtyRowTracker.markRangeDirty(e,t)}}t.InputHandler=k;let L=class{constructor(e){this._bufferService=e,this.clearRange()}clearRange(){this.start=this._bufferService.buffer.y,this.end=this._bufferService.buffer.y}markDirty(e){e<this.start?this.start=e:e>this.end&&(this.end=e)}markRangeDirty(e,t){e>t&&(E=e,e=t,t=E),e<this.start&&(this.start=e),t>this.end&&(this.end=t)}markAllDirty(){this.markRangeDirty(0,this._bufferService.rows-1)}};function D(e){return 0<=e&&e<256}L=s([r(0,v.IBufferService)],L)},844:(e,t)=>{function i(e){for(const t of e)t.dispose();e.length=0}Object.defineProperty(t,"__esModule",{value:!0}),t.getDisposeArrayDisposable=t.disposeArray=t.toDisposable=t.MutableDisposable=t.Disposable=void 0,t.Disposable=class{constructor(){this._disposables=[],this._isDisposed=!1}dispose(){this._isDisposed=!0;for(const e of this._disposables)e.dispose();this._disposables.length=0}register(e){return this._disposables.push(e),e}unregister(e){const t=this._disposables.indexOf(e);-1!==t&&this._disposables.splice(t,1)}},t.MutableDisposable=class{constructor(){this._isDisposed=!1}get value(){return this._isDisposed?void 0:this._value}set value(e){this._isDisposed||e===this._value||(this._value?.dispose(),this._value=e)}clear(){this.value=void 0}dispose(){this._isDisposed=!0,this._value?.dispose(),this._value=void 0}},t.toDisposable=function(e){return{dispose:e}},t.disposeArray=i,t.getDisposeArrayDisposable=function(e){return{dispose:()=>i(e)}}},1505:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.FourKeyMap=t.TwoKeyMap=void 0;class i{constructor(){this._data={}}set(e,t,i){this._data[e]||(this._data[e]={}),this._data[e][t]=i}get(e,t){return this._data[e]?this._data[e][t]:void 0}clear(){this._data={}}}t.TwoKeyMap=i,t.FourKeyMap=class{constructor(){this._data=new i}set(e,t,s,r,n){this._data.get(e,t)||this._data.set(e,t,new i),this._data.get(e,t).set(s,r,n)}get(e,t,i,s){return this._data.get(e,t)?.get(i,s)}clear(){this._data.clear()}}},6114:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.isChromeOS=t.isLinux=t.isWindows=t.isIphone=t.isIpad=t.isMac=t.getSafariVersion=t.isSafari=t.isLegacyEdge=t.isFirefox=t.isNode=void 0,t.isNode="undefined"!=typeof process&&"title"in process;const i=t.isNode?"node":navigator.userAgent,s=t.isNode?"node":navigator.platform;t.isFirefox=i.includes("Firefox"),t.isLegacyEdge=i.includes("Edge"),t.isSafari=/^((?!chrome|android).)*safari/i.test(i),t.getSafariVersion=function(){if(!t.isSafari)return 0;const e=i.match(/Version\/(\d+)/);return null===e||e.length<2?0:parseInt(e[1])},t.isMac=["Macintosh","MacIntel","MacPPC","Mac68K"].includes(s),t.isIpad="iPad"===s,t.isIphone="iPhone"===s,t.isWindows=["Windows","Win16","Win32","WinCE"].includes(s),t.isLinux=s.indexOf("Linux")>=0,t.isChromeOS=/\bCrOS\b/.test(i)},6106:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.SortedList=void 0;let i=0;t.SortedList=class{constructor(e){this._getKey=e,this._array=[]}clear(){this._array.length=0}insert(e){0!==this._array.length?(i=this._search(this._getKey(e)),this._array.splice(i,0,e)):this._array.push(e)}delete(e){if(0===this._array.length)return!1;const t=this._getKey(e);if(void 0===t)return!1;if(i=this._search(t),-1===i)return!1;if(this._getKey(this._array[i])!==t)return!1;do{if(this._array[i]===e)return this._array.splice(i,1),!0}while(++i<this._array.length&&this._getKey(this._array[i])===t);return!1}*getKeyIterator(e){if(0!==this._array.length&&(i=this._search(e),!(i<0||i>=this._array.length)&&this._getKey(this._array[i])===e))do{yield this._array[i]}while(++i<this._array.length&&this._getKey(this._array[i])===e)}forEachByKey(e,t){if(0!==this._array.length&&(i=this._search(e),!(i<0||i>=this._array.length)&&this._getKey(this._array[i])===e))do{t(this._array[i])}while(++i<this._array.length&&this._getKey(this._array[i])===e)}values(){return[...this._array].values()}_search(e){let t=0,i=this._array.length-1;for(;i>=t;){let s=t+i>>1;const r=this._getKey(this._array[s]);if(r>e)i=s-1;else{if(!(r<e)){for(;s>0&&this._getKey(this._array[s-1])===e;)s--;return s}t=s+1}}return t}}},7226:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.DebouncedIdleTask=t.IdleTaskQueue=t.PriorityTaskQueue=void 0;const s=i(6114);class r{constructor(){this._tasks=[],this._i=0}enqueue(e){this._tasks.push(e),this._start()}flush(){for(;this._i<this._tasks.length;)this._tasks[this._i]()||this._i++;this.clear()}clear(){this._idleCallback&&(this._cancelCallback(this._idleCallback),this._idleCallback=void 0),this._i=0,this._tasks.length=0}_start(){this._idleCallback||(this._idleCallback=this._requestCallback(this._process.bind(this)))}_process(e){this._idleCallback=void 0;let t=0,i=0,s=e.timeRemaining(),r=0;for(;this._i<this._tasks.length;){if(t=Date.now(),this._tasks[this._i]()||this._i++,t=Math.max(1,Date.now()-t),i=Math.max(t,i),r=e.timeRemaining(),1.5*i>r)return s-t<-20&&console.warn(`task queue exceeded allotted deadline by ${Math.abs(Math.round(s-t))}ms`),void this._start();s=r}this.clear()}}class n extends r{_requestCallback(e){return setTimeout((()=>e(this._createDeadline(16))))}_cancelCallback(e){clearTimeout(e)}_createDeadline(e){const t=Date.now()+e;return{timeRemaining:()=>Math.max(0,t-Date.now())}}}t.PriorityTaskQueue=n,t.IdleTaskQueue=!s.isNode&&"requestIdleCallback"in window?class extends r{_requestCallback(e){return requestIdleCallback(e)}_cancelCallback(e){cancelIdleCallback(e)}}:n,t.DebouncedIdleTask=class{constructor(){this._queue=new t.IdleTaskQueue}set(e){this._queue.clear(),this._queue.enqueue(e)}flush(){this._queue.flush()}}},9282:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.updateWindowsModeWrappedState=void 0;const s=i(643);t.updateWindowsModeWrappedState=function(e){const t=e.buffer.lines.get(e.buffer.ybase+e.buffer.y-1),i=t?.get(e.cols-1),r=e.buffer.lines.get(e.buffer.ybase+e.buffer.y);r&&i&&(r.isWrapped=i[s.CHAR_DATA_CODE_INDEX]!==s.NULL_CELL_CODE&&i[s.CHAR_DATA_CODE_INDEX]!==s.WHITESPACE_CELL_CODE)}},3734:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.ExtendedAttrs=t.AttributeData=void 0;class i{constructor(){this.fg=0,this.bg=0,this.extended=new s}static toColorRGB(e){return[e>>>16&255,e>>>8&255,255&e]}static fromColorRGB(e){return(255&e[0])<<16|(255&e[1])<<8|255&e[2]}clone(){const e=new i;return e.fg=this.fg,e.bg=this.bg,e.extended=this.extended.clone(),e}isInverse(){return 67108864&this.fg}isBold(){return 134217728&this.fg}isUnderline(){return this.hasExtendedAttrs()&&0!==this.extended.underlineStyle?1:268435456&this.fg}isBlink(){return 536870912&this.fg}isInvisible(){return 1073741824&this.fg}isItalic(){return 67108864&this.bg}isDim(){return 134217728&this.bg}isStrikethrough(){return 2147483648&this.fg}isProtected(){return 536870912&this.bg}isOverline(){return 1073741824&this.bg}getFgColorMode(){return 50331648&this.fg}getBgColorMode(){return 50331648&this.bg}isFgRGB(){return 50331648==(50331648&this.fg)}isBgRGB(){return 50331648==(50331648&this.bg)}isFgPalette(){return 16777216==(50331648&this.fg)||33554432==(50331648&this.fg)}isBgPalette(){return 16777216==(50331648&this.bg)||33554432==(50331648&this.bg)}isFgDefault(){return 0==(50331648&this.fg)}isBgDefault(){return 0==(50331648&this.bg)}isAttributeDefault(){return 0===this.fg&&0===this.bg}getFgColor(){switch(50331648&this.fg){case 16777216:case 33554432:return 255&this.fg;case 50331648:return 16777215&this.fg;default:return-1}}getBgColor(){switch(50331648&this.bg){case 16777216:case 33554432:return 255&this.bg;case 50331648:return 16777215&this.bg;default:return-1}}hasExtendedAttrs(){return 268435456&this.bg}updateExtended(){this.extended.isEmpty()?this.bg&=-268435457:this.bg|=268435456}getUnderlineColor(){if(268435456&this.bg&&~this.extended.underlineColor)switch(50331648&this.extended.underlineColor){case 16777216:case 33554432:return 255&this.extended.underlineColor;case 50331648:return 16777215&this.extended.underlineColor;default:return this.getFgColor()}return this.getFgColor()}getUnderlineColorMode(){return 268435456&this.bg&&~this.extended.underlineColor?50331648&this.extended.underlineColor:this.getFgColorMode()}isUnderlineColorRGB(){return 268435456&this.bg&&~this.extended.underlineColor?50331648==(50331648&this.extended.underlineColor):this.isFgRGB()}isUnderlineColorPalette(){return 268435456&this.bg&&~this.extended.underlineColor?16777216==(50331648&this.extended.underlineColor)||33554432==(50331648&this.extended.underlineColor):this.isFgPalette()}isUnderlineColorDefault(){return 268435456&this.bg&&~this.extended.underlineColor?0==(50331648&this.extended.underlineColor):this.isFgDefault()}getUnderlineStyle(){return 268435456&this.fg?268435456&this.bg?this.extended.underlineStyle:1:0}getUnderlineVariantOffset(){return this.extended.underlineVariantOffset}}t.AttributeData=i;class s{get ext(){return this._urlId?-469762049&this._ext|this.underlineStyle<<26:this._ext}set ext(e){this._ext=e}get underlineStyle(){return this._urlId?5:(469762048&this._ext)>>26}set underlineStyle(e){this._ext&=-469762049,this._ext|=e<<26&469762048}get underlineColor(){return 67108863&this._ext}set underlineColor(e){this._ext&=-67108864,this._ext|=67108863&e}get urlId(){return this._urlId}set urlId(e){this._urlId=e}get underlineVariantOffset(){const e=(3758096384&this._ext)>>29;return e<0?4294967288^e:e}set underlineVariantOffset(e){this._ext&=536870911,this._ext|=e<<29&3758096384}constructor(e=0,t=0){this._ext=0,this._urlId=0,this._ext=e,this._urlId=t}clone(){return new s(this._ext,this._urlId)}isEmpty(){return 0===this.underlineStyle&&0===this._urlId}}t.ExtendedAttrs=s},9092:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.Buffer=t.MAX_BUFFER_SIZE=void 0;const s=i(6349),r=i(7226),n=i(3734),o=i(8437),a=i(4634),h=i(511),c=i(643),l=i(4863),d=i(7116);t.MAX_BUFFER_SIZE=4294967295,t.Buffer=class{constructor(e,t,i){this._hasScrollback=e,this._optionsService=t,this._bufferService=i,this.ydisp=0,this.ybase=0,this.y=0,this.x=0,this.tabs={},this.savedY=0,this.savedX=0,this.savedCurAttrData=o.DEFAULT_ATTR_DATA.clone(),this.savedCharset=d.DEFAULT_CHARSET,this.markers=[],this._nullCell=h.CellData.fromCharData([0,c.NULL_CELL_CHAR,c.NULL_CELL_WIDTH,c.NULL_CELL_CODE]),this._whitespaceCell=h.CellData.fromCharData([0,c.WHITESPACE_CELL_CHAR,c.WHITESPACE_CELL_WIDTH,c.WHITESPACE_CELL_CODE]),this._isClearing=!1,this._memoryCleanupQueue=new r.IdleTaskQueue,this._memoryCleanupPosition=0,this._cols=this._bufferService.cols,this._rows=this._bufferService.rows,this.lines=new s.CircularList(this._getCorrectBufferLength(this._rows)),this.scrollTop=0,this.scrollBottom=this._rows-1,this.setupTabStops()}getNullCell(e){return e?(this._nullCell.fg=e.fg,this._nullCell.bg=e.bg,this._nullCell.extended=e.extended):(this._nullCell.fg=0,this._nullCell.bg=0,this._nullCell.extended=new n.ExtendedAttrs),this._nullCell}getWhitespaceCell(e){return e?(this._whitespaceCell.fg=e.fg,this._whitespaceCell.bg=e.bg,this._whitespaceCell.extended=e.extended):(this._whitespaceCell.fg=0,this._whitespaceCell.bg=0,this._whitespaceCell.extended=new n.ExtendedAttrs),this._whitespaceCell}getBlankLine(e,t){return new o.BufferLine(this._bufferService.cols,this.getNullCell(e),t)}get hasScrollback(){return this._hasScrollback&&this.lines.maxLength>this._rows}get isCursorInViewport(){const e=this.ybase+this.y-this.ydisp;return e>=0&&e<this._rows}_getCorrectBufferLength(e){if(!this._hasScrollback)return e;const i=e+this._optionsService.rawOptions.scrollback;return i>t.MAX_BUFFER_SIZE?t.MAX_BUFFER_SIZE:i}fillViewportRows(e){if(0===this.lines.length){void 0===e&&(e=o.DEFAULT_ATTR_DATA);let t=this._rows;for(;t--;)this.lines.push(this.getBlankLine(e))}}clear(){this.ydisp=0,this.ybase=0,this.y=0,this.x=0,this.lines=new s.CircularList(this._getCorrectBufferLength(this._rows)),this.scrollTop=0,this.scrollBottom=this._rows-1,this.setupTabStops()}resize(e,t){const i=this.getNullCell(o.DEFAULT_ATTR_DATA);let s=0;const r=this._getCorrectBufferLength(t);if(r>this.lines.maxLength&&(this.lines.maxLength=r),this.lines.length>0){if(this._cols<e)for(let t=0;t<this.lines.length;t++)s+=+this.lines.get(t).resize(e,i);let n=0;if(this._rows<t)for(let s=this._rows;s<t;s++)this.lines.length<t+this.ybase&&(this._optionsService.rawOptions.windowsMode||void 0!==this._optionsService.rawOptions.windowsPty.backend||void 0!==this._optionsService.rawOptions.windowsPty.buildNumber?this.lines.push(new o.BufferLine(e,i)):this.ybase>0&&this.lines.length<=this.ybase+this.y+n+1?(this.ybase--,n++,this.ydisp>0&&this.ydisp--):this.lines.push(new o.BufferLine(e,i)));else for(let e=this._rows;e>t;e--)this.lines.length>t+this.ybase&&(this.lines.length>this.ybase+this.y+1?this.lines.pop():(this.ybase++,this.ydisp++));if(r<this.lines.maxLength){const e=this.lines.length-r;e>0&&(this.lines.trimStart(e),this.ybase=Math.max(this.ybase-e,0),this.ydisp=Math.max(this.ydisp-e,0),this.savedY=Math.max(this.savedY-e,0)),this.lines.maxLength=r}this.x=Math.min(this.x,e-1),this.y=Math.min(this.y,t-1),n&&(this.y+=n),this.savedX=Math.min(this.savedX,e-1),this.scrollTop=0}if(this.scrollBottom=t-1,this._isReflowEnabled&&(this._reflow(e,t),this._cols>e))for(let t=0;t<this.lines.length;t++)s+=+this.lines.get(t).resize(e,i);this._cols=e,this._rows=t,this._memoryCleanupQueue.clear(),s>.1*this.lines.length&&(this._memoryCleanupPosition=0,this._memoryCleanupQueue.enqueue((()=>this._batchedMemoryCleanup())))}_batchedMemoryCleanup(){let e=!0;this._memoryCleanupPosition>=this.lines.length&&(this._memoryCleanupPosition=0,e=!1);let t=0;for(;this._memoryCleanupPosition<this.lines.length;)if(t+=this.lines.get(this._memoryCleanupPosition++).cleanupMemory(),t>100)return!0;return e}get _isReflowEnabled(){const e=this._optionsService.rawOptions.windowsPty;return e&&e.buildNumber?this._hasScrollback&&"conpty"===e.backend&&e.buildNumber>=21376:this._hasScrollback&&!this._optionsService.rawOptions.windowsMode}_reflow(e,t){this._cols!==e&&(e>this._cols?this._reflowLarger(e,t):this._reflowSmaller(e,t))}_reflowLarger(e,t){const i=(0,a.reflowLargerGetLinesToRemove)(this.lines,this._cols,e,this.ybase+this.y,this.getNullCell(o.DEFAULT_ATTR_DATA));if(i.length>0){const s=(0,a.reflowLargerCreateNewLayout)(this.lines,i);(0,a.reflowLargerApplyNewLayout)(this.lines,s.layout),this._reflowLargerAdjustViewport(e,t,s.countRemoved)}}_reflowLargerAdjustViewport(e,t,i){const s=this.getNullCell(o.DEFAULT_ATTR_DATA);let r=i;for(;r-- >0;)0===this.ybase?(this.y>0&&this.y--,this.lines.length<t&&this.lines.push(new o.BufferLine(e,s))):(this.ydisp===this.ybase&&this.ydisp--,this.ybase--);this.savedY=Math.max(this.savedY-i,0)}_reflowSmaller(e,t){const i=this.getNullCell(o.DEFAULT_ATTR_DATA),s=[];let r=0;for(let n=this.lines.length-1;n>=0;n--){let h=this.lines.get(n);if(!h||!h.isWrapped&&h.getTrimmedLength()<=e)continue;const c=[h];for(;h.isWrapped&&n>0;)h=this.lines.get(--n),c.unshift(h);const l=this.ybase+this.y;if(l>=n&&l<n+c.length)continue;const d=c[c.length-1].getTrimmedLength(),_=(0,a.reflowSmallerGetNewLineLengths)(c,this._cols,e),u=_.length-c.length;let f;f=0===this.ybase&&this.y!==this.lines.length-1?Math.max(0,this.y-this.lines.maxLength+u):Math.max(0,this.lines.length-this.lines.maxLength+u);const v=[];for(let e=0;e<u;e++){const e=this.getBlankLine(o.DEFAULT_ATTR_DATA,!0);v.push(e)}v.length>0&&(s.push({start:n+c.length+r,newLines:v}),r+=v.length),c.push(...v);let p=_.length-1,g=_[p];0===g&&(p--,g=_[p]);let m=c.length-u-1,S=d;for(;m>=0;){const e=Math.min(S,g);if(void 0===c[p])break;if(c[p].copyCellsFrom(c[m],S-e,g-e,e,!0),g-=e,0===g&&(p--,g=_[p]),S-=e,0===S){m--;const e=Math.max(m,0);S=(0,a.getWrappedLineTrimmedLength)(c,e,this._cols)}}for(let t=0;t<c.length;t++)_[t]<e&&c[t].setCell(_[t],i);let C=u-f;for(;C-- >0;)0===this.ybase?this.y<t-1?(this.y++,this.lines.pop()):(this.ybase++,this.ydisp++):this.ybase<Math.min(this.lines.maxLength,this.lines.length+r)-t&&(this.ybase===this.ydisp&&this.ydisp++,this.ybase++);this.savedY=Math.min(this.savedY+u,this.ybase+t-1)}if(s.length>0){const e=[],t=[];for(let e=0;e<this.lines.length;e++)t.push(this.lines.get(e));const i=this.lines.length;let n=i-1,o=0,a=s[o];this.lines.length=Math.min(this.lines.maxLength,this.lines.length+r);let h=0;for(let c=Math.min(this.lines.maxLength-1,i+r-1);c>=0;c--)if(a&&a.start>n+h){for(let e=a.newLines.length-1;e>=0;e--)this.lines.set(c--,a.newLines[e]);c++,e.push({index:n+1,amount:a.newLines.length}),h+=a.newLines.length,a=s[++o]}else this.lines.set(c,t[n--]);let c=0;for(let t=e.length-1;t>=0;t--)e[t].index+=c,this.lines.onInsertEmitter.fire(e[t]),c+=e[t].amount;const l=Math.max(0,i+r-this.lines.maxLength);l>0&&this.lines.onTrimEmitter.fire(l)}}translateBufferLineToString(e,t,i=0,s){const r=this.lines.get(e);return r?r.translateToString(t,i,s):""}getWrappedRangeForLine(e){let t=e,i=e;for(;t>0&&this.lines.get(t).isWrapped;)t--;for(;i+1<this.lines.length&&this.lines.get(i+1).isWrapped;)i++;return{first:t,last:i}}setupTabStops(e){for(null!=e?this.tabs[e]||(e=this.prevStop(e)):(this.tabs={},e=0);e<this._cols;e+=this._optionsService.rawOptions.tabStopWidth)this.tabs[e]=!0}prevStop(e){for(null==e&&(e=this.x);!this.tabs[--e]&&e>0;);return e>=this._cols?this._cols-1:e<0?0:e}nextStop(e){for(null==e&&(e=this.x);!this.tabs[++e]&&e<this._cols;);return e>=this._cols?this._cols-1:e<0?0:e}clearMarkers(e){this._isClearing=!0;for(let t=0;t<this.markers.length;t++)this.markers[t].line===e&&(this.markers[t].dispose(),this.markers.splice(t--,1));this._isClearing=!1}clearAllMarkers(){this._isClearing=!0;for(let e=0;e<this.markers.length;e++)this.markers[e].dispose(),this.markers.splice(e--,1);this._isClearing=!1}addMarker(e){const t=new l.Marker(e);return this.markers.push(t),t.register(this.lines.onTrim((e=>{t.line-=e,t.line<0&&t.dispose()}))),t.register(this.lines.onInsert((e=>{t.line>=e.index&&(t.line+=e.amount)}))),t.register(this.lines.onDelete((e=>{t.line>=e.index&&t.line<e.index+e.amount&&t.dispose(),t.line>e.index&&(t.line-=e.amount)}))),t.register(t.onDispose((()=>this._removeMarker(t)))),t}_removeMarker(e){this._isClearing||this.markers.splice(this.markers.indexOf(e),1)}}},8437:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.BufferLine=t.DEFAULT_ATTR_DATA=void 0;const s=i(3734),r=i(511),n=i(643),o=i(482);t.DEFAULT_ATTR_DATA=Object.freeze(new s.AttributeData);let a=0;class h{constructor(e,t,i=!1){this.isWrapped=i,this._combined={},this._extendedAttrs={},this._data=new Uint32Array(3*e);const s=t||r.CellData.fromCharData([0,n.NULL_CELL_CHAR,n.NULL_CELL_WIDTH,n.NULL_CELL_CODE]);for(let t=0;t<e;++t)this.setCell(t,s);this.length=e}get(e){const t=this._data[3*e+0],i=2097151&t;return[this._data[3*e+1],2097152&t?this._combined[e]:i?(0,o.stringFromCodePoint)(i):"",t>>22,2097152&t?this._combined[e].charCodeAt(this._combined[e].length-1):i]}set(e,t){this._data[3*e+1]=t[n.CHAR_DATA_ATTR_INDEX],t[n.CHAR_DATA_CHAR_INDEX].length>1?(this._combined[e]=t[1],this._data[3*e+0]=2097152|e|t[n.CHAR_DATA_WIDTH_INDEX]<<22):this._data[3*e+0]=t[n.CHAR_DATA_CHAR_INDEX].charCodeAt(0)|t[n.CHAR_DATA_WIDTH_INDEX]<<22}getWidth(e){return this._data[3*e+0]>>22}hasWidth(e){return 12582912&this._data[3*e+0]}getFg(e){return this._data[3*e+1]}getBg(e){return this._data[3*e+2]}hasContent(e){return 4194303&this._data[3*e+0]}getCodePoint(e){const t=this._data[3*e+0];return 2097152&t?this._combined[e].charCodeAt(this._combined[e].length-1):2097151&t}isCombined(e){return 2097152&this._data[3*e+0]}getString(e){const t=this._data[3*e+0];return 2097152&t?this._combined[e]:2097151&t?(0,o.stringFromCodePoint)(2097151&t):""}isProtected(e){return 536870912&this._data[3*e+2]}loadCell(e,t){return a=3*e,t.content=this._data[a+0],t.fg=this._data[a+1],t.bg=this._data[a+2],2097152&t.content&&(t.combinedData=this._combined[e]),268435456&t.bg&&(t.extended=this._extendedAttrs[e]),t}setCell(e,t){2097152&t.content&&(this._combined[e]=t.combinedData),268435456&t.bg&&(this._extendedAttrs[e]=t.extended),this._data[3*e+0]=t.content,this._data[3*e+1]=t.fg,this._data[3*e+2]=t.bg}setCellFromCodepoint(e,t,i,s){268435456&s.bg&&(this._extendedAttrs[e]=s.extended),this._data[3*e+0]=t|i<<22,this._data[3*e+1]=s.fg,this._data[3*e+2]=s.bg}addCodepointToCell(e,t,i){let s=this._data[3*e+0];2097152&s?this._combined[e]+=(0,o.stringFromCodePoint)(t):2097151&s?(this._combined[e]=(0,o.stringFromCodePoint)(2097151&s)+(0,o.stringFromCodePoint)(t),s&=-2097152,s|=2097152):s=t|1<<22,i&&(s&=-12582913,s|=i<<22),this._data[3*e+0]=s}insertCells(e,t,i){if((e%=this.length)&&2===this.getWidth(e-1)&&this.setCellFromCodepoint(e-1,0,1,i),t<this.length-e){const s=new r.CellData;for(let i=this.length-e-t-1;i>=0;--i)this.setCell(e+t+i,this.loadCell(e+i,s));for(let s=0;s<t;++s)this.setCell(e+s,i)}else for(let t=e;t<this.length;++t)this.setCell(t,i);2===this.getWidth(this.length-1)&&this.setCellFromCodepoint(this.length-1,0,1,i)}deleteCells(e,t,i){if(e%=this.length,t<this.length-e){const s=new r.CellData;for(let i=0;i<this.length-e-t;++i)this.setCell(e+i,this.loadCell(e+t+i,s));for(let e=this.length-t;e<this.length;++e)this.setCell(e,i)}else for(let t=e;t<this.length;++t)this.setCell(t,i);e&&2===this.getWidth(e-1)&&this.setCellFromCodepoint(e-1,0,1,i),0!==this.getWidth(e)||this.hasContent(e)||this.setCellFromCodepoint(e,0,1,i)}replaceCells(e,t,i,s=!1){if(s)for(e&&2===this.getWidth(e-1)&&!this.isProtected(e-1)&&this.setCellFromCodepoint(e-1,0,1,i),t<this.length&&2===this.getWidth(t-1)&&!this.isProtected(t)&&this.setCellFromCodepoint(t,0,1,i);e<t&&e<this.length;)this.isProtected(e)||this.setCell(e,i),e++;else for(e&&2===this.getWidth(e-1)&&this.setCellFromCodepoint(e-1,0,1,i),t<this.length&&2===this.getWidth(t-1)&&this.setCellFromCodepoint(t,0,1,i);e<t&&e<this.length;)this.setCell(e++,i)}resize(e,t){if(e===this.length)return 4*this._data.length*2<this._data.buffer.byteLength;const i=3*e;if(e>this.length){if(this._data.buffer.byteLength>=4*i)this._data=new Uint32Array(this._data.buffer,0,i);else{const e=new Uint32Array(i);e.set(this._data),this._data=e}for(let i=this.length;i<e;++i)this.setCell(i,t)}else{this._data=this._data.subarray(0,i);const t=Object.keys(this._combined);for(let i=0;i<t.length;i++){const s=parseInt(t[i],10);s>=e&&delete this._combined[s]}const s=Object.keys(this._extendedAttrs);for(let t=0;t<s.length;t++){const i=parseInt(s[t],10);i>=e&&delete this._extendedAttrs[i]}}return this.length=e,4*i*2<this._data.buffer.byteLength}cleanupMemory(){if(4*this._data.length*2<this._data.buffer.byteLength){const e=new Uint32Array(this._data.length);return e.set(this._data),this._data=e,1}return 0}fill(e,t=!1){if(t)for(let t=0;t<this.length;++t)this.isProtected(t)||this.setCell(t,e);else{this._combined={},this._extendedAttrs={};for(let t=0;t<this.length;++t)this.setCell(t,e)}}copyFrom(e){this.length!==e.length?this._data=new Uint32Array(e._data):this._data.set(e._data),this.length=e.length,this._combined={};for(const t in e._combined)this._combined[t]=e._combined[t];this._extendedAttrs={};for(const t in e._extendedAttrs)this._extendedAttrs[t]=e._extendedAttrs[t];this.isWrapped=e.isWrapped}clone(){const e=new h(0);e._data=new Uint32Array(this._data),e.length=this.length;for(const t in this._combined)e._combined[t]=this._combined[t];for(const t in this._extendedAttrs)e._extendedAttrs[t]=this._extendedAttrs[t];return e.isWrapped=this.isWrapped,e}getTrimmedLength(){for(let e=this.length-1;e>=0;--e)if(4194303&this._data[3*e+0])return e+(this._data[3*e+0]>>22);return 0}getNoBgTrimmedLength(){for(let e=this.length-1;e>=0;--e)if(4194303&this._data[3*e+0]||50331648&this._data[3*e+2])return e+(this._data[3*e+0]>>22);return 0}copyCellsFrom(e,t,i,s,r){const n=e._data;if(r)for(let r=s-1;r>=0;r--){for(let e=0;e<3;e++)this._data[3*(i+r)+e]=n[3*(t+r)+e];268435456&n[3*(t+r)+2]&&(this._extendedAttrs[i+r]=e._extendedAttrs[t+r])}else for(let r=0;r<s;r++){for(let e=0;e<3;e++)this._data[3*(i+r)+e]=n[3*(t+r)+e];268435456&n[3*(t+r)+2]&&(this._extendedAttrs[i+r]=e._extendedAttrs[t+r])}const o=Object.keys(e._combined);for(let s=0;s<o.length;s++){const r=parseInt(o[s],10);r>=t&&(this._combined[r-t+i]=e._combined[r])}}translateToString(e,t,i,s){t=t??0,i=i??this.length,e&&(i=Math.min(i,this.getTrimmedLength())),s&&(s.length=0);let r="";for(;t<i;){const e=this._data[3*t+0],i=2097151&e,a=2097152&e?this._combined[t]:i?(0,o.stringFromCodePoint)(i):n.WHITESPACE_CELL_CHAR;if(r+=a,s)for(let e=0;e<a.length;++e)s.push(t);t+=e>>22||1}return s&&s.push(t),r}}t.BufferLine=h},4841:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.getRangeLength=void 0,t.getRangeLength=function(e,t){if(e.start.y>e.end.y)throw new Error(`Buffer range end (${e.end.x}, ${e.end.y}) cannot be before start (${e.start.x}, ${e.start.y})`);return t*(e.end.y-e.start.y)+(e.end.x-e.start.x+1)}},4634:(e,t)=>{function i(e,t,i){if(t===e.length-1)return e[t].getTrimmedLength();const s=!e[t].hasContent(i-1)&&1===e[t].getWidth(i-1),r=2===e[t+1].getWidth(0);return s&&r?i-1:i}Object.defineProperty(t,"__esModule",{value:!0}),t.getWrappedLineTrimmedLength=t.reflowSmallerGetNewLineLengths=t.reflowLargerApplyNewLayout=t.reflowLargerCreateNewLayout=t.reflowLargerGetLinesToRemove=void 0,t.reflowLargerGetLinesToRemove=function(e,t,s,r,n){const o=[];for(let a=0;a<e.length-1;a++){let h=a,c=e.get(++h);if(!c.isWrapped)continue;const l=[e.get(a)];for(;h<e.length&&c.isWrapped;)l.push(c),c=e.get(++h);if(r>=a&&r<h){a+=l.length-1;continue}let d=0,_=i(l,d,t),u=1,f=0;for(;u<l.length;){const e=i(l,u,t),r=e-f,o=s-_,a=Math.min(r,o);l[d].copyCellsFrom(l[u],f,_,a,!1),_+=a,_===s&&(d++,_=0),f+=a,f===e&&(u++,f=0),0===_&&0!==d&&2===l[d-1].getWidth(s-1)&&(l[d].copyCellsFrom(l[d-1],s-1,_++,1,!1),l[d-1].setCell(s-1,n))}l[d].replaceCells(_,s,n);let v=0;for(let e=l.length-1;e>0&&(e>d||0===l[e].getTrimmedLength());e--)v++;v>0&&(o.push(a+l.length-v),o.push(v)),a+=l.length-1}return o},t.reflowLargerCreateNewLayout=function(e,t){const i=[];let s=0,r=t[s],n=0;for(let o=0;o<e.length;o++)if(r===o){const i=t[++s];e.onDeleteEmitter.fire({index:o-n,amount:i}),o+=i-1,n+=i,r=t[++s]}else i.push(o);return{layout:i,countRemoved:n}},t.reflowLargerApplyNewLayout=function(e,t){const i=[];for(let s=0;s<t.length;s++)i.push(e.get(t[s]));for(let t=0;t<i.length;t++)e.set(t,i[t]);e.length=t.length},t.reflowSmallerGetNewLineLengths=function(e,t,s){const r=[],n=e.map(((s,r)=>i(e,r,t))).reduce(((e,t)=>e+t));let o=0,a=0,h=0;for(;h<n;){if(n-h<s){r.push(n-h);break}o+=s;const c=i(e,a,t);o>c&&(o-=c,a++);const l=2===e[a].getWidth(o-1);l&&o--;const d=l?s-1:s;r.push(d),h+=d}return r},t.getWrappedLineTrimmedLength=i},5295:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.BufferSet=void 0;const s=i(8460),r=i(844),n=i(9092);class o extends r.Disposable{constructor(e,t){super(),this._optionsService=e,this._bufferService=t,this._onBufferActivate=this.register(new s.EventEmitter),this.onBufferActivate=this._onBufferActivate.event,this.reset(),this.register(this._optionsService.onSpecificOptionChange("scrollback",(()=>this.resize(this._bufferService.cols,this._bufferService.rows)))),this.register(this._optionsService.onSpecificOptionChange("tabStopWidth",(()=>this.setupTabStops())))}reset(){this._normal=new n.Buffer(!0,this._optionsService,this._bufferService),this._normal.fillViewportRows(),this._alt=new n.Buffer(!1,this._optionsService,this._bufferService),this._activeBuffer=this._normal,this._onBufferActivate.fire({activeBuffer:this._normal,inactiveBuffer:this._alt}),this.setupTabStops()}get alt(){return this._alt}get active(){return this._activeBuffer}get normal(){return this._normal}activateNormalBuffer(){this._activeBuffer!==this._normal&&(this._normal.x=this._alt.x,this._normal.y=this._alt.y,this._alt.clearAllMarkers(),this._alt.clear(),this._activeBuffer=this._normal,this._onBufferActivate.fire({activeBuffer:this._normal,inactiveBuffer:this._alt}))}activateAltBuffer(e){this._activeBuffer!==this._alt&&(this._alt.fillViewportRows(e),this._alt.x=this._normal.x,this._alt.y=this._normal.y,this._activeBuffer=this._alt,this._onBufferActivate.fire({activeBuffer:this._alt,inactiveBuffer:this._normal}))}resize(e,t){this._normal.resize(e,t),this._alt.resize(e,t),this.setupTabStops(e)}setupTabStops(e){this._normal.setupTabStops(e),this._alt.setupTabStops(e)}}t.BufferSet=o},511:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.CellData=void 0;const s=i(482),r=i(643),n=i(3734);class o extends n.AttributeData{constructor(){super(...arguments),this.content=0,this.fg=0,this.bg=0,this.extended=new n.ExtendedAttrs,this.combinedData=""}static fromCharData(e){const t=new o;return t.setFromCharData(e),t}isCombined(){return 2097152&this.content}getWidth(){return this.content>>22}getChars(){return 2097152&this.content?this.combinedData:2097151&this.content?(0,s.stringFromCodePoint)(2097151&this.content):""}getCode(){return this.isCombined()?this.combinedData.charCodeAt(this.combinedData.length-1):2097151&this.content}setFromCharData(e){this.fg=e[r.CHAR_DATA_ATTR_INDEX],this.bg=0;let t=!1;if(e[r.CHAR_DATA_CHAR_INDEX].length>2)t=!0;else if(2===e[r.CHAR_DATA_CHAR_INDEX].length){const i=e[r.CHAR_DATA_CHAR_INDEX].charCodeAt(0);if(55296<=i&&i<=56319){const s=e[r.CHAR_DATA_CHAR_INDEX].charCodeAt(1);56320<=s&&s<=57343?this.content=1024*(i-55296)+s-56320+65536|e[r.CHAR_DATA_WIDTH_INDEX]<<22:t=!0}else t=!0}else this.content=e[r.CHAR_DATA_CHAR_INDEX].charCodeAt(0)|e[r.CHAR_DATA_WIDTH_INDEX]<<22;t&&(this.combinedData=e[r.CHAR_DATA_CHAR_INDEX],this.content=2097152|e[r.CHAR_DATA_WIDTH_INDEX]<<22)}getAsCharData(){return[this.fg,this.getChars(),this.getWidth(),this.getCode()]}}t.CellData=o},643:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.WHITESPACE_CELL_CODE=t.WHITESPACE_CELL_WIDTH=t.WHITESPACE_CELL_CHAR=t.NULL_CELL_CODE=t.NULL_CELL_WIDTH=t.NULL_CELL_CHAR=t.CHAR_DATA_CODE_INDEX=t.CHAR_DATA_WIDTH_INDEX=t.CHAR_DATA_CHAR_INDEX=t.CHAR_DATA_ATTR_INDEX=t.DEFAULT_EXT=t.DEFAULT_ATTR=t.DEFAULT_COLOR=void 0,t.DEFAULT_COLOR=0,t.DEFAULT_ATTR=256|t.DEFAULT_COLOR<<9,t.DEFAULT_EXT=0,t.CHAR_DATA_ATTR_INDEX=0,t.CHAR_DATA_CHAR_INDEX=1,t.CHAR_DATA_WIDTH_INDEX=2,t.CHAR_DATA_CODE_INDEX=3,t.NULL_CELL_CHAR="",t.NULL_CELL_WIDTH=1,t.NULL_CELL_CODE=0,t.WHITESPACE_CELL_CHAR=" ",t.WHITESPACE_CELL_WIDTH=1,t.WHITESPACE_CELL_CODE=32},4863:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.Marker=void 0;const s=i(8460),r=i(844);class n{get id(){return this._id}constructor(e){this.line=e,this.isDisposed=!1,this._disposables=[],this._id=n._nextId++,this._onDispose=this.register(new s.EventEmitter),this.onDispose=this._onDispose.event}dispose(){this.isDisposed||(this.isDisposed=!0,this.line=-1,this._onDispose.fire(),(0,r.disposeArray)(this._disposables),this._disposables.length=0)}register(e){return this._disposables.push(e),e}}t.Marker=n,n._nextId=1},7116:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.DEFAULT_CHARSET=t.CHARSETS=void 0,t.CHARSETS={},t.DEFAULT_CHARSET=t.CHARSETS.B,t.CHARSETS[0]={"`":"◆",a:"▒",b:"␉",c:"␌",d:"␍",e:"␊",f:"°",g:"±",h:"␤",i:"␋",j:"┘",k:"┐",l:"┌",m:"└",n:"┼",o:"⎺",p:"⎻",q:"─",r:"⎼",s:"⎽",t:"├",u:"┤",v:"┴",w:"┬",x:"│",y:"≤",z:"≥","{":"π","|":"≠","}":"£","~":"·"},t.CHARSETS.A={"#":"£"},t.CHARSETS.B=void 0,t.CHARSETS[4]={"#":"£","@":"¾","[":"ij","\\":"½","]":"|","{":"¨","|":"f","}":"¼","~":"´"},t.CHARSETS.C=t.CHARSETS[5]={"[":"Ä","\\":"Ö","]":"Å","^":"Ü","`":"é","{":"ä","|":"ö","}":"å","~":"ü"},t.CHARSETS.R={"#":"£","@":"à","[":"°","\\":"ç","]":"§","{":"é","|":"ù","}":"è","~":"¨"},t.CHARSETS.Q={"@":"à","[":"â","\\":"ç","]":"ê","^":"î","`":"ô","{":"é","|":"ù","}":"è","~":"û"},t.CHARSETS.K={"@":"§","[":"Ä","\\":"Ö","]":"Ü","{":"ä","|":"ö","}":"ü","~":"ß"},t.CHARSETS.Y={"#":"£","@":"§","[":"°","\\":"ç","]":"é","`":"ù","{":"à","|":"ò","}":"è","~":"ì"},t.CHARSETS.E=t.CHARSETS[6]={"@":"Ä","[":"Æ","\\":"Ø","]":"Å","^":"Ü","`":"ä","{":"æ","|":"ø","}":"å","~":"ü"},t.CHARSETS.Z={"#":"£","@":"§","[":"¡","\\":"Ñ","]":"¿","{":"°","|":"ñ","}":"ç"},t.CHARSETS.H=t.CHARSETS[7]={"@":"É","[":"Ä","\\":"Ö","]":"Å","^":"Ü","`":"é","{":"ä","|":"ö","}":"å","~":"ü"},t.CHARSETS["="]={"#":"ù","@":"à","[":"é","\\":"ç","]":"ê","^":"î",_:"è","`":"ô","{":"ä","|":"ö","}":"ü","~":"û"}},2584:(e,t)=>{var i,s,r;Object.defineProperty(t,"__esModule",{value:!0}),t.C1_ESCAPED=t.C1=t.C0=void 0,function(e){e.NUL="\0",e.SOH="",e.STX="",e.ETX="",e.EOT="",e.ENQ="",e.ACK="",e.BEL="",e.BS="\b",e.HT="\t",e.LF="\n",e.VT="\v",e.FF="\f",e.CR="\r",e.SO="",e.SI="",e.DLE="",e.DC1="",e.DC2="",e.DC3="",e.DC4="",e.NAK="",e.SYN="",e.ETB="",e.CAN="",e.EM="",e.SUB="",e.ESC="",e.FS="",e.GS="",e.RS="",e.US="",e.SP=" ",e.DEL=""}(i||(t.C0=i={})),function(e){e.PAD="",e.HOP="",e.BPH="",e.NBH="",e.IND="",e.NEL="",e.SSA="",e.ESA="",e.HTS="",e.HTJ="",e.VTS="",e.PLD="",e.PLU="",e.RI="",e.SS2="",e.SS3="",e.DCS="",e.PU1="",e.PU2="",e.STS="",e.CCH="",e.MW="",e.SPA="",e.EPA="",e.SOS="",e.SGCI="",e.SCI="",e.CSI="",e.ST="",e.OSC="",e.PM="",e.APC=""}(s||(t.C1=s={})),function(e){e.ST=`${i.ESC}\\`}(r||(t.C1_ESCAPED=r={}))},7399:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.evaluateKeyboardEvent=void 0;const s=i(2584),r={48:["0",")"],49:["1","!"],50:["2","@"],51:["3","#"],52:["4","$"],53:["5","%"],54:["6","^"],55:["7","&"],56:["8","*"],57:["9","("],186:[";",":"],187:["=","+"],188:[",","<"],189:["-","_"],190:[".",">"],191:["/","?"],192:["`","~"],219:["[","{"],220:["\\","|"],221:["]","}"],222:["'",'"']};t.evaluateKeyboardEvent=function(e,t,i,n){const o={type:0,cancel:!1,key:void 0},a=(e.shiftKey?1:0)|(e.altKey?2:0)|(e.ctrlKey?4:0)|(e.metaKey?8:0);switch(e.keyCode){case 0:"UIKeyInputUpArrow"===e.key?o.key=t?s.C0.ESC+"OA":s.C0.ESC+"[A":"UIKeyInputLeftArrow"===e.key?o.key=t?s.C0.ESC+"OD":s.C0.ESC+"[D":"UIKeyInputRightArrow"===e.key?o.key=t?s.C0.ESC+"OC":s.C0.ESC+"[C":"UIKeyInputDownArrow"===e.key&&(o.key=t?s.C0.ESC+"OB":s.C0.ESC+"[B");break;case 8:o.key=e.ctrlKey?"\b":s.C0.DEL,e.altKey&&(o.key=s.C0.ESC+o.key);break;case 9:if(e.shiftKey){o.key=s.C0.ESC+"[Z";break}o.key=s.C0.HT,o.cancel=!0;break;case 13:o.key=e.altKey?s.C0.ESC+s.C0.CR:s.C0.CR,o.cancel=!0;break;case 27:o.key=s.C0.ESC,e.altKey&&(o.key=s.C0.ESC+s.C0.ESC),o.cancel=!0;break;case 37:if(e.metaKey)break;a?(o.key=s.C0.ESC+"[1;"+(a+1)+"D",o.key===s.C0.ESC+"[1;3D"&&(o.key=s.C0.ESC+(i?"b":"[1;5D"))):o.key=t?s.C0.ESC+"OD":s.C0.ESC+"[D";break;case 39:if(e.metaKey)break;a?(o.key=s.C0.ESC+"[1;"+(a+1)+"C",o.key===s.C0.ESC+"[1;3C"&&(o.key=s.C0.ESC+(i?"f":"[1;5C"))):o.key=t?s.C0.ESC+"OC":s.C0.ESC+"[C";break;case 38:if(e.metaKey)break;a?(o.key=s.C0.ESC+"[1;"+(a+1)+"A",i||o.key!==s.C0.ESC+"[1;3A"||(o.key=s.C0.ESC+"[1;5A")):o.key=t?s.C0.ESC+"OA":s.C0.ESC+"[A";break;case 40:if(e.metaKey)break;a?(o.key=s.C0.ESC+"[1;"+(a+1)+"B",i||o.key!==s.C0.ESC+"[1;3B"||(o.key=s.C0.ESC+"[1;5B")):o.key=t?s.C0.ESC+"OB":s.C0.ESC+"[B";break;case 45:e.shiftKey||e.ctrlKey||(o.key=s.C0.ESC+"[2~");break;case 46:o.key=a?s.C0.ESC+"[3;"+(a+1)+"~":s.C0.ESC+"[3~";break;case 36:o.key=a?s.C0.ESC+"[1;"+(a+1)+"H":t?s.C0.ESC+"OH":s.C0.ESC+"[H";break;case 35:o.key=a?s.C0.ESC+"[1;"+(a+1)+"F":t?s.C0.ESC+"OF":s.C0.ESC+"[F";break;case 33:e.shiftKey?o.type=2:e.ctrlKey?o.key=s.C0.ESC+"[5;"+(a+1)+"~":o.key=s.C0.ESC+"[5~";break;case 34:e.shiftKey?o.type=3:e.ctrlKey?o.key=s.C0.ESC+"[6;"+(a+1)+"~":o.key=s.C0.ESC+"[6~";break;case 112:o.key=a?s.C0.ESC+"[1;"+(a+1)+"P":s.C0.ESC+"OP";break;case 113:o.key=a?s.C0.ESC+"[1;"+(a+1)+"Q":s.C0.ESC+"OQ";break;case 114:o.key=a?s.C0.ESC+"[1;"+(a+1)+"R":s.C0.ESC+"OR";break;case 115:o.key=a?s.C0.ESC+"[1;"+(a+1)+"S":s.C0.ESC+"OS";break;case 116:o.key=a?s.C0.ESC+"[15;"+(a+1)+"~":s.C0.ESC+"[15~";break;case 117:o.key=a?s.C0.ESC+"[17;"+(a+1)+"~":s.C0.ESC+"[17~";break;case 118:o.key=a?s.C0.ESC+"[18;"+(a+1)+"~":s.C0.ESC+"[18~";break;case 119:o.key=a?s.C0.ESC+"[19;"+(a+1)+"~":s.C0.ESC+"[19~";break;case 120:o.key=a?s.C0.ESC+"[20;"+(a+1)+"~":s.C0.ESC+"[20~";break;case 121:o.key=a?s.C0.ESC+"[21;"+(a+1)+"~":s.C0.ESC+"[21~";break;case 122:o.key=a?s.C0.ESC+"[23;"+(a+1)+"~":s.C0.ESC+"[23~";break;case 123:o.key=a?s.C0.ESC+"[24;"+(a+1)+"~":s.C0.ESC+"[24~";break;default:if(!e.ctrlKey||e.shiftKey||e.altKey||e.metaKey)if(i&&!n||!e.altKey||e.metaKey)!i||e.altKey||e.ctrlKey||e.shiftKey||!e.metaKey?e.key&&!e.ctrlKey&&!e.altKey&&!e.metaKey&&e.keyCode>=48&&1===e.key.length?o.key=e.key:e.key&&e.ctrlKey&&("_"===e.key&&(o.key=s.C0.US),"@"===e.key&&(o.key=s.C0.NUL)):65===e.keyCode&&(o.type=1);else{const t=r[e.keyCode],i=t?.[e.shiftKey?1:0];if(i)o.key=s.C0.ESC+i;else if(e.keyCode>=65&&e.keyCode<=90){const t=e.ctrlKey?e.keyCode-64:e.keyCode+32;let i=String.fromCharCode(t);e.shiftKey&&(i=i.toUpperCase()),o.key=s.C0.ESC+i}else if(32===e.keyCode)o.key=s.C0.ESC+(e.ctrlKey?s.C0.NUL:" ");else if("Dead"===e.key&&e.code.startsWith("Key")){let t=e.code.slice(3,4);e.shiftKey||(t=t.toLowerCase()),o.key=s.C0.ESC+t,o.cancel=!0}}else e.keyCode>=65&&e.keyCode<=90?o.key=String.fromCharCode(e.keyCode-64):32===e.keyCode?o.key=s.C0.NUL:e.keyCode>=51&&e.keyCode<=55?o.key=String.fromCharCode(e.keyCode-51+27):56===e.keyCode?o.key=s.C0.DEL:219===e.keyCode?o.key=s.C0.ESC:220===e.keyCode?o.key=s.C0.FS:221===e.keyCode&&(o.key=s.C0.GS)}return o}},482:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.Utf8ToUtf32=t.StringToUtf32=t.utf32ToString=t.stringFromCodePoint=void 0,t.stringFromCodePoint=function(e){return e>65535?(e-=65536,String.fromCharCode(55296+(e>>10))+String.fromCharCode(e%1024+56320)):String.fromCharCode(e)},t.utf32ToString=function(e,t=0,i=e.length){let s="";for(let r=t;r<i;++r){let t=e[r];t>65535?(t-=65536,s+=String.fromCharCode(55296+(t>>10))+String.fromCharCode(t%1024+56320)):s+=String.fromCharCode(t)}return s},t.StringToUtf32=class{constructor(){this._interim=0}clear(){this._interim=0}decode(e,t){const i=e.length;if(!i)return 0;let s=0,r=0;if(this._interim){const i=e.charCodeAt(r++);56320<=i&&i<=57343?t[s++]=1024*(this._interim-55296)+i-56320+65536:(t[s++]=this._interim,t[s++]=i),this._interim=0}for(let n=r;n<i;++n){const r=e.charCodeAt(n);if(55296<=r&&r<=56319){if(++n>=i)return this._interim=r,s;const o=e.charCodeAt(n);56320<=o&&o<=57343?t[s++]=1024*(r-55296)+o-56320+65536:(t[s++]=r,t[s++]=o)}else 65279!==r&&(t[s++]=r)}return s}},t.Utf8ToUtf32=class{constructor(){this.interim=new Uint8Array(3)}clear(){this.interim.fill(0)}decode(e,t){const i=e.length;if(!i)return 0;let s,r,n,o,a=0,h=0,c=0;if(this.interim[0]){let s=!1,r=this.interim[0];r&=192==(224&r)?31:224==(240&r)?15:7;let n,o=0;for(;(n=63&this.interim[++o])&&o<4;)r<<=6,r|=n;const h=192==(224&this.interim[0])?2:224==(240&this.interim[0])?3:4,l=h-o;for(;c<l;){if(c>=i)return 0;if(n=e[c++],128!=(192&n)){c--,s=!0;break}this.interim[o++]=n,r<<=6,r|=63&n}s||(2===h?r<128?c--:t[a++]=r:3===h?r<2048||r>=55296&&r<=57343||65279===r||(t[a++]=r):r<65536||r>1114111||(t[a++]=r)),this.interim.fill(0)}const l=i-4;let d=c;for(;d<i;){for(;!(!(d<l)||128&(s=e[d])||128&(r=e[d+1])||128&(n=e[d+2])||128&(o=e[d+3]));)t[a++]=s,t[a++]=r,t[a++]=n,t[a++]=o,d+=4;if(s=e[d++],s<128)t[a++]=s;else if(192==(224&s)){if(d>=i)return this.interim[0]=s,a;if(r=e[d++],128!=(192&r)){d--;continue}if(h=(31&s)<<6|63&r,h<128){d--;continue}t[a++]=h}else if(224==(240&s)){if(d>=i)return this.interim[0]=s,a;if(r=e[d++],128!=(192&r)){d--;continue}if(d>=i)return this.interim[0]=s,this.interim[1]=r,a;if(n=e[d++],128!=(192&n)){d--;continue}if(h=(15&s)<<12|(63&r)<<6|63&n,h<2048||h>=55296&&h<=57343||65279===h)continue;t[a++]=h}else if(240==(248&s)){if(d>=i)return this.interim[0]=s,a;if(r=e[d++],128!=(192&r)){d--;continue}if(d>=i)return this.interim[0]=s,this.interim[1]=r,a;if(n=e[d++],128!=(192&n)){d--;continue}if(d>=i)return this.interim[0]=s,this.interim[1]=r,this.interim[2]=n,a;if(o=e[d++],128!=(192&o)){d--;continue}if(h=(7&s)<<18|(63&r)<<12|(63&n)<<6|63&o,h<65536||h>1114111)continue;t[a++]=h}}return a}}},225:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.UnicodeV6=void 0;const s=i(1480),r=[[768,879],[1155,1158],[1160,1161],[1425,1469],[1471,1471],[1473,1474],[1476,1477],[1479,1479],[1536,1539],[1552,1557],[1611,1630],[1648,1648],[1750,1764],[1767,1768],[1770,1773],[1807,1807],[1809,1809],[1840,1866],[1958,1968],[2027,2035],[2305,2306],[2364,2364],[2369,2376],[2381,2381],[2385,2388],[2402,2403],[2433,2433],[2492,2492],[2497,2500],[2509,2509],[2530,2531],[2561,2562],[2620,2620],[2625,2626],[2631,2632],[2635,2637],[2672,2673],[2689,2690],[2748,2748],[2753,2757],[2759,2760],[2765,2765],[2786,2787],[2817,2817],[2876,2876],[2879,2879],[2881,2883],[2893,2893],[2902,2902],[2946,2946],[3008,3008],[3021,3021],[3134,3136],[3142,3144],[3146,3149],[3157,3158],[3260,3260],[3263,3263],[3270,3270],[3276,3277],[3298,3299],[3393,3395],[3405,3405],[3530,3530],[3538,3540],[3542,3542],[3633,3633],[3636,3642],[3655,3662],[3761,3761],[3764,3769],[3771,3772],[3784,3789],[3864,3865],[3893,3893],[3895,3895],[3897,3897],[3953,3966],[3968,3972],[3974,3975],[3984,3991],[3993,4028],[4038,4038],[4141,4144],[4146,4146],[4150,4151],[4153,4153],[4184,4185],[4448,4607],[4959,4959],[5906,5908],[5938,5940],[5970,5971],[6002,6003],[6068,6069],[6071,6077],[6086,6086],[6089,6099],[6109,6109],[6155,6157],[6313,6313],[6432,6434],[6439,6440],[6450,6450],[6457,6459],[6679,6680],[6912,6915],[6964,6964],[6966,6970],[6972,6972],[6978,6978],[7019,7027],[7616,7626],[7678,7679],[8203,8207],[8234,8238],[8288,8291],[8298,8303],[8400,8431],[12330,12335],[12441,12442],[43014,43014],[43019,43019],[43045,43046],[64286,64286],[65024,65039],[65056,65059],[65279,65279],[65529,65531]],n=[[68097,68099],[68101,68102],[68108,68111],[68152,68154],[68159,68159],[119143,119145],[119155,119170],[119173,119179],[119210,119213],[119362,119364],[917505,917505],[917536,917631],[917760,917999]];let o;t.UnicodeV6=class{constructor(){if(this.version="6",!o){o=new Uint8Array(65536),o.fill(1),o[0]=0,o.fill(0,1,32),o.fill(0,127,160),o.fill(2,4352,4448),o[9001]=2,o[9002]=2,o.fill(2,11904,42192),o[12351]=1,o.fill(2,44032,55204),o.fill(2,63744,64256),o.fill(2,65040,65050),o.fill(2,65072,65136),o.fill(2,65280,65377),o.fill(2,65504,65511);for(let e=0;e<r.length;++e)o.fill(0,r[e][0],r[e][1]+1)}}wcwidth(e){return e<32?0:e<127?1:e<65536?o[e]:function(e,t){let i,s=0,r=t.length-1;if(e<t[0][0]||e>t[r][1])return!1;for(;r>=s;)if(i=s+r>>1,e>t[i][1])s=i+1;else{if(!(e<t[i][0]))return!0;r=i-1}return!1}(e,n)?0:e>=131072&&e<=196605||e>=196608&&e<=262141?2:1}charProperties(e,t){let i=this.wcwidth(e),r=0===i&&0!==t;if(r){const e=s.UnicodeService.extractWidth(t);0===e?r=!1:e>i&&(i=e)}return s.UnicodeService.createPropertyValue(0,i,r)}}},5981:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.WriteBuffer=void 0;const s=i(8460),r=i(844);class n extends r.Disposable{constructor(e){super(),this._action=e,this._writeBuffer=[],this._callbacks=[],this._pendingData=0,this._bufferOffset=0,this._isSyncWriting=!1,this._syncCalls=0,this._didUserInput=!1,this._onWriteParsed=this.register(new s.EventEmitter),this.onWriteParsed=this._onWriteParsed.event}handleUserInput(){this._didUserInput=!0}writeSync(e,t){if(void 0!==t&&this._syncCalls>t)return void(this._syncCalls=0);if(this._pendingData+=e.length,this._writeBuffer.push(e),this._callbacks.push(void 0),this._syncCalls++,this._isSyncWriting)return;let i;for(this._isSyncWriting=!0;i=this._writeBuffer.shift();){this._action(i);const e=this._callbacks.shift();e&&e()}this._pendingData=0,this._bufferOffset=2147483647,this._isSyncWriting=!1,this._syncCalls=0}write(e,t){if(this._pendingData>5e7)throw new Error("write data discarded, use flow control to avoid losing data");if(!this._writeBuffer.length){if(this._bufferOffset=0,this._didUserInput)return this._didUserInput=!1,this._pendingData+=e.length,this._writeBuffer.push(e),this._callbacks.push(t),void this._innerWrite();setTimeout((()=>this._innerWrite()))}this._pendingData+=e.length,this._writeBuffer.push(e),this._callbacks.push(t)}_innerWrite(e=0,t=!0){const i=e||Date.now();for(;this._writeBuffer.length>this._bufferOffset;){const e=this._writeBuffer[this._bufferOffset],s=this._action(e,t);if(s){const e=e=>Date.now()-i>=12?setTimeout((()=>this._innerWrite(0,e))):this._innerWrite(i,e);return void s.catch((e=>(queueMicrotask((()=>{throw e})),Promise.resolve(!1)))).then(e)}const r=this._callbacks[this._bufferOffset];if(r&&r(),this._bufferOffset++,this._pendingData-=e.length,Date.now()-i>=12)break}this._writeBuffer.length>this._bufferOffset?(this._bufferOffset>50&&(this._writeBuffer=this._writeBuffer.slice(this._bufferOffset),this._callbacks=this._callbacks.slice(this._bufferOffset),this._bufferOffset=0),setTimeout((()=>this._innerWrite()))):(this._writeBuffer.length=0,this._callbacks.length=0,this._pendingData=0,this._bufferOffset=0),this._onWriteParsed.fire()}}t.WriteBuffer=n},5941:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.toRgbString=t.parseColor=void 0;const i=/^([\da-f])\/([\da-f])\/([\da-f])$|^([\da-f]{2})\/([\da-f]{2})\/([\da-f]{2})$|^([\da-f]{3})\/([\da-f]{3})\/([\da-f]{3})$|^([\da-f]{4})\/([\da-f]{4})\/([\da-f]{4})$/,s=/^[\da-f]+$/;function r(e,t){const i=e.toString(16),s=i.length<2?"0"+i:i;switch(t){case 4:return i[0];case 8:return s;case 12:return(s+s).slice(0,3);default:return s+s}}t.parseColor=function(e){if(!e)return;let t=e.toLowerCase();if(0===t.indexOf("rgb:")){t=t.slice(4);const e=i.exec(t);if(e){const t=e[1]?15:e[4]?255:e[7]?4095:65535;return[Math.round(parseInt(e[1]||e[4]||e[7]||e[10],16)/t*255),Math.round(parseInt(e[2]||e[5]||e[8]||e[11],16)/t*255),Math.round(parseInt(e[3]||e[6]||e[9]||e[12],16)/t*255)]}}else if(0===t.indexOf("#")&&(t=t.slice(1),s.exec(t)&&[3,6,9,12].includes(t.length))){const e=t.length/3,i=[0,0,0];for(let s=0;s<3;++s){const r=parseInt(t.slice(e*s,e*s+e),16);i[s]=1===e?r<<4:2===e?r:3===e?r>>4:r>>8}return i}},t.toRgbString=function(e,t=16){const[i,s,n]=e;return`rgb:${r(i,t)}/${r(s,t)}/${r(n,t)}`}},5770:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.PAYLOAD_LIMIT=void 0,t.PAYLOAD_LIMIT=1e7},6351:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.DcsHandler=t.DcsParser=void 0;const s=i(482),r=i(8742),n=i(5770),o=[];t.DcsParser=class{constructor(){this._handlers=Object.create(null),this._active=o,this._ident=0,this._handlerFb=()=>{},this._stack={paused:!1,loopPosition:0,fallThrough:!1}}dispose(){this._handlers=Object.create(null),this._handlerFb=()=>{},this._active=o}registerHandler(e,t){void 0===this._handlers[e]&&(this._handlers[e]=[]);const i=this._handlers[e];return i.push(t),{dispose:()=>{const e=i.indexOf(t);-1!==e&&i.splice(e,1)}}}clearHandler(e){this._handlers[e]&&delete this._handlers[e]}setHandlerFallback(e){this._handlerFb=e}reset(){if(this._active.length)for(let e=this._stack.paused?this._stack.loopPosition-1:this._active.length-1;e>=0;--e)this._active[e].unhook(!1);this._stack.paused=!1,this._active=o,this._ident=0}hook(e,t){if(this.reset(),this._ident=e,this._active=this._handlers[e]||o,this._active.length)for(let e=this._active.length-1;e>=0;e--)this._active[e].hook(t);else this._handlerFb(this._ident,"HOOK",t)}put(e,t,i){if(this._active.length)for(let s=this._active.length-1;s>=0;s--)this._active[s].put(e,t,i);else this._handlerFb(this._ident,"PUT",(0,s.utf32ToString)(e,t,i))}unhook(e,t=!0){if(this._active.length){let i=!1,s=this._active.length-1,r=!1;if(this._stack.paused&&(s=this._stack.loopPosition-1,i=t,r=this._stack.fallThrough,this._stack.paused=!1),!r&&!1===i){for(;s>=0&&(i=this._active[s].unhook(e),!0!==i);s--)if(i instanceof Promise)return this._stack.paused=!0,this._stack.loopPosition=s,this._stack.fallThrough=!1,i;s--}for(;s>=0;s--)if(i=this._active[s].unhook(!1),i instanceof Promise)return this._stack.paused=!0,this._stack.loopPosition=s,this._stack.fallThrough=!0,i}else this._handlerFb(this._ident,"UNHOOK",e);this._active=o,this._ident=0}};const a=new r.Params;a.addParam(0),t.DcsHandler=class{constructor(e){this._handler=e,this._data="",this._params=a,this._hitLimit=!1}hook(e){this._params=e.length>1||e.params[0]?e.clone():a,this._data="",this._hitLimit=!1}put(e,t,i){this._hitLimit||(this._data+=(0,s.utf32ToString)(e,t,i),this._data.length>n.PAYLOAD_LIMIT&&(this._data="",this._hitLimit=!0))}unhook(e){let t=!1;if(this._hitLimit)t=!1;else if(e&&(t=this._handler(this._data,this._params),t instanceof Promise))return t.then((e=>(this._params=a,this._data="",this._hitLimit=!1,e)));return this._params=a,this._data="",this._hitLimit=!1,t}}},2015:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.EscapeSequenceParser=t.VT500_TRANSITION_TABLE=t.TransitionTable=void 0;const s=i(844),r=i(8742),n=i(6242),o=i(6351);class a{constructor(e){this.table=new Uint8Array(e)}setDefault(e,t){this.table.fill(e<<4|t)}add(e,t,i,s){this.table[t<<8|e]=i<<4|s}addMany(e,t,i,s){for(let r=0;r<e.length;r++)this.table[t<<8|e[r]]=i<<4|s}}t.TransitionTable=a;const h=160;t.VT500_TRANSITION_TABLE=function(){const e=new a(4095),t=Array.apply(null,Array(256)).map(((e,t)=>t)),i=(e,i)=>t.slice(e,i),s=i(32,127),r=i(0,24);r.push(25),r.push.apply(r,i(28,32));const n=i(0,14);let o;for(o in e.setDefault(1,0),e.addMany(s,0,2,0),n)e.addMany([24,26,153,154],o,3,0),e.addMany(i(128,144),o,3,0),e.addMany(i(144,152),o,3,0),e.add(156,o,0,0),e.add(27,o,11,1),e.add(157,o,4,8),e.addMany([152,158,159],o,0,7),e.add(155,o,11,3),e.add(144,o,11,9);return e.addMany(r,0,3,0),e.addMany(r,1,3,1),e.add(127,1,0,1),e.addMany(r,8,0,8),e.addMany(r,3,3,3),e.add(127,3,0,3),e.addMany(r,4,3,4),e.add(127,4,0,4),e.addMany(r,6,3,6),e.addMany(r,5,3,5),e.add(127,5,0,5),e.addMany(r,2,3,2),e.add(127,2,0,2),e.add(93,1,4,8),e.addMany(s,8,5,8),e.add(127,8,5,8),e.addMany([156,27,24,26,7],8,6,0),e.addMany(i(28,32),8,0,8),e.addMany([88,94,95],1,0,7),e.addMany(s,7,0,7),e.addMany(r,7,0,7),e.add(156,7,0,0),e.add(127,7,0,7),e.add(91,1,11,3),e.addMany(i(64,127),3,7,0),e.addMany(i(48,60),3,8,4),e.addMany([60,61,62,63],3,9,4),e.addMany(i(48,60),4,8,4),e.addMany(i(64,127),4,7,0),e.addMany([60,61,62,63],4,0,6),e.addMany(i(32,64),6,0,6),e.add(127,6,0,6),e.addMany(i(64,127),6,0,0),e.addMany(i(32,48),3,9,5),e.addMany(i(32,48),5,9,5),e.addMany(i(48,64),5,0,6),e.addMany(i(64,127),5,7,0),e.addMany(i(32,48),4,9,5),e.addMany(i(32,48),1,9,2),e.addMany(i(32,48),2,9,2),e.addMany(i(48,127),2,10,0),e.addMany(i(48,80),1,10,0),e.addMany(i(81,88),1,10,0),e.addMany([89,90,92],1,10,0),e.addMany(i(96,127),1,10,0),e.add(80,1,11,9),e.addMany(r,9,0,9),e.add(127,9,0,9),e.addMany(i(28,32),9,0,9),e.addMany(i(32,48),9,9,12),e.addMany(i(48,60),9,8,10),e.addMany([60,61,62,63],9,9,10),e.addMany(r,11,0,11),e.addMany(i(32,128),11,0,11),e.addMany(i(28,32),11,0,11),e.addMany(r,10,0,10),e.add(127,10,0,10),e.addMany(i(28,32),10,0,10),e.addMany(i(48,60),10,8,10),e.addMany([60,61,62,63],10,0,11),e.addMany(i(32,48),10,9,12),e.addMany(r,12,0,12),e.add(127,12,0,12),e.addMany(i(28,32),12,0,12),e.addMany(i(32,48),12,9,12),e.addMany(i(48,64),12,0,11),e.addMany(i(64,127),12,12,13),e.addMany(i(64,127),10,12,13),e.addMany(i(64,127),9,12,13),e.addMany(r,13,13,13),e.addMany(s,13,13,13),e.add(127,13,0,13),e.addMany([27,156,24,26],13,14,0),e.add(h,0,2,0),e.add(h,8,5,8),e.add(h,6,0,6),e.add(h,11,0,11),e.add(h,13,13,13),e}();class c extends s.Disposable{constructor(e=t.VT500_TRANSITION_TABLE){super(),this._transitions=e,this._parseStack={state:0,handlers:[],handlerPos:0,transition:0,chunkPos:0},this.initialState=0,this.currentState=this.initialState,this._params=new r.Params,this._params.addParam(0),this._collect=0,this.precedingJoinState=0,this._printHandlerFb=(e,t,i)=>{},this._executeHandlerFb=e=>{},this._csiHandlerFb=(e,t)=>{},this._escHandlerFb=e=>{},this._errorHandlerFb=e=>e,this._printHandler=this._printHandlerFb,this._executeHandlers=Object.create(null),this._csiHandlers=Object.create(null),this._escHandlers=Object.create(null),this.register((0,s.toDisposable)((()=>{this._csiHandlers=Object.create(null),this._executeHandlers=Object.create(null),this._escHandlers=Object.create(null)}))),this._oscParser=this.register(new n.OscParser),this._dcsParser=this.register(new o.DcsParser),this._errorHandler=this._errorHandlerFb,this.registerEscHandler({final:"\\"},(()=>!0))}_identifier(e,t=[64,126]){let i=0;if(e.prefix){if(e.prefix.length>1)throw new Error("only one byte as prefix supported");if(i=e.prefix.charCodeAt(0),i&&60>i||i>63)throw new Error("prefix must be in range 0x3c .. 0x3f")}if(e.intermediates){if(e.intermediates.length>2)throw new Error("only two bytes as intermediates are supported");for(let t=0;t<e.intermediates.length;++t){const s=e.intermediates.charCodeAt(t);if(32>s||s>47)throw new Error("intermediate must be in range 0x20 .. 0x2f");i<<=8,i|=s}}if(1!==e.final.length)throw new Error("final must be a single byte");const s=e.final.charCodeAt(0);if(t[0]>s||s>t[1])throw new Error(`final must be in range ${t[0]} .. ${t[1]}`);return i<<=8,i|=s,i}identToString(e){const t=[];for(;e;)t.push(String.fromCharCode(255&e)),e>>=8;return t.reverse().join("")}setPrintHandler(e){this._printHandler=e}clearPrintHandler(){this._printHandler=this._printHandlerFb}registerEscHandler(e,t){const i=this._identifier(e,[48,126]);void 0===this._escHandlers[i]&&(this._escHandlers[i]=[]);const s=this._escHandlers[i];return s.push(t),{dispose:()=>{const e=s.indexOf(t);-1!==e&&s.splice(e,1)}}}clearEscHandler(e){this._escHandlers[this._identifier(e,[48,126])]&&delete this._escHandlers[this._identifier(e,[48,126])]}setEscHandlerFallback(e){this._escHandlerFb=e}setExecuteHandler(e,t){this._executeHandlers[e.charCodeAt(0)]=t}clearExecuteHandler(e){this._executeHandlers[e.charCodeAt(0)]&&delete this._executeHandlers[e.charCodeAt(0)]}setExecuteHandlerFallback(e){this._executeHandlerFb=e}registerCsiHandler(e,t){const i=this._identifier(e);void 0===this._csiHandlers[i]&&(this._csiHandlers[i]=[]);const s=this._csiHandlers[i];return s.push(t),{dispose:()=>{const e=s.indexOf(t);-1!==e&&s.splice(e,1)}}}clearCsiHandler(e){this._csiHandlers[this._identifier(e)]&&delete this._csiHandlers[this._identifier(e)]}setCsiHandlerFallback(e){this._csiHandlerFb=e}registerDcsHandler(e,t){return this._dcsParser.registerHandler(this._identifier(e),t)}clearDcsHandler(e){this._dcsParser.clearHandler(this._identifier(e))}setDcsHandlerFallback(e){this._dcsParser.setHandlerFallback(e)}registerOscHandler(e,t){return this._oscParser.registerHandler(e,t)}clearOscHandler(e){this._oscParser.clearHandler(e)}setOscHandlerFallback(e){this._oscParser.setHandlerFallback(e)}setErrorHandler(e){this._errorHandler=e}clearErrorHandler(){this._errorHandler=this._errorHandlerFb}reset(){this.currentState=this.initialState,this._oscParser.reset(),this._dcsParser.reset(),this._params.reset(),this._params.addParam(0),this._collect=0,this.precedingJoinState=0,0!==this._parseStack.state&&(this._parseStack.state=2,this._parseStack.handlers=[])}_preserveStack(e,t,i,s,r){this._parseStack.state=e,this._parseStack.handlers=t,this._parseStack.handlerPos=i,this._parseStack.transition=s,this._parseStack.chunkPos=r}parse(e,t,i){let s,r=0,n=0,o=0;if(this._parseStack.state)if(2===this._parseStack.state)this._parseStack.state=0,o=this._parseStack.chunkPos+1;else{if(void 0===i||1===this._parseStack.state)throw this._parseStack.state=1,new Error("improper continuation due to previous async handler, giving up parsing");const t=this._parseStack.handlers;let n=this._parseStack.handlerPos-1;switch(this._parseStack.state){case 3:if(!1===i&&n>-1)for(;n>=0&&(s=t[n](this._params),!0!==s);n--)if(s instanceof Promise)return this._parseStack.handlerPos=n,s;this._parseStack.handlers=[];break;case 4:if(!1===i&&n>-1)for(;n>=0&&(s=t[n](),!0!==s);n--)if(s instanceof Promise)return this._parseStack.handlerPos=n,s;this._parseStack.handlers=[];break;case 6:if(r=e[this._parseStack.chunkPos],s=this._dcsParser.unhook(24!==r&&26!==r,i),s)return s;27===r&&(this._parseStack.transition|=1),this._params.reset(),this._params.addParam(0),this._collect=0;break;case 5:if(r=e[this._parseStack.chunkPos],s=this._oscParser.end(24!==r&&26!==r,i),s)return s;27===r&&(this._parseStack.transition|=1),this._params.reset(),this._params.addParam(0),this._collect=0}this._parseStack.state=0,o=this._parseStack.chunkPos+1,this.precedingJoinState=0,this.currentState=15&this._parseStack.transition}for(let i=o;i<t;++i){switch(r=e[i],n=this._transitions.table[this.currentState<<8|(r<160?r:h)],n>>4){case 2:for(let s=i+1;;++s){if(s>=t||(r=e[s])<32||r>126&&r<h){this._printHandler(e,i,s),i=s-1;break}if(++s>=t||(r=e[s])<32||r>126&&r<h){this._printHandler(e,i,s),i=s-1;break}if(++s>=t||(r=e[s])<32||r>126&&r<h){this._printHandler(e,i,s),i=s-1;break}if(++s>=t||(r=e[s])<32||r>126&&r<h){this._printHandler(e,i,s),i=s-1;break}}break;case 3:this._executeHandlers[r]?this._executeHandlers[r]():this._executeHandlerFb(r),this.precedingJoinState=0;break;case 0:break;case 1:if(this._errorHandler({position:i,code:r,currentState:this.currentState,collect:this._collect,params:this._params,abort:!1}).abort)return;break;case 7:const o=this._csiHandlers[this._collect<<8|r];let a=o?o.length-1:-1;for(;a>=0&&(s=o[a](this._params),!0!==s);a--)if(s instanceof Promise)return this._preserveStack(3,o,a,n,i),s;a<0&&this._csiHandlerFb(this._collect<<8|r,this._params),this.precedingJoinState=0;break;case 8:do{switch(r){case 59:this._params.addParam(0);break;case 58:this._params.addSubParam(-1);break;default:this._params.addDigit(r-48)}}while(++i<t&&(r=e[i])>47&&r<60);i--;break;case 9:this._collect<<=8,this._collect|=r;break;case 10:const c=this._escHandlers[this._collect<<8|r];let l=c?c.length-1:-1;for(;l>=0&&(s=c[l](),!0!==s);l--)if(s instanceof Promise)return this._preserveStack(4,c,l,n,i),s;l<0&&this._escHandlerFb(this._collect<<8|r),this.precedingJoinState=0;break;case 11:this._params.reset(),this._params.addParam(0),this._collect=0;break;case 12:this._dcsParser.hook(this._collect<<8|r,this._params);break;case 13:for(let s=i+1;;++s)if(s>=t||24===(r=e[s])||26===r||27===r||r>127&&r<h){this._dcsParser.put(e,i,s),i=s-1;break}break;case 14:if(s=this._dcsParser.unhook(24!==r&&26!==r),s)return this._preserveStack(6,[],0,n,i),s;27===r&&(n|=1),this._params.reset(),this._params.addParam(0),this._collect=0,this.precedingJoinState=0;break;case 4:this._oscParser.start();break;case 5:for(let s=i+1;;s++)if(s>=t||(r=e[s])<32||r>127&&r<h){this._oscParser.put(e,i,s),i=s-1;break}break;case 6:if(s=this._oscParser.end(24!==r&&26!==r),s)return this._preserveStack(5,[],0,n,i),s;27===r&&(n|=1),this._params.reset(),this._params.addParam(0),this._collect=0,this.precedingJoinState=0}this.currentState=15&n}}}t.EscapeSequenceParser=c},6242:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.OscHandler=t.OscParser=void 0;const s=i(5770),r=i(482),n=[];t.OscParser=class{constructor(){this._state=0,this._active=n,this._id=-1,this._handlers=Object.create(null),this._handlerFb=()=>{},this._stack={paused:!1,loopPosition:0,fallThrough:!1}}registerHandler(e,t){void 0===this._handlers[e]&&(this._handlers[e]=[]);const i=this._handlers[e];return i.push(t),{dispose:()=>{const e=i.indexOf(t);-1!==e&&i.splice(e,1)}}}clearHandler(e){this._handlers[e]&&delete this._handlers[e]}setHandlerFallback(e){this._handlerFb=e}dispose(){this._handlers=Object.create(null),this._handlerFb=()=>{},this._active=n}reset(){if(2===this._state)for(let e=this._stack.paused?this._stack.loopPosition-1:this._active.length-1;e>=0;--e)this._active[e].end(!1);this._stack.paused=!1,this._active=n,this._id=-1,this._state=0}_start(){if(this._active=this._handlers[this._id]||n,this._active.length)for(let e=this._active.length-1;e>=0;e--)this._active[e].start();else this._handlerFb(this._id,"START")}_put(e,t,i){if(this._active.length)for(let s=this._active.length-1;s>=0;s--)this._active[s].put(e,t,i);else this._handlerFb(this._id,"PUT",(0,r.utf32ToString)(e,t,i))}start(){this.reset(),this._state=1}put(e,t,i){if(3!==this._state){if(1===this._state)for(;t<i;){const i=e[t++];if(59===i){this._state=2,this._start();break}if(i<48||57<i)return void(this._state=3);-1===this._id&&(this._id=0),this._id=10*this._id+i-48}2===this._state&&i-t>0&&this._put(e,t,i)}}end(e,t=!0){if(0!==this._state){if(3!==this._state)if(1===this._state&&this._start(),this._active.length){let i=!1,s=this._active.length-1,r=!1;if(this._stack.paused&&(s=this._stack.loopPosition-1,i=t,r=this._stack.fallThrough,this._stack.paused=!1),!r&&!1===i){for(;s>=0&&(i=this._active[s].end(e),!0!==i);s--)if(i instanceof Promise)return this._stack.paused=!0,this._stack.loopPosition=s,this._stack.fallThrough=!1,i;s--}for(;s>=0;s--)if(i=this._active[s].end(!1),i instanceof Promise)return this._stack.paused=!0,this._stack.loopPosition=s,this._stack.fallThrough=!0,i}else this._handlerFb(this._id,"END",e);this._active=n,this._id=-1,this._state=0}}},t.OscHandler=class{constructor(e){this._handler=e,this._data="",this._hitLimit=!1}start(){this._data="",this._hitLimit=!1}put(e,t,i){this._hitLimit||(this._data+=(0,r.utf32ToString)(e,t,i),this._data.length>s.PAYLOAD_LIMIT&&(this._data="",this._hitLimit=!0))}end(e){let t=!1;if(this._hitLimit)t=!1;else if(e&&(t=this._handler(this._data),t instanceof Promise))return t.then((e=>(this._data="",this._hitLimit=!1,e)));return this._data="",this._hitLimit=!1,t}}},8742:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.Params=void 0;const i=2147483647;class s{static fromArray(e){const t=new s;if(!e.length)return t;for(let i=Array.isArray(e[0])?1:0;i<e.length;++i){const s=e[i];if(Array.isArray(s))for(let e=0;e<s.length;++e)t.addSubParam(s[e]);else t.addParam(s)}return t}constructor(e=32,t=32){if(this.maxLength=e,this.maxSubParamsLength=t,t>256)throw new Error("maxSubParamsLength must not be greater than 256");this.params=new Int32Array(e),this.length=0,this._subParams=new Int32Array(t),this._subParamsLength=0,this._subParamsIdx=new Uint16Array(e),this._rejectDigits=!1,this._rejectSubDigits=!1,this._digitIsSub=!1}clone(){const e=new s(this.maxLength,this.maxSubParamsLength);return e.params.set(this.params),e.length=this.length,e._subParams.set(this._subParams),e._subParamsLength=this._subParamsLength,e._subParamsIdx.set(this._subParamsIdx),e._rejectDigits=this._rejectDigits,e._rejectSubDigits=this._rejectSubDigits,e._digitIsSub=this._digitIsSub,e}toArray(){const e=[];for(let t=0;t<this.length;++t){e.push(this.params[t]);const i=this._subParamsIdx[t]>>8,s=255&this._subParamsIdx[t];s-i>0&&e.push(Array.prototype.slice.call(this._subParams,i,s))}return e}reset(){this.length=0,this._subParamsLength=0,this._rejectDigits=!1,this._rejectSubDigits=!1,this._digitIsSub=!1}addParam(e){if(this._digitIsSub=!1,this.length>=this.maxLength)this._rejectDigits=!0;else{if(e<-1)throw new Error("values lesser than -1 are not allowed");this._subParamsIdx[this.length]=this._subParamsLength<<8|this._subParamsLength,this.params[this.length++]=e>i?i:e}}addSubParam(e){if(this._digitIsSub=!0,this.length)if(this._rejectDigits||this._subParamsLength>=this.maxSubParamsLength)this._rejectSubDigits=!0;else{if(e<-1)throw new Error("values lesser than -1 are not allowed");this._subParams[this._subParamsLength++]=e>i?i:e,this._subParamsIdx[this.length-1]++}}hasSubParams(e){return(255&this._subParamsIdx[e])-(this._subParamsIdx[e]>>8)>0}getSubParams(e){const t=this._subParamsIdx[e]>>8,i=255&this._subParamsIdx[e];return i-t>0?this._subParams.subarray(t,i):null}getSubParamsAll(){const e={};for(let t=0;t<this.length;++t){const i=this._subParamsIdx[t]>>8,s=255&this._subParamsIdx[t];s-i>0&&(e[t]=this._subParams.slice(i,s))}return e}addDigit(e){let t;if(this._rejectDigits||!(t=this._digitIsSub?this._subParamsLength:this.length)||this._digitIsSub&&this._rejectSubDigits)return;const s=this._digitIsSub?this._subParams:this.params,r=s[t-1];s[t-1]=~r?Math.min(10*r+e,i):e}}t.Params=s},5741:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.AddonManager=void 0,t.AddonManager=class{constructor(){this._addons=[]}dispose(){for(let e=this._addons.length-1;e>=0;e--)this._addons[e].instance.dispose()}loadAddon(e,t){const i={instance:t,dispose:t.dispose,isDisposed:!1};this._addons.push(i),t.dispose=()=>this._wrappedAddonDispose(i),t.activate(e)}_wrappedAddonDispose(e){if(e.isDisposed)return;let t=-1;for(let i=0;i<this._addons.length;i++)if(this._addons[i]===e){t=i;break}if(-1===t)throw new Error("Could not dispose an addon that has not been loaded");e.isDisposed=!0,e.dispose.apply(e.instance),this._addons.splice(t,1)}}},8771:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.BufferApiView=void 0;const s=i(3785),r=i(511);t.BufferApiView=class{constructor(e,t){this._buffer=e,this.type=t}init(e){return this._buffer=e,this}get cursorY(){return this._buffer.y}get cursorX(){return this._buffer.x}get viewportY(){return this._buffer.ydisp}get baseY(){return this._buffer.ybase}get length(){return this._buffer.lines.length}getLine(e){const t=this._buffer.lines.get(e);if(t)return new s.BufferLineApiView(t)}getNullCell(){return new r.CellData}}},3785:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.BufferLineApiView=void 0;const s=i(511);t.BufferLineApiView=class{constructor(e){this._line=e}get isWrapped(){return this._line.isWrapped}get length(){return this._line.length}getCell(e,t){if(!(e<0||e>=this._line.length))return t?(this._line.loadCell(e,t),t):this._line.loadCell(e,new s.CellData)}translateToString(e,t,i){return this._line.translateToString(e,t,i)}}},8285:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.BufferNamespaceApi=void 0;const s=i(8771),r=i(8460),n=i(844);class o extends n.Disposable{constructor(e){super(),this._core=e,this._onBufferChange=this.register(new r.EventEmitter),this.onBufferChange=this._onBufferChange.event,this._normal=new s.BufferApiView(this._core.buffers.normal,"normal"),this._alternate=new s.BufferApiView(this._core.buffers.alt,"alternate"),this._core.buffers.onBufferActivate((()=>this._onBufferChange.fire(this.active)))}get active(){if(this._core.buffers.active===this._core.buffers.normal)return this.normal;if(this._core.buffers.active===this._core.buffers.alt)return this.alternate;throw new Error("Active buffer is neither normal nor alternate")}get normal(){return this._normal.init(this._core.buffers.normal)}get alternate(){return this._alternate.init(this._core.buffers.alt)}}t.BufferNamespaceApi=o},7975:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.ParserApi=void 0,t.ParserApi=class{constructor(e){this._core=e}registerCsiHandler(e,t){return this._core.registerCsiHandler(e,(e=>t(e.toArray())))}addCsiHandler(e,t){return this.registerCsiHandler(e,t)}registerDcsHandler(e,t){return this._core.registerDcsHandler(e,((e,i)=>t(e,i.toArray())))}addDcsHandler(e,t){return this.registerDcsHandler(e,t)}registerEscHandler(e,t){return this._core.registerEscHandler(e,t)}addEscHandler(e,t){return this.registerEscHandler(e,t)}registerOscHandler(e,t){return this._core.registerOscHandler(e,t)}addOscHandler(e,t){return this.registerOscHandler(e,t)}}},7090:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.UnicodeApi=void 0,t.UnicodeApi=class{constructor(e){this._core=e}register(e){this._core.unicodeService.register(e)}get versions(){return this._core.unicodeService.versions}get activeVersion(){return this._core.unicodeService.activeVersion}set activeVersion(e){this._core.unicodeService.activeVersion=e}}},744:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.BufferService=t.MINIMUM_ROWS=t.MINIMUM_COLS=void 0;const n=i(8460),o=i(844),a=i(5295),h=i(2585);t.MINIMUM_COLS=2,t.MINIMUM_ROWS=1;let c=t.BufferService=class extends o.Disposable{get buffer(){return this.buffers.active}constructor(e){super(),this.isUserScrolling=!1,this._onResize=this.register(new n.EventEmitter),this.onResize=this._onResize.event,this._onScroll=this.register(new n.EventEmitter),this.onScroll=this._onScroll.event,this.cols=Math.max(e.rawOptions.cols||0,t.MINIMUM_COLS),this.rows=Math.max(e.rawOptions.rows||0,t.MINIMUM_ROWS),this.buffers=this.register(new a.BufferSet(e,this))}resize(e,t){this.cols=e,this.rows=t,this.buffers.resize(e,t),this._onResize.fire({cols:e,rows:t})}reset(){this.buffers.reset(),this.isUserScrolling=!1}scroll(e,t=!1){const i=this.buffer;let s;s=this._cachedBlankLine,s&&s.length===this.cols&&s.getFg(0)===e.fg&&s.getBg(0)===e.bg||(s=i.getBlankLine(e,t),this._cachedBlankLine=s),s.isWrapped=t;const r=i.ybase+i.scrollTop,n=i.ybase+i.scrollBottom;if(0===i.scrollTop){const e=i.lines.isFull;n===i.lines.length-1?e?i.lines.recycle().copyFrom(s):i.lines.push(s.clone()):i.lines.splice(n+1,0,s.clone()),e?this.isUserScrolling&&(i.ydisp=Math.max(i.ydisp-1,0)):(i.ybase++,this.isUserScrolling||i.ydisp++)}else{const e=n-r+1;i.lines.shiftElements(r+1,e-1,-1),i.lines.set(n,s.clone())}this.isUserScrolling||(i.ydisp=i.ybase),this._onScroll.fire(i.ydisp)}scrollLines(e,t,i){const s=this.buffer;if(e<0){if(0===s.ydisp)return;this.isUserScrolling=!0}else e+s.ydisp>=s.ybase&&(this.isUserScrolling=!1);const r=s.ydisp;s.ydisp=Math.max(Math.min(s.ydisp+e,s.ybase),0),r!==s.ydisp&&(t||this._onScroll.fire(s.ydisp))}};t.BufferService=c=s([r(0,h.IOptionsService)],c)},7994:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.CharsetService=void 0,t.CharsetService=class{constructor(){this.glevel=0,this._charsets=[]}reset(){this.charset=void 0,this._charsets=[],this.glevel=0}setgLevel(e){this.glevel=e,this.charset=this._charsets[e]}setgCharset(e,t){this._charsets[e]=t,this.glevel===e&&(this.charset=t)}}},1753:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.CoreMouseService=void 0;const n=i(2585),o=i(8460),a=i(844),h={NONE:{events:0,restrict:()=>!1},X10:{events:1,restrict:e=>4!==e.button&&1===e.action&&(e.ctrl=!1,e.alt=!1,e.shift=!1,!0)},VT200:{events:19,restrict:e=>32!==e.action},DRAG:{events:23,restrict:e=>32!==e.action||3!==e.button},ANY:{events:31,restrict:e=>!0}};function c(e,t){let i=(e.ctrl?16:0)|(e.shift?4:0)|(e.alt?8:0);return 4===e.button?(i|=64,i|=e.action):(i|=3&e.button,4&e.button&&(i|=64),8&e.button&&(i|=128),32===e.action?i|=32:0!==e.action||t||(i|=3)),i}const l=String.fromCharCode,d={DEFAULT:e=>{const t=[c(e,!1)+32,e.col+32,e.row+32];return t[0]>255||t[1]>255||t[2]>255?"":`[M${l(t[0])}${l(t[1])}${l(t[2])}`},SGR:e=>{const t=0===e.action&&4!==e.button?"m":"M";return`[<${c(e,!0)};${e.col};${e.row}${t}`},SGR_PIXELS:e=>{const t=0===e.action&&4!==e.button?"m":"M";return`[<${c(e,!0)};${e.x};${e.y}${t}`}};let _=t.CoreMouseService=class extends a.Disposable{constructor(e,t){super(),this._bufferService=e,this._coreService=t,this._protocols={},this._encodings={},this._activeProtocol="",this._activeEncoding="",this._lastEvent=null,this._onProtocolChange=this.register(new o.EventEmitter),this.onProtocolChange=this._onProtocolChange.event;for(const e of Object.keys(h))this.addProtocol(e,h[e]);for(const e of Object.keys(d))this.addEncoding(e,d[e]);this.reset()}addProtocol(e,t){this._protocols[e]=t}addEncoding(e,t){this._encodings[e]=t}get activeProtocol(){return this._activeProtocol}get areMouseEventsActive(){return 0!==this._protocols[this._activeProtocol].events}set activeProtocol(e){if(!this._protocols[e])throw new Error(`unknown protocol "${e}"`);this._activeProtocol=e,this._onProtocolChange.fire(this._protocols[e].events)}get activeEncoding(){return this._activeEncoding}set activeEncoding(e){if(!this._encodings[e])throw new Error(`unknown encoding "${e}"`);this._activeEncoding=e}reset(){this.activeProtocol="NONE",this.activeEncoding="DEFAULT",this._lastEvent=null}triggerMouseEvent(e){if(e.col<0||e.col>=this._bufferService.cols||e.row<0||e.row>=this._bufferService.rows)return!1;if(4===e.button&&32===e.action)return!1;if(3===e.button&&32!==e.action)return!1;if(4!==e.button&&(2===e.action||3===e.action))return!1;if(e.col++,e.row++,32===e.action&&this._lastEvent&&this._equalEvents(this._lastEvent,e,"SGR_PIXELS"===this._activeEncoding))return!1;if(!this._protocols[this._activeProtocol].restrict(e))return!1;const t=this._encodings[this._activeEncoding](e);return t&&("DEFAULT"===this._activeEncoding?this._coreService.triggerBinaryEvent(t):this._coreService.triggerDataEvent(t,!0)),this._lastEvent=e,!0}explainEvents(e){return{down:!!(1&e),up:!!(2&e),drag:!!(4&e),move:!!(8&e),wheel:!!(16&e)}}_equalEvents(e,t,i){if(i){if(e.x!==t.x)return!1;if(e.y!==t.y)return!1}else{if(e.col!==t.col)return!1;if(e.row!==t.row)return!1}return e.button===t.button&&e.action===t.action&&e.ctrl===t.ctrl&&e.alt===t.alt&&e.shift===t.shift}};t.CoreMouseService=_=s([r(0,n.IBufferService),r(1,n.ICoreService)],_)},6975:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.CoreService=void 0;const n=i(1439),o=i(8460),a=i(844),h=i(2585),c=Object.freeze({insertMode:!1}),l=Object.freeze({applicationCursorKeys:!1,applicationKeypad:!1,bracketedPasteMode:!1,origin:!1,reverseWraparound:!1,sendFocus:!1,wraparound:!0});let d=t.CoreService=class extends a.Disposable{constructor(e,t,i){super(),this._bufferService=e,this._logService=t,this._optionsService=i,this.isCursorInitialized=!1,this.isCursorHidden=!1,this._onData=this.register(new o.EventEmitter),this.onData=this._onData.event,this._onUserInput=this.register(new o.EventEmitter),this.onUserInput=this._onUserInput.event,this._onBinary=this.register(new o.EventEmitter),this.onBinary=this._onBinary.event,this._onRequestScrollToBottom=this.register(new o.EventEmitter),this.onRequestScrollToBottom=this._onRequestScrollToBottom.event,this.modes=(0,n.clone)(c),this.decPrivateModes=(0,n.clone)(l)}reset(){this.modes=(0,n.clone)(c),this.decPrivateModes=(0,n.clone)(l)}triggerDataEvent(e,t=!1){if(this._optionsService.rawOptions.disableStdin)return;const i=this._bufferService.buffer;t&&this._optionsService.rawOptions.scrollOnUserInput&&i.ybase!==i.ydisp&&this._onRequestScrollToBottom.fire(),t&&this._onUserInput.fire(),this._logService.debug(`sending data "${e}"`,(()=>e.split("").map((e=>e.charCodeAt(0))))),this._onData.fire(e)}triggerBinaryEvent(e){this._optionsService.rawOptions.disableStdin||(this._logService.debug(`sending binary "${e}"`,(()=>e.split("").map((e=>e.charCodeAt(0))))),this._onBinary.fire(e))}};t.CoreService=d=s([r(0,h.IBufferService),r(1,h.ILogService),r(2,h.IOptionsService)],d)},9074:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.DecorationService=void 0;const s=i(8055),r=i(8460),n=i(844),o=i(6106);let a=0,h=0;class c extends n.Disposable{get decorations(){return this._decorations.values()}constructor(){super(),this._decorations=new o.SortedList((e=>e?.marker.line)),this._onDecorationRegistered=this.register(new r.EventEmitter),this.onDecorationRegistered=this._onDecorationRegistered.event,this._onDecorationRemoved=this.register(new r.EventEmitter),this.onDecorationRemoved=this._onDecorationRemoved.event,this.register((0,n.toDisposable)((()=>this.reset())))}registerDecoration(e){if(e.marker.isDisposed)return;const t=new l(e);if(t){const e=t.marker.onDispose((()=>t.dispose()));t.onDispose((()=>{t&&(this._decorations.delete(t)&&this._onDecorationRemoved.fire(t),e.dispose())})),this._decorations.insert(t),this._onDecorationRegistered.fire(t)}return t}reset(){for(const e of this._decorations.values())e.dispose();this._decorations.clear()}*getDecorationsAtCell(e,t,i){let s=0,r=0;for(const n of this._decorations.getKeyIterator(t))s=n.options.x??0,r=s+(n.options.width??1),e>=s&&e<r&&(!i||(n.options.layer??"bottom")===i)&&(yield n)}forEachDecorationAtCell(e,t,i,s){this._decorations.forEachByKey(t,(t=>{a=t.options.x??0,h=a+(t.options.width??1),e>=a&&e<h&&(!i||(t.options.layer??"bottom")===i)&&s(t)}))}}t.DecorationService=c;class l extends n.Disposable{get isDisposed(){return this._isDisposed}get backgroundColorRGB(){return null===this._cachedBg&&(this.options.backgroundColor?this._cachedBg=s.css.toColor(this.options.backgroundColor):this._cachedBg=void 0),this._cachedBg}get foregroundColorRGB(){return null===this._cachedFg&&(this.options.foregroundColor?this._cachedFg=s.css.toColor(this.options.foregroundColor):this._cachedFg=void 0),this._cachedFg}constructor(e){super(),this.options=e,this.onRenderEmitter=this.register(new r.EventEmitter),this.onRender=this.onRenderEmitter.event,this._onDispose=this.register(new r.EventEmitter),this.onDispose=this._onDispose.event,this._cachedBg=null,this._cachedFg=null,this.marker=e.marker,this.options.overviewRulerOptions&&!this.options.overviewRulerOptions.position&&(this.options.overviewRulerOptions.position="full")}dispose(){this._onDispose.fire(),super.dispose()}}},4348:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.InstantiationService=t.ServiceCollection=void 0;const s=i(2585),r=i(8343);class n{constructor(...e){this._entries=new Map;for(const[t,i]of e)this.set(t,i)}set(e,t){const i=this._entries.get(e);return this._entries.set(e,t),i}forEach(e){for(const[t,i]of this._entries.entries())e(t,i)}has(e){return this._entries.has(e)}get(e){return this._entries.get(e)}}t.ServiceCollection=n,t.InstantiationService=class{constructor(){this._services=new n,this._services.set(s.IInstantiationService,this)}setService(e,t){this._services.set(e,t)}getService(e){return this._services.get(e)}createInstance(e,...t){const i=(0,r.getServiceDependencies)(e).sort(((e,t)=>e.index-t.index)),s=[];for(const t of i){const i=this._services.get(t.id);if(!i)throw new Error(`[createInstance] ${e.name} depends on UNKNOWN service ${t.id}.`);s.push(i)}const n=i.length>0?i[0].index:t.length;if(t.length!==n)throw new Error(`[createInstance] First service dependency of ${e.name} at position ${n+1} conflicts with ${t.length} static arguments`);return new e(...[...t,...s])}}},7866:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.traceCall=t.setTraceLogger=t.LogService=void 0;const n=i(844),o=i(2585),a={trace:o.LogLevelEnum.TRACE,debug:o.LogLevelEnum.DEBUG,info:o.LogLevelEnum.INFO,warn:o.LogLevelEnum.WARN,error:o.LogLevelEnum.ERROR,off:o.LogLevelEnum.OFF};let h,c=t.LogService=class extends n.Disposable{get logLevel(){return this._logLevel}constructor(e){super(),this._optionsService=e,this._logLevel=o.LogLevelEnum.OFF,this._updateLogLevel(),this.register(this._optionsService.onSpecificOptionChange("logLevel",(()=>this._updateLogLevel()))),h=this}_updateLogLevel(){this._logLevel=a[this._optionsService.rawOptions.logLevel]}_evalLazyOptionalParams(e){for(let t=0;t<e.length;t++)"function"==typeof e[t]&&(e[t]=e[t]())}_log(e,t,i){this._evalLazyOptionalParams(i),e.call(console,(this._optionsService.options.logger?"":"xterm.js: ")+t,...i)}trace(e,...t){this._logLevel<=o.LogLevelEnum.TRACE&&this._log(this._optionsService.options.logger?.trace.bind(this._optionsService.options.logger)??console.log,e,t)}debug(e,...t){this._logLevel<=o.LogLevelEnum.DEBUG&&this._log(this._optionsService.options.logger?.debug.bind(this._optionsService.options.logger)??console.log,e,t)}info(e,...t){this._logLevel<=o.LogLevelEnum.INFO&&this._log(this._optionsService.options.logger?.info.bind(this._optionsService.options.logger)??console.info,e,t)}warn(e,...t){this._logLevel<=o.LogLevelEnum.WARN&&this._log(this._optionsService.options.logger?.warn.bind(this._optionsService.options.logger)??console.warn,e,t)}error(e,...t){this._logLevel<=o.LogLevelEnum.ERROR&&this._log(this._optionsService.options.logger?.error.bind(this._optionsService.options.logger)??console.error,e,t)}};t.LogService=c=s([r(0,o.IOptionsService)],c),t.setTraceLogger=function(e){h=e},t.traceCall=function(e,t,i){if("function"!=typeof i.value)throw new Error("not supported");const s=i.value;i.value=function(...e){if(h.logLevel!==o.LogLevelEnum.TRACE)return s.apply(this,e);h.trace(`GlyphRenderer#${s.name}(${e.map((e=>JSON.stringify(e))).join(", ")})`);const t=s.apply(this,e);return h.trace(`GlyphRenderer#${s.name} return`,t),t}}},7302:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.OptionsService=t.DEFAULT_OPTIONS=void 0;const s=i(8460),r=i(844),n=i(6114);t.DEFAULT_OPTIONS={cols:80,rows:24,cursorBlink:!1,cursorStyle:"block",cursorWidth:1,cursorInactiveStyle:"outline",customGlyphs:!0,drawBoldTextInBrightColors:!0,documentOverride:null,fastScrollModifier:"alt",fastScrollSensitivity:5,fontFamily:"courier-new, courier, monospace",fontSize:15,fontWeight:"normal",fontWeightBold:"bold",ignoreBracketedPasteMode:!1,lineHeight:1,letterSpacing:0,linkHandler:null,logLevel:"info",logger:null,scrollback:1e3,scrollOnUserInput:!0,scrollSensitivity:1,screenReaderMode:!1,smoothScrollDuration:0,macOptionIsMeta:!1,macOptionClickForcesSelection:!1,minimumContrastRatio:1,disableStdin:!1,allowProposedApi:!1,allowTransparency:!1,tabStopWidth:8,theme:{},rescaleOverlappingGlyphs:!1,rightClickSelectsWord:n.isMac,windowOptions:{},windowsMode:!1,windowsPty:{},wordSeparator:" ()[]{}',\"`",altClickMovesCursor:!0,convertEol:!1,termName:"xterm",cancelEvents:!1,overviewRulerWidth:0};const o=["normal","bold","100","200","300","400","500","600","700","800","900"];class a extends r.Disposable{constructor(e){super(),this._onOptionChange=this.register(new s.EventEmitter),this.onOptionChange=this._onOptionChange.event;const i={...t.DEFAULT_OPTIONS};for(const t in e)if(t in i)try{const s=e[t];i[t]=this._sanitizeAndValidateOption(t,s)}catch(e){console.error(e)}this.rawOptions=i,this.options={...i},this._setupOptions(),this.register((0,r.toDisposable)((()=>{this.rawOptions.linkHandler=null,this.rawOptions.documentOverride=null})))}onSpecificOptionChange(e,t){return this.onOptionChange((i=>{i===e&&t(this.rawOptions[e])}))}onMultipleOptionChange(e,t){return this.onOptionChange((i=>{-1!==e.indexOf(i)&&t()}))}_setupOptions(){const e=e=>{if(!(e in t.DEFAULT_OPTIONS))throw new Error(`No option with key "${e}"`);return this.rawOptions[e]},i=(e,i)=>{if(!(e in t.DEFAULT_OPTIONS))throw new Error(`No option with key "${e}"`);i=this._sanitizeAndValidateOption(e,i),this.rawOptions[e]!==i&&(this.rawOptions[e]=i,this._onOptionChange.fire(e))};for(const t in this.rawOptions){const s={get:e.bind(this,t),set:i.bind(this,t)};Object.defineProperty(this.options,t,s)}}_sanitizeAndValidateOption(e,i){switch(e){case"cursorStyle":if(i||(i=t.DEFAULT_OPTIONS[e]),!function(e){return"block"===e||"underline"===e||"bar"===e}(i))throw new Error(`"${i}" is not a valid value for ${e}`);break;case"wordSeparator":i||(i=t.DEFAULT_OPTIONS[e]);break;case"fontWeight":case"fontWeightBold":if("number"==typeof i&&1<=i&&i<=1e3)break;i=o.includes(i)?i:t.DEFAULT_OPTIONS[e];break;case"cursorWidth":i=Math.floor(i);case"lineHeight":case"tabStopWidth":if(i<1)throw new Error(`${e} cannot be less than 1, value: ${i}`);break;case"minimumContrastRatio":i=Math.max(1,Math.min(21,Math.round(10*i)/10));break;case"scrollback":if((i=Math.min(i,4294967295))<0)throw new Error(`${e} cannot be less than 0, value: ${i}`);break;case"fastScrollSensitivity":case"scrollSensitivity":if(i<=0)throw new Error(`${e} cannot be less than or equal to 0, value: ${i}`);break;case"rows":case"cols":if(!i&&0!==i)throw new Error(`${e} must be numeric, value: ${i}`);break;case"windowsPty":i=i??{}}return i}}t.OptionsService=a},2660:function(e,t,i){var s=this&&this.__decorate||function(e,t,i,s){var r,n=arguments.length,o=n<3?t:null===s?s=Object.getOwnPropertyDescriptor(t,i):s;if("object"==typeof Reflect&&"function"==typeof Reflect.decorate)o=Reflect.decorate(e,t,i,s);else for(var a=e.length-1;a>=0;a--)(r=e[a])&&(o=(n<3?r(o):n>3?r(t,i,o):r(t,i))||o);return n>3&&o&&Object.defineProperty(t,i,o),o},r=this&&this.__param||function(e,t){return function(i,s){t(i,s,e)}};Object.defineProperty(t,"__esModule",{value:!0}),t.OscLinkService=void 0;const n=i(2585);let o=t.OscLinkService=class{constructor(e){this._bufferService=e,this._nextId=1,this._entriesWithId=new Map,this._dataByLinkId=new Map}registerLink(e){const t=this._bufferService.buffer;if(void 0===e.id){const i=t.addMarker(t.ybase+t.y),s={data:e,id:this._nextId++,lines:[i]};return i.onDispose((()=>this._removeMarkerFromLink(s,i))),this._dataByLinkId.set(s.id,s),s.id}const i=e,s=this._getEntryIdKey(i),r=this._entriesWithId.get(s);if(r)return this.addLineToLink(r.id,t.ybase+t.y),r.id;const n=t.addMarker(t.ybase+t.y),o={id:this._nextId++,key:this._getEntryIdKey(i),data:i,lines:[n]};return n.onDispose((()=>this._removeMarkerFromLink(o,n))),this._entriesWithId.set(o.key,o),this._dataByLinkId.set(o.id,o),o.id}addLineToLink(e,t){const i=this._dataByLinkId.get(e);if(i&&i.lines.every((e=>e.line!==t))){const e=this._bufferService.buffer.addMarker(t);i.lines.push(e),e.onDispose((()=>this._removeMarkerFromLink(i,e)))}}getLinkData(e){return this._dataByLinkId.get(e)?.data}_getEntryIdKey(e){return`${e.id};;${e.uri}`}_removeMarkerFromLink(e,t){const i=e.lines.indexOf(t);-1!==i&&(e.lines.splice(i,1),0===e.lines.length&&(void 0!==e.data.id&&this._entriesWithId.delete(e.key),this._dataByLinkId.delete(e.id)))}};t.OscLinkService=o=s([r(0,n.IBufferService)],o)},8343:(e,t)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.createDecorator=t.getServiceDependencies=t.serviceRegistry=void 0;const i="di$target",s="di$dependencies";t.serviceRegistry=new Map,t.getServiceDependencies=function(e){return e[s]||[]},t.createDecorator=function(e){if(t.serviceRegistry.has(e))return t.serviceRegistry.get(e);const r=function(e,t,n){if(3!==arguments.length)throw new Error("@IServiceName-decorator can only be used to decorate a parameter");!function(e,t,r){t[i]===t?t[s].push({id:e,index:r}):(t[s]=[{id:e,index:r}],t[i]=t)}(r,e,n)};return r.toString=()=>e,t.serviceRegistry.set(e,r),r}},2585:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.IDecorationService=t.IUnicodeService=t.IOscLinkService=t.IOptionsService=t.ILogService=t.LogLevelEnum=t.IInstantiationService=t.ICharsetService=t.ICoreService=t.ICoreMouseService=t.IBufferService=void 0;const s=i(8343);var r;t.IBufferService=(0,s.createDecorator)("BufferService"),t.ICoreMouseService=(0,s.createDecorator)("CoreMouseService"),t.ICoreService=(0,s.createDecorator)("CoreService"),t.ICharsetService=(0,s.createDecorator)("CharsetService"),t.IInstantiationService=(0,s.createDecorator)("InstantiationService"),function(e){e[e.TRACE=0]="TRACE",e[e.DEBUG=1]="DEBUG",e[e.INFO=2]="INFO",e[e.WARN=3]="WARN",e[e.ERROR=4]="ERROR",e[e.OFF=5]="OFF"}(r||(t.LogLevelEnum=r={})),t.ILogService=(0,s.createDecorator)("LogService"),t.IOptionsService=(0,s.createDecorator)("OptionsService"),t.IOscLinkService=(0,s.createDecorator)("OscLinkService"),t.IUnicodeService=(0,s.createDecorator)("UnicodeService"),t.IDecorationService=(0,s.createDecorator)("DecorationService")},1480:(e,t,i)=>{Object.defineProperty(t,"__esModule",{value:!0}),t.UnicodeService=void 0;const s=i(8460),r=i(225);class n{static extractShouldJoin(e){return 0!=(1&e)}static extractWidth(e){return e>>1&3}static extractCharKind(e){return e>>3}static createPropertyValue(e,t,i=!1){return(16777215&e)<<3|(3&t)<<1|(i?1:0)}constructor(){this._providers=Object.create(null),this._active="",this._onChange=new s.EventEmitter,this.onChange=this._onChange.event;const e=new r.UnicodeV6;this.register(e),this._active=e.version,this._activeProvider=e}dispose(){this._onChange.dispose()}get versions(){return Object.keys(this._providers)}get activeVersion(){return this._active}set activeVersion(e){if(!this._providers[e])throw new Error(`unknown Unicode version "${e}"`);this._active=e,this._activeProvider=this._providers[e],this._onChange.fire(e)}register(e){this._providers[e.version]=e}wcwidth(e){return this._activeProvider.wcwidth(e)}getStringCellWidth(e){let t=0,i=0;const s=e.length;for(let r=0;r<s;++r){let o=e.charCodeAt(r);if(55296<=o&&o<=56319){if(++r>=s)return t+this.wcwidth(o);const i=e.charCodeAt(r);56320<=i&&i<=57343?o=1024*(o-55296)+i-56320+65536:t+=this.wcwidth(i)}const a=this.charProperties(o,i);let h=n.extractWidth(a);n.extractShouldJoin(a)&&(h-=n.extractWidth(i)),t+=h,i=a}return t}charProperties(e,t){return this._activeProvider.charProperties(e,t)}}t.UnicodeService=n}},t={};function i(s){var r=t[s];if(void 0!==r)return r.exports;var n=t[s]={exports:{}};return e[s].call(n.exports,n,n.exports,i),n.exports}var s={};return(()=>{var e=s;Object.defineProperty(e,"__esModule",{value:!0}),e.Terminal=void 0;const t=i(9042),r=i(3236),n=i(844),o=i(5741),a=i(8285),h=i(7975),c=i(7090),l=["cols","rows"];class d extends n.Disposable{constructor(e){super(),this._core=this.register(new r.Terminal(e)),this._addonManager=this.register(new o.AddonManager),this._publicOptions={...this._core.options};const t=e=>this._core.options[e],i=(e,t)=>{this._checkReadonlyOptions(e),this._core.options[e]=t};for(const e in this._core.options){const s={get:t.bind(this,e),set:i.bind(this,e)};Object.defineProperty(this._publicOptions,e,s)}}_checkReadonlyOptions(e){if(l.includes(e))throw new Error(`Option "${e}" can only be set in the constructor`)}_checkProposedApi(){if(!this._core.optionsService.rawOptions.allowProposedApi)throw new Error("You must set the allowProposedApi option to true to use proposed API")}get onBell(){return this._core.onBell}get onBinary(){return this._core.onBinary}get onCursorMove(){return this._core.onCursorMove}get onData(){return this._core.onData}get onKey(){return this._core.onKey}get onLineFeed(){return this._core.onLineFeed}get onRender(){return this._core.onRender}get onResize(){return this._core.onResize}get onScroll(){return this._core.onScroll}get onSelectionChange(){return this._core.onSelectionChange}get onTitleChange(){return this._core.onTitleChange}get onWriteParsed(){return this._core.onWriteParsed}get element(){return this._core.element}get parser(){return this._parser||(this._parser=new h.ParserApi(this._core)),this._parser}get unicode(){return this._checkProposedApi(),new c.UnicodeApi(this._core)}get textarea(){return this._core.textarea}get rows(){return this._core.rows}get cols(){return this._core.cols}get buffer(){return this._buffer||(this._buffer=this.register(new a.BufferNamespaceApi(this._core))),this._buffer}get markers(){return this._checkProposedApi(),this._core.markers}get modes(){const e=this._core.coreService.decPrivateModes;let t="none";switch(this._core.coreMouseService.activeProtocol){case"X10":t="x10";break;case"VT200":t="vt200";break;case"DRAG":t="drag";break;case"ANY":t="any"}return{applicationCursorKeysMode:e.applicationCursorKeys,applicationKeypadMode:e.applicationKeypad,bracketedPasteMode:e.bracketedPasteMode,insertMode:this._core.coreService.modes.insertMode,mouseTrackingMode:t,originMode:e.origin,reverseWraparoundMode:e.reverseWraparound,sendFocusMode:e.sendFocus,wraparoundMode:e.wraparound}}get options(){return this._publicOptions}set options(e){for(const t in e)this._publicOptions[t]=e[t]}blur(){this._core.blur()}focus(){this._core.focus()}input(e,t=!0){this._core.input(e,t)}resize(e,t){this._verifyIntegers(e,t),this._core.resize(e,t)}open(e){this._core.open(e)}attachCustomKeyEventHandler(e){this._core.attachCustomKeyEventHandler(e)}attachCustomWheelEventHandler(e){this._core.attachCustomWheelEventHandler(e)}registerLinkProvider(e){return this._core.registerLinkProvider(e)}registerCharacterJoiner(e){return this._checkProposedApi(),this._core.registerCharacterJoiner(e)}deregisterCharacterJoiner(e){this._checkProposedApi(),this._core.deregisterCharacterJoiner(e)}registerMarker(e=0){return this._verifyIntegers(e),this._core.registerMarker(e)}registerDecoration(e){return this._checkProposedApi(),this._verifyPositiveIntegers(e.x??0,e.width??0,e.height??0),this._core.registerDecoration(e)}hasSelection(){return this._core.hasSelection()}select(e,t,i){this._verifyIntegers(e,t,i),this._core.select(e,t,i)}getSelection(){return this._core.getSelection()}getSelectionPosition(){return this._core.getSelectionPosition()}clearSelection(){this._core.clearSelection()}selectAll(){this._core.selectAll()}selectLines(e,t){this._verifyIntegers(e,t),this._core.selectLines(e,t)}dispose(){super.dispose()}scrollLines(e){this._verifyIntegers(e),this._core.scrollLines(e)}scrollPages(e){this._verifyIntegers(e),this._core.scrollPages(e)}scrollToTop(){this._core.scrollToTop()}scrollToBottom(){this._core.scrollToBottom()}scrollToLine(e){this._verifyIntegers(e),this._core.scrollToLine(e)}clear(){this._core.clear()}write(e,t){this._core.write(e,t)}writeln(e,t){this._core.write(e),this._core.write("\r\n",t)}paste(e){this._core.paste(e)}refresh(e,t){this._verifyIntegers(e,t),this._core.refresh(e,t)}reset(){this._core.reset()}clearTextureAtlas(){this._core.clearTextureAtlas()}loadAddon(e){this._addonManager.loadAddon(this,e)}static get strings(){return t}_verifyIntegers(...e){for(const t of e)if(t===1/0||isNaN(t)||t%1!=0)throw new Error("This API only accepts integers")}_verifyPositiveIntegers(...e){for(const t of e)if(t&&(t===1/0||isNaN(t)||t%1!=0||t<0))throw new Error("This API only accepts positive integers")}}e.Terminal=d})(),s})()));

FIM_MVOS_ARQUIVO
cat > "$PASTA/xterm-fit.js" <<'FIM_MVOS_ARQUIVO'
!function(e,t){"object"==typeof exports&&"object"==typeof module?module.exports=t():"function"==typeof define&&define.amd?define([],t):"object"==typeof exports?exports.FitAddon=t():e.FitAddon=t()}(self,(()=>(()=>{"use strict";var e={};return(()=>{var t=e;Object.defineProperty(t,"__esModule",{value:!0}),t.FitAddon=void 0,t.FitAddon=class{activate(e){this._terminal=e}dispose(){}fit(){const e=this.proposeDimensions();if(!e||!this._terminal||isNaN(e.cols)||isNaN(e.rows))return;const t=this._terminal._core;this._terminal.rows===e.rows&&this._terminal.cols===e.cols||(t._renderService.clear(),this._terminal.resize(e.cols,e.rows))}proposeDimensions(){if(!this._terminal)return;if(!this._terminal.element||!this._terminal.element.parentElement)return;const e=this._terminal._core,t=e._renderService.dimensions;if(0===t.css.cell.width||0===t.css.cell.height)return;const r=0===this._terminal.options.scrollback?0:e.viewport.scrollBarWidth,i=window.getComputedStyle(this._terminal.element.parentElement),o=parseInt(i.getPropertyValue("height")),s=Math.max(0,parseInt(i.getPropertyValue("width"))),n=window.getComputedStyle(this._terminal.element),l=o-(parseInt(n.getPropertyValue("padding-top"))+parseInt(n.getPropertyValue("padding-bottom"))),a=s-(parseInt(n.getPropertyValue("padding-right"))+parseInt(n.getPropertyValue("padding-left")))-r;return{cols:Math.max(2,Math.floor(a/t.css.cell.width)),rows:Math.max(1,Math.floor(l/t.css.cell.height))}}}})(),e})()));

FIM_MVOS_ARQUIVO
cat > "$PASTA/xterm.css" <<'FIM_MVOS_ARQUIVO'
/**
 * Copyright (c) 2014 The xterm.js authors. All rights reserved.
 * Copyright (c) 2012-2013, Christopher Jeffrey (MIT License)
 * https://github.com/chjj/term.js
 * @license MIT
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 *
 * Originally forked from (with the author's permission):
 *   Fabrice Bellard's javascript vt100 for jslinux:
 *   http://bellard.org/jslinux/
 *   Copyright (c) 2011 Fabrice Bellard
 *   The original design remains. The terminal itself
 *   has been extended to include xterm CSI codes, among
 *   other features.
 */

/**
 *  Default styles for xterm.js
 */

.xterm {
    cursor: text;
    position: relative;
    user-select: none;
    -ms-user-select: none;
    -webkit-user-select: none;
}

.xterm.focus,
.xterm:focus {
    outline: none;
}

.xterm .xterm-helpers {
    position: absolute;
    top: 0;
    /**
     * The z-index of the helpers must be higher than the canvases in order for
     * IMEs to appear on top.
     */
    z-index: 5;
}

.xterm .xterm-helper-textarea {
    padding: 0;
    border: 0;
    margin: 0;
    /* Move textarea out of the screen to the far left, so that the cursor is not visible */
    position: absolute;
    opacity: 0;
    left: -9999em;
    top: 0;
    width: 0;
    height: 0;
    z-index: -5;
    /** Prevent wrapping so the IME appears against the textarea at the correct position */
    white-space: nowrap;
    overflow: hidden;
    resize: none;
}

.xterm .composition-view {
    /* TODO: Composition position got messed up somewhere */
    background: #000;
    color: #FFF;
    display: none;
    position: absolute;
    white-space: nowrap;
    z-index: 1;
}

.xterm .composition-view.active {
    display: block;
}

.xterm .xterm-viewport {
    /* On OS X this is required in order for the scroll bar to appear fully opaque */
    background-color: #000;
    overflow-y: scroll;
    cursor: default;
    position: absolute;
    right: 0;
    left: 0;
    top: 0;
    bottom: 0;
}

.xterm .xterm-screen {
    position: relative;
}

.xterm .xterm-screen canvas {
    position: absolute;
    left: 0;
    top: 0;
}

.xterm .xterm-scroll-area {
    visibility: hidden;
}

.xterm-char-measure-element {
    display: inline-block;
    visibility: hidden;
    position: absolute;
    top: 0;
    left: -9999em;
    line-height: normal;
}

.xterm.enable-mouse-events {
    /* When mouse events are enabled (eg. tmux), revert to the standard pointer cursor */
    cursor: default;
}

.xterm.xterm-cursor-pointer,
.xterm .xterm-cursor-pointer {
    cursor: pointer;
}

.xterm.column-select.focus {
    /* Column selection mode */
    cursor: crosshair;
}

.xterm .xterm-accessibility:not(.debug),
.xterm .xterm-message {
    position: absolute;
    left: 0;
    top: 0;
    bottom: 0;
    right: 0;
    z-index: 10;
    color: transparent;
    pointer-events: none;
}

.xterm .xterm-accessibility-tree:not(.debug) *::selection {
  color: transparent;
}

.xterm .xterm-accessibility-tree {
  user-select: text;
  white-space: pre;
}

.xterm .live-region {
    position: absolute;
    left: -9999px;
    width: 1px;
    height: 1px;
    overflow: hidden;
}

.xterm-dim {
    /* Dim should not apply to background, so the opacity of the foreground color is applied
     * explicitly in the generated class and reset to 1 here */
    opacity: 1 !important;
}

.xterm-underline-1 { text-decoration: underline; }
.xterm-underline-2 { text-decoration: double underline; }
.xterm-underline-3 { text-decoration: wavy underline; }
.xterm-underline-4 { text-decoration: dotted underline; }
.xterm-underline-5 { text-decoration: dashed underline; }

.xterm-overline {
    text-decoration: overline;
}

.xterm-overline.xterm-underline-1 { text-decoration: overline underline; }
.xterm-overline.xterm-underline-2 { text-decoration: overline double underline; }
.xterm-overline.xterm-underline-3 { text-decoration: overline wavy underline; }
.xterm-overline.xterm-underline-4 { text-decoration: overline dotted underline; }
.xterm-overline.xterm-underline-5 { text-decoration: overline dashed underline; }

.xterm-strikethrough {
    text-decoration: line-through;
}

.xterm-screen .xterm-decoration-container .xterm-decoration {
	z-index: 6;
	position: absolute;
}

.xterm-screen .xterm-decoration-container .xterm-decoration.xterm-decoration-top-layer {
	z-index: 7;
}

.xterm-decoration-overview-ruler {
    z-index: 8;
    position: absolute;
    top: 0;
    right: 0;
    pointer-events: none;
}

.xterm-decoration-top {
    z-index: 2;
    position: relative;
}

FIM_MVOS_ARQUIVO
cat > "$PASTA/terminal.js" <<'FIM_MVOS_ARQUIVO'
/* terminal do painel. A tela fica viva enquanto voce navega pelas outras partes */
let term=null,ajuste,caixaTerm,termId=sessionStorage.getItem("terminal"),termN=0,ctrlPreso=false,filaTerm=Promise.resolve();

function coresTerminal(){
 const css=getComputedStyle(document.documentElement),claro=document.documentElement.dataset.modo==="claro",t=css.getPropertyValue("--t").trim().split(/\s+/).join(","),luz=css.getPropertyValue("--luz").trim();
 const fundo=css.getPropertyValue("--solido").trim(),frente=`rgb(${t})`,c=claro?
  ["#1d2a30","#b3261e","#1b6e3c","#7d5a00","#1f5fa8","#8a3b8f","#0b6b73","#56666d"]:["#5b6b73","#ff8f7a","#8df0b0","#ffd98a","#8cc4ff","#e0a6ea","#7fe3e0","#e8eef0"];
 const nomes=["black","red","green","yellow","blue","magenta","cyan","white"];
 const tema={background:fundo.startsWith("#")?fundo:claro?"#f4f8f8":"#12313a",foreground:frente,cursor:claro?frente:luz,cursorAccent:fundo,selectionBackground:`rgba(${t},.25)`};
 nomes.forEach((n,i)=>{tema[n]=c[i];tema["bright"+n[0].toUpperCase()+n.slice(1)]=c[i]});
 return tema}
new MutationObserver(()=>{if(term){term.options.theme=coresTerminal();if(caixaTerm)caixaTerm.style.background=term.options.theme.background}})
 .observe(document.documentElement,{attributes:true,attributeFilter:["style","data-modo","data-fundo","data-epoca"]});

const bytes=b=>Uint8Array.from(atob(b),c=>c.charCodeAt(0));
/* um envio de cada vez, pra as teclas chegarem na ordem */
function mandar(d){const id=termId;filaTerm=filaTerm.then(()=>id===termId&&api("terminal",{id,...d})).catch(e=>avisar(e.message))}
function digitar(d){
 if(ctrlPreso&&d.length===1){const k=d.toUpperCase().charCodeAt(0);if(k>=64&&k<96)d=String.fromCharCode(k-64);soltarCtrl()}
 for(let i=0;i<d.length;i+=20000)mandar({acao:"tecla",d:d.slice(i,i+20000)})}
function soltarCtrl(){ctrlPreso=false;document.querySelector(".teclas [data-ctrl]")?.setAttribute("aria-pressed","false")}

function esquecerTerminal(){termId=null;sessionStorage.removeItem("terminal");term?.dispose();term=null;caixaTerm=null}
async function escutar(id){let falhas=0;
 while(termId===id&&sessao){
  let r;try{r=await api(`terminal?id=${encodeURIComponent(id)}&n=${termN}`);falhas=0}
  catch(e){if(!sessao||termId!==id)return;if(e.message.includes("terminal fechou")||++falhas>15){term?.write("\r\n\x1b[31mO terminal fechou.\x1b[0m\r\n");termId=null;sessionStorage.removeItem("terminal");pintarBotoes();return}await new Promise(ok=>setTimeout(ok,2000));continue}
  if(termId!==id)return;termN=r.n;if(r.d)term.write(bytes(r.d));
  if(r.fim){term.write("\r\n\x1b[2mSessão encerrada.\x1b[0m\r\n");termId=null;sessionStorage.removeItem("terminal");pintarBotoes();return}}}

function montarTela(){
 caixaTerm=el("div.tela",{});term=new Terminal({fontSize:innerWidth<781?12:14,fontFamily:'ui-monospace,"Cascadia Code",Menlo,Consolas,"DejaVu Sans Mono",monospace',cursorBlink:true,scrollback:3000,theme:coresTerminal()});
 ajuste=new FitAddon.FitAddon();term.loadAddon(ajuste);term.onData(digitar);
 term.onResize(t=>termId&&mandar({acao:"tamanho",c:t.cols,l:t.rows}));
 caixaTerm.style.background=term.options.theme.background}
function caber(){if(term&&caixaTerm?.isConnected&&caixaTerm.offsetWidth){ajuste.fit()}}
addEventListener("resize",()=>setTimeout(caber,150));

function pintarBotoes(){const b=$("botoesTerm");if(!b)return;
 b.replaceChildren(el("button.botao",{onclick:async()=>{if(termId)await tentar(()=>api("terminal",{acao:"fechar",id:termId}));esquecerTerminal();verTerminal()}},termId?"Fechar terminal":"Abrir outro"))}

async function verTerminal(){
 if(!term&&!termId){
  const nome=el("input",{value:mem.ler("usuarioTerm")||"",autocomplete:"off",autocapitalize:"none",spellcheck:false,maxLength:32,required:true,placeholder:"o mesmo que você usa no servidor"}),erro=el("p.erro",{role:"alert"});
  pagina(el("div.topo",{},el("h1",{},"Terminal")),el("form.vidro.entrarTerm",{onsubmit:async e=>{e.preventDefault();erro.textContent="";const u=nome.value.trim();
    try{const r=await api("terminal",{acao:"abrir",usuario:u});mem.por("usuarioTerm",u);termId=r.id;sessionStorage.setItem("terminal",termId);montarTela();termN=0;await verTerminal();escutar(termId)}catch(x){erro.textContent=x.message}}},
   el("label",{},"Usuário do Ubuntu",nome),el("p.sub",{},"A senha é pedida no próprio terminal. Com ela dá pra usar sudo."),erro,el("button.botao.forte",{},"Abrir terminal")));return}
 const nova=!term;if(nova){montarTela();termN=0}
 const tecla=(rot,d)=>el("button.botao",{type:"button",onclick:()=>{digitar(d);term.focus()}},rot);
 pagina(el("div.topo",{},el("h1",{},"Terminal"),el("div",{id:"botoesTerm"})),caixaTerm,
  el("div.teclas",{},tecla("Esc","\x1b"),tecla("Tab","\t"),el("button.botao",{type:"button","data-ctrl":"1","aria-pressed":ctrlPreso,onclick:e=>{ctrlPreso=!ctrlPreso;e.currentTarget.setAttribute("aria-pressed",ctrlPreso);term.focus()}},"Ctrl"),tecla("Ctrl+C","\x03"),tecla("←","\x1b[D"),tecla("↑","\x1b[A"),tecla("↓","\x1b[B"),tecla("→","\x1b[C")));
 if(!term.element)term.open(caixaTerm);
 pintarBotoes();requestAnimationFrame(()=>{caber();if(termId)mandar({acao:"tamanho",c:term.cols,l:term.rows});term.focus()});
 if(nova&&termId)escutar(termId)}
FIM_MVOS_ARQUIVO
cat > "$PASTA/psmove.js" <<'FIM_MVOS_ARQUIVO'
"use strict";
/* central do PS Move */
const CORES_MOVE=["#ff0000","#ff7a00","#ffd500","#00ff40","#00e5ff","#0040ff","#8000ff","#ff00aa","#ffffff"];
async function verPSMove(){
 const r=await api("psmove");if(vista!=="psmove")return;const c=r.luz;
 const pedir=async(d,ok)=>{if(await tentar(()=>api("psmove",d),ok))await tentar(verPSMove)};
 const mudar=d=>pedir(d);
 const cor=el("input",{type:"color",value:c.cor,"aria-label":"Outra cor",onchange:e=>mudar({cor:e.target.value,ligada:true})});
 const brilho=el("input",{type:"range",min:5,max:100,value:c.brilho,"aria-label":"Brilho",onchange:e=>mudar({brilho:+e.target.value})});
 const calibrar=m=>formulario("Calibrar o controle",[el("p",{},"Deixa o controle parado em cima da mesa e não encosta nele por uns segundos.")],"Calibrar",async()=>{await api("psmove",{acao:"calibrar",id:m.id});avisar("Calibrado.");await verPSMove()});
 const testar=async m=>{const x=await tentar(()=>api("psmove",{acao:"testar",id:m.id}));if(x)abrir(false,el("div.corpo",{},el("h2",{},"Sensores agora"),el("p",{},"Acelerômetro: "+x.acel.join(" · ")),el("p",{},"Giroscópio: "+x.giro.join(" · ")),el("p",{},"Gatilho: "+x.gatilho),el("div.acoes",{},cancelar("Fechar"))))};
 const comSenha=(titulo,texto,acao,botao,ok)=>{const s=campo("Senha do painel",{type:"password",autocomplete:"current-password"});formulario(titulo,[el("p",{},texto),s],botao,async()=>{await api("psmove",{acao,senha:s.campo.value});avisar(ok);await verPSMove()})};
 const parear=()=>comSenha("Parear pelo Bluetooth","Deixa o cabo ligado. Pra o PS Move conectar, o servidor passa a aceitar controles Bluetooth sem vínculo, o que deixa ele menos protegido contra aparelhos por perto. Dá pra desfazer em Esquecer controles.","parear","Parear","Pareado. Tira o cabo e aperta o botão PS.");
 const esquecer=()=>comSenha("Esquecer os PS Move","Apaga o pareamento e volta a proteção do Bluetooth como era antes.","esquecer","Esquecer","Pronto.");
 const bateria=m=>{const n=m.nivel,u=m.ultimo;return[el("p",{},m.ligacao==="usb"?"No cabo USB · carregando":"No Bluetooth"+(n?"":" · esperando a leitura da bateria")),
  n&&el("div.linha",{},el("span",{},"Bateria"),el("b",{},n+"%")),n&&el("div.barra",{},el("i",{style:{width:n+"%"}})),
  !n&&u&&el("p",{},`Última leitura pelo Bluetooth: ${u.pct}% em ${new Date(u.quando*1000).toLocaleString("pt-BR")}`),
  el("p.sub",{},"O controle informa a bateria em degraus (20, 40, 60, 80 e 100%) e só pelo Bluetooth.")].filter(Boolean)};
 const acoes=m=>m.ligacao==="bluetooth"?el("div.temas",{},el("button.botao",{onclick:()=>calibrar(m)},"Calibrar"),el("button.botao",{onclick:()=>testar(m)},"Testar sensores"),m.calibracao&&el("button.botao.leve",{onclick:()=>pedir({acao:"apagar-calibracao",id:m.id},"Calibração apagada.")},"Apagar calibração"))
  :el("div.temas",{},el("button.botao.forte",{onclick:parear},"Parear pelo Bluetooth"),el("small",{},"Pra calibrar e ver a bateria, pareia primeiro."));
 pagina(el("section.heroi",{},el("div",{},el("h1",{},"PS Move"),el("button.botao",{onclick:()=>tentar(verPSMove)},"Atualizar"))),
  el("div",{id:"move"},r.controles.length?r.controles.map(m=>bloco(m.modelo,null,...bateria(m),el("p.sub",{},m.calibracao?`Calibrado em ${new Date(m.calibracao.quando*1000).toLocaleString("pt-BR")}`:"Ainda não foi calibrado."),acoes(m)))
  :el("div.vidro.vazio",{},"Nenhum PS Move conectado. Liga ele no servidor com um cabo de dados e toca em Atualizar."),
  bloco("Luz da esfera",null,el("div.opcoes",{},
   opcao("Luz",grupo(c.ligada?"sim":"nao",[["sim","Ligada"],["nao","Desligada"]],k=>mudar({ligada:k==="sim"}))),
   opcao("Cor",grupo(c.cor,CORES_MOVE.map((k,i)=>[k,["Vermelho","Laranja","Amarelo","Verde","Ciano","Azul","Roxo","Rosa","Branco"][i],k]),k=>mudar({cor:k,ligada:true}))),
   opcao("Outra cor",cor),opcao("Brilho",brilho),el("small",{},"Com a luz ligada a carga demora um pouco mais."))),
  el("div.temas",{},el("button.botao.leve",{onclick:esquecer},"Esquecer controles pareados"))));
 vestirBlocos();
}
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
<meta name="theme-color" content="#071d22">
<link rel="icon" href="icone.png">
<link rel="apple-touch-icon" href="icone.png">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="MV OS">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<link rel="stylesheet" href="xterm.css">
<link rel="stylesheet" href="estilo.css">
</head>
<body>
<main id="login" hidden>
  <form class="vidro" id="fLogin">
    <span class="canto"></span><span class="canto dir"></span>
    <p id="tituloLogin">MV OS</p>
    <div id="cara"><button type="button" id="fotoLogin"></button></div>
    <h1 id="nomeLogin">Entrar</h1>
    <span id="cargo" hidden></span>
    <p id="festaLogin" hidden></p>
    <label id="rotUsuario">Usuário<input id="usuario" autocomplete="username" autocapitalize="none" placeholder="Vazio se você for o dono"></label>
    <label id="rotSenha">Senha<input type="password" id="senha" autocomplete="current-password"></label>
    <p class="erro" id="erroLogin" role="alert"></p>
    <button class="botao forte" id="bEntrar">Entrar</button>
    <button type="button" class="botao leve" id="outraConta" hidden></button>
  </form>
</main>
<div id="painel" hidden>
  <nav id="menu" class="vidro" aria-label="Seções">
    <div class="marca"><svg viewBox="0 0 26 26" fill="none" aria-hidden="true"><circle cx="13" cy="13" r="12" stroke="currentColor" stroke-width="1.6"/><path d="M5 17.500V9l4 5.500L13 9v8.500M14.500 9l3.300 8.500L21 9" stroke="currentColor" stroke-width="1.900" stroke-linecap="round" stroke-linejoin="round"/></svg><b id="marca">MV OS</b></div>
    <button id="lupa" type="button"></button>
    <div id="secoes"></div>
    <div id="abertos"></div>
    <p id="maquina"></p>
  </nav>
  <main id="conteudo" tabindex="-1"></main>
  <section id="navegador" class="vidro" aria-label="Navegador" hidden><div id="barraNav"></div><div id="quadros"></div></section>
</div>
<div id="envios" class="solido" hidden></div>
<dialog id="caixa"></dialog>
<section id="tocador" class="solido" aria-label="Tocador de música" hidden></section>
<div id="prova" class="solido" role="status" hidden></div>
<div id="faixa" class="solido" role="status" hidden></div>
<div id="aviso" role="status" hidden></div>
<input type="file" id="escolher" multiple hidden>
<input type="file" id="escolherFotos" accept="image/*,video/*" multiple hidden>
<input type="file" id="escolherPasta" webkitdirectory hidden>
<input type="file" id="escolherPapel" accept="image/*" hidden>
<input type="file" id="escolherAvatar" accept="image/*" hidden>
<script src="enfeites.js"></script>
<script src="extras.js"></script>
<script src="xterm.js"></script>
<script src="xterm-fit.js"></script>
<script src="terminal.js"></script>
<script src="psmove.js"></script>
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
#painel{display:grid;grid-template-columns:224px minmax(0,1fr);gap:clamp(20px,3vw,40px);max-width:1680px;margin:auto;padding:18px clamp(18px,3vw,36px) 18px 18px}
#menu{position:sticky;top:18px;height:calc(100dvh - 36px);padding:20px 12px 16px;display:flex;flex-direction:column}
.marca{display:flex;align-items:center;gap:10px;font-size:1.08rem;padding:0 10px 22px}.marca svg{width:26px}.marca b{font-weight:600}
#secoes{display:grid;gap:4px}
#secoes a{display:flex;align-items:center;gap:12px;color:rgb(var(--t)/0.85);text-decoration:none;padding:10px 12px;border-radius:14px}
#secoes a:hover{background:rgb(var(--t)/0.08)}
#secoes a[aria-current]{background:rgb(var(--t)/0.17);font-weight:600}
#secoes svg,.botao svg{width:20px;height:20px}
#secoes a.novo svg{color:var(--luz);filter:drop-shadow(0 0 5px var(--luz))}
#secoes a.novo::after{content:"";width:9px;height:9px;border-radius:50%;background:var(--luz);margin-left:auto}
#maquina{margin-top:auto;padding:0;font-size:.87rem;color:rgb(var(--t)/0.8);overflow-wrap:anywhere}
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
.arq{display:grid;grid-template-columns:40px 40px minmax(0,1fr) 96px 104px;align-items:center;gap:8px;border-radius:12px;min-height:50px;padding-right:12px}
.arq:hover{background:rgb(var(--t)/0.08)}.arq.sel{background:rgb(var(--t)/0.15)}
.arq label{display:grid;place-items:center;height:48px}
.arq .abre{border:0;background:none;text-align:left;padding:12px 4px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;border-radius:8px}
.arq .n{text-align:right;color:rgb(var(--t)/0.8);font-size:.9rem;font-variant-numeric:tabular-nums}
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
 .marca,#maquina{display:none}#secoes{grid-template-columns:repeat(auto-fit,minmax(48px,1fr));gap:2px}
 #secoes a{flex-direction:column;gap:3px;padding:8px 2px;font-size:.7rem;text-align:center}
 #secoes a{position:relative}#secoes a.novo::after{position:absolute;top:7px;right:22%}
 #conteudo{padding-bottom:110px}#envios,#aviso{bottom:94px}#envios{right:16px}
 .arq{grid-template-columns:36px 38px minmax(0,1fr) 76px}.arq .d{display:none}
 .item{flex-wrap:wrap}.item>.nome{flex:1 1 150px}
}


/* fundo com foto: vidro fosco de verdade nos blocos da tela inicial */
[data-fundo=papel] .vidro{-webkit-backdrop-filter:blur(calc(4px + var(--vidro)*26px));backdrop-filter:blur(calc(4px + var(--vidro)*26px));background-color:rgb(var(--f)/.28)}
[data-modo=claro] .icone:not([style]){color:rgb(var(--t))}

.coluna>*+section{margin-top:32px}.coluna h2{margin-top:0}
.setas{display:flex;justify-content:center;gap:4px;margin-top:6px}.setas button{border:1px solid rgb(var(--t)/.25);background:rgb(var(--t)/.12);border-radius:8px;min-width:34px;height:32px;padding:0 6px}
.opcoes{display:grid;gap:20px}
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

.busca{max-width:220px}
.alerta{padding:14px 18px;margin-bottom:12px;background:color-mix(in srgb,#c9573f 38%,var(--solido));border:1px solid rgb(var(--t)/.3);border-radius:16px}
#tarefa{margin-bottom:16px;padding:14px 18px}
.fotos{display:grid;grid-template-columns:repeat(auto-fill,minmax(168px,1fr));gap:8px}
.fotos button{position:relative;aspect-ratio:1;border:0;padding:0;background:rgb(var(--t)/.1);border-radius:10px;overflow:hidden;display:grid;place-items:center}
.fotos img{width:100%;height:100%;object-fit:cover;display:block}.fotos svg{width:34px;height:34px}.fotos span{position:absolute;inset:auto 0 0;padding:14px 8px 6px;font-size:.78rem;color:#fff;background:linear-gradient(transparent,#000a);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.editor{min-height:52dvh;font:14px/1.55 ui-monospace,"Cascadia Code",Consolas,monospace;resize:vertical;tab-size:4}
.graficos{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,400px),1fr));gap:14px}
[data-modo=claro] .grafico polyline{stroke:currentColor}
.grafico svg{width:100%;height:130px;overflow:visible;margin-top:10px}
.grafico .linha b{font-weight:500}
@media(max-width:780px){.fotos{grid-template-columns:repeat(3,1fr);gap:3px}.fotos button{border-radius:4px}.busca{max-width:none;flex:1 1 100%;order:9}#envios{bottom:90px}}

/* efeitos */
.porcento{font-size:2rem;font-weight:350;letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.barra.viva{height:12px;margin:10px 0 12px}.barra.viva i{transition:none;position:relative;overflow:hidden}
#secoes a,.botao,.arq,.setas button{transition:background-color .18s,border-color .18s,transform .12s}
.carta{transition:transform .22s cubic-bezier(.2,.8,.3,1)}
@keyframes subir{from{opacity:0;transform:translateY(16px)}}
@keyframes surgir{from{opacity:0}}
@keyframes abrir{from{opacity:0;transform:scale(.95) translateY(12px)}}
@keyframes avisar{from{opacity:0;transform:translate(-50%,20px)}}
@keyframes brilho{from{transform:translateX(-100%)}to{transform:translateX(100%)}}
@keyframes mare{from{transform:translate3d(-2%,-1%,0) scale(1.06)}to{transform:translate3d(2%,2%,0) scale(1.12)}}
@keyframes pulsar{50%{box-shadow:0 0 0 5px rgb(141 240 176/.18)}}
#conteudo.entra>*{animation:surgir .28s ease-out both}
.troca>*{animation:surgir .25s ease-out both}
dialog[open],dialog[open]::backdrop,#envios{animation:surgir .18s ease-out}
:is([data-efeitos=normal],[data-efeitos=completo]) #conteudo.entra>*,:is([data-efeitos=normal],[data-efeitos=completo]) .troca>*{animation:subir .4s cubic-bezier(.2,.8,.3,1) both}
:is([data-efeitos=normal],[data-efeitos=completo]) #conteudo.entra>:nth-child(2){animation-delay:.05s}
:is([data-efeitos=normal],[data-efeitos=completo]) #conteudo.entra>:nth-child(n+3){animation-delay:.1s}
:is([data-efeitos=normal],[data-efeitos=completo]) dialog[open]{animation:abrir .26s cubic-bezier(.2,.9,.3,1.1)}
:is([data-efeitos=normal],[data-efeitos=completo]) #aviso{animation:avisar .3s cubic-bezier(.2,.9,.3,1.1)}
:is([data-efeitos=normal],[data-efeitos=completo]) .botao:active:not(:disabled),:is([data-efeitos=normal],[data-efeitos=completo]) .icone:active{transform:scale(.96)}
:is([data-efeitos=normal],[data-efeitos=completo]) .barra.viva i::after{content:"";position:absolute;inset:0;background:linear-gradient(90deg,transparent,#fff9,transparent);animation:brilho 1.6s linear infinite}
@media(hover:hover){:is([data-efeitos=normal],[data-efeitos=completo]) .carta:hover{transform:translateY(-4px)}}
[data-efeitos=completo] body::before{inset:-6%;animation:mare 26s ease-in-out infinite alternate;will-change:transform}
[data-efeitos=completo] .ponto.ok{animation:pulsar 2.8s ease-in-out infinite}
:is([data-efeitos=leve],[data-efeitos=desligado]) :is(.vidro,#menu,#login .vidro){-webkit-backdrop-filter:none!important;backdrop-filter:none!important;box-shadow:inset 0 1px 0 rgb(var(--t)/.2)}
:is([data-efeitos=leve],[data-efeitos=desligado])[data-fundo=papel] .vidro{background-color:color-mix(in srgb,var(--solido) 84%,transparent)}
[data-efeitos=leve] .app a:hover .icone,[data-efeitos=leve] .app button:hover .icone{transform:none}
[data-efeitos=desligado] *,[data-efeitos=desligado] *::before,[data-efeitos=desligado] *::after,[data-efeitos=desligado] ::backdrop{animation:none!important;transition:none!important}

/* tela inicial em quadros */
.casa{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));gap:16px;grid-auto-flow:row dense}
.casa>*{grid-column:span 12}
.casa>[data-b=apps],.casa>[data-b=recentes],.casa>[data-b=fotos]{grid-column:span 8}
.casa>[data-b=servicos],.casa>[data-b=espaco],.casa>[data-b=backup]{grid-column:span 4}
.quadro{padding:20px 22px 22px;min-width:0}
.quadro>header{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:16px;min-height:26px}
.quadro h2{margin:0;font-size:1.05rem}
.vai{display:inline-flex;align-items:center;gap:4px;color:rgb(var(--t)/.86);text-decoration:none;border:0;background:none;padding:6px 8px;margin:-6px -8px;border-radius:8px;font-size:.92rem}
.vai:hover{background:rgb(var(--t)/.12)}.vai svg{width:16px;height:16px}
.heroi{display:flex;justify-content:space-between;align-items:flex-end;gap:24px;flex-wrap:wrap;padding:6px 4px 14px}
.heroi .hora{font-size:3.6rem;margin:0 0 4px -.03em}.heroi.pequeno .hora{font-size:1.7rem;font-weight:400}.heroi .data{margin:0}
.saud{display:flex;align-items:center;gap:14px;font:400 2.7rem/1.15 "Iowan Old Style","Palatino Nova",Palatino,"Palatino Linotype",Constantia,Georgia,serif;letter-spacing:-.015em;margin-bottom:18px}
.saud.longa{font-size:2.3rem}
.simbolo{flex:none;color:var(--luz);display:grid}.simbolo svg{width:1.02em;height:1.02em;stroke-width:1.4}
[data-modo=claro] .simbolo{filter:brightness(.62) saturate(1.5)}
.palavras{text-wrap:balance}.palavras span{display:inline-block}
.resumo{display:grid;gap:14px;justify-items:end}
.estado{display:flex;align-items:center;gap:10px}.estado::before{content:"";width:10px;height:10px;border-radius:50%;background:#8df0b0;flex:none}.estado.ruim::before{background:#ff8f7a}
[data-modo=claro] :is(.estado::before,.ponto.ok){background:#23935a}
.atalhos{display:flex;gap:8px;flex-wrap:wrap;justify-content:flex-end}
.medidores{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:16px}
.medidor{padding:18px 20px 0;overflow:hidden;display:grid;align-content:start;min-height:158px}
.medidor header{display:flex;align-items:center;gap:8px;color:rgb(var(--t)/.86)}.medidor header svg{width:18px;height:18px}
.medidor>b{font-size:2rem;font-weight:400;letter-spacing:-.03em;line-height:1.25;margin-top:6px;font-variant-numeric:tabular-nums;white-space:nowrap}
.medidor small{font-variant-numeric:tabular-nums}
.faisca{height:44px;margin:12px -20px 0}.faisca svg{width:100%;height:100%}
.medidor .barra{height:10px;margin:26px 0 20px}
.quadro .item{padding:10px 0;min-height:58px}.quadro .item .botao{min-height:36px;padding:6px 12px}
.rec{display:flex;align-items:center;gap:14px;width:calc(100% + 16px);margin:0 -8px;padding:8px;border:0;background:none;border-radius:12px;text-align:left}
.rec:hover{background:rgb(var(--t)/.1)}.rec .nome{margin-right:auto;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.rec small{overflow:hidden;text-overflow:ellipsis}.rec .n{color:rgb(var(--t)/.8);font-size:.9rem;white-space:nowrap}
.lad{width:38px;height:38px;border-radius:10px;display:grid;place-items:center;color:#fff;flex:none;overflow:hidden}.lad svg{width:21px;height:21px}.lad img{width:100%;height:100%;object-fit:cover}
.lad.g{width:100%;height:auto;aspect-ratio:4/3;border-radius:12px}.lad.g svg{width:38px;height:38px}
.tira{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:8px}
.tira button{aspect-ratio:1;border:0;padding:0;border-radius:12px;overflow:hidden;background:rgb(var(--t)/.1);display:grid;place-items:center}.tira img{width:100%;height:100%;object-fit:cover;display:block;transition:transform .3s}.tira svg{width:30px}
:is([data-efeitos=normal],[data-efeitos=completo]) :is(.tira,.fotos) button:hover img{transform:scale(1.05)}
.fotos img{transition:transform .3s}
.convite{display:grid;justify-items:center;align-content:center;gap:14px;text-align:center;padding:18px 12px;color:rgb(var(--t)/.88)}.convite>svg{width:40px;height:40px;color:var(--luz)}.convite p{max-width:42ch}
.convite.alto{padding:72px 24px}[data-modo=claro] .convite>svg{color:inherit}
.pilha.fina{height:14px;border-radius:7px}.legenda.uma{grid-template-columns:1fr;gap:9px;margin-top:16px}
.quadro .grande{font-size:2rem;margin:-4px 0 0}
#copia{display:grid;gap:14px;justify-items:start}#copia .convite{justify-self:stretch}
.selo{display:flex;gap:14px;align-items:center}.selo svg{width:42px;height:42px;color:#8df0b0}.selo.ruim svg{color:#ff8f7a}[data-modo=claro] .selo svg{color:#23935a}[data-modo=claro] .selo.ruim svg{color:#b43a22}
/* menu */
.pe{padding:14px;border-radius:14px;background:rgb(var(--t)/.08);margin-bottom:12px}.pe small{margin-top:7px}#peNome{padding:0 12px}
/* arquivos */
.par2{display:flex}.par2 .botao{padding:8px 11px}.par2 .botao:first-child{border-radius:12px 0 0 12px}.par2 .botao:last-child{border-radius:0 12px 12px 0;border-left:0}.par2 [aria-pressed=true]{background:rgb(var(--t)/.28)}
.grade{display:grid;grid-template-columns:repeat(auto-fill,minmax(158px,1fr));gap:14px}
.arq.cartao{display:block;position:relative;padding:10px;border-radius:var(--raio);background:rgb(var(--t)/.08);border:1px solid rgb(var(--t)/.12)}
.arq.cartao:hover{background:rgb(var(--t)/.14)}.arq.cartao.sel{background:rgb(var(--t)/.24);border-color:var(--luz)}
.arq.cartao label{position:absolute;top:14px;left:14px;z-index:1;width:36px;height:36px;border-radius:10px;background:#0007}
.arq.cartao .abre{display:block;width:100%;padding:0;white-space:normal}.arq.cartao .nome{display:block;margin-top:10px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.rodape{display:flex;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-top:14px;color:rgb(var(--t)/.8);font-size:.92rem}
/* apps e ajustes */
.topo.meio{margin:32px 0 16px}.topo.meio h2{margin:0 auto 0 0}
.lista.duas{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,420px),1fr));column-gap:36px}.lista.duas .item{border-top:0;border-bottom:1px solid rgb(var(--t)/.1)}
.quadros{columns:2 400px;column-gap:16px}.quadros>*{break-inside:avoid;margin-bottom:16px}
.quadros .opcao{grid-template-columns:150px minmax(0,1fr)}
.pilhaf{display:grid;gap:14px}
.fatos{display:grid;grid-template-columns:auto 1fr;gap:0;margin:0}.fatos dt{padding-right:20px!important}.fatos>*{padding:10px 0;margin:0;border-top:1px solid rgb(var(--t)/.1)}.fatos dt{color:rgb(var(--t)/.8)}.fatos dd{text-align:right;overflow-wrap:anywhere}.fatos>:nth-child(-n+2){border-top:0;padding-top:0}
.quadro>.caixinha{max-width:none}
@media(min-width:1181px){.casa.dela>:is([data-b=recentes],[data-b=fotos]){grid-column:span 6}}
@media(max-width:1180px){.casa>[data-b]{grid-column:span 12}.casa>:is([data-b=servicos],[data-b=espaco],[data-b=backup]){grid-column:span 6}.medidores{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:780px){.casa{gap:12px}.casa>:is([data-b=servicos],[data-b=espaco],[data-b=backup]){grid-column:span 12}.medidores{gap:10px}.medidor{padding:14px 14px 0;min-height:140px}.medidor>b{font-size:1.5rem}.faisca{margin:10px -14px 0}
 .heroi{padding-bottom:6px;gap:18px}.heroi .hora{font-size:3.4rem}.resumo,.atalhos{justify-items:start;justify-content:flex-start}.quadro{padding:16px}.tira button:nth-child(n+7){display:none}.tira{grid-template-columns:repeat(3,1fr)}
 .quadros .opcao{grid-template-columns:1fr}.grade{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}}
.pontos{padding-left:20px;display:grid;gap:12px}.pontos li::marker{color:var(--luz)}
.lad{font-weight:600}
[data-modo=claro] .faisca{filter:brightness(.55) saturate(1.8)}
[data-modo=claro] .ponto:not(.ok),[data-modo=claro] .estado.ruim::before{background:#c2452c}

/* navegador */
#navegador{height:calc(100dvh - 36px);position:sticky;top:18px;display:flex;flex-direction:column;overflow:hidden;min-width:0}
#barraNav{display:flex;align-items:center;gap:8px;padding:8px 8px 8px 10px;border-bottom:1px solid rgb(var(--t)/.14)}
.abasnav{display:flex;gap:4px;flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}
.abanav{display:flex;align-items:center;border-radius:11px;flex:0 1 200px;min-width:112px}
.abanav:hover{background:rgb(var(--t)/.08)}.abanav.on{background:rgb(var(--t)/.18)}
.abanav a{display:flex;align-items:center;gap:9px;flex:1;min-width:0;padding:6px 4px 6px 8px;color:inherit;text-decoration:none;border-radius:11px}
.abanav a span:last-child{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.abanav button{border:0;background:none;width:30px;height:30px;margin-right:4px;border-radius:8px;display:grid;place-items:center;flex:none}.abanav button:hover{background:rgb(var(--t)/.18)}.abanav button svg{width:15px;height:15px}
.abanav .lad,#abertos .lad{width:26px;height:26px;border-radius:7px}.abanav .lad svg,#abertos .lad svg{width:15px;height:15px}
.ferramentas{display:flex;flex:none}.ferramentas .botao{padding:8px 10px}.ferramentas [aria-pressed=true]{background:rgb(var(--t)/.2)}
#quadros{position:relative;flex:1;min-height:0}
#quadros iframe{position:absolute;inset:0;width:100%;height:100%;border:0;background:#fff;transition:opacity .25s;color-scheme:light}
.abrindo{position:absolute;inset:0;display:grid;place-content:center;justify-items:center;gap:18px;text-align:center;padding:24px}
.gira{width:34px;height:34px;border-radius:50%;border:3px solid rgb(var(--t)/.2);border-top-color:var(--luz);animation:girar .9s linear infinite}
@keyframes girar{to{transform:rotate(1turn)}}
#abertos{display:grid;gap:4px;margin-top:18px;overflow-y:auto;min-height:0}#abertos p{padding:0 12px 4px;font-size:.87rem;color:rgb(var(--t)/.8)}
#abertos a{display:flex;align-items:center;gap:11px;padding:7px 10px;border-radius:12px;color:inherit;text-decoration:none}#abertos a:hover{background:rgb(var(--t)/.08)}#abertos [aria-current]{background:rgb(var(--t)/.17);font-weight:600}
.cheia #painel{display:block;padding:0;max-width:none}.cheia #menu{display:none}.cheia #navegador{height:100dvh;top:0;border-radius:0;border:0}
[data-menu=baixo] #navegador{height:calc(100dvh - 118px)}[data-menu=baixo].cheia #navegador{height:100dvh}
[data-menu=baixo] #abertos{display:none}
@media(max-width:780px){#abertos{display:none}.navegando #painel{padding:0}#navegador,[data-menu=baixo] #navegador{height:calc(100dvh - 86px);top:0;border-radius:0;border:0}.cheia #navegador,[data-menu=baixo].cheia #navegador{height:100dvh}
 .abanav{min-width:52px}.abanav:not(.on) a span:last-child,.abanav:not(.on) button{display:none}.ferramentas .botao{padding:8px 7px}}

#faixa{position:fixed;left:50%;top:16px;transform:translateX(-50%);width:min(420px,calc(100vw - 24px));padding:14px 18px;z-index:12;display:grid;gap:8px}
#faixa .barra.viva{margin:2px 0}
:is([data-efeitos=normal],[data-efeitos=completo]) #faixa{animation:descer .35s cubic-bezier(.2,.8,.3,1)}
@keyframes descer{from{opacity:0;transform:translate(-50%,-24px)}}
#abertos{scrollbar-width:none}
@media(min-width:781px) and (max-height:760px){#menu{padding-top:14px}.marca{padding-bottom:12px}#secoes a{padding:7px 12px}#abertos{margin-top:10px}#abertos a{padding:5px 10px}.pe{padding:10px 12px;margin-bottom:8px}.pe small{display:none}}

.festa .selo h2{font-size:1.45rem;font-weight:500}.festa .pontos{margin:4px 0 6px}
@keyframes pular{0%{transform:scale(.4);opacity:0}60%{transform:scale(1.15)}}
:is([data-efeitos=normal],[data-efeitos=completo]) .festa .selo svg{animation:pular .6s .15s cubic-bezier(.2,.9,.3,1.2) both}
:is([data-efeitos=normal],[data-efeitos=completo]) .festa li{animation:subir .4s cubic-bezier(.2,.8,.3,1) both}.festa li:nth-child(2){animation-delay:.12s!important}.festa li:nth-child(n+3){animation-delay:.24s!important}

/* ---------- celular ---------- */
button,a,label,input,select{touch-action:manipulation;-webkit-tap-highlight-color:transparent}
#secoes button{display:none;border:0;background:none}
.tresp,.sobre,.dica,.limpa,.sair{display:none}
.folha{display:grid}.folha>*{display:flex;align-items:center;gap:16px;min-height:52px;padding:8px 6px;border:0;background:none;color:inherit;text-decoration:none;text-align:left;border-bottom:1px solid rgb(var(--t)/.1)}.folha>:last-child{border-bottom:0}.folha>p{min-height:38px;border:0;align-items:end}
.folha svg{width:23px;height:23px;color:var(--luz)}.folha .lad{width:32px;height:32px}.folha .lad svg{color:#fff;width:18px;height:18px}[data-modo=claro] .folha>:not(p)>svg{color:inherit}
.quem{display:flex;gap:14px;align-items:center;min-width:0}.quem>div{min-width:0}.quem .lad{width:46px;height:46px}
.botoes{display:flex;gap:8px;flex-wrap:wrap}
@media(hover:none){.botao:hover:not(:disabled){background:rgb(var(--t)/.11)}.botao.forte:hover:not(:disabled){background:rgb(var(--t))}.botao.leve:hover{background:none}.botao:active:not(:disabled){background:rgb(var(--t)/.26)}.botao.forte:active{opacity:.85}
 .arq:hover,.rec:hover,#secoes a:hover,.escolha button:hover{background:none}.arq.sel{background:rgb(var(--t)/.15)}.arq.cartao:hover{background:rgb(var(--t)/.08)}#secoes [aria-current]{background:rgb(var(--t)/.17)}.arq:active,.rec:active,.folha>*:active{background:rgb(var(--t)/.12)}
 .app a:hover .icone,.app button:hover .icone{transform:none}}
@media(max-width:780px){
 :root{--pe:env(safe-area-inset-bottom,0px);--topo:env(safe-area-inset-top,0px)}
 html{-webkit-text-size-adjust:100%}
 input,textarea,select{font-size:16px!important}
 #painel,[data-menu=baixo] #painel{padding:calc(10px + var(--topo)) 16px 0}
 #conteudo,[data-menu=baixo] #conteudo{padding:6px 0 calc(104px + var(--pe))}
 /* menu: cinco botoes grandes, colados embaixo */
 #menu,[data-menu=baixo] #menu{inset:auto 0 0;width:auto;max-width:none;transform:none;border-radius:0;border-width:1px 0 0;padding:6px 8px calc(6px + var(--pe));box-shadow:none;background:var(--solido)}
 #secoes,[data-menu=baixo] #secoes{display:grid;grid-auto-flow:column;grid-auto-columns:minmax(0,1fr);grid-template-columns:none;gap:2px}
 #secoes .sogrande{display:none}
 #secoes a,#secoes button{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;min-height:50px;padding:5px 2px;font-size:.76rem;border-radius:12px;color:rgb(var(--t)/.86);position:relative;user-select:none;-webkit-user-select:none}
 #secoes .sogrande{display:none!important}
 #secoes a,#secoes a:hover,#secoes [aria-current]{background:none}#secoes [aria-current]{color:rgb(var(--t));font-weight:600}
 #secoes svg{width:25px;height:25px;padding:0;box-sizing:content-box}#secoes [aria-current] svg{background:rgb(var(--t)/.2);border-radius:99px;padding:3px 15px;margin:-3px 0}
 #secoes .novo::after{content:"";width:9px;height:9px;border-radius:50%;background:var(--luz);position:absolute;top:5px;right:28%;margin:0}
 h1{font-size:1.6rem}
 .topo{gap:8px;margin-bottom:14px}
 .botao{min-height:44px}
 .abas,#filtros{flex-wrap:nowrap;overflow-x:auto;scrollbar-width:none;margin-inline:-16px;padding-inline:16px;scroll-padding:16px}.abas .botao,#filtros .botao{flex:none}
 .topo.meio{display:block}.topo.meio h2{margin-bottom:12px!important}
 #conteudo.entra>.topo{animation-name:surgir!important}
 /* inicio */
 .heroi{padding:2px 0 4px;gap:14px}.heroi .hora{font-size:3rem}.resumo{width:100%;gap:14px}
 .atalhos{width:100%;display:grid;grid-template-columns:1fr 1fr}.atalhos>:first-child{grid-column:1/-1}
 .medidor{min-height:0}.medidor .barra{margin:22px 0 20px}.faisca{height:34px}
 .casa .quadro .item .botao{min-height:42px}
 .apps{grid-template-columns:repeat(4,minmax(0,1fr));gap:18px 6px;font-size:.88rem}[data-icones=g] .apps{grid-template-columns:repeat(3,minmax(0,1fr))}.apps.org{grid-template-columns:repeat(2,minmax(0,1fr))}
 [data-icones=m]{--ico:62px}
 /* arquivos */
 .migalhas{font-size:1.15rem}.so{width:44px;padding:0;border-color:rgb(var(--t)/.2)}.so span{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)}
 .busca{order:9;flex:1 1 100%;max-width:none}
 .cab,.arq .n{display:none!important}
 .tabela{padding:4px 6px}
 .arq{grid-template-columns:44px minmax(0,1fr) 44px;gap:10px;min-height:62px;padding:0 0 0 8px;user-select:none;-webkit-user-select:none;-webkit-touch-callout:none}
 .arq>label,.arq>span:empty:not(.tresp):not(.lad){display:none}
 .arq .lad:not(.g){width:42px;height:42px;border-radius:11px}
 .arq .abre{padding:9px 0;line-height:1.3}.sobre{display:block;margin-top:2px;font-size:.84rem}.cartao .sobre{display:none}
 .tresp{display:grid;place-items:center;width:44px;height:52px;border:0;background:none;border-radius:10px}.tresp svg{width:22px;height:22px}
 .selecionando .arq:not(.cartao){grid-template-columns:36px 42px minmax(0,1fr)}.selecionando .arq>label{display:grid}.selecionando .arq>.tresp{display:none}.selecionando .arq:not(.cartao)>span:first-child:empty{display:block!important}
 .arq.cartao{padding:8px}.arq.cartao .tresp{position:absolute;right:10px;top:10px;z-index:1;width:40px;height:40px;background:#0008;color:#fff}
 .dica{display:block;margin-top:12px;color:rgb(var(--t)/.8);font-size:.88rem}.rodape{margin-top:8px}
 .fab{position:fixed;right:16px;bottom:calc(78px + var(--pe));z-index:6;min-height:54px;padding:0 22px;border-radius:18px;box-shadow:0 12px 28px -8px #000b}
 .selecionando .fab,body:has(#envios:not([hidden])) .fab{display:none}
 .selecionando #menu{visibility:hidden}
 .selecao{position:fixed;inset:auto 0 0;z-index:8;margin:0;border-radius:20px 20px 0 0;padding:12px 16px calc(12px + var(--pe));display:grid;grid-template-columns:1fr auto;gap:8px 12px}
 .limpa{display:inline-flex;grid-column:2;grid-row:1}.selecao .botoes{grid-column:1/-1;display:grid;grid-template-columns:repeat(3,1fr)}.selecao .botoes .botao{flex-direction:column;gap:4px;min-height:60px;padding:6px 2px;font-size:.84rem}
 #envios{right:12px;left:12px;width:auto;bottom:calc(76px + var(--pe))}#aviso{bottom:calc(84px + var(--pe))}#faixa{top:calc(8px + var(--topo))}
 /* fotos */
 .fotos{grid-template-columns:repeat(3,1fr);gap:3px;margin-inline:-16px}.fotos button{border-radius:0}
 /* janelas sobem de baixo */
 dialog,dialog.larga{margin:auto 0 var(--teclado,0px);width:100%;max-width:100%;max-height:calc(92dvh - var(--teclado,0px));border-radius:24px 24px 0 0;border-width:1px 0 0;padding:26px 20px calc(18px + var(--pe))}
 dialog::before{content:"";position:absolute;left:50%;top:9px;width:40px;height:4px;margin-left:-20px;border-radius:4px;background:rgb(var(--t)/.35)}
 dialog form>.acoes,dialog .corpo>.acoes{display:grid;grid-auto-flow:column;grid-auto-columns:minmax(0,1fr)}dialog .acoes>span{display:none}
 .corpo>.acoes[style*=flex-start]{grid-auto-flow:row;grid-template-columns:1fr 1fr}
 :is([data-efeitos=normal],[data-efeitos=completo]) dialog[open]{animation:folha .32s cubic-bezier(.2,.85,.3,1)}
 dialog.foto{height:100dvh;max-height:100dvh;margin:0;border:0;border-radius:0;background:#000;color:#fff;padding:calc(14px + var(--topo)) 0 calc(14px + var(--pe))}dialog.foto::before{display:none}
 dialog.foto .corpo{height:100%;grid-template-rows:auto minmax(0,1fr) auto}dialog.foto h2{font-size:1rem;padding:0 18px;text-align:center}dialog.foto :is(img,video){max-height:100%;border-radius:0;touch-action:pinch-zoom pan-x}dialog.foto .acoes{padding:0 14px}dialog.foto .botao{background:#fff2;border-color:#fff4;color:#fff}
 .editor{min-height:calc(56dvh - var(--teclado,0px)*.6)}
 /* navegador usa a tela toda */
 .navegando #menu{display:none}
 .navegando #painel,[data-menu=baixo].navegando #painel{padding:0}
 #navegador,[data-menu=baixo] #navegador,.cheia #navegador,[data-menu=baixo].cheia #navegador{height:100dvh;top:0;padding-top:var(--topo);background:var(--solido)}
 #barraNav{padding:5px 4px}.sair{display:inline-flex;padding:8px 11px}#bCheia{display:none}.ferramentas .botao{padding:8px 11px}
 .abanav{flex:none;min-width:0}.abanav.on{flex:0 1 180px}
 .quadros{columns:1}.temas{gap:8px}
 #login{align-content:center;padding:calc(20px + var(--topo)) 18px calc(20px + var(--pe))}
}
@media(max-width:780px){
 /* faixa atras do relogio do iPhone, pra nada passar borrado por baixo dele */
 #painel::before{content:"";position:fixed;inset:0 0 auto;height:var(--topo);z-index:5;background:var(--fundo);opacity:0;transition:opacity .2s;pointer-events:none}
 .rolou #painel::before{opacity:.95}.navegando #painel::before{display:none}
 .atalhos,.resumo{justify-items:stretch;justify-content:stretch}.resumo{flex:1 1 100%}
 #conteudo:has(.fab),[data-menu=baixo] #conteudo:has(.fab){padding-bottom:calc(156px + var(--pe))}
 #secoes a[aria-current],#secoes a[aria-current]:hover{background:none}
 .lad.g{aspect-ratio:8/5}.grafico svg{height:96px}.medidores{gap:10px}
}
@media(max-width:360px){.apps{grid-template-columns:repeat(3,minmax(0,1fr))}}
@media(max-height:500px) and (max-width:950px){.heroi .hora{font-size:2.6rem}}
@keyframes folha{from{transform:translateY(60%);opacity:.4}}

@keyframes palavra{from{opacity:0;transform:translateY(.35em);filter:blur(6px)}}
@keyframes nascer{from{opacity:0;transform:rotate(-70deg) scale(.4)}}
:is([data-efeitos=normal],[data-efeitos=completo]) .palavras span{animation:palavra .6s cubic-bezier(.2,.8,.3,1) both}
:is([data-efeitos=normal],[data-efeitos=completo]) .simbolo{animation:nascer .8s cubic-bezier(.2,.8,.3,1.1) both}
@media(max-width:780px){.saud{font-size:2.05rem;gap:11px;margin-bottom:12px}.saud.longa{font-size:1.75rem}}

/* temas de epoca */
#ceu,#cena,#astros{position:fixed;pointer-events:none;z-index:-1}
#ceu{inset:0;width:100%;height:100%}#ceu.frente{z-index:11}
#cena{left:0;right:0;bottom:0;width:100%;height:auto}#astros{top:0;left:0}
[data-enf=pouco] #cena{opacity:.5}[data-modo=claro] #astros{opacity:.6}
#varal{position:absolute;top:0;left:0;z-index:1;pointer-events:none;overflow:visible}
#varal .pende{pointer-events:auto;cursor:pointer}
.brilho{opacity:.2}
.marca{position:relative}.chapeu{position:absolute;left:10px;top:-17px;width:26px!important;height:23px;transform:rotate(-9deg);pointer-events:none}
.epoca{display:inline-flex;align-items:center;gap:8px;margin-top:12px;min-height:36px;padding:5px 14px 5px 11px;border-radius:99px;border:1px solid rgb(var(--t)/.22);background:rgb(var(--t)/.1);font-size:.9rem}
.epoca svg{width:18px;height:18px;color:var(--luz)}.epoca:hover{background:rgb(var(--t)/.2)}
.epoca[aria-pressed=true]{background:rgb(var(--t)/.2);border-color:var(--luz)}
[data-modo=claro] .epoca svg{filter:brightness(.62) saturate(1.5)}
[data-epoca] .simbolo{cursor:pointer}
.navegando #varal,.navegando #cena,.navegando #astros,.navegando #ceu,body:has(#painel[hidden]) .chapeu{display:none}
[data-epoca] .vidro{-webkit-backdrop-filter:none;backdrop-filter:none}
[data-epoca]:not(.navegando) #painel{padding-top:46px}
@media(min-width:781px){[data-epoca]:not(.navegando):not([data-menu=baixo]) #menu{top:46px;height:calc(100dvh - 64px)}}
@media(max-width:780px){
 [data-epoca]:not(.navegando) #painel,[data-epoca][data-menu=baixo]:not(.navegando) #painel{padding-top:calc(44px + var(--topo))}
 #varal{top:var(--topo)}#cena{bottom:calc(58px + var(--pe))}}
/* neve juntando em cima dos blocos */
[data-epoca] :is(.quadro,.pe,.heroi){position:relative}
[data-modo=claro]/* as luzes trocam por um relogio so (data-pisca), bem mais leve do que animar cada uma */
[data-pisca="0"] .lampada.g0,[data-pisca="1"] .lampada.g1,[data-pisca="2"] .lampada.g2{opacity:.4}
[data-pisca="0"] .brilho.g0,[data-pisca="1"] .brilho.g1,[data-pisca="2"] .brilho.g2{opacity:.05}
@media(hover:hover){.pende:hover .mexe{transform:rotate(12deg)}.mexe{transition:transform .25s}}
[data-epoca] #menu{padding-top:24px}
@media(min-width:1000px){.heroi{flex-wrap:nowrap}.heroi>:first-child{flex:1 1 0;min-width:0}.saud{width:max-content;max-width:calc(100vw - 350px)}[data-enf=muito] .saud{max-width:calc(100vw - 740px)}}

/* enfeites caprichados */
[data-epoca] .vidro{background-color:color-mix(in srgb,var(--solido) 80%,transparent)}
[data-epoca] #conteudo{padding-bottom:max(190px,16.500vw)}
.emcima{position:absolute;bottom:calc(100% - 1px);right:26px;height:46px;width:auto;overflow:visible;cursor:pointer;z-index:1}
.quadro:nth-child(even)>.emcima{right:auto;left:34px}
.pe>.emcima{height:42px;right:14px;left:auto}
[data-enf=muito] .casa{row-gap:56px}[data-enf=muito] .casa>.medidores{margin-top:-38px}
.ilustra{position:absolute;right:4px;top:-16px;height:128px;width:auto;overflow:visible;cursor:pointer}.pequeno .ilustra{display:none}
.heroi .resumo{position:relative;z-index:1}
@media(max-width:999px){.heroi>:first-child{position:relative;flex:1 1 100%}.ilustra{top:auto;bottom:-4px;right:0;height:132px}}
@media(max-width:780px){[data-epoca] #conteudo{padding-bottom:calc(270px + var(--pe))}.ilustra{height:112px;right:-6px}[data-enf=muito] .casa{row-gap:52px}.emcima{height:42px}[data-enf=muito] .casa>.medidores{margin-top:-34px}}
/* barras listradas e icones com neve */
[data-epoca] .barra i{background-image:repeating-linear-gradient(-45deg,#fff0 0 7px,rgb(255 255 255/.38) 7px 14px)}
[data-epoca=natal] .barra i{background:repeating-linear-gradient(-45deg,#e02f3c 0 8px,#fff 8px 16px)}
[data-epoca=orgulho] .barra i{background:linear-gradient(90deg,#e8453c,#f58a2c,#f7d23e,#3fae5a,#3b7be0,#9250c8)}
/* pecas que se mexem */
.chama,.flutua,.balanca,.asas,.tremula,.fumaca,.roda,.ponteiro{transform-box:fill-box}
:is([data-efeitos=normal],[data-efeitos=completo]) .chama{transform-origin:50% 100%;animation:chama .9s steps(6) infinite alternate}
:is([data-efeitos=normal],[data-efeitos=completo]) .flutua{animation:flutua 3.4s steps(12) infinite alternate}
.flutua.f2{animation-delay:-1.1s!important}.flutua.f3{animation-delay:-2.2s!important}
:is([data-efeitos=normal],[data-efeitos=completo]) .balanca{transform-origin:50% 100%;animation:balanca 3s steps(12) infinite alternate}
:is([data-efeitos=normal],[data-efeitos=completo]) .asas{transform-origin:50% 50%;animation:asas .5s steps(5) infinite alternate}
:is([data-efeitos=normal],[data-efeitos=completo]) .tremula{transform-origin:0 50%;animation:tremula 1.8s steps(9) infinite alternate}
.fumaca{opacity:0}:is([data-efeitos=normal],[data-efeitos=completo]) .fumaca{animation:fumaca 4s steps(20) infinite}
.fumaca.f2{animation-delay:-1.3s!important}.fumaca.f3{animation-delay:-2.6s!important}
:is([data-efeitos=normal],[data-efeitos=completo]) .roda{transform-origin:50% 50%;animation:girar 40s steps(300) infinite}
@keyframes chama{from{transform:scale(1)}to{transform:scale(.9,1.120) skewX(3deg)}}
@keyframes flutua{to{transform:translateY(-6px)}}@keyframes balanca{from{transform:rotate(-4deg)}to{transform:rotate(4deg)}}
@keyframes asas{to{transform:scaleX(.45)}}@keyframes tremula{from{transform:skewY(-3deg)}to{transform:skewY(4deg) scaleX(.96)}}
@keyframes fumaca{0%{opacity:0;transform:none}20%{opacity:1}100%{opacity:0;transform:translate(8px,-26px) scale(2.200)}}@keyframes girar{to{transform:rotate(360deg)}}
/* o cenario grande fica parado, fora as luzes: redesenhar ele inteiro pesa. O modo Completo mexe tudo */
[data-efeitos=normal] #cena *,[data-efeitos=normal] #varal .flutua{animation:none!important}#cena .fumaca{opacity:.8}
/* neve desenhada por cima da borda do bloco (nevar, no app.js) */
.neve{position:absolute;left:-1px;top:-1px;width:auto!important;height:30px!important;max-width:none;overflow:visible;pointer-events:none;z-index:2}
[data-epoca] :is(.medidor,.app .icone){position:relative;overflow:visible}
[data-epoca] .medidor>.faisca{border-radius:0 0 var(--raio) var(--raio);overflow:hidden}
[data-epoca] .medidores{row-gap:22px}

/* entrada com perfil */
#login form{position:relative;justify-items:stretch;text-align:center}#login label{text-align:left}
#tituloLogin{color:rgb(var(--t)/.75);font-size:.95rem}
#nomeLogin{font-size:1.9rem;line-height:1.15;overflow-wrap:anywhere}
#cargo{justify-self:center;margin-top:-8px;padding:2px 12px;border-radius:99px;background:rgb(var(--t)/.14);font-size:.82rem;font-weight:600}
#festaLogin{color:var(--luz);font-weight:600}[data-modo=claro] #festaLogin{color:#9c2410}
#cara{position:relative;width:160px;height:160px;justify-self:center;display:grid;place-items:center}
#fotoLogin{position:relative;width:112px;height:112px;padding:0;border:3px solid rgb(var(--t)/.85);border-radius:50%;overflow:hidden;background:var(--a);color:rgb(var(--t))}
#fotoLogin:disabled{opacity:1}#fotoLogin img,#meuRetrato img{display:block;width:100%;height:100%;object-fit:cover}
#fotoLogin span{font-size:2.3rem;font-weight:600}
#fotoLogin small{position:absolute;inset:auto 0 0;padding:3px 0 7px;background:#000a;color:#fff;font-size:.72rem}
.coroa{position:absolute;inset:0;width:160px;height:160px;pointer-events:none;overflow:visible}
.gorro{position:absolute;top:-19px;left:18px;width:84px;height:70px;transform:rotate(-20deg);transform-origin:50% 100%;pointer-events:none;filter:drop-shadow(0 3px 3px #0006)}
#login .canto{position:absolute;top:0;left:26px;width:0;height:0}#login .canto.dir{left:auto;right:26px}
#login .canto>.emcima{bottom:0;left:0;right:auto;height:64px}#login .canto.dir>.emcima{left:auto;right:0}
[data-epoca] #login{padding-top:calc(120px + var(--topo,0px));padding-bottom:max(60px,7vw)}
body:has(#painel[hidden]) #cena{bottom:0}
.minhaFoto{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
#meuRetrato{width:56px;height:56px;border-radius:50%;overflow:hidden;display:grid;place-items:center;background:var(--a);font-weight:600}
:is([data-efeitos=normal],[data-efeitos=completo]) #fLogin{animation:chegar .6s cubic-bezier(.2,.8,.3,1) both}
:is([data-efeitos=normal],[data-efeitos=completo]) .gorro{animation:gorro 2.600s ease-in-out infinite alternate}
@keyframes chegar{from{opacity:0;transform:translateY(26px)}}@keyframes gorro{from{transform:rotate(-23deg)}to{transform:rotate(-15deg)}}
#erroLogin:empty{display:none}
@media(max-height:700px){[data-epoca] #login{padding-top:104px;padding-bottom:24px}#login form{gap:11px;padding:20px 26px}#cara{width:132px;height:132px}#fotoLogin{width:92px;height:92px}.coroa{width:132px;height:132px}.gorro{width:70px;height:58px;top:-14px}}
[data-epoca=anonovo] .barra i{background:repeating-linear-gradient(-45deg,#ffd977 0px 8px,#b8861c 8px 16px,#fff3cf 16px 24px)}
[data-epoca=carnaval] .barra i{background:repeating-linear-gradient(-45deg,#ff5fa8 0px 8px,#ffe066 8px 16px,#35d6c2 16px 24px,#8f6bff 24px 32px)}
[data-epoca=pascoa] .barra i{background:repeating-linear-gradient(-45deg,#ffc2d9 0px 8px,#ffe89a 8px 16px,#a9e6c8 16px 24px,#b9c9ff 24px 32px)}
[data-epoca=maes] .barra i{background:repeating-linear-gradient(-45deg,#ff7fa6 0px 8px,#fff 8px 16px,#ffc37a 16px 24px)}
[data-epoca=namorados] .barra i{background:repeating-linear-gradient(-45deg,#e8345a 0px 8px,#ffd0dc 8px 16px)}
[data-epoca=junina] .barra i{background:repeating-linear-gradient(-45deg,#f0503c 0px 8px,#ffc93d 8px 16px,#3f9be0 16px 24px,#46b56a 24px 32px)}
[data-epoca=pais] .barra i{background:repeating-linear-gradient(-45deg,#2f6ca8 0px 8px,#ffdb9a 8px 16px,#8cc4ff 16px 24px)}
[data-epoca=independencia] .barra i{background:repeating-linear-gradient(-45deg,#1f9e4a 0px 8px,#ffd92e 8px 16px,#23489e 16px 24px)}
[data-epoca=criancas] .barra i{background:repeating-linear-gradient(-45deg,#ff5f57 0px 8px,#ffd43d 8px 16px,#46c46f 16px 24px,#4aa3ff 24px 32px)}
[data-epoca=bruxas] .barra i{background:repeating-linear-gradient(-45deg,#6fe05a 0px 8px,#2a1140 8px 16px,#f07c1e 16px 24px,#2a1140 24px 32px)}
[data-epoca=consciencia] .barra i{background:repeating-linear-gradient(-45deg,#c8402c 0px 8px,#ffc94d 8px 16px,#2f8f52 16px 24px,#1a0f0a 24px 32px)}
[data-epoca=verao] .barra i{background:repeating-linear-gradient(-45deg,#1fb0c0 0px 8px,#fff 8px 16px,#ff8f6b 16px 24px)}
@media(min-width:781px) and (max-width:1250px){.ilustra{max-width:440px}}
[data-epoca]:not([data-epoca=natal]) .quadro>header{margin-top:5px}

/* ---------- 2.0 ---------- */
#lupa{display:flex;align-items:center;gap:10px;width:100%;margin:-8px 0 12px;padding:8px 12px;border-radius:12px;border:1px solid rgb(var(--t)/.18);background:rgb(var(--f)/.18);color:rgb(var(--t)/.85);text-align:left}
#lupa:hover{background:rgb(var(--t)/.1)}#lupa svg{width:18px;height:18px}#lupa span{margin-right:auto}kbd{font:inherit;font-size:.78rem;color:rgb(var(--t)/.75)}
[data-menu=baixo] #lupa{display:none}
.rapida .busca{max-width:none;font-size:1.05rem}
.achados{display:grid;gap:2px;max-height:52dvh;overflow:auto;margin:0 -8px}
.achados button{display:grid;grid-template-columns:22px minmax(0,1fr) minmax(0,auto);align-items:center;gap:12px;padding:9px 10px;min-height:44px;border:0;border-radius:12px;background:none;text-align:left}
.achados button>*{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.achados svg{width:21px;height:21px;color:var(--luz)}[data-modo=claro] .achados svg{color:inherit}
.achados .on,.achados button:hover{background:rgb(var(--t)/.14)}.achados p{padding:8px 10px}.achados small{max-width:180px}
/* notas */
.notas{columns:3 260px;column-gap:14px}.nota{break-inside:avoid;margin-bottom:14px;padding:16px 18px;display:grid;gap:10px;position:relative}
.nota[data-cor="1"]{background:color-mix(in srgb,var(--tinta) 46%,var(--solido));border:1px solid color-mix(in srgb,var(--tinta) 60%,rgb(var(--t)/.3))}
[data-modo=claro] .nota[data-cor="1"]{background:color-mix(in srgb,var(--tinta) 22%,#fff)}
.abrenota{display:grid;gap:6px;border:0;background:none;padding:0;text-align:left;width:100%;border-radius:8px}.abrenota b{font-size:1.04rem;font-weight:600;overflow-wrap:anywhere}.abrenota p{white-space:pre-wrap;overflow-wrap:anywhere}.abrenota:empty{display:none}
.itens{display:grid;gap:7px}.itens .check{overflow-wrap:anywhere;align-items:start}.itens .check span{min-width:0}.itens .feito span{text-decoration:line-through;color:rgb(var(--t)/.7)}
.pes{display:flex!important;flex-wrap:wrap;gap:4px 14px}.pes span{display:inline-flex;align-items:center;gap:5px}.pes svg{width:16px;height:16px}
.notas.mini{columns:auto;display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:12px}
.nota.curta{margin:0;padding:14px;border-radius:14px;background:rgb(var(--t)/.08);align-content:start}.nota.curta .abrenota p{display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}
.formNota .texto{resize:vertical;min-height:130px}.itens.edita>div{display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:10px;align-items:center}.itens.edita .botao{padding:8px}
.paleta{display:flex;gap:10px;flex-wrap:wrap}.paleta button{width:34px;height:34px;border-radius:50%;border:2px solid rgb(var(--t)/.35)}.paleta [aria-pressed=true]{outline:2px solid rgb(var(--t));outline-offset:2px}
.lembrete{display:flex;align-items:center;gap:10px;flex-wrap:wrap;background:color-mix(in srgb,#3f74ad 42%,var(--solido))}.lembrete svg{width:22px;height:22px}.lembrete span{margin-right:auto;min-width:0;overflow-wrap:anywhere}
input[type=datetime-local],input[type=time]{color-scheme:inherit;min-height:44px}
/* musica */
.faixas{padding:6px}.faixa{display:grid;grid-template-columns:38px minmax(0,1fr) auto;align-items:center;gap:14px;width:100%;padding:8px 12px;border:0;border-radius:12px;background:none;text-align:left}
.faixa:hover{background:rgb(var(--t)/.09)}.faixa[aria-current]{background:rgb(var(--t)/.17)}.faixa[aria-current] .nome{font-weight:600}
.faixa .nome,.quemtoca .nome,.faixa .nome small,.quemtoca small{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
#tocador{position:fixed;left:50%;bottom:16px;transform:translateX(-50%);z-index:8;width:min(760px,calc(100vw - 28px));padding:10px 12px;display:grid;grid-template-columns:minmax(0,1fr) auto auto;gap:6px 14px;align-items:center}
.quemtoca{display:flex;align-items:center;gap:12px;min-width:0;border:0;background:none;text-align:left;padding:0}.controles{display:flex;align-items:center;gap:2px}.controles .botao,.fechasom{width:42px;height:42px;padding:0;min-height:0}.controles .forte{border-radius:50%;margin:0 4px}
.controles .liga{color:rgb(var(--t)/.7)}.controles .liga[aria-pressed=true]{color:var(--luz);background:rgb(var(--t)/.14)}[data-modo=claro] .controles .liga[aria-pressed=true]{color:inherit}
.andasom{grid-column:1/-1;display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:12px;align-items:center;font-variant-numeric:tabular-nums}.andasom input{padding:0;border:0;background:none;accent-color:var(--luz);height:20px}
.comsom:not(.navegando) #conteudo{margin-bottom:110px}.comsom #aviso{bottom:140px}.navegando #tocador{display:none}
[data-menu=baixo] #tocador{bottom:92px}[data-menu=baixo].comsom #aviso{bottom:216px}
/* desenhos */
.pecas{display:grid;grid-template-columns:repeat(auto-fill,minmax(168px,1fr));gap:14px}.cartaPeca{padding:14px;display:grid;gap:4px;justify-items:center;text-align:center}.cartaPeca .peca{width:100%;height:120px;margin-bottom:6px}.cartaPeca .acoes{justify-content:center;gap:4px;flex-wrap:nowrap}.cartaPeca .acoes .leve{padding:8px}
#prova{position:fixed;left:50%;top:14px;transform:translateX(-50%);z-index:12;width:min(640px,calc(100vw - 24px));padding:14px 18px;display:flex;align-items:center;gap:12px;flex-wrap:wrap}#prova>:first-child{margin-right:auto;flex:1 1 200px}#prova .acoes{margin:0;flex-wrap:wrap}.navegando #prova{display:none}
/* rotinas e relatorio */
.rotina{flex-wrap:wrap}.rotina .nome{flex:1 1 180px}.rotina>input{flex:none}
.checagem{display:grid;grid-template-columns:repeat(auto-fill,minmax(270px,1fr));gap:4px 24px}.checagem>div{display:grid;grid-template-columns:auto auto minmax(0,1fr);gap:10px;align-items:baseline;padding:6px 0}.checagem small{text-align:right;overflow-wrap:anywhere}.ponto.neutro{background:rgb(var(--t)/.45)!important}
.relato{min-height:200px;max-height:34dvh;font-size:.85rem}
.casa>[data-b=notas]{grid-column:span 12}
@media(max-width:780px){
 #lupa{display:none}#tocador,[data-menu=baixo] #tocador{bottom:calc(74px + var(--pe));left:8px;right:8px;width:auto;transform:none;gap:4px 6px;padding:8px 10px}.controles [data-b=misturar],.controles [data-b=repetir]{display:none}
 .comsom #aviso,[data-menu=baixo].comsom #aviso{bottom:calc(196px + var(--pe))}.comsom .fab{bottom:calc(190px + var(--pe))!important}
 .pecas{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}.notas{columns:1}.notas.mini{grid-template-columns:1fr}#prova{top:calc(8px + var(--topo))}#prova .acoes{width:100%}#prova .acoes>*{flex:1 1 auto}.achados small{max-width:110px}}
.rapida .busca{order:0!important}
@media(min-width:781px){.provando:not(.navegando) #painel{padding-top:104px!important}.provando:not([data-menu=baixo]) #menu{top:104px!important;height:calc(100dvh - 120px)!important}}
@media(max-width:780px){.provando:not(.navegando) #painel{padding-top:calc(172px + var(--topo))!important}}
/* terminal */
.tela{height:calc(100dvh - 190px);min-height:260px;padding:12px;border-radius:var(--raio);border:1px solid rgb(var(--t)/.16);overflow:hidden}
.tela .xterm{height:100%}.tela .xterm-viewport{background:transparent!important}
.teclas{position:relative;z-index:5;display:flex;gap:8px;flex-wrap:wrap;margin-top:10px}.teclas .botao{background:var(--solido)}.teclas .botao[aria-pressed=true]{background:rgb(var(--t)/.25)}
.entrarTerm{display:grid;gap:14px;max-width:420px;padding:22px}
@media (max-width:780px){.tela{height:calc(100dvh - 300px);padding:8px}}
/* movimento proprio de cada tema. No modo Normal o cenario de baixo continua parado; no Completo tudo mexe */
#cena .peca,#varal .mexe,.emcima .peca,.ilustra .peca{transform-box:fill-box}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=natal] .peca{transform-origin:50% 100%;animation:tema-natal-pula 2.6s steps(16) infinite}
@keyframes tema-natal-pula{0%,70%,100%{transform:none}78%{transform:translateY(-6px) scale(.96,1.05)}86%{transform:scale(1.05,.95)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=natal] .p-rena{transform-origin:50% 100%;animation:tema-natal-galope .9s steps(9) infinite}
@keyframes tema-natal-galope{0%,100%{transform:rotate(-4deg)}50%{transform:translateY(-9px) rotate(5deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=natal] .mexe{transform-origin:50% 0;animation:tema-natal-sino 2.4s steps(14) infinite}
@keyframes tema-natal-sino{0%,100%{transform:rotate(-7deg)}50%{transform:rotate(7deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=anonovo] .peca{transform-origin:50% 100%;animation:tema-anonovo-brinde 2.2s steps(16) infinite}
@keyframes tema-anonovo-brinde{0%,60%,100%{transform:none}70%{transform:rotate(-9deg) translateY(-5px)}82%{transform:rotate(9deg) translateY(-5px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=anonovo] .p-foguete{transform-origin:50% 100%;animation:tema-anonovo-decola 3.6s steps(30) infinite}
@keyframes tema-anonovo-decola{0%,35%{transform:none;opacity:1}42%{transform:translateY(3px)}75%{transform:translateY(-70px);opacity:0}76%{transform:none;opacity:0}100%{opacity:1}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=anonovo] .p-garrafa{transform-origin:50% 100%;animation:tema-anonovo-estoura 2.8s steps(28) infinite}
@keyframes tema-anonovo-estoura{0%,55%,100%{transform:none}60%,68%{transform:rotate(-7deg)}64%,72%{transform:rotate(7deg)}78%{transform:translateY(-12px) scale(1.06)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=anonovo] .mexe{transform-origin:50% 50%;animation:tema-anonovo-cintila 1.6s steps(10) infinite}
@keyframes tema-anonovo-cintila{0%,100%{transform:scale(.8) rotate(0)}50%{transform:scale(1.2) rotate(36deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=carnaval] .peca{transform-origin:50% 100%;animation:tema-carnaval-samba .9s steps(10) infinite}
@keyframes tema-carnaval-samba{0%,100%{transform:rotate(-8deg)}25%,75%{transform:translateY(-8px)}50%{transform:rotate(8deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=carnaval] .p-surdo{transform-origin:50% 100%;animation:tema-carnaval-batuque .45s steps(5) infinite}
@keyframes tema-carnaval-batuque{0%,100%{transform:none}40%{transform:scale(1.1,.9)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=carnaval] .p-trio{transform-origin:50% 100%;animation:tema-carnaval-trio 1.8s steps(14) infinite}
@keyframes tema-carnaval-trio{0%,100%{transform:translateX(-7px)}50%{transform:translateX(7px) translateY(-3px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=carnaval] .mexe{transform-origin:50% 0;animation:tema-carnaval-folia .9s steps(8) infinite}
@keyframes tema-carnaval-folia{0%,100%{transform:rotate(-16deg)}50%{transform:rotate(16deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pascoa] .peca{transform-origin:50% 100%;animation:tema-pascoa-rola 3s steps(20) infinite}
@keyframes tema-pascoa-rola{0%,60%,100%{transform:none}68%{transform:rotate(-10deg)}78%{transform:rotate(10deg)}88%{transform:rotate(-4deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pascoa] .p-coelhinho{transform-origin:50% 100%;animation:tema-pascoa-pulinho 1.6s steps(16) infinite}
@keyframes tema-pascoa-pulinho{0%,40%,100%{transform:none}48%{transform:scale(1.1,.86)}62%{transform:translateY(-22px) scale(.94,1.08)}76%{transform:scale(1.08,.9)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pascoa] .mexe{transform-origin:50% 0;animation:tema-pascoa-ovinho 2s steps(12) infinite}
@keyframes tema-pascoa-ovinho{0%,100%{transform:rotate(-12deg)}50%{transform:rotate(12deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=maes] .peca{transform-origin:50% 100%;animation:tema-maes-brisa 4s steps(24) infinite}
@keyframes tema-maes-brisa{0%,100%{transform:rotate(-5deg)}50%{transform:rotate(5deg) scale(1.04)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=maes] .p-borboleta{transform-origin:50% 50%;animation:tema-maes-voa 5s steps(40) infinite}
@keyframes tema-maes-voa{0%,100%{transform:none}25%{transform:translate(12px,-18px) rotate(10deg)}50%{transform:translate(-4px,-28px)}75%{transform:translate(-14px,-12px) rotate(-10deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=maes] .mexe{transform-origin:50% 50%;animation:tema-maes-desabrocha 3s steps(18) infinite}
@keyframes tema-maes-desabrocha{0%,100%{transform:scale(.85)}50%{transform:scale(1.15) rotate(30deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=namorados] .peca{transform-origin:50% 100%;animation:tema-namorados-coracao 1.3s steps(14) infinite}
@keyframes tema-namorados-coracao{0%,45%,100%{transform:none}10%{transform:scale(1.12)}20%{transform:none}30%{transform:scale(1.08)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=namorados] .mexe{transform-origin:50% 50%;animation:tema-namorados-batida 1.3s steps(14) infinite}
@keyframes tema-namorados-batida{0%,45%,100%{transform:none}10%{transform:scale(1.35)}20%{transform:none}30%{transform:scale(1.22)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=junina] .peca{transform-origin:50% 100%;animation:tema-junina-quadrilha 2.4s steps(20) infinite}
@keyframes tema-junina-quadrilha{0%,100%{transform:translateX(-7px) rotate(-4deg)}25%,75%{transform:translateY(-6px)}50%{transform:translateX(7px) rotate(4deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=junina] .p-fogueira{transform-origin:50% 100%;animation:tema-junina-labareda .5s steps(5) infinite}
@keyframes tema-junina-labareda{0%,100%{transform:none}50%{transform:scale(.95,1.1)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=junina] .p-barraca{transform-origin:50% 100%;animation:none}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=junina] .p-balaojunino{transform-origin:50% 50%;animation:tema-junina-sobe 6s steps(40) infinite}
@keyframes tema-junina-sobe{0%,100%{transform:translateY(4px) rotate(-4deg)}50%{transform:translateY(-26px) rotate(4deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=junina] .mexe{transform-origin:50% 0;animation:tema-junina-bandeirinha 1.1s steps(8) infinite}
@keyframes tema-junina-bandeirinha{0%,100%{transform:skewX(-14deg)}50%{transform:skewX(14deg) scaleY(.9)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=orgulho] .peca{transform-origin:50% 100%;animation:tema-orgulho-ola 2.4s steps(20) infinite}
@keyframes tema-orgulho-ola{0%,55%,100%{transform:none}75%{transform:translateY(-14px) scale(1.08)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=orgulho] .mexe{transform-origin:50% 50%;animation:tema-orgulho-onda 2.4s steps(16) infinite}
@keyframes tema-orgulho-onda{0%,55%,100%{transform:none}75%{transform:translateY(7px) scale(1.25)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pais] .peca{transform-origin:50% 100%;animation:tema-pais-festeja 3s steps(20) infinite}
@keyframes tema-pais-festeja{0%,65%,100%{transform:none}75%{transform:rotate(-7deg) scale(1.05)}87%{transform:rotate(7deg) scale(1.05)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pais] .p-bola{transform-origin:50% 100%;animation:tema-pais-quica 1.1s steps(12) infinite}
@keyframes tema-pais-quica{0%,100%{transform:scale(1.14,.86)}12%{transform:none}55%{transform:translateY(-26px) rotate(180deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pais] .p-ferramentas{transform-origin:50% 100%;animation:tema-pais-martela 1.2s steps(8) infinite}
@keyframes tema-pais-martela{0%,55%,100%{transform:rotate(0)}30%{transform:rotate(-18deg)}45%{transform:rotate(10deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=pais] .mexe{transform-origin:50% 0;animation:tema-pais-balanco 2.6s steps(14) infinite}
@keyframes tema-pais-balanco{0%,100%{transform:rotate(-10deg)}50%{transform:rotate(10deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=independencia] .peca{transform-origin:50% 100%;animation:tema-independencia-vento 3s steps(20) infinite}
@keyframes tema-independencia-vento{0%,100%{transform:skewX(-4deg)}50%{transform:skewX(4deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=independencia] .p-pipa{transform-origin:50% 50%;animation:tema-independencia-empina 4s steps(32) infinite}
@keyframes tema-independencia-empina{0%,100%{transform:rotate(-10deg)}25%{transform:translate(10px,-18px) rotate(12deg)}50%{transform:translate(-6px,-24px) rotate(-8deg)}75%{transform:translate(-12px,-8px) rotate(10deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=independencia] .p-arara{transform-origin:50% 50%;animation:tema-independencia-bate 1s steps(10) infinite}
@keyframes tema-independencia-bate{0%,100%{transform:translateY(0) rotate(-5deg)}50%{transform:translateY(-12px) scale(1.04,.93) rotate(5deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=independencia] .mexe{transform-origin:50% 0;animation:tema-independencia-tremular 1.2s steps(9) infinite}
@keyframes tema-independencia-tremular{0%,100%{transform:skewY(-12deg)}50%{transform:skewY(12deg) scaleX(.85)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .peca{transform-origin:50% 100%;animation:tema-criancas-pulapula 1.4s steps(14) infinite}
@keyframes tema-criancas-pulapula{0%,100%{transform:scale(1.07,.93)}50%{transform:translateY(-12px) scale(.96,1.05)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .p-piao{transform-origin:50% 100%;animation:tema-criancas-piao .7s steps(8) infinite}
@keyframes tema-criancas-piao{0%,100%{transform:rotate(-12deg)}50%{transform:rotate(12deg) scaleX(.75)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .p-trem{transform-origin:50% 100%;animation:tema-criancas-anda 3s steps(30) infinite}
@keyframes tema-criancas-anda{0%,100%{transform:translateX(-14px)}50%{transform:translateX(14px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .p-baloes{transform-origin:50% 100%;animation:tema-criancas-baloes 4s steps(24) infinite}
@keyframes tema-criancas-baloes{0%,100%{transform:rotate(-6deg)}50%{transform:translateY(-16px) rotate(6deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .p-castelinho{transform-origin:50% 100%;animation:none}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=criancas] .mexe{transform-origin:50% 50%;animation:tema-criancas-gira-bola 2s steps(16) infinite}
@keyframes tema-criancas-gira-bola{0%,100%{transform:translateY(0)}50%{transform:translateY(8px) scale(1.15)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=bruxas] .peca{transform-origin:50% 100%;animation:tema-bruxas-treme 3.2s steps(32) infinite}
@keyframes tema-bruxas-treme{0%,70%,100%{transform:none}74%,82%{transform:rotate(-6deg)}78%,86%{transform:rotate(6deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=bruxas] .p-fantasma{transform-origin:50% 50%;animation:tema-bruxas-assombra 4.5s steps(36) infinite}
@keyframes tema-bruxas-assombra{0%,100%{transform:translate(-10px,0);opacity:1}50%{transform:translate(10px,-22px) scale(1.08);opacity:.35}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=bruxas] .p-caldeirao{transform-origin:50% 100%;animation:tema-bruxas-ferve .6s steps(6) infinite}
@keyframes tema-bruxas-ferve{0%,100%{transform:none}50%{transform:scale(1.05,.95) translateY(-2px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=bruxas] .p-casarao{transform-origin:50% 100%;animation:none}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=bruxas] .mexe{transform-origin:50% 0;animation:tema-bruxas-morcego 3s steps(20) infinite}
@keyframes tema-bruxas-morcego{0%,100%{transform:rotate(-22deg)}50%{transform:rotate(22deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=consciencia] .peca{transform-origin:50% 100%;animation:tema-consciencia-gingado 2s steps(16) infinite}
@keyframes tema-consciencia-gingado{0%,100%{transform:rotate(-5deg)}25%,75%{transform:translateY(-4px)}50%{transform:rotate(5deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=consciencia] .p-atabaque{transform-origin:50% 100%;animation:tema-consciencia-toque 1s steps(12) infinite}
@keyframes tema-consciencia-toque{0%,30%,60%,100%{transform:none}15%,45%{transform:scale(1.08,.9)}75%{transform:scale(1.14,.84)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=consciencia] .p-baoba{transform-origin:50% 100%;animation:tema-consciencia-respira 5s steps(30) infinite}
@keyframes tema-consciencia-respira{0%,100%{transform:none}50%{transform:scale(1.04)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=consciencia] .mexe{transform-origin:50% 50%;animation:tema-consciencia-ritmo 1s steps(10) infinite}
@keyframes tema-consciencia-ritmo{0%,100%{transform:none}50%{transform:scale(1.22)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=verao] .peca{transform-origin:50% 100%;animation:tema-verao-mare 3.6s steps(24) infinite}
@keyframes tema-verao-mare{0%,100%{transform:rotate(-4deg)}50%{transform:rotate(4deg) translateY(-3px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=verao] .p-caranguejo{transform-origin:50% 100%;animation:tema-verao-de-lado 2.4s steps(24) infinite}
@keyframes tema-verao-de-lado{0%,100%{transform:translateX(-16px)}12%,37%,62%,87%{transform:translateX(0) translateY(-3px)}50%{transform:translateX(16px)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=verao] .p-prancha{transform-origin:50% 100%;animation:tema-verao-surfa 2.2s steps(18) infinite}
@keyframes tema-verao-surfa{0%,100%{transform:rotate(-9deg)}50%{transform:translateY(-10px) rotate(9deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=verao] .p-sol{transform-origin:50% 50%;animation:tema-verao-raios 12s steps(120) infinite}
@keyframes tema-verao-raios{to{transform:rotate(360deg)}}
:is([data-efeitos=normal],[data-efeitos=completo])[data-epoca=verao] .mexe{transform-origin:50% 50%;animation:tema-verao-calor 2.8s steps(16) infinite}
@keyframes tema-verao-calor{0%,100%{transform:rotate(-20deg)}50%{transform:rotate(20deg) scale(1.1)}}
.peca.d1,.pende:nth-of-type(3n+2) .mexe{animation-delay:-.45s!important}
.peca.d2,.pende:nth-of-type(3n) .mexe{animation-delay:-.9s!important}
[data-efeitos=normal] #cena .peca{animation:none!important}

/* menu lateral no computador: o que e menos usado fica dentro do Mais, pra nada escorregar pra baixo */
@media(min-width:781px){#secoes a.guardado{display:none}#secoes button#mais{display:flex;align-items:center;gap:12px;width:100%;color:rgb(var(--t)/.85);padding:10px 12px;border-radius:14px;text-align:left}#secoes button#mais:hover{background:rgb(var(--t)/.08)}#secoes button#mais[aria-current]{background:rgb(var(--t)/.17);font-weight:600}#secoes button#mais.novo svg{color:var(--luz)}
 [data-menu=baixo] #secoes button#mais{flex-direction:column;gap:3px;width:auto}}
/* central do PS Move */
#move{display:grid;gap:16px}[data-epoca][data-enf=muito] #move{gap:52px;padding-top:36px}
FIM_MVOS_ARQUIVO
cat > "$PASTA/enfeites.js" <<'FIM_MVOS_ARQUIVO'
/* desenhos dos temas de epoca. Cada peca: [largura, altura, desenho], com o pe no ponto 0,0 */
const EN=(()=>{
const c=(x,y,r,f,e="")=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${f}" ${e}/>`,o=(x,y,a,b,f,e="")=>`<ellipse cx="${x}" cy="${y}" rx="${a}" ry="${b}" fill="${f}" ${e}/>`,p=(d,f,e="")=>`<path d="${d}" fill="${f}" ${e}/>`,l=(d,s,w=2,e="")=>`<path d="${d}" fill="none" stroke="${s}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" ${e}/>`,r=(x,y,w,h,f,q=0,e="")=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${q}" fill="${f}" ${e}/>`,g=(t,...f)=>`<g ${t}>${f.join("")}</g>`,em=(x,y,s,...f)=>g(`transform="translate(${x} ${y}) scale(${s})"`,...f),gi=(a,x,y,...f)=>g(`transform="rotate(${a} ${x} ${y})"`,...f),cl=(n,...f)=>g(`class="${n}"`,...f);
const seq=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join("");
const CORA="M0 18C-9 11-11 8-11 4.500A5.500 5.500 0 0 1 0 2.500 5.500 5.500 0 0 1 11 4.500C11 8 9 11 0 18Z",EST="m0-10 2.900 6.300 6.900.8-5.100 4.700 1.400 6.800L0 5.200-6.100 8.600l1.400-6.800-5.100-4.700 6.900-.8Z";
const cora=(x,y,s,f)=>em(x,y,s,p(CORA,f),p("M-8 4.500A3 3 0 0 1-4.500 2","none",'stroke="#fff" stroke-width="1.600" stroke-linecap="round" opacity=".6"')),est=(x,y,s,f)=>em(x,y,s,p(EST,f));
const presente=(a,b,w=26,h=22)=>r(-w/2,-h,w,h,a,2)+r(-w/2,-h,w/2.600,h,"#fff2",2)+r(-3,-h,6,h,b)+r(-w/2-2,-h-6,w+4,7,a,2)+r(-w/2-2,-h-6,w+4,7,"#fff2",2)+r(-3,-h-6,6,7,b)+p(`M0 ${-h-6}C-4 ${-h-18}-15 ${-h-17}-12 ${-h-10}-10 ${-h-6}-4 ${-h-6} 0 ${-h-6}ZM0 ${-h-6}C4 ${-h-18} 15 ${-h-17} 12 ${-h-10} 10 ${-h-6} 4 ${-h-6} 0 ${-h-6}Z`,b)+c(0,-h-6.500,2.600,b)+c(0,-h-6.500,2.600,"#0002");
const flor=(x,y,s,f,m="#ffc83d")=>em(x,y,s,seq(6,i=>o(0,-5.500,3.200,5,f,`transform="rotate(${i*60})"`)),c(0,0,3.200,m),c(-.8,-.8,1.200,"#fff8"));
const tulipa=(x,h,f)=>l(`M${x} 0C${x-2} ${-h*.5} ${x+1} ${-h*.7} ${x} ${-h}`,"#3f8a4e",2.200)+p(`M${x} ${-h*.2}c8-2 12-9 11-15-7 1-11 7-11 15Z`,"#4fa05e")+p(`M${x-6} ${-h-10}l3 3 3-4 3 4 3-3c2 8-1 13-6 13s-8-5-6-13Z`,f)+p(`M${x-3} ${-h-7}l3-4 3 4-3 9Z`,"#fff3");
const bandeirola=(x1,y1,x2,y2,cs,n=6)=>{const q=t=>[(x1+(x2-x1)*t),(y1+(y2-y1)*t+Math.sin(t*3.14)*10)];return l(`M${x1} ${y1}Q${(x1+x2)/2} ${(y1+y2)/2+20} ${x2} ${y2}`,"#fff9",1)+seq(n,i=>{const[a,b]=q((i+.5)/n);return p(`M${a-4} ${b}h8v10l-4-3.500-4 3.500Z`,cs[i%cs.length])})};
const galhada=(x,y,s,t,f)=>em(x,y,s,o(0,0,20,14,f),o(-16,6,14,11,f),o(16,6,14,11,f),o(-6,-7,10,5,t));
const nuvem=(x,y,s,f="#fff")=>em(x,y,s,c(-14,0,10,f),c(0,-6,14,f),c(15,0,10,f),r(-24,0,49,10,f,5));
const chama=(s=1)=>g(`class="chama" style="transform:scale(${s})"`,p("M0-44C5-30 20-24 18-9A18 14 0 0 1-18-9C-18-20-9-23-6-31-3-26-3-24 0-23 3-31-3-36 0-44Z","#ff6a1c"),p("M0-32C4-22 14-18 13-7A13 10 0 0 1-13-7C-13-16-6-18-3-24-1-19 1-26 0-32Z","#ffa42c"),p("M0-18C2-12 8-11 7-4A7 5 0 0 1-7-4C-7-10-2-12 0-18Z","#ffe98a"));
const fumaca=(x,y)=>cl("fumaca",c(x,y,4,"#fff6"))+cl("fumaca f2",c(x+2,y,5,"#fff5"))+cl("fumaca f3",c(x-1,y,3.500,"#fff6"));
const balaoFesta=(x,y,f,h=40)=>l(`M${x} ${y+15}q5 ${h*.4} 0 ${h}`,"#fff8",1)+o(x,y,12,15,f)+o(x-4.500,y-6,2.600,4.500,"#fff8")+p(`M${x-3} ${y+18}l3-4 3 4Z`,f);
const P={
/* natal */
arvore:[96,132,o(0,0,44,5,"#0003")+r(-7,-18,14,18,"#6b4027")+r(-7,-18,5,18,"#8a5636")+[[0,46,-16,-58,"#12522f"],[0,39,-44,-86,"#176338"],[0,29,-72,-112,"#1d7644"]].map(([x,w,b,t,f])=>p(`M0 ${t}C${w*.25} ${t+18} ${w*.6} ${b-10} ${w} ${b}q${-w*.16} 7${-w*.33} 1-${w*.16} 8-${w*.34} 2-${w*.16} 7-${w*.33} 1-${w*.17} 6-${w*.34}-1-${w*.16} 8-${w*.33} 0-${w*.16} 5-${w*.33}-3C${-w*.6} ${b-10} ${-w*.25} ${t+18} 0 ${t}Z`,f)+p(`M0 ${t}C${-w*.25} ${t+18}-${w*.6} ${b-10}-${w} ${b}q${w*.2} 5 ${w*.4} 2C${-w*.3} ${b-16}-6 ${t+20} 0 ${t}Z`,"#fff",'opacity=".13"')).join("")+l("M-24-80Q0-66 26-86M-34-52Q2-34 37-58M-40-24Q0-6 43-28","#ffd76a",2.200)+[[-12,-92,"#ff5548"],[11,-88,"#5aa8ff"],[-22,-66,"#ffd34d"],[3,-66,"#ff5548"],[24,-68,"#ff8ad0"],[-30,-36,"#5aa8ff"],[-9,-40,"#ff8ad0"],[14,-38,"#ffd34d"],[33,-40,"#ff5548"],[-14,-20,"#ff5548"],[8,-20,"#5aa8ff"]].map(([x,y,f],i)=>c(x,y,4.300,f)+c(x-1.300,y-1.400,1.300,"#fffc")+c(x,y,8,f,`class="brilho g${i%3}"`)).join("")+cl("brilho g1",c(0,-116,17,"#ffe48a"))+est(0,-116,1.250,"#ffd54a")+p("m0-128 3.500 8.200L0-114Z","#fff7")],
boneco:[56,84,o(0,0,26,4,"#0003")+c(0,-18,20,"#fff")+c(0,-46,14.500,"#fff")+p("M-20-18A20 20 0 0 0 20-18 22 22 0 0 1-20-18Z","#c9d8ea")+p("M-14-44A14.500 14.500 0 0 0 14-44 16 16 0 0 1-14-44Z","#c9d8ea")+l("M-18-28-34-40M-29-36l-7 0M-29-36l1-8M18-28 33-42M28-37l8 0","#6b4027",2.400)+p("M-15-38q15 9 30 0v6q-15 8-30 0Z","#d3222f")+p("M8-33l9 2 1 16-8 1Z","#b3141f")+l("M10-18l8-1M9.500-24l8-1","#fff",1.600)+c(-5,-49,1.900,"#1e2430")+c(5,-49,1.900,"#1e2430")+p("M0-46 14-43 0-42Z","#ff8a2c")+l("M-6-40q5 4 11 1","#1e2430",1.500)+c(0,-22,2,"#1e2430")+c(0,-14,2,"#1e2430")+r(-17,-60,34,4,"#20242e",2)+r(-11,-80,22,21,"#20242e",2)+r(-11,-66,22,5,"#d3222f")+r(-8,-79,4,12,"#fff2",2)+g('transform="translate(8 -63) scale(.5)"',o(-5,0,6,3,"#3fae5a",'transform="rotate(-25)"'),o(5,0,6,3,"#3fae5a",'transform="rotate(25)"'),c(0,1,2.500,"#ff5548"))],
presente1:[30,42,presente("#d3222f","#ffd76a")],presente2:[24,38,presente("#1f8a4c","#fff",20,18)],presente3:[38,34,presente("#3b7be0","#ffd34d",34,14)],
presentes:[74,54,em(-20,0,1,presente("#1f8a4c","#ffd76a",30,26))+em(16,0,1,presente("#d3222f","#fff",34,18))+em(2,-24,.8,presente("#f4c84a","#d3222f",22,16))],
bengala:[24,46,g('transform="rotate(8)"',l("M0-2V-32C0-44 16-44 16-32","#fff",7),l("M0-2V-32C0-44 16-44 16-32","#e02f3c",7,'stroke-dasharray="4.500 6.500" style="stroke-linecap:butt"'),l("M-2-4V-32C-2-46 12-46 15-39","#fff",1.200,'opacity=".6"')),em(0,-20,.8,p("M0 0C-6-9-15-7-13 0-15 7-6 9 0 0ZM0 0C6-9 15-7 13 0 15 7 6 9 0 0Z","#1f8a4c"),c(0,0,3,"#ffd76a"))],
casinha:[84,80,r(-34,-36,68,36,"#8a4a2c",2)+seq(5,i=>l(`M-34 ${-30+i*7}h68`,"#6f381f",1))+fumaca(20,-72)+r(14,-70,12,20,"#a04a3a")+r(12,-73,16,5,"#fff",2.500)+p("M-44-34 0-68 44-34Z","#6f2a22")+p("M-46-32 0-69 46-32q-5 5-10 0-6 6-12 0-6 7-12 0-6 6-12 0-6 7-12 0-6 6-12 0-6 7-12 0-5 4-10 0Z","#fff")+r(-8,-24,16,24,"#4d2415",2)+c(4,-12,1.400,"#ffd76a")+[[-26],[14]].map(([x])=>r(x,-26,13,13,"#ffd76a",1.500)+l(`M${x+6.500}-26v13M${x}-19.500h13`,"#4d2415",1.300)+r(x-1.500,-13.500,16,3,"#fff",1.500)).join("")+c(0,-28,5,"none",'stroke="#1f8a4c" stroke-width="3"')+c(0,-23.500,1.600,"#ff5548")+seq(7,i=>c(-36+i*12,-28.500,1.900,["#ff5548","#ffd34d","#4fd07a","#5aa8ff"][i%4],`class="lampada g${i%3}"`))],
rena:[64,74,o(2,0,26,3.500,"#0003")+l("M-14-18V-2M-7-16V-2M12-16V-2M18-20V-2","#7a4a28",4)+o(2,-23,21,11.500,"#9a6238")+o(4,-19,15,6,"#c08a58")+p("M-20-26q-8-4-7-9 7 1 9 6Z","#fff")+p("M14-28 20-48 29-46 24-22Z","#9a6238")+o(28,-50,9,7,"#9a6238")+o(33,-47,6,4.500,"#c08a58")+c(38,-49,3,"#ff3b3b")+c(38,-49,7,"#ff3b3b",'class="brilho g0"')+c(28,-52,1.500,"#1e1410")+p("M20-53q-8-2-9-7 8 0 11 4Z","#9a6238")+l("M23-56C20-64 14-64 12-70M19-63l-7 1M27-57C27-65 32-66 33-73M29-65l7-1","#6b4027",2.200)+p("M16-36q6 5 12 1l-1 6q-6 3-12-1Z","#d3222f")+c(22,-29,2.200,"#ffd76a")],
meia:[26,38,p("M-7-36H8V-15L14-8C16-2 11 0 7 0H-2C-8 0-8-6-6-12Z","#d3222f")+p("M14-8C16-2 11 0 7 0L4-7Z","#fff")+r(-9,-38,19,8,"#fff",3)+est(0,-19,.45,"#ffd76a")],
gingerbread:[34,44,p("M0-42a9 9 0 0 1 7 15c8-2 11 6 3 8L8-16 13-3C10 3 4 1 0-7-4 1-10 3-13-3L-8-16l-2-3c-8-2-5-10 3-8A9 9 0 0 1 0-42Z","#b8743a")+l("M-11-23l5 1M11-23l-5 1M-10-4l5-2M10-4l-5-2","#fff",1.600)+c(-3,-35,1.200,"#fff")+c(3,-35,1.200,"#fff")+l("M-3-31q3 2.500 6 0","#fff",1.200)+c(0,-22,1.600,"#ff5548")+c(0,-16,1.600,"#4fd07a")],
/* ano novo */
tacas:[54,60,[-1,1].map(s=>g(`transform="rotate(${s*13} ${s*12} 0) translate(${s*12} 0)"`,o(0,-1,8,2,"#dfe8ff"),r(-1,-20,2,20,"#dfe8ff"),p("M-8-52H8C9-36 6-22 0-20-6-22-9-36-8-52Z","#fff4"),p("M-7.700-44H7.700C7-32 5-24 0-22-5-24-7-32-7.700-44Z","#ffd76a"),cl("bolhinhas",c(-2,-28,1,"#fff"),c(2,-34,1.200,"#fff"),c(-1,-40,1,"#fff")),r(-5,-50,2,20,"#fff8",1))).join("")+cl("brilho g0",est(0,-54,.9,"#fff3cf"))],
garrafa:[40,84,p("M-10 0V-36C-10-44-5-46-5-54V-64H5V-54C5-46 10-44 10-36V0Z","#1f5a3a")+r(-5.500,-66,11,14,"#e8bf5a",1.500)+r(-10,-28,20,16,"#fff3cf")+est(0,-20,.5,"#e8bf5a")+r(-7,-36,3,34,"#fff3",1.500)+cl("flutua",c(4,-78,3,"#c08a58"),l("M-4-70l-6-8M0-70v-8M5-70l9-5","#fff3cf",2))],
relogio:[70,78,o(0,0,26,4,"#0003")+p("M-20 0l4-8h32l4 8Z","#b8912f")+c(0,-38,32,"#e8bf5a")+c(0,-38,27,"#fdf8e8")+seq(12,i=>l("M0-62v4","#23306e",i%3?1.300:2.600,`transform="rotate(${i*30} 0 -38)"`))+l("M0-38V-58","#23306e",2.600,'transform="rotate(-6 0 -38)"')+l("M0-38V-53","#23306e",3.400,'transform="rotate(-1 0 -38)"')+l("M0-32V-60","#e8453c",1,'class="ponteiro"')+c(0,-38,2.600,"#23306e")+p("M-6-70h12v-4a6 6 0 0 0-12 0Z","#b8912f")],
foguete:[26,70,l("M0 0V-40","#c08a58",2)+r(-6,-58,12,28,"#e8453c",2)+l("M-6-50 6-56M-6-42 6-48M-6-34 6-40","#fff3cf",2.600)+p("M-9-57 0-72 9-57Z","#23306e")+est(0,-63,.35,"#ffd977")+cl("chama",p("M-3-30 0-14 3-30Z","#ffb340"))],
baloesano:[120,86,""],
globo:[44,70,l("M0-70v14","#c9d4ff",1.500)+c(0,-34,21,"#8fa2e8")+seq(5,j=>seq(6,i=>{const y=-50+j*8,w=Math.sqrt(Math.max(0,441-(y+34)**2));return r(-w+i*w/3+.6,y,w/3-1.200,6.800,["#c9d4ff","#fff","#ffd977","#aab8f5","#e4b9ff"][(i*3+j*2)%5],1,(i+j)%4?"":'class="lampada g1"')}))],
/* carnaval */
mascara:[78,62,seq(5,i=>gi(-44+i*22,0,-24,o(0,-46,5,17,["#35d6c2","#ff5fa8","#ffe066","#8f6bff","#ff9640"][i]),l("M0-32v-26","#fff6",1)))+p("M-34-34C-20-42-8-36 0-32 8-36 20-42 34-34 36-18 24-6 12-10 6-12 3-18 0-18S-6-12-12-10C-24-6-36-18-34-34Z","#8f2bd0")+p("M-34-34C-20-42-8-36 0-32V-18C-3-18-6-12-12-10-24-6-36-18-34-34Z","#b34bf0")+p("M-26-27q8-6 16 2-8 7-16-2ZM26-27q-8-6-16 2 8 7 16-2Z","#1b0730")+l("M-34-34C-20-42-8-36 0-32 8-36 20-42 34-34","#ffe066",2.500)+c(0,-31,4.500,"#ffe066")+c(0,-31,2.300,"#ff5fa8")+seq(6,i=>c(-28+i*11.200,-13-Math.abs(2.500-i)*.5,1.400,"#ffe066"))],
pandeiro:[52,54,c(0,-26,25,"#c8743a")+c(0,-26,20,"#fff3df")+c(0,-26,20,"none",'stroke="#e2c79a" stroke-width="2"')+seq(6,i=>g(`transform="rotate(${i*60} 0 -26)"`,r(-4,-51,8,4.500,"#ffe066",2)))+cora(0,-36,.9,"#ff5fa8")],
surdo:[50,56,o(0,-2,22,5,"#0004")+r(-22,-46,44,42,"#1f9e8f")+o(0,-4,22,5.500,"#1f9e8f")+l("M-22-40-11-8 0-40 11-8 22-40","#ffe066",2)+r(-23,-47,46,5,"#dfe6ee",2)+p("M-22-9a22 5.500 0 0 0 44 0v4a22 5.500 0 0 1-44 0Z","#dfe6ee")+o(0,-46,23,6,"#fff7ea")+l("M8-50 26-64","#c8743a",3)+c(6,-49,4.500,"#ff5fa8")],
sombrinha:[74,78,l("M0-6V-52","#fff",2.600)+l("M0-6q0 6-6 5","#fff",2.600)+["#e8453c","#f7d23e","#3b7be0","#3fae5a"].map((f,i)=>p(`M0-74C${-34+i*17}-72 ${-36+i*18}-54 ${-36+i*18}-44q9-6 18 0C${-18+i*18}-58 ${-16+i*17+4}-70 0-74Z`,f)).join("")+c(0,-75,2.600,"#fff")],
serpentina:[30,44,l("M-10 0C12-4 12-14-6-15S-14-26 6-27 14-40-4-42","#ff5fa8",3.500)+l("M8 0C-10-8 8-14 12-20S-4-32 10-38","#ffe066",3)],
trio:[104,66,r(-46,-32,92,24,"#8f2bd0",4)+r(-46,-20,92,5,"#ffe066")+r(-34,-52,62,20,"#ff5fa8",2)+seq(5,i=>c(-26+i*12,-42,4.500,i%2?"#ffe066":"#35d6c2")+c(-26+i*12,-42,2,"#240a3c"))+p("M30-32V-46H40l6 10v6Z","#6b1ba8")+p("M33-43h6l4 8H33Z","#bff3ff")+[-28,30].map(x=>c(x,-7,8,"#1a1024")+c(x,-7,3.500,"#dfe6ee")).join("")+bandeirola(-36,-62,30,-62,["#35d6c2","#ffe066","#ff9640"],6)+l("M-36-62v10M30-62v10","#fff",1.600)],
/* pascoa */
coelhinho:[52,74,o(0,0,22,4,"#0003")+o(0,-16,18,17,"#fff")+o(0,-13,11,12,"#ffe6ef")+gi(-9,-7,-50,o(-7,-60,5,16,"#fff"),o(-7,-59,2.400,12,"#ffb3cf"))+gi(12,7,-50,o(7,-60,5,16,"#fff"),o(7,-59,2.400,12,"#ffb3cf"))+c(0,-38,14.500,"#fff")+c(-5,-40,2,"#2b1b33")+c(5,-40,2,"#2b1b33")+c(-4.400,-40.700,.7,"#fff")+c(5.600,-40.700,.7,"#fff")+o(-9,-35,3,2,"#ffc2d9")+o(9,-35,3,2,"#ffc2d9")+p("M-2-36h4l-2 2.500Z","#ff7fae")+l("M0-33.500q-3 3-5 1M0-33.500q3 3 5 1","#2b1b33",1.100)+o(-10,-2,8,4,"#fff")+o(10,-2,8,4,"#fff")+o(-10,-2,3,2,"#ffb3cf")+o(10,-2,3,2,"#ffb3cf")+em(0,-14,.75,"")+p("M-6-22C-6-29 6-29 6-22 7-14-7-14-6-22Z","#8fb0ff")+l("M-6-21l3 2 3-2 3 2 3-2","#fff",1.300)],
cesta:[66,56,l("M-24-22C-24-60 24-60 24-22","#a8743c",4)+[[-14,-26,"#ff8ab5"],[0,-30,"#ffd84f"],[14,-26,"#7fd8a8"],[-6,-22,"#8fb0ff"],[8,-21,"#d79bff"]].map(([x,y,f],i)=>o(x,y,8,10.500,f)+(i%2?c(x-3,y-3,1.500,"#fff")+c(x+3,y-1,1.500,"#fff")+c(x,y-6,1.300,"#fff"):l(`M${x-7} ${y-2}l3.500 2.500 3.500-2.500 3.500 2.500 3.500-2.500`,"#fff",1.500))).join("")+p("M-30-20H30L22 0H-22Z","#c98f4f")+seq(3,i=>l(`M${-28+i*2.500} ${-15+i*5}H${28-i*2.500}`,"#a8743c",1.500))+seq(7,i=>l(`M${-24+i*8}-20L${-18+i*6} 0`,"#a8743c",1.300))+r(-32,-23,64,5,"#e0ab6a",2.500)+em(0,-20,.9,p("M0 0C-6-9-15-7-13 0-15 7-6 9 0 0ZM0 0C6-9 15-7 13 0 15 7 6 9 0 0Z","#ff8ab5"),c(0,0,3,"#ff6a9f"))],
ovo:[30,42,o(0,-1,12,3,"#0003")+p("M0-40C10-40 15-24 15-16A15 15 0 0 1-15-16C-15-24-10-40 0-40Z","#c99bff")+p("M-14.500-20 -7-15 0-20 7-15 14.500-20 15-14-0-9.500-15-14Z","#ffe89a")+l("M-11-28l5.500 3 5.500-3 5.500 3 5.500-3","#fff",2)+seq(4,i=>c(-8+i*5.300,-5.500,1.500,"#fff"))+o(-6,-31,2,4,"#fff8")],
ovos:[70,40,em(-20,0,.8,p("M0-40C10-40 15-24 15-16A15 15 0 0 1-15-16C-15-24-10-40 0-40Z","#ff9ac0"),l("M-14-22q7 6 14 0t14 0M-15-13q7.500 6 15 0t15 0","#fff",2.500))+em(20,0,.78,p("M0-40C10-40 15-24 15-16A15 15 0 0 1-15-16C-15-24-10-40 0-40Z","#7fd8a8"),seq(6,i=>c(-8+i%3*8,-26+(i/3|0)*12,2.300,"#fff")))+em(0,2,.95,p("M0-40C10-40 15-24 15-16A15 15 0 0 1-15-16C-15-24-10-40 0-40Z","#8fb0ff"),p("M-14.500-20l7 5 7.500-5 7 5 7.500-5v6L7-9.500 0-14-7-9.500-15-14Z","#fff"),o(-6,-31,2,4,"#fff8"))],
tulipas:[56,46,tulipa(-16,26,"#ff8ab5")+tulipa(0,34,"#ffd84f")+tulipa(16,24,"#c99bff")],
cenoura:[22,42,p("M-6-26Q0-32 6-26 6-10 0 0-6-10-6-26Z","#ff8a2c")+l("M-5-20h4M2-14h3M-3-9h3","#d96a14",1.300)+l("M0-28-7-38M0-28V-42M0-28 7-38","#4fa05e",3)],
/* maes, namorados */
vaso:[60,82,[[-14,-58,"#ff9ebb",1.600],[13,-60,"#fff",1.500],[0,-70,"#ffc37a",1.600],[-22,-44,"#ffd0dc",1.200],[22,-46,"#ff7fa6",1.300]].map(([x,y,f,s])=>l(`M0-24Q${x*.4} ${y*.6} ${x} ${y}`,"#3f8a4e",2)+flor(x,y,s,f)).join("")+p("M-3-26C-20-30-24-40-22-46-10-42-4-34-3-26ZM3-26C18-28 24-36 24-42 12-42 5-34 3-26Z","#4fa05e")+p("M-14-26H14L18-10C18 0 10 0 8 0H-8C-10 0-18 0-18-10Z","#7fb7e8")+p("M-14-26H-6L-9 0C-12 0-18 0-18-10Z","#fff4")+r(-16,-29,32,5,"#a5d0f5",2.500)+cora(0,-20,.6,"#fff")],
buque:[56,68,[[0,-52,"#ff5b78"],[-13,-46,"#ff9ebb"],[13,-46,"#fff"],[-7,-37,"#ffc37a"],[8,-36,"#ff7fa6"]].map(([x,y,f])=>flor(x,y,1.500,f)).join("")+p("M-22-38C-10-28 10-28 22-38L6-4H-6Z","#fff5ea")+p("M-22-38C-14-31-8-30-2-30L-3-4H-6Z","#f3d9c4")+em(0,-13,.9,p("M0 0C-6-9-15-7-13 0-15 7-6 9 0 0ZM0 0C6-9 15-7 13 0 15 7 6 9 0 0ZM0 0-7 13M0 0 7 13","#ff5b78",'stroke="#ff5b78" stroke-width="2"'),c(0,0,3,"#d93a58"))],
borboleta:[36,30,cl("asas",p("M0-14C-8-32-22-28-16-16-24-8-10 2 0-10ZM0-14C8-32 22-28 16-16 24-8 10 2 0-10Z","#ff9ebb"),c(-11,-20,2.500,"#fff9"),c(11,-20,2.500,"#fff9"),c(-10,-9,2,"#ffc37a"),c(10,-9,2,"#ffc37a"))+l("M0-20V-6M0-20-4-26M0-20 4-26","#5a2438",2)],
xicara:[52,46,fumaca(-2,-36)+o(0,-1,22,3.500,"#ffd0dc")+l("M14-22c12-2 12 12-1 12","#fff",4)+p("M-17-28H17C17-10 9-3 0-3S-17-10-17-28Z","#fff")+o(0,-28,17,4,"#7a4426")+cora(-1,-21,.65,"#ff5b78")],
urso:[56,68,o(0,0,22,4,"#0003")+c(-12,-54,7,"#a8703e")+c(12,-54,7,"#a8703e")+c(-12,-54,3.500,"#e8bf94")+c(12,-54,3.500,"#e8bf94")+o(0,-18,19,18,"#a8703e")+o(0,-15,11,11,"#e8bf94")+c(0,-43,16,"#b87d48")+o(0,-37,8,6,"#f0d0aa")+o(0,-40,2.800,2,"#3a2014")+l("M0-38v2.500M-3-34q3 2.500 6 0","#3a2014",1.200)+c(-6,-45,1.900,"#3a2014")+c(6,-45,1.900,"#3a2014")+o(-15,-4,8,6,"#b87d48")+o(15,-4,8,6,"#b87d48")+cora(0,-28,1.300,"#e8345a")+gi(35,-15,-22,o(-15,-21,5,9,"#b87d48"))+gi(-35,15,-22,o(15,-21,5,9,"#b87d48"))],
carta:[52,38,r(-24,-34,48,34,"#fff5ea",3)+p("M-24-3-4-19 4-19 24-3V0H-24Z","#f3d9c4")+p("M-24-31 0-12 24-31V-34H-24Z","#ffe6ea")+l("M-23-32 0-12 23-32","#f0b8c2",1.300)+cora(0,-24,1,"#e8345a")],
coracoes:[84,92,l("M-20-52Q-6-20 0 0M20-56Q8-22 0 0M0-70V0","#fff8",1.200)+cl("flutua",cora(-22,-76,1.500,"#ff5b78"))+cl("flutua f2",cora(21,-80,1.500,"#ffb8c6"))+cl("flutua f3",cora(0,-90,1.700,"#e8345a"))],
rosa:[26,56,l("M0 0C-2-16 2-26 0-38","#2f7a42",2.600)+p("M0-16c8 0 13-5 13-12-8 0-12 5-13 12ZM-1-9c-7 0-12-4-12-10 7 0 11 4 12 10Z","#3f9a55")+c(0,-44,10,"#d3203f")+p("M-10-44C-8-56 8-56 10-44 6-50-4-50-10-44Z","#f0506c")+p("M-6-43a6 6 0 1 1 6 6 4 4 0 1 1 3-6","none",'stroke="#8c0f28" stroke-width="1.800" stroke-linecap="round"')],
/* junina */
fogueira:[76,74,cl("brilho g0",c(0,-24,42,"#ff8a2c"))+em(0,-8,1.350,chama())+[[-12],[12],[0]].map(([a],i)=>gi(a,0,-5,r(-30,-9,60,9,i%2?"#7a4526":"#8f5530",4.500),o(-29,-4.500,3,4.500,"#d9a873"),o(29,-4.500,3,4.500,"#d9a873"))).join("")],
barraca:[92,84,r(-36,-50,4,50,"#8f5530")+r(32,-50,4,50,"#8f5530")+r(-38,-26,76,26,"#a8623a",2)+seq(6,i=>r(-38+i*13,-26,1.500,26,"#7a4526"))+r(-41,-30,82,6,"#c98f4f",2)+seq(7,i=>p(`M${-44+i*12.570}-54h12.570v8a6.280 6.280 0 0 1-12.570 0Z`,i%2?"#fff":"#e8453c"))+p("M-44-54-34-74H34L44-54Z","#c8302c")+seq(3,i=>p(`M${-26+i*21}-74h10l${-1+i*1} 20h-12Z`,"#fff",'opacity=".9"'))+bandeirola(-32,-42,32,-42,["#ffc93d","#3f9be0","#46b56a","#f58ac0"],7)+[[-24,"#ffc861"],[-10,"#e8842c"],[6,"#fff3df"],[20,"#ffc861"]].map(([x,f])=>r(x-5,-34,10,5,"#8f5530",1)+o(x,-34.500,5.500,3.500,f)).join("")],
milho:[26,52,p("M0-50C9-46 9-16 0-6-9-16-9-46 0-50Z","#ffd34d")+seq(7,j=>seq(3,i=>r(-5.500+i*4,-44+j*5,3,4,"#f2b21c",1.200)))+p("M0 0C-16-10-15-28-9-36-9-20-4-12 0-8ZM0 0C16-10 15-28 9-36 9-20 4-12 0-8Z","#4fa05e")+l("M-2-50q-3-3-1-6M2-50q3-2 2-6","#c98f4f",1.300)],
balaojunino:[46,70,cl("flutua",p("M0-68C24-66 20-36 8-22H-8C-20-36-24-66 0-68Z","#e8453c"),p("M0-68C9-60 9-36 4-22H-4C-9-36-9-60 0-68Z","#ffc93d"),p("M-18-44Q0-36 18-44L16-38Q0-30-16-38Z","#3f9be0"),est(0,-52,.55,"#fff"),r(-7,-22,14,3,"#7a4526"),p("M-3-19h6l-3 7Z","#ffb340"),c(0,-16,9,"#ffb340",'class="brilho g1"'))],
caipira:[50,82,o(0,0,18,3.500,"#0003")+r(-9,-20,7,20,"#2f5fa8",2)+r(2,-20,7,20,"#2f5fa8",2)+r(-12,-3,11,4,"#5a3420",2)+r(1,-3,11,4,"#5a3420",2)+p("M-13-44H13L11-18H-11Z","#e8453c")+l("M-13-37H13M-12-29H12M-7-44V-18M0-44V-18M7-44V-18","#fff6",1.500)+r(-4,-28,8,8,"#ffc93d",1)+l("M-13-41-22-28M13-41 22-52","#e8453c",6)+c(-22,-27,3.300,"#8a5636")+c(22,-53,3.300,"#8a5636")+c(0,-54,11,"#8a5636")+c(-4,-55,1.500,"#1e1410")+c(4,-55,1.500,"#1e1410")+l("M-5-50q5 5 10 0","#fff",1.800)+l("M-6-48.500l-1 2M6-48.500l1 2","#1e1410",1)+o(0,-62,19,4,"#d9a441")+p("M-10-62C-10-78 10-78 10-62Z","#edc268")+r(-10,-66,20,4,"#c8302c")+p("M-5-44h10l-5 7Z","#ffc93d")],
/* orgulho */
arcoiris:[128,78,["#e8453c","#f58a2c","#f7d23e","#3fae5a","#3b7be0","#9250c8"].map((f,i)=>l(`M${-52+i*5}-8A${52-i*5} ${52-i*5} 0 0 1 ${52-i*5}-8`,f,5.300,'style="stroke-linecap:butt"')).join("")+nuvem(-42,-8,.9)+nuvem(42,-8,.9)],
bandeira:[62,86,o(-20,0,9,2.500,"#0003")+l("M-20 0V-82","#dfe6ee",3)+c(-20,-83,3,"#ffd977")+cl("tremula",["#e8453c","#f58a2c","#f7d23e","#3fae5a","#3b7be0","#9250c8"].map((f,i)=>p(`M-18 ${-79+i*6}q12-6 24 0t24 0v6.300q-12 6-24 0t-24 0Z`,f)).join(""))],
coracaoarco:[56,54,g('transform="translate(0 -46) scale(2.400)"',["#e8453c","#f58a2c","#f7d23e","#3fae5a","#3b7be0","#9250c8"].map((f,i)=>g('style="clip-path:inset('+(i*16.600)+'% 0 '+(83.300-i*16.600)+'% 0)"',p(CORA,f))).join(""),p("M-8 4.500A3 3 0 0 1-4.500 2","none",'stroke="#fff" stroke-width="1.200" stroke-linecap="round" opacity=".7"'))],
unicornio:[66,74,o(0,0,24,4,"#0003")+r(-14,-20,6,20,"#fff",2)+r(-5,-18,6,18,"#e9ecff",2)+r(7,-18,6,18,"#e9ecff",2)+r(14,-20,6,20,"#fff",2)+["#e8453c","#f7d23e","#3fae5a","#3b7be0"].map((f,i)=>l(`M-16-28C-30-${30-i*4}-24-${10-i*2}-32-${8-i*3}`,f,3)).join("")+o(2,-25,20,11,"#fff")+p("M10-28 15-52 26-48 22-22Z","#fff")+o(24,-50,11,8,"#fff")+o(31,-46,5.500,5,"#ffd0dc")+p("M21-57 26-74 28-57Z","#ffd34d")+l("M22.500-62l4-1M23.500-67l3-1","#d99a1c",1)+c(26,-52,1.700,"#2b1b44")+["#e8453c","#f58a2c","#3fae5a","#9250c8"].map((f,i)=>c(15-i*1.500,-57+i*8,5,f)).join("")+p("M16-57l-2-8 7 4Z","#fff")],
/* pais */
churrasqueira:[66,72,fumaca(6,-54)+l("M-12-26-20 0M12-26 20 0M0-22V-4","#5a6470",3)+c(18,-3,4,"#2a3038")+p("M-26-40H26C26-22 14-18 0-18S-26-22-26-40Z","#c8402c")+p("M-26-40h12C-14-26-8-19-2-18-14-18-26-24-26-40Z","#fff3")+r(-28,-43,56,4,"#2a3038",2)+[[-14,"#8f3a22"],[2,"#a84a2c"],[16,"#8f3a22"]].map(([x,f])=>o(x,-46,7,4,f)+l(`M${x-3}-47l5 2M${x-1}-49l5 2`,"#5a2010",1)).join("")+cl("chama",p("M-8-40l3-6 3 6ZM8-40l3-6 3 6Z","#ffa42c"))],
trofeu:[48,60,r(-14,-8,28,8,"#3a2a1c",2)+r(-9,-2,18,-0,"#ffd34d")+p("M-3-26h6v12h6v6H-9v-6h6Z","#d99a1c")+l("M-15-50c-14 0-10 18 4 18M15-50c14 0 10 18-4 18","#e8bf5a",3.500)+p("M-16-56H16C16-36 10-24 0-24S-16-36-16-56Z","#ffd34d")+p("M-16-56h9C-7-40-5-30-1-24-10-24-16-36-16-56Z","#fff5")+est(1,-42,.8,"#fff")],
camisa:[52,56,p("M-10-54 0-46 10-54 24-46 18-32 14-34V0H-14V-34L-18-32-24-46Z","#dfeaf7")+p("M-10-54 0-46-6-38ZM10-54 0-46 6-38Z","#fff")+p("M-3-46H3L2-40 6-14 0-6-6-14-2-40Z","#1d558c")+l("M-4-26 4-31M-5-19 5-25","#8cc4ff",2)],
ferramentas:[58,40,r(-26,-22,52,22,"#c8402c",3)+r(-26,-22,52,7,"#e8604a",3)+l("M-10-22v-6h20v6","#5a6470",3)+r(-4,-16,8,5,"#ffd34d",1)+l("M-18-24-14-38M18-24 20-36","#c98f4f",3)+r(-22,-40,14,5,"#8a949e",1.500)+c(20,-37,3.500,"none",'stroke="#8a949e" stroke-width="3"')],
bola:[40,40,o(0,0,15,3,"#0003")+c(0,-18,18,"#fff")+p("M0-26 7-21 4-12H-4L-7-21Z","#1e2430")+p("M-4-36h8l-4 5ZM17-22l-6 3 3 6ZM-17-22l6 3-3 6ZM-10-3l2-6 6 4ZM10-3 8-9 2-5Z","#1e2430")+l("M0-26V-31M7-21l5-2M4-12l4 4M-4-12l-4 4M-7-21l-5-2","#1e2430",1.300)],
/* 7 de setembro */
brasil:[70,86,o(-24,0,9,2.500,"#0003")+l("M-24 0V-82","#dfe6ee",3)+c(-24,-83,3,"#ffd977")+cl("tremula",p("M-22-80q14-6 28 0t28 0v38q-14 6-28 0t-28 0Z","#1f9e4a"),p("M6-75 28-61 6-47-16-61Z","#ffd92e"),c(6,-61,8.500,"#23489e"),l("M-1.500-63q8-2 14.500 5","#fff",1.800))],
arara:[44,78,l("M-20-10H20","#7a4526",5)+p("M-4-14 4-14 8 14-2 18Z","#2b62c9")+p("M4-14 8-14 13 10 7 14Z","#e8453c")+p("M-12-44C-14-62 12-64 13-44 14-28 8-12 0-12S-11-26-12-44Z","#2b7be0")+p("M-6-40C-8-24-2-14 1-12 8-14 12-26 12-38 8-46-4-48-6-40Z","#ffd92e")+p("M12-46c4 12 1 26-6 33C6-24 4-36 12-46Z","#1b4fa0")+c(-1,-52,11.500,"#2b7be0")+o(-5,-52,6,6.500,"#fff")+c(-5,-53,1.900,"#1e2430")+p("M-10-56C-20-55-19-44-13-42-14-46-10-48-8-48Z","#2a3038")+l("M-4-12v4M3-12v4","#5a6470",2.500)],
ipe:[92,98,o(0,0,20,3.500,"#0003")+l("M0 0C-3-22 3-30 0-50M0-34-20-54M0-40 22-58","#6b4027",7)+galhada(-22,-62,1,"#ffe98a","#f2c21c")+galhada(22,-64,1,"#ffe98a","#eab512")+galhada(0,-78,1.150,"#fff0a0","#ffd92e")+seq(12,i=>c(-34+i*29%70,-86+i*17%37,2.100,"#fff3b0"))+seq(5,i=>c(-24+i*12,-1-i%2*2,2,"#ffd92e"))],
pipa:[44,72,cl("flutua",p("M0-70 18-48 0-22-18-48Z","#1f9e4a"),p("M0-70 18-48H-18Z","#ffd92e"),l("M0-70V-22M-18-48H18","#fff9",1.300),l("M0-22q8 6 0 11t0 11","#fff",1.300),p("M4-15l6-2-1 5ZM-4-6l-6-2 1 5Z","#3b7be0"))],
/* criancas */
castelinho:[76,64,r(-30,-30,60,30,"#ffb340",2)+[[-30,"#ff5f57"],[14,"#4aa3ff"]].map(([x,f])=>r(x,-44,16,44,"#ffc861",1)+p(`M${x-3}-44h22L${x+8}-64Z`,f)+r(x+5,-36,6,9,"#7a4526",3)).join("")+seq(3,i=>r(-12+i*9,-36,6,7,"#ffb340"))+p("M-7 0V-12a7 7 0 0 1 14 0V0Z","#7a4526")+l("M0-36v-16","#fff",1.500)+p("M0-52h11l-3 3.500 3 3.500H0Z","#46c46f")],
piao:[30,42,l("M0-34v-7","#c98f4f",3.500)+p("M-14-30C-14-38 14-38 14-30 14-16 4-8 0 0-4-8-14-16-14-30Z","#4aa3ff")+p("M-13.500-26Q0-20 13.500-26L12-20Q0-14-12-20Z","#ffd43d")+p("M-9-15Q0-10 9-15L5-9Q0-6-5-9Z","#ff5f57")+o(-6,-31,3,2,"#fff8")],
blocos:[56,50,[[-13,0,"#ff5f57","A"],[13,0,"#46c46f","B"],[0,-24,"#4aa3ff","C"]].map(([x,y,f,t])=>r(x-12,y-24,24,24,f,3)+r(x-9,y-21,18,18,"#fff3",2)+`<text x="${x}" y="${y-6.500}" text-anchor="middle" font-size="16" font-weight="700" font-family="Arial,sans-serif" fill="#fff">${t}</text>`).join("")],
baloes:[74,92,l("M-20-48Q-4-20 0 0M20-50Q6-20 0 0M0-62V0","#fff8",1)+cl("flutua",o(-20,-62,13,16,"#ff5f57"),o(-25,-68,2.800,5,"#fff8"))+cl("flutua f2",o(20,-64,13,16,"#46c46f"),o(15,-70,2.800,5,"#fff8"))+cl("flutua f3",o(0,-74,13,16,"#ffd43d"),o(-5,-80,2.800,5,"#fff8"))],
trem:[96,48,r(-44,-26,26,18,"#46c46f",2)+c(-37,-28,4,"#ffd43d")+c(-27,-29,5,"#ff5f57")+r(-15,-24,24,16,"#ffd43d",2)+c(-8,-26,5,"#4aa3ff")+c(2,-27,4,"#c77dff")+r(12,-22,30,14,"#ff5f57",3)+r(12,-38,14,18,"#4aa3ff",2)+r(15,-34,8,8,"#dff3ff",1.500)+r(10,-41,18,4,"#1f74b8",2)+r(33,-32,6,11,"#2a3038",1)+fumaca(36,-38)+l("M-18-12h4M9-12h4","#2a3038",2.500)+seq(6,i=>c(-38+i*15,-5,5.500,"#2a3038")+c(-38+i*15,-5,2,"#fff"))],
/* bruxas */
abobora:[62,58,o(0,0,26,4,"#0004")+cl("brilho g0",c(0,-22,32,"#ffb340"))+o(-15,-22,13,20,"#d9660f")+o(15,-22,13,20,"#d9660f")+o(-7,-22,12,21.500,"#ee7d1c")+o(7,-22,12,21.500,"#ee7d1c")+o(0,-22,8,22,"#ff9636")+p("M-3-42C-4-50 2-54 7-54L8-50C4-49 4-46 4-42Z","#4f7a34")+l("M4-45q10-4 14 3t8 0","#5f9040",1.800)+p("M-15-26-9-34-4-26ZM4-26 9-34 15-26ZM-3-20 0-24 3-20ZM-17-17l5 3 4-3 4 4 4-4 4 4 4-4 4 3 5-3C15-5 7-3 0-3S-15-5-17-17Z","#ffe98a",'class="lampada g0"')],
fantasma:[44,64,cl("flutua",p("M-18-6V-40C-18-66 18-66 18-40V-6l-6-5-6 5-6-5-6 5-6-5Z","#f4f0ff"),p("M-18-6V-40C-18-52-10-59-2-59-12-50-10-30-12-11Z","#cfc4ee"),o(-5,-42,3,4.500,"#24132f"),o(7,-42,3,4.500,"#24132f"),o(1,-31,3.500,5,"#24132f"),o(-10,-34,3,1.800,"#ffb8d8"),o(12,-34,3,1.800,"#ffb8d8"))],
caldeirao:[66,68,em(0,-2,.55,chama())+cl("brilho g1",o(0,-42,30,12,"#7dff6a"))+p("M-25-42C-32-20-20-6 0-6S32-20 25-42Z","#2a2333")+p("M-25-42C-31-22-22-10-10-7-18-16-18-30-16-42Z","#4d4260")+o(0,-42,27,6.500,"#3a3048")+o(0,-42.500,22,4.500,"#6fe05a")+cl("bolhinhas",c(-8,-47,4,"#8ff57a"),c(5,-50,5.500,"#8ff57a"),c(12,-46,3,"#b6ffa5"),c(-2,-59,2.500,"#b6ffa5"))+l("M-18-8l-4 7M18-8l4 7","#2a2333",4)],
gato:[56,58,l("M18-6C34-10 24-30 30-38","#0f0a16",5)+o(2,-13,17,14,"#17101f")+c(-4,-34,13,"#17101f")+p("M-16-38-15-54-6-45ZM8-38 7-54-2-45Z","#17101f")+p("M-14-42-13.500-49-9-45ZM6-42 5.500-49 1-45Z","#7a4c8c")+o(-9,-35,3.600,4,"#ffe066")+o(2,-35,3.600,4,"#ffe066")+o(-9,-35,1,3.400,"#17101f")+o(2,-35,1,3.400,"#17101f")+p("M-5-30h3l-1.500 2Z","#ff8ab5")+l("M-10-29l-8-1M-10-27l-7 2M3-29l8-1M3-27l7 2","#b9aac8",.9)+o(-6,-1,5,3,"#17101f")+o(8,-1,5,3,"#17101f")+p("M-14-24q10 6 20 0v4q-10 6-20 0Z","#f07c1e")+c(-4,-19,2.300,"#ffe066")],
casarao:[92,104,r(-28,-54,56,54,"#2b1838")+r(-36,-70,20,70,"#38214a")+r(12,-40,30,40,"#38214a")+p("M-41-68-26-98-11-68ZM-20-52 6-78 32-52ZM8-38 27-58 46-38Z","#170c20")+[[-30,-60],[-30,-40],[-6,-44],[8,-44],[20,-30],[31,-30]].map(([x,y],i)=>p(`M${x} ${y+11}V${y+4}a4 4 0 0 1 8 0v7Z`,"#ffc24d",`class="lampada g${i%3}"`)+l(`M${x+4} ${y}v11M${x} ${y+6}h8`,"#170c20",1)).join("")+p("M-8 0V-15a8 8 0 0 1 16 0V0Z","#120818")+c(4,-8,1.300,"#ffc24d")+l("M-46 0V-14M-40 0V-14M40 0V-12M46 0V-12M-49-9h12M37-8h12","#170c20",2)],
lapide:[36,44,p("M-15 0V-26a15 15 0 0 1 30 0V0Z","#7a7090")+p("M-15 0V-26A15 15 0 0 1-3-40C-9-34-9-20-9 0Z","#9a90b0")+l("M0-32v14M-5-27H5","#4d4460",2.600)+l("M6-10l-4 4 3 5","#4d4460",1.300)+p("M-20 0q3-9 6 0 3-7 6 0ZM10 0q3-8 6 0 3-6 5 0Z","#4a7a3f")],
arvoreseca:[70,96,l("M0 0C-4-24 4-38 0-58M0-36C-14-44-18-52-26-56M-14-46-18-62M0-44C14-50 16-62 28-66M15-56 26-54M0-58-8-80M0-56 9-82M4-68 14-76","#22122e",5)+em(-20,-62,.4,"")+c(4,-28,3.500,"#ffc24d",'class="lampada g2"')],
/* consciencia */
baoba:[108,104,o(0,0,30,4,"#0003")+p("M-20 0C-12-20-16-40-12-56H12C16-40 12-20 20 0Z","#7a4526")+p("M-20 0C-12-20-16-40-12-56H-5C-8-38-6-18-10 0Z","#9a5f38")+l("M-8-52C-16-66-30-66-38-72M0-54V-80M8-52C16-66 30-66 38-74M-22-65-28-80M22-66 26-82","#7a4526",6)+[[-40,-78,.75],[-24,-88,.8],[0,-92,.95],[25,-89,.8],[41,-79,.75]].map(([x,y,s],i)=>galhada(x,y,s,"#6fbf6a",i%2?"#2f8f52":"#3aa05e")).join("")],
atabaque:[36,70,p("M-15-62H15C18-40 12-24 9 0H-9C-12-24-18-40-15-62Z","#a8562c")+p("M-15-62h7C-9-40-8-22-6 0h-3C-12-24-18-40-15-62Z","#fff2")+["#e0a521","#1a0f0a","#2f8f52"].map((f,i)=>p(`M${-15.500+i*.9} ${-46+i*6}l5 5 5-5 5 5 5-5 5 5 5-5v4l-5 5-5-5-5 5-5-5-5 5-5-5Z`,f,`transform="scale(${.98-i*.06} 1)"`)).join("")+l("M-15-60-11-50-7-60-3-50 1-60 5-50 9-60 13-50 15-60","#f3e3c0",1.300)+o(0,-62,16,4.500,"#f3e3c0")+o(0,-62,16,4.500,"none",'stroke="#c8402c" stroke-width="2"')],
berimbau:[46,84,l("M-12 0C-30-30-20-66 8-82","#8f5530",3.500)+l("M-12 0 8-82","#f3e3c0",1)+c(-10,-17,10,"#c98f4f")+c(-13,-20,3,"#fff4")+l("M-19-15h18","#7a4526",1.300)+l("M6-30 20-42","#8f5530",2.200)+p("M12-22c6-4 12 0 10 7s-10 6-12 1Z","#e0a521")],
girassol:[42,76,l("M0 0C-3-20 3-34 0-54","#3f8a4e",3)+p("M0-18C12-20 19-28 18-36 8-35 1-28 0-18ZM0-10C-12-12-18-19-17-26-7-26-1-19 0-10Z","#4fa05e")+seq(14,i=>o(0,-70,3.800,8,i%2?"#ffc21c":"#ffd94d",`transform="rotate(${i*25.700} 0 -56)"`))+c(0,-56,8.500,"#5a2f16")+seq(8,i=>c(Math.cos(i*.785)*5,-56+Math.sin(i*.785)*5,1.100,"#a8703e"))],
/* verao */
palmeira:[96,112,o(0,0,20,3.500,"#0003")+p("M-6 0C-4-34 0-60 12-84L18-82C8-58 6-34 7 0Z","#a8743c")+seq(8,i=>l(`M${-5+i*1.900} ${-9-i*9.500}q6 3 ${11-i*.4} 0`,"#7a5228",1.500))+[-172,-140,-98,-52,-14,24].map((a,i)=>g(`transform="translate(15 -84) rotate(${a}) ${Math.abs(a)>90?"scale(1 -1)":""}"`,p("M0 0C14-13 34-10 44 6 32 0 28 4 24 0 20 5 16 1 12 3 8 4 4 3 0 0Z",i%2?"#2f9e5a":"#3fb56c"),l("M0 0C14-8 30-6 42 5","#1f7a44",1.200))).join("")+c(11,-80,4.500,"#7a4526")+c(19,-79,4.500,"#8f5530")],
guardasol:[84,88,l("M0 0 6-70","#fff",3)+["#ff5f57","#fff","#ffd43d","#fff","#1fb0c0"].map((f,i)=>p(`M8-84C${-34+i*18}-80 ${-38+i*17}-58 ${-36+i*17}-46q8-6 17 0C${-19+i*17}-60 ${-14+i*17}-78 8-84Z`,f)).join("")+c(8,-85,3,"#ffd43d")+r(-34,-7,32,5,"#1fb0c0",2.500)+gi(-24,-32,-6,r(-36,-9,16,5,"#1fb0c0",2.500))+r(-34,-3,3,3,"#fff")+r(-6,-3,3,3,"#fff")],
prancha:[26,82,gi(7,0,0,p("M0-80C13-66 13-22 6 0H-6C-13-22-13-66 0-80Z","#ffd43d"),p("M0-80C6-66 6-22 3 0H-3C-6-22-6-66 0-80Z","#fff"),l("M-11-34H11M-11-28H11","#ff5f57",3),flor(0,-56,.8,"#ff8f6b"))],
coco:[40,54,l("M8-24 18-50","#ff5f57",3)+c(0,-17,17,"#3f9a4a")+p("M-13-29C-6-36 6-36 13-29 6-23-6-23-13-29Z","#fff8e4")+o(0,-29,8,2.800,"#dfeedd")+p("M-16-14A17 17 0 0 0-4 0C-12-6-13-20-10-28-15-24-17-19-16-14Z","#fff3")+g('transform="translate(-6 -34) rotate(-15)"',flor(0,0,1,"#ff8ab5"))],
caranguejo:[52,34,l("M-15-10-24-4M-14-6-20 0M15-10 24-4M14-6 20 0","#c8302c",2.500)+l("M-14-15-22-22M14-15 22-22","#e8453c",3)+p("M-22-20c-8-2-7-13 1-13l0 6 5-4c3 7-1 11-6 11ZM22-20c8-2 7-13-1-13l0 6-5-4c-3 7 1 11 6 11Z","#ff5f57")+o(0,-11,17,10,"#ff5f57")+o(0,-14,12,4.500,"#fff3")+l("M-5-19v-6M5-19v-6","#e8453c",2)+c(-5,-26,3,"#fff")+c(5,-26,3,"#fff")+c(-5,-26,1.400,"#1e1410")+c(5,-26,1.400,"#1e1410")+l("M-4-7q4 3 8 0","#7a1a14",1.500)],
sol:[84,84,g('class="roda"',seq(12,i=>p("M-4-26 0-40 4-26Z","#ffc93d",`transform="translate(0 -42) rotate(${i*30})"`)))+c(0,-42,23,"#ffd94d")+c(-6,-48,12,"#fff4")+c(-7,-45,2.300,"#7a4a14")+c(7,-45,2.300,"#7a4a14")+l("M-8-37q8 8 16 0","#7a4a14",2)+o(-13,-39,3.500,2.200,"#ff9e6a")+o(13,-39,3.500,2.200,"#ff9e6a")],
barco:[60,64,cl("balanca",l("M0-14V-60","#a8743c",2.500),p("M3-58C26-44 26-28 24-20H3Z","#fff"),p("M-3-50C-18-38-20-28-20-20H-3Z","#ff8f6b"),p("M-26-14H28C24-2 16 0 10 0H-10C-18 0-24-4-26-14Z","#c8402c"),r(-26,-15,54,3.500,"#fff",1.500))]};
/* numeros dourados do ano que vem */
const ano=()=>{const d=new Date(),y=String(d.getFullYear()+(d.getMonth()>5?1:0));return[...y].map((n,i)=>g(`class="flutua f${i%3+1}"`,l(`M${-42+i*28}-34q4 16 0 34`,"#fff8",1),`<text x="${-42+i*28}" y="-34" text-anchor="middle" font-family="Arial Rounded MT Bold,Arial,sans-serif" font-weight="900" font-size="46" fill="#ffd34d" stroke="#b8861c" stroke-width="1.500">${n}</text><text x="${-43+i*28}" y="-35.500" text-anchor="middle" font-family="Arial Rounded MT Bold,Arial,sans-serif" font-weight="900" font-size="46" fill="#fff" opacity=".28">${n}</text>`)).join("")};
P.baloesano[2]=ano();
/* t: de cada tema. ilustra = desenho grande da tela inicial (o primeiro e o principal); topo = em cima dos blocos; chao = cenario */
const T={
 natal:{ilustra:["arvore","boneco","presentes","rena"],topo:["boneco","presentes","rena","bengala","gingerbread","presente1","casinha","meia"],chao:["casinha","arvore","boneco","arvore","presentes","arvore","rena","casinha","arvore"],terra:["#dfe8f5","#fff"],fundo:"pinhal",astros:"aurora",no:"laco"},
 anonovo:{ilustra:["relogio","baloesano","tacas","garrafa"],topo:["tacas","foguete","baloesano","garrafa","globo","relogio"],chao:["foguete","garrafa","relogio","foguete","tacas","globo","foguete"],terra:["#141a40","#1d2560"],fundo:"predios",astros:"estrelas",no:"estrela"},
 carnaval:{ilustra:["mascara","trio","sombrinha","surdo"],topo:["pandeiro","mascara","surdo","serpentina","sombrinha","trio"],chao:["surdo","trio","pandeiro","sombrinha","mascara","trio","serpentina","surdo"],terra:["#4b1670","#6b219c"],fundo:"morros",astros:"estrelas",no:"roseta"},
 pascoa:{ilustra:["coelhinho","cesta","tulipas","ovos"],topo:["coelhinho","ovos","cesta","cenoura","tulipas","ovo"],chao:["tulipas","coelhinho","ovo","cesta","tulipas","cenoura","ovos","coelhinho","tulipas"],terra:["#3f8a5e","#5bb37a"],fundo:"colinas",astros:"nuvens",no:"laco"},
 maes:{ilustra:["vaso","xicara","buque","borboleta"],topo:["buque","xicara","borboleta","vaso","carta"],chao:["tulipas","vaso","tulipas","buque","tulipas","borboleta","vaso","tulipas"],terra:["#6a3a52","#8a4c68"],fundo:"colinas",astros:"nuvens",no:"flor"},
 namorados:{ilustra:["urso","coracoes","rosa","carta"],topo:["urso","carta","coracoes","rosa","buque"],chao:["rosa","urso","coracoes","rosa","carta","rosa","coracoes","urso","rosa"],terra:["#6e1230","#8e1c40"],fundo:"colinas",astros:"estrelas",no:"laco"},
 junina:{ilustra:["fogueira","barraca","caipira","milho"],topo:["milho","caipira","fogueira","balaojunino","barraca"],chao:["barraca","caipira","milho","fogueira","barraca","balaojunino","milho","caipira","barraca"],terra:["#4a2618","#643624"],fundo:"morros",astros:"estrelas",no:"balao"},
 orgulho:{ilustra:["arcoiris","unicornio","bandeira","coracaoarco"],topo:["unicornio","coracaoarco","arcoiris","bandeira","globo"],chao:["bandeira","unicornio","arcoiris","coracaoarco","bandeira","globo","arcoiris","bandeira"],terra:["#3f2a78","#5539a0"],fundo:"morros",astros:"estrelas",no:"roseta"},
 pais:{ilustra:["churrasqueira","trofeu","camisa","bola"],topo:["trofeu","bola","camisa","ferramentas","churrasqueira"],chao:["bola","churrasqueira","trofeu","ferramentas","camisa","churrasqueira","bola"],terra:["#1f4a3a","#2c6650"],fundo:"colinas",astros:"nuvens",no:"estrela"},
 independencia:{ilustra:["ipe","brasil","arara","pipa"],topo:["arara","brasil","pipa","bola","ipe"],chao:["ipe","brasil","arara","ipe","pipa","brasil","ipe"],terra:["#125c34","#1c7a48"],fundo:"morros",astros:"nuvens",no:"roseta"},
 criancas:{ilustra:["castelinho","baloes","blocos","piao"],topo:["trem","piao","urso","blocos","baloes","bola"],chao:["baloes","trem","urso","castelinho","blocos","pipa","trem","piao","baloes"],terra:["#2f8a5a","#46b076"],fundo:"colinas",astros:"nuvens",no:"roseta"},
 bruxas:{ilustra:["casarao","abobora","gato","fantasma"],topo:["gato","abobora","caldeirao","fantasma","lapide"],chao:["arvoreseca","lapide","abobora","casarao","fantasma","lapide","caldeirao","arvoreseca","abobora","lapide"],terra:["#3d2160","#51307a"],fundo:"morros",astros:"lua",no:"aranha"},
 consciencia:{ilustra:["baoba","atabaque","girassol","berimbau"],topo:["atabaque","girassol","berimbau","baoba"],chao:["girassol","baoba","atabaque","girassol","berimbau","baoba","girassol"],terra:["#5a2c18","#7a3f22"],fundo:"morros",astros:"sol",no:"trama"},
 verao:{ilustra:["palmeira","guardasol","sol","prancha"],topo:["coco","caranguejo","prancha","barco","guardasol"],chao:["palmeira","guardasol","coco","caranguejo","prancha","palmeira","guardasol","caranguejo","palmeira"],terra:["#e3bf80","#f3d9a4"],fundo:"mar",astros:"nuvens",no:"flor"}};
const NO={laco:f=>p("M0 0C-7-11-19-9-17 0-19 9-7 11 0 0ZM0 0C7-11 19-9 17 0 19 9 7 11 0 0Z",f)+p("M-13-4Q-7-3-3 0M13-4Q7-3 3 0","none",'stroke="#0003" stroke-width="1.500"')+p("M-1 0-9 19-4 17-2 21 2 2ZM1 0 9 19 4 17 2 21-2 2Z",f)+c(0,0,4.500,f)+c(-1,-1,2,"#fff5"),estrela:f=>est(0,4,1.500,f)+est(-1,3,.7,"#fff7"),roseta:f=>seq(10,i=>o(0,-8,3.500,6,i%2?f:"#fff",`transform="translate(0 4) rotate(${i*36})"`))+c(0,4,5,f)+c(0,4,2.500,"#fff"),flor:f=>flor(0,4,1.700,f),aranha:()=>l("M0-4V22","#fff7",1)+l("M-3 24l-8-5M-3 26h-9M-3 28l-8 5M3 24l8-5M3 26h9M3 28l8 5","#0b0610",1.700)+c(0,27,5,"#0b0610")+c(-1.700,26,1,"#ff5548")+c(1.700,26,1,"#ff5548"),balao:()=>em(0,40,.6,P.balaojunino[2]),trama:f=>r(-9,-5,18,18,f,2,'transform="rotate(45 0 4)"')+r(-5,-1,10,10,"#1a0f0a",1,'transform="rotate(45 0 4)"')+c(0,4,2.500,"#e0a521")};
/* cada peca leva o nome dela, pra ganhar o movimento do tema. d0 a d2 desencontra o compasso */
const poe=(n,x,y,s,cls="")=>em(x,y,s,cl(cls,`<g class="peca p-${n} d${Math.abs(Math.round(x/37))%3}">${P[n][2]}</g>`));
/* desenho da tela inicial */
function ilustra(t,pequeno){const L=T[t].ilustra;if(pequeno){const[w,h]=P[L[0]],s=108/Math.max(w,h);return[118,116,poe(L[0],59,112,s)]}
 const a=[1,.82,.7,.6,.6],ord=L[4]?[2,0,1,3,4]:[2,0,1,3];let x=4,out="";for(const i of ord){const[w,h]=P[L[i]],s=Math.min(a[i]*136/h,i?1.250:1.300);out+=poe(L[i],x+w*s/2,142,s);x+=w*s*.96+3}return[x+4,146,out]}
const topo=(t,i)=>{const L=T[t].topo,n=L[i%L.length],m=L[(i*2+3)%L.length],[w,h]=P[n],[w2,h2]=P[m],s=46/h,s2=m===n?0:36/h2;return[w*s+(s2?w2*s2+4:0)+4,50,poe(n,w*s/2+2,50,s)+(s2?poe(m,w*s+6+w2*s2/2,50,s2):"")]};
const FUNDO={
 pinhal:()=>seq(26,i=>{const x=i*49-10,s=.7+i*7%5*.16,y=128+i*11%14;return p("M0-60 14-38H8L20-18H11L26 4H-26L-11-18H-20L-8-38H-14Z",i%2?"#0d3f26":"#11502f",`transform="translate(${x} ${y}) scale(${s})"`)+p("M0-60 6-50Q0-46-6-50ZM-14-38-8-38Q-3-33 2-38L-4-44ZM-20-18-11-18Q-4-12 4-18L-8-26Z","#fff",`opacity=".75" transform="translate(${x} ${y}) scale(${s})"`)}),
 predios:()=>seq(30,i=>{const h=50+i*53%84,x=i*41-6;return r(x,150-h,37,h,i%2?"#10163a":"#171e4a")+(i%5===2?l(`M${x+18} ${150-h}v-16`,"#171e4a",2)+c(x+18,134-h,2,"#ff6a5c",'class="lampada g0"'):"")+(i%7===3?p(`M${x} ${150-h}l18.500-14 18.500 14Z`,"#171e4a"):"")+seq(Math.floor(h/13),j=>seq(3,q=>(i*7+j*5+q*3)%5<3?r(x+5+q*10,157-h+j*13,6,7,(i+j+q)%4?"#ffd977":"#c9d4ff",1,(i*3+j+q)%9?'opacity=".75"':`class="lampada g${j%3}"`):""))}),
 morros:t=>p("M0 96C110 40 190 50 270 88 340 20 420 14 500 82 590 48 660 52 740 90 830 22 930 26 1000 84 1080 50 1150 54 1200 80V180H0Z",T[t].terra[0],'opacity=".55"')+p("M0 124C160 76 280 110 420 104S700 74 860 112 1100 90 1200 116V180H0Z",T[t].terra[0],'opacity=".8"'),
 colinas:t=>p("M0 104C180 56 330 120 560 90S980 58 1200 100V180H0Z",T[t].terra[0],'opacity=".6"')+[[120,92],[340,100],[620,86],[850,76],[1080,90]].map(([x,y],i)=>em(x,y+6,.5,l("M0 6V-10","#4a3020",6),galhada(0,-22,1.100,"#fff3",T[t].terra[1]))).join("")+p("M0 128C240 88 480 136 700 120S1060 104 1200 124V180H0Z",T[t].terra[0]),
 mar:()=>r(0,66,1200,90,"#0f7f98")+seq(3,j=>p(`M-60 ${80+j*20}`+"q25-12 50 0t50 0".repeat(13)+"V170H-60Z",["#1391a8","#1aa3b6","#25b7c4"][j],`class="onda o${j}"`))+seq(16,i=>l(`M${i*77+10} ${76+i*13%50}h${12+i*7%16}`,"#fff7",1.600))+em(300,82,.7,P.barco[2])+em(930,80,.5,P.barco[2])};
function chao(t,w){const e=T[t],f=e.fundo;
 const n=Math.max(3,Math.min(e.chao.length,Math.round(w/135))),v=n*133;let x=0,it="",gr="";
 // no celular entram menos pecas, com o mesmo tamanho
 for(let i=0;i<n;i++){const k=e.chao[Math.round(i*(e.chao.length-1)/(n-1))],[,h]=P[k];it+=poe(k,(i+.5)*133+(i*29%22-11),163+i*7%8,Math.min(1.050,96/h))}
 // miudezas na frente, entre uma peca e outra
 if(e.miudo)for(let i=0;i<n;i++){const k=e.miudo[i%e.miudo.length];gr+=poe(k,(i+1)*133-6+(i*17%14),181,Math.min(.62,42/P[k][1]))}
 if(f!=="mar")for(let i=0;i<n*7;i++){const X=i*19.300%v,Y=164+i*5%14;gr+=t==="natal"?o(X,Y+4,9,2,"#cfdcec"):f==="colinas"&&i%3===0?flor(X,Y,.42,["#ffc2d9","#ffe89a","#fff"][i%9/3|0]):l(`M${X} ${Y}q-1-5-3-7M${X} ${Y}q1-6 3-7M${X} ${Y}v-8`,e.terra[1],1.300,'opacity=".9"')}
 return[v,184,g(`transform="scale(${v/1200} 1)"`,`</g><g transform="translate(${-(1200-v)/2} 0)">`,FUNDO[f](t),`</g><g transform="scale(${v/1200} 1)">`,p("M0 146C200 126 380 158 600 144S1010 130 1200 148V184H0Z",e.terra[0]))+it+g(`transform="scale(${v/1200} 1)"`,p("M0 166c260-12 520 8 800-2s300-2 400 0v20H0Z",e.terra[1]))+gr]}
/* ceu: estrelas, lua, nuvens, aurora e sol, na parte de cima */
function astros(t,w,h){return astrosBase(t,w,h)+(CEU[t]?g(w>800?"":`opacity=".62"`,CEU[t](w,h)):"")}
function astrosBase(t,w,h){const k=T[t].astros,es=(n,op=1)=>seq(n,i=>{const x=(i*197.300)%w,y=(i*83.700)%(h*.75);return i%6===0?l(`M${x-4} ${y}h8M${x} ${y-4}v8`,"#fff",1,`class="lampada g${i%3}" opacity="${op}"`):c(x,y,.6+i%3*.5,"#fff",`opacity="${op*(.3+i%4*.18)}"`)});
 if(k==="estrelas")return es(w/13|0);
 if(k==="aurora")return es(w/18|0,.8)+seq(3,i=>p(`M${-w*.1} ${h*(.12+i*.07)}C${w*.2} ${h*(-.02+i*.06)} ${w*.45} ${h*(.26+i*.05)} ${w*.7} ${h*(.08+i*.05)}S${w} ${h*.16} ${w*1.100} ${h*.05}V${h*(.2+i*.06)}C${w*.9} ${h*.3} ${w*.75} ${h*.2} ${w*.5} ${h*(.36+i*.03)}S${w*.1} ${h*.2} ${-w*.1} ${h*(.3+i*.05)}Z`,["#49e08a","#ffd98a","#6ad0ff"][i],'opacity=".055"'));
 if(k==="lua")return es(w/16|0,.8)+em(w>800?w*.48:w*.6,w>800?182:h*.2,w>800?.85:.55,c(0,0,72,"#ffdf9a",'opacity=".08"'),c(0,0,56,"#ffdf9a",'opacity=".12"'),c(0,0,40,"#ffe7b8"),c(-12,-10,8,"#e8c98a"),c(12,8,10,"#e8c98a"),c(10,-18,4.500,"#e8c98a"),c(-14,16,5,"#e8c98a"),p("M12-38A40 40 0 0 1 12 38 46 46 0 0 0 12-38Z","#c99a5a",'opacity=".35"'));
 if(k==="sol")return em(w>800?w*.48:w*.6,w>800?185:h*.2,.8,seq(16,i=>p("M-5-60 0-130 5-60Z","#ffc94d",`opacity=".12" transform="rotate(${i*22.500})"`)),c(0,0,54,"#ffc94d",'opacity=".12"'),c(0,0,38,"#ffc94d",'opacity=".28"'));
 return seq(Math.max(3,w/210|0),i=>g(`opacity="${.09+i%3*.03}"`,nuvem((i*271+90)%w,50+i*67%(h*.42),.9+i%3*.5)))}
/* ---- capricho dos temas: borda dos blocos, varal recheado, fundo, ceu e moldura da foto, tudo proprio de cada data ---- */
const ARC=["#e8453c","#f58a2c","#f7d23e","#3fae5a","#3b7be0","#9250c8"],n1=x=>Math.round(x*10)/10,PENA="M0 0C-5-5-5-15 0-21 5-15 5-5 0 0Z",FOLHA="M0 0C-6-4-6-13 0-19 6-13 6-4 0 0Z";
Object.assign(P,{
/* carnaval */
passista:[74,100,o(0,0,20,3.500,"#0003")+seq(9,i=>gi(-72+i*18,0,-52,p("M0-52C-7-66-6-92 0-100 6-92 7-66 0-52Z",["#35d6c2","#ff5fa8","#ffe066","#ff9640","#8f6bff"][i%5]),l("M0-56v-36","#fff7",1)))+l("M-5-26-9-2M5-26 11-14 7-2","#8a5636",5.500)+l("M-11-1h5M6-1h6","#ffe066",3)+p("M-12-30Q0-20 12-30L9-24Q0-14-9-24Z","#ff5fa8")+seq(6,i=>l(`M${-10+i*4}-25v7`,"#ffe066",1.500))+p("M-8-52H8L6-32H-6Z","#8a5636")+p("M-9-50q4 6 9 1 5 5 9-1l-1 7H-8Z","#ffe066")+l("M-8-50-22-58-30-72M8-50 24-46 32-58","#8a5636",4.500)+c(0,-61,8,"#8a5636")+p("M-8-63C-9-73 9-73 8-63 4-67-4-67-8-63Z","#ffe066")+seq(5,i=>gi(-40+i*20,0,-66,p("M0-68C-3-74-3-82 0-86 3-82 3-74 0-68Z",i%2?"#ff5fa8":"#35d6c2")))+c(-3,-61,1,"#1e1410")+c(3,-61,1,"#1e1410")+l("M-3-57.500q3 3 6 0","#fff",1.500)],
trombone:[60,50,l("M-26-12H14M-26-22H14M-26-12a5 5 0 0 1 0-10","#ffd34d",3.500)+p("M12-26C20-26 24-34 27-40V6C24 0 20-8 12-8Z","#ffd34d")+p("M27-40V6q4-23 0-46Z","#b8861c")+l("M-6-26v18","#b8861c",3)+em(-20,-34,.8,c(0,0,3.500,"#fff"),l("M3.200 0v-13l8 3","#fff",2))],
arlequim:[46,78,p("M-14-34H14L18 0H4L0-16-4 0H-18Z","#8f2bd0")+p("M0-34H14L18 0H4L0-16Z","#ffe066")+seq(4,i=>p(`M${-9+i*6}-30l4 6-4 6-4-6Z`,i%2?"#35d6c2":"#ff5fa8"))+p("M-17-36q8 7 17 0 9 7 17 0l-4-7H-13Z","#fff")+c(0,-52,11,"#ffe3cf")+p("M-11-55C-20-72-24-70-24-62M-11-55-22-62C-20-78-4-74 0-60 4-74 20-78 22-62L11-55Q0-62-11-55Z","#ff5fa8")+p("M0-60C4-74 20-78 22-62L11-55Q5-59 0-59Z","#35d6c2")+c(-22,-62,3,"#ffe066")+c(22,-62,3,"#ffe066")+p("M-10-55q5-3 9 1 5-4 10-1-1 6-5 5-4 0-5-3-1 3-4 3-4 1-5-5Z","#1b0730")+l("M-4-45q4 3 8 0","#c8302c",1.600)],
/* orgulho */
cartaz:[62,84,l("M0 0V-46","#c98f4f",4)+r(-30,-82,60,38,"#fff",4)+seq(6,i=>r(-30,-82+i*2,60,2,ARC[i]))+seq(6,i=>r(-30,-56+i*2,60,2,ARC[i]))+`<text y="-60.500" text-anchor="middle" font-size="8" font-weight="900" font-family="Arial,sans-serif" fill="#5a2a94" textLength="52" lengthAdjust="spacingAndGlyphs">AMOR É AMOR</text>`],
leque:[80,52,g('transform="translate(0 -4)"',seq(12,i=>p("M0 0 -5.800-44Q0-48 5.800-44Z",ARC[i/2|0],`transform="rotate(${-77+i*14})"`)),seq(13,i=>l("M0 0V-43","#fff8",1,`transform="rotate(${-84+i*14})"`)),c(0,0,4,"#ffd977"))],
bandeiratrans:[62,86,o(-20,0,9,2.500,"#0003")+l("M-20 0V-82","#dfe6ee",3)+c(-20,-83,3,"#ffd977")+cl("tremula",["#5bcffa","#f5abb9","#fff","#f5abb9","#5bcffa"].map((f,i)=>p(`M-18 ${-79+i*7.200}q12-6 24 0t24 0v7.500q-12 6-24 0t-24 0Z`,f)).join(""))],
bota:[48,60,p("M-12-58H8L6-26C10-16 24-14 24-4V0H-6L-8-10-10 0H-15L-12-30Z","#ff3f9a")+p("M-12-58H-4L-6-26C-6-14-8-12-8-10L-10 0H-15L-12-30Z","#fff3")+seq(6,i=>l(`M${-11+i*.2} ${-54+i*5}H${7-i*.3}`,ARC[i],2.600))+cl("brilho g0",est(12,-24,.8,"#fff"))],
bolas6:[84,96,seq(6,i=>l(`M${-32+i*12.800}-56Q${-10+i*4}-24 0 0`,"#fff7",1))+seq(6,i=>cl("flutua f"+(i%3+1),o(-32+i*12.800,-68-(i>0&&i<5?12:0)-(i===2||i===3?6:0),10,12.500,ARC[i]),o(-35+i*12.800,-73-(i>0&&i<5?12:0)-(i===2||i===3?6:0),2,4,"#fff9")))],
/* pascoa */
pintinho:[40,44,o(0,0,12,3,"#0003")+l("M-4-4V0M5-4V0","#f08a1c",2)+c(0,-17,15,"#ffdf4d")+c(3,-30,10,"#ffe873")+p("M12-31 20-28 12-25Z","#ff8a2c")+c(6,-32,1.800,"#2b1b33")+p("M-14-20C-20-14-10-6-3-12-4-18-10-20-14-20Z","#f2c52e")+l("M1-40l-2-5M4-40l3-5","#f2c52e",1.800)],
ovochoco:[40,62,p("M0-42C13-42 18-26 18-17A18 17 0 0 1-18-17C-18-26-13-42 0-42Z","#c0398a")+seq(5,i=>l(`M${-14+i*7}-6 ${-9+i*4.500}-38`,"#ffd76a",2))+p("M0-42C-8-48-14-60-16-62-8-60-4-58 0-60 4-58 8-60 16-62 14-60 8-48 0-42Z","#e0559f")+em(0,-42,.9,NO0("#ffd76a"))],
cogumelo:[42,46,r(-7,-22,14,22,"#fff3e0",5)+p("M-20-20C-20-46 20-46 20-20 10-15-10-15-20-20Z","#ff6f9c")+c(-9,-28,3.500,"#fff")+c(6,-33,4.200,"#fff")+c(13,-24,2.500,"#fff")+c(-2,-10,1.100,"#5a3a2a")+c(4,-10,1.100,"#5a3a2a")],
/* maes */
regador:[66,54,p("M-14-34H16V0H-14Z","#5fb0c9")+p("M-14-34h8V0h-8Z","#fff4")+l("M16-30C34-34 34-6 16-6","#3f8ea8",4)+p("M-14-16-30-36-26-39-14-26Z","#5fb0c9")+p("M-36-34-24-44-22-40-33-31Z","#3f8ea8")+flor(1,-17,1.200,"#ffd0dc")+flor(-4,-38,1.300,"#ff7fa6")+flor(9,-38,1.300,"#ffc37a")],
bolo:[60,62,o(0,-2,30,5,"#fff")+r(-23,-22,46,20,"#ffb3c9",3)+p("M-23-20q6 9 11.500 0t11.500 0 11.500 0 11.500 0v-4H-23Z","#fff")+r(-15,-40,30,18,"#ffd0dc",3)+p("M-15-38q5 8 10 0t10 0 10 0v-4H-15Z","#ff7fa6")+cora(0,-60,1,"#e8345a")+c(-19,-8,2,"#fff")+c(0,-8,2,"#fff")+c(19,-8,2,"#fff")],
/* namorados */
bombons:[64,44,p("M0 0C-22-12-30-18-30-28A13 13 0 0 1 0-34 13 13 0 0 1 30-28C30-18 22-12 0 0Z","#c8102e")+p("M0-5C-18-15-24-20-24-27A9 9 0 0 1 0-29 9 9 0 0 1 24-27C24-20 18-15 0-5Z","#fff0f3")+[[-14,-26],[-4,-22],[8,-26],[16,-24],[0,-13]].map(([x,y],i)=>c(x,y,4.300,i%2?"#5a2d18":"#7d4326")+l(`M${x-2.500} ${y-1}l5 2`,"#ffd0dc",1)).join("")],
anel:[42,48,c(0,-16,13,"none",'stroke="#ffd34d" stroke-width="4"')+p("M-9-38-5-44H5L9-38 0-27Z","#bfeaff")+p("M-9-38H9M-4-44 0-27 4-44","none",'stroke="#7cc4e8"')+cl("lampada g1",est(11,-42,.6,"#fff"))],
flecha:[72,30,gi(-18,0,-14,l("M-30-14H24","#c98f4f",3)+p("M24-14l-3-7 13 7-13 7Z","#e8345a")+p("M-30-14l-6-6h8l5 6-5 6h-8Z","#ffb8c6"),cora(0,-23,1.200,"#ff5b78"))],
/* junina */
sanfona:[64,50,r(-30,-42,14,42,"#c8302c",3)+r(16,-42,14,42,"#c8302c",3)+seq(6,i=>p(`M${-16+i*5.300}-39l2.650 4 2.650-4V-3l-2.650-4-2.650 4Z`,i%2?"#ffc93d":"#fff3df"))+seq(6,i=>r(18,-38+i*6,8,4.500,"#fff",1))+seq(8,i=>c(-26+i%2*6,-36+(i/2|0)*9,1.800,"#ffe9a8"))],
macas:[40,58,l("M-9-26V0M9-30V0","#e8c08a",3)+c(-9,-34,11,"#d3122a")+c(9,-38,11,"#e8243a")+c(-13,-38,3,"#fff8")+c(5,-42,3,"#fff8")+p("M-20-32q3 9 7 3 4 7 8 0 4 4 6-3v-3Z","#8c0f1c",'opacity=".6"')],
capela:[84,110,r(-24,-50,48,50,"#fff3df")+r(-24,-50,14,50,"#e8d3b0")+p("M-30-48 0-72 30-48Z","#c8502c")+r(-9,-92,18,30,"#fff3df")+p("M-12-90 0-106 12-90Z","#c8502c")+l("M0-106v-8M-3-111h6","#ffe9a8",2)+c(0,-82,4.500,"#ffc861",'class="lampada g0"')+p("M-8 0V-20a8 8 0 0 1 16 0V0Z","#3f6fb0")+p("M-20-20v-10a4 4 0 0 1 8 0v10ZM12-20v-10a4 4 0 0 1 8 0v10Z","#ffc861",'class="lampada g1"')],
/* pais */
aviao:[96,54,p("M-40-30C-20-38 20-38 36-30 44-26 44-18 36-14 10-8-24-14-40-24Z","#c8402c")+p("M-40-30-50-46-38-46-26-33Z","#8f2a1c")+r(-16,-46,40,5,"#ffdb9a",2)+r(-16,-13,40,5,"#ffdb9a",2)+l("M-8-42V-12M16-42V-12","#dfe6ee",2)+c(4,-37,6,"#8a5636")+p("M-3-39q7-9 14 0Z","#5a3420")+l("M46-38V-8","#fff9",4)+c(43,-23,4,"#ffdb9a")+l("M4-10V-2","#2a3038",2)+c(4,-2,3.500,"#2a3038")],
carro:[104,50,o(0,0,46,4,"#0003")+p("M-46-10C-48-24-34-26-28-27L-18-42H16L30-27C44-26 48-22 47-10Z","#c8402c")+p("M-22-27-15-38H-2V-27ZM2-38H14L24-27H2Z","#cfe8f8")+p("M-46-14H47v5H-46Z","#8f2a1c")+c(-28,-8,9,"#1e2430")+c(28,-8,9,"#1e2430")+c(-28,-8,4,"#dfe6ee")+c(28,-8,4,"#dfe6ee")+c(44,-20,3,"#ffe9a8",'class="lampada g0"')+l("M-14-46H12","#8f5530",4)],
caneca:[48,44,fumaca(-2,-40)+l("M14-28c14-3 14 18 0 15","#fff",4.500)+r(-17,-34,32,34,"#fff",4)+r(-17,-34,9,34,"#dbe6f2",4)+`<text x="-1" y="-11" text-anchor="middle" font-size="14" font-weight="900" font-family="Arial,sans-serif" fill="#1d558c">PAI</text>`+o(-1,-34,16,3.500,"#5a2f16")],
pesca:[70,84,l("M-24 0 20-78","#8f5530",3)+l("M20-78C34-70 28-50 28-40","#fff9",1)+c(-16,-15,5,"#5a6470")+cl("balanca",p("M28-42C40-36 40-20 28-14 16-20 16-36 28-42ZM28-16l-8 12h16Z","#5fb0e0"),c(25,-34,1.600,"#1e2430"),l("M22-26q6 4 12 0","#fff8",1.500))],
bigode:[56,42,l("M-8-32q8-5 16 0","#1e2430",2.600)+c(-15,-30,9,"#fff3",'stroke="#1e2430" stroke-width="3"')+c(15,-30,9,"#fff3",'stroke="#1e2430" stroke-width="3"')+p("M0-14C-6-21-18-20-20-10-24-8-28-11-28-15-28-4-8 0 0-8 8 0 28-4 28-15 28-11 24-8 20-10 18-20 6-21 0-14Z","#4a2d1a")],
/* 7 de setembro */
tucano:[56,72,l("M-22-8H18","#7a4526",5)+p("M-6-12-12 4-4 2 2-12Z","#14181f")+p("M-14-42C-14-20-4-10 4-10 14-12 16-30 10-44Z","#1b2029")+c(0,-50,13,"#1b2029")+p("M-3-60C12-58 13-42 6-34-4-34-8-40-6-48Z","#fff")+p("M8-58C28-62 36-48 34-38 26-46 16-46 10-44Z","#ff9a2c")+p("M29-54C35-49 35-43 34-38L28-43Z","#1b2029")+c(3,-52,3.400,"#4a9be0")+c(3,-52,1.600,"#0b0e14")+l("M-3-12v5M4-12v5","#5a6470",2.500)],
capivara:[78,50,o(0,0,32,4,"#0003")+l("M-20-12V-2M-10-10V-2M12-10V-2M20-12V-2","#7a4e2c",6)+p("M-32-16C-32-34-14-38 6-36 10-46 32-46 36-36 38-28 34-22 24-22 18-6-32-4-32-16Z","#a5703f")+p("M-32-16C-32-28-20-34-8-36-18-28-18-14-10-8-24-8-32-10-32-16Z","#fff2")+c(15,-43,3.500,"#7a4e2c")+l("M20-36h4","#2a180c",2.200)+o(34,-34,3.500,3,"#5a361c")+em(22,-46,.8,flor(0,0,1.300,"#ffd92e","#e07a1c"))],
tambor:[52,48,r(-22,-36,44,34,"#1f9e4a",2)+l("M-22-32-11-6 0-32 11-6 22-32","#ffd92e",2)+r(-23,-39,46,6,"#23489e",2)+r(-23,-5,46,6,"#23489e",2)+o(0,-38,22,5,"#fff7e6")+l("M-20-48 2-39M22-50 2-41","#c98f4f",3)+c(2,-39,2.600,"#fff")],
/* criancas */
robo:[52,66,r(-13,-3,9,3,"#5a6470",1)+r(4,-3,9,3,"#5a6470",1)+l("M-8-12V-2M8-12V-2","#8a949e",4)+r(-15,-36,30,26,"#4aa3ff",5)+r(-9,-31,18,11,"#0c2140",2)+c(-4,-25.500,2,"#ff5f57",'class="lampada g0"')+c(3,-25.500,2,"#46c46f",'class="lampada g1"')+l("M-16-30-24-18M16-30 24-40","#8a949e",4)+c(-24,-17,3.500,"#ffd43d")+c(24,-41,3.500,"#ffd43d")+r(-13,-58,26,20,"#ffd43d",5)+c(-5,-49,3.500,"#fff")+c(5,-49,3.500,"#fff")+c(-5,-49,1.600,"#0c2140")+c(5,-49,1.600,"#0c2140")+l("M-4-42h8","#0c2140",1.800)+l("M0-58v-6","#8a949e",2)+c(0,-65,3,"#ff5f57",'class="lampada g2"')],
sorvete:[36,68,p("M-11-34H11L0 0Z","#e0a558")+l("M-8-30 4-8M8-30-4-8M-10-26 0-14M10-26 0-14","#b87a34",1.200)+c(-7,-38,9,"#ff9ac0")+c(7,-38,9,"#8fe0c0")+c(0,-49,10,"#fff3cf")+c(0,-60,3.500,"#e8243a")+l("M-4-52l2 3M3-46l3-2M-9-40l3 1M8-38l2 2","#ff5f57",1.600)],
pirulito:[40,66,l("M0 0V-34","#fff",3)+c(0,-46,17,"#ff5fa8")+seq(6,i=>p("M0-46C4-56 10-60 14-56 18-50 10-46 0-46Z",i%2?"#ffd43d":"#fff",`transform="rotate(${i*60} 0 -46)"`))+c(0,-46,17,"none",'stroke="#fff6" stroke-width="2"')],
/* bruxas */
bruxinha:[72,70,cl("flutua",l("M-32-14 30-26","#8f5530",3.500),p("M-32-14l-10-4 0 14Z","#e0a558"),p("M-6-46C-16-36-18-22-12-16L12-20C10-34 6-42 2-46Z","#6b3a9c"),l("M2-36 16-24","#8bd06a",3.500),c(0,-50,8,"#8bd06a"),p("M7-51l6 3-6 2Z","#74b855"),c(3,-52,1.400,"#1b1024"),p("M-14-55 12-58 2-62-4-82-8-59Z","#2a1140"),l("M-8-60 3-62","#f07c1e",2.600),p("M-7-52C-16-48-14-38-18-36-10-36-6-42-5-46Z","#f07c1e"))],
pocao:[34,50,cl("brilho g2",c(0,-16,20,"#c77dff"))+r(-5,-44,10,14,"#cfe0f0",1)+r(-6,-49,12,6,"#8f5530",2)+c(0,-16,16,"#cfe0f055")+p("M-15-18A16 16 0 1 0 15-18Q0-12-15-18Z","#b04bf0")+cl("bolhinhas",c(-5,-9,2,"#fff9"),c(4,-12,2.600,"#fff9"),c(1,-22,1.700,"#e6b8ff"))+c(-7,-22,3,"#fff7")],
velas:[48,48,[[-14,20,"#e9e0f5"],[0,32,"#fff"],[14,15,"#e9e0f5"]].map(([x,h,f],i)=>cl("brilho g"+i,c(x,-h-7,11,"#ffb340"))+r(x-5,-h,10,h,f,2)+l(`M${x-3} ${-h}v7M${x+3} ${-h}v10`,"#cfc4ee",2.400)+cl("chama",p(`M${x} ${-h-14}q6 9 0 13-6-4 0-13Z`,"#ffc24d"))).join("")],
caveira:[42,40,c(0,-23,16,"#efe8dc")+r(-9,-12,18,11,"#efe8dc",3)+o(-6,-22,4.300,5,"#24132f")+o(6,-22,4.300,5,"#24132f")+p("M0-16-2.500-11H2.500Z","#24132f")+l("M-4-7v6M0-7v6M4-7v6","#24132f",1.400)],
/* consciencia */
punho:[52,82,p("M-13 0V-34H13V0Z","#5a3018")+p("M-13 0V-34H-6V0Z","#fff1")+p("M-17-36C-20-60-18-66-10-66H10C18-66 20-58 17-36 8-30-8-30-17-36Z","#6b3a1e")+[-11.500,-3.800,3.900,11.500].map((x,i)=>r(x-3.700,-70+(i===0||i===3?2:0),7.400,19,"#7d4526",3.500)).join("")+p("M-17-47C-8-54 6-52 10-46 8-41 2-42-4-42Z","#8a5030")+r(-15,-12,30,5,"#c8402c")+r(-15,-7,30,4,"#e0a521")+r(-15,-3,30,4,"#2f8f52")],
turbante:[56,84,p("M-26 0C-26-16-14-20-6-22V-34H8V-22C16-20 26-16 26 0Z","#e0a521")+p("M-6-34H8V-20Q1-14-6-20Z","#5a3018")+seq(3,i=>l(`M-14 ${-14+i*4}Q0 ${-4+i*4} 14 ${-14+i*4}`,["#c8402c","#1a0f0a","#2f8f52"][i],2.600))+o(0,-43,13,15,"#6b3a1e")+p("M-16-46C-20-70-6-82 4-80 20-80 20-60 15-46 6-54-6-54-16-46Z","#c8402c")+p("M-16-50C-10-66 8-70 17-56M-14-60C-4-74 10-74 16-64","none",'stroke="#ffc94d" stroke-width="3"')+c(2,-79,7,"#2f8f52")+c(-15,-34,3,"none",'stroke="#ffc94d" stroke-width="2"')+c(15,-34,3,"none",'stroke="#ffc94d" stroke-width="2"')+l("M-7-44h5M4-44h5","#1a0f0a",1.800)+l("M-4-35q5 3 9 0","#2a0f08",2)],
pilao:[46,60,l("M4-22 14-58","#8f5530",5)+p("M-16-34H16C14-24 6-20 7-10L12 0H-12L-7-10C-6-20-14-24-16-34Z","#a8562c")+o(0,-34,16,4,"#5a2c18")+l("M-12-28H12M-8-6H8","#e0a521",2)],
/* verao */
flamingo:[74,72,o(0,-3,34,6,"#fff5")+p("M-32-14C-32-28-10-28 0-22 14-28 32-26 32-14 28 0-28 0-32-14Z","#ff7fae")+o(0,-17,13,5,"#fff4")+l("M-20-20C-36-40-8-44-14-60","#ff7fae",7)+c(-15,-61,7,"#ff7fae")+p("M-21-62-32-56-29-52-20-57Z","#fff")+p("M-32-56l1 6 3-3Z","#1e1410")+c(-16,-63,1.500,"#1e1410")+p("M30-20C40-28 36-36 28-34Z","#ff5f93")],
casteloareia:[74,60,r(-28,-26,56,26,"#e0b064",2)+[[-30,40],[-7,50],[16,40]].map(([x,h])=>r(x,-h,14,h,"#eec47c",1)+seq(3,i=>r(x+i*5,-h-4,4,5,"#eec47c"))+r(x+4,-h+8,6,8,"#a8763a",3)).join("")+l("M0-54v-12","#fff",1.500)+p("M0-66h11l-3 3.500 3 3.500H0Z","#ff5f57")+p("M-6 0V-10a6 6 0 0 1 12 0V0Z","#a8763a")],
oculos:[58,32,r(-26,-24,23,17,"#1e2430",7)+r(3,-24,23,17,"#1e2430",7)+l("M-4-19h8","#ff5f57",4)+p("M-22-20h8l-7 9ZM7-20h8l-7 9Z","#fff5")+r(-26,-24,23,4,"#ff5f57",2)+r(3,-24,23,4,"#ff5f57",2)],
estrelamar:[40,38,g('transform="translate(0 -17) scale(1.900)"',p(EST,"#ff9a5c",'stroke="#ff9a5c" stroke-width="2.500" stroke-linejoin="round"'))+seq(5,i=>c(Math.sin(i*1.257)*8,-17-Math.cos(i*1.257)*8,1.500,"#ffd9b8"))+c(-3,-18,1.300,"#5a2010")+c(3,-18,1.300,"#5a2010")],
/* ano novo */
chapeufesta:[38,54,p("M0-48 17 0H-17Z","#c23b7a")+p("M-5-34 6-31 9-22-9-27ZM-13-12 13-5 16-2-15-3Z","#ffd977")+seq(4,i=>c(-5+i*4,-16-i*5%9,1.700,"#fff"))+seq(8,i=>l("M0-48v-8","#fff3cf",2,`transform="rotate(${-80+i*23} 0 -48)"`))+o(0,-1,18,3,"#fff3cf")],
lanterna:[34,64,l("M0-64v8","#ffd977",1.500)+cl("brilho g2",c(0,-34,24,"#ff8a5c"))+o(0,-34,16,20,"#e8453c")+l("M-9-50Q-14-34-9-18M0-54V-14M9-50Q14-34 9-18","#ffb08a",1.300)+r(-8,-57,16,5,"#ffd977",1)+r(-8,-16,16,5,"#ffd977",1)+l("M-4-11V-2M0-11V0M4-11V-2","#ffd977",1.600)]});
function NO0(f){return p("M0 0C-6-9-15-7-13 0-15 7-6 9 0 0ZM0 0C6-9 15-7 13 0 15 7 6 9 0 0Z",f)+c(0,0,3,f)}
const poeT=(t,ilu,topo,chao,mi,fundo)=>Object.assign(T[t],{ilustra:ilu.split(" "),topo:topo.split(" "),chao:chao.split(" "),miudo:mi.split(" "),fundo});
poeT("anonovo","relogio baloesano tacas garrafa chapeufesta","tacas foguete chapeufesta baloesano garrafa lanterna relogio","foguete garrafa lanterna relogio tacas globo foguete garrafa lanterna","chapeufesta foguete tacas lanterna","predios");
poeT("carnaval","passista mascara trio surdo trombone","mascara passista pandeiro arlequim surdo trombone sombrinha serpentina","passista surdo trio arlequim passista mascara trio sombrinha passista","pandeiro serpentina trombone mascara serpentina","sambodromo");
poeT("pascoa","coelhinho cesta ovochoco pintinho tulipas","coelhinho ovos pintinho cesta cenoura ovochoco cogumelo tulipas","tulipas coelhinho ovochoco cesta pintinho coelhinho ovos cogumelo tulipas","ovo pintinho cenoura cogumelo ovos","jardim");
poeT("maes","vaso buque bolo xicara regador","buque xicara regador bolo borboleta vaso carta","vaso regador tulipas buque bolo tulipas vaso xicara buque","tulipas carta borboleta tulipas","estufa");
poeT("namorados","urso coracoes bombons rosa anel","urso bombons carta coracoes rosa anel buque flecha","urso rosa coracoes bombons carta buque coracoes anel urso","rosa flecha rosa carta","mirante");
poeT("junina","fogueira barraca caipira sanfona macas","milho sanfona caipira macas fogueira balaojunino barraca","barraca caipira milho fogueira sanfona barraca macas caipira fogueira","milho macas balaojunino sanfona","arraial");
poeT("orgulho","arcoiris unicornio cartaz bolas6 leque","unicornio leque coracaoarco cartaz bota bolas6 bandeira","bandeira unicornio bolas6 cartaz arcoiris bandeiratrans leque unicornio bandeira","coracaoarco bota leque coracaoarco globo","parada");
poeT("pais","churrasqueira carro trofeu caneca bigode","trofeu caneca bigode bola ferramentas camisa churrasqueira","pesca churrasqueira carro trofeu ferramentas caneca churrasqueira pesca camisa","bola bigode caneca trofeu","lago");
poeT("independencia","ipe brasil tucano capivara arara","arara capivara tucano brasil tambor pipa","ipe brasil tucano capivara arara ipe brasil tambor ipe","tambor bola pipa capivara","rio");
poeT("criancas","castelinho robo baloes trem sorvete","trem robo urso sorvete piao blocos baloes pirulito","baloes trem robo castelinho urso sorvete trem piao baloes","blocos pirulito bola piao pipa","parque");
poeT("bruxas","casarao bruxinha abobora gato pocao","gato abobora bruxinha caldeirao caveira fantasma velas pocao","arvoreseca abobora gato casarao fantasma caldeirao arvoreseca bruxinha abobora","lapide velas caveira pocao lapide","cemiterio");
poeT("consciencia","turbante baoba atabaque punho girassol","atabaque turbante punho girassol berimbau pilao","baoba atabaque turbante girassol punho berimbau pilao atabaque baoba","girassol pilao girassol atabaque","quilombo");
poeT("verao","palmeira flamingo guardasol sorvete casteloareia","coco flamingo caranguejo oculos casteloareia sorvete prancha","palmeira guardasol flamingo coco casteloareia caranguejo prancha guardasol palmeira","estrelamar oculos coco caranguejo sorvete","mar");
T.pascoa.terra=["#4a9a63","#6cc486"];T.maes.terra=["#4d7a4a","#6a9a5c"];T.independencia.terra=["#157040","#2a9a58"];T.consciencia.astros="sol";T.junina.astros="lua";T.verao.astros=T.pais.astros="sol";

/* ---------- borda de cima dos blocos ---------- */
function guia(w,raio){const R=Math.min(raio,w/2),A=Math.PI*.36,arco=R*A,total=w-2*R+2*arco,na=q=>{let a=0,x=R+q-arco;if(q<arco){a=-(A-q/R);x=R}else if(q>total-arco){a=A-(total-q)/R;x=w-R}const nx=Math.sin(a),ny=-Math.cos(a);return a?[x+R*nx,R+R*ny,nx,ny,a]:[x,0,0,-1,0]};
 const pt=(q,s)=>{const[x,y,a,b]=na(q);return n1(x+a*s)+" "+n1(y+b*s)},ponta=q=>Math.sin(Math.min(1,Math.min(q,total-q)/14)*1.57);
 return{total,pt,ponta,
  faixa(a,b,f,e="",st=4){const n=Math.max(8,Math.round(total/st)),F=v=>typeof v==="function"?v:()=>v,A=F(a),B=F(b);let d="",z="";for(let i=0;i<=n;i++){const q=i/n*total,k=ponta(q);d+=(i?"L":"M")+pt(q,A(q)*k);z="L"+pt(q,B(q)*k)+z}return p(d+z+"Z",f,e)},
  cada(passo,f,fase=.5){const n=Math.max(1,Math.round(total/passo)),out=[];for(let i=0;i<n;i++)out.push(f((i+fase)/n*total,i,n));return out.join("")},
  gruda(q,s,k,...f){const[x,y,a,b,ang]=na(q);return`<g transform="translate(${n1(x+a*s)} ${n1(y+b*s)}) rotate(${n1(ang*57.3)}) scale(${n1(k*10)/10})">${f.join("")}</g>`},
  fio(passo,f,cor,lw,e=""){const n=Math.max(2,Math.round(total/passo));let d="";for(let i=0;i<=n;i++){const q=i/n*total,[a,b,dx=0]=f(i,q);d+=`M${pt(q,a)}L${pt(Math.max(0,Math.min(total,q+dx)),b)}`}return l(d,cor,lw,e)}}}
const pingo=(sem,per)=>q=>{const i=Math.floor(q/per),f=q/per-i;return Math.pow(Math.sin(f*Math.PI),3)*((i*37+sem*53+11)%10)/9};
const teia=(s,cor="#fff8")=>em(0,0,s,l("M0 0 40 4M0 0 34 22M0 0 21 35M0 0 3 41M12 1.200Q10 6 10 6.500 7 8 6.300 10.500 4 11 1 12M23 2.300Q19 10 19.500 12.600 14 15 12 20 7 20 1.800 23M33 3.300Q27 13 28 18 20 22 17.500 29 10 29 2.500 34",cor,1));
const BORDA={
 anonovo:(G,k,m)=>G.fio(3,i=>[1,-(5+i*7%8)*k],"#b8861c",1.500)+G.fio(3.400,i=>[1,-(4+i*5%7)*k,1.500],"#ffe9a0",1)+G.faixa(3*k,-2*k,"#d9a62e")+G.faixa(2.500*k,.5*k,"#fff0b8")+G.cada(m?22:40,(q,i)=>G.gruda(q,2,k*(i%2?.55:.95),i%2?c(0,0,6,"#c9d4ff")+c(-2,-2,2,"#fff"):est(0,0,1,"#ffd34d")+est(-.5,-.5,.45,"#fff8"))),
 carnaval:(G,k,m)=>G.cada(m?9:11,(q,i)=>G.gruda(q,0,k*(i%3?.78:1),`<path d="${PENA}" fill="${["#35d6c2","#ff5fa8","#ffe066","#8f6bff","#ff9640"][i%5]}" transform="rotate(${(i%2?1:-1)*14})"/>`,l("M0-2V-15","#fff6",1)))+G.faixa(3*k,-5*k,"#7a1fa8")+G.faixa(3*k,1.500*k,"#ffe066")+G.faixa(-4*k,-5.500*k,"#ffe066")+G.cada(m?9:12,(q,i)=>G.gruda(q,-1.200*k,k,i%3?c(0,0,1.800,"#ffe9a0"):p("M0-3.500 3 0 0 3.500-3 0Z",i%2?"#ff5fa8":"#35d6c2"))),
 pascoa:(G,k,m)=>G.faixa(2*k,-4*k,"#3f9a55")+G.fio(3,i=>[-3*k,(4+i*7%6)*k,(i%5-2)*1.500],"#3f9a55",2)+G.fio(4,i=>[-1,(3+i*5%6)*k,(i%3-1)*2],"#86d98a",1.400)+G.fio(5,i=>[-3*k,-(5+i*3%4)*k],"#3f9a55",2)+G.cada(m?24:32,(q,i)=>i%3===2&&!m?G.gruda(q,-2,.34*k,P.ovo[2]):G.gruda(q,4*k,k*.75,flor(0,0,1,["#ffc2d9","#fff","#e2b9ff"][i%3]))),
 maes:(G,k,m)=>G.fio(7,i=>[0,(i%2?6:-6)*k,4],"#3f8a4e",3.600)+G.fio(9,i=>[0,(i%2?-5:5)*k,-3],"#74bd6c",2.400)+G.faixa(1,-1,"#2f6e3e")+G.cada(m?17:24,(q,i)=>G.gruda(q,(i%2?1.500:-1)*k,k*(i%3?.8:1.150),flor(0,0,1,["#ff7fa6","#fff","#ffc37a","#ffd0dc"][i%4])))+G.cada(m?30:48,(q,i)=>G.gruda(q,-6*k,k,c(0,0,2,"#ff5b8a"),c(3,2,1.500,"#ffd0dc")),.25),
 namorados:(G,k,m)=>G.cada(10*k,q=>G.gruda(q,-3*k,k,c(0,0,6,"#fff"),c(0,2.500,1.500,"#e8345a")))+G.cada(10*k,q=>G.gruda(q,-3*k,k,c(-2.600,-.5,.9,"#ff8aa0"),c(2.600,-.5,.9,"#ff8aa0")))+G.faixa(3.500*k,-3*k,"#d3203f")+G.faixa(3*k,1*k,"#ff7a92")+G.cada(m?30:44,(q,i)=>G.gruda(q,7*k,k*(i%2?.62:.85),cora(0,0,1,i%2?"#ffb8c6":"#ff4467"))),
 junina:(G,k,m)=>G.fio(2.600,i=>[-1,(4+i*7%5)*k,(i%5-2)*1.300],"#c8923a",2)+G.fio(3.700,i=>[-1,(3+i*5%5)*k,(i%3-1)*2],"#f5d27a",1.200)+G.faixa(2*k,-3*k,"#c8302c")+G.cada(7,q=>G.gruda(q,-.5*k,k,c(0,0,.9,"#fff")))+G.cada(11*k,(q,i)=>G.gruda(q,-3*k,k,p("M-4 0H4V10L0 6.500-4 10Z",["#ffc93d","#3f9be0","#46b56a","#f58ac0","#fff","#f0503c"][i%6]))),
 orgulho:(G,k,m,sem)=>{const f=pingo(sem,m?13:21);return ARC.slice().reverse().map((cor,j)=>G.faixa(2.500*k,q=>-((6-j)*1.700+f(q)*(6-j)*1.900)*k,cor,"",3)).join("")+G.faixa(2.500*k,1*k,"#ffb0a8")+(m?"":G.cada(76,(q,i)=>G.gruda(q,8,.6,i%2?est(0,0,1,"#fff"):cora(0,-6,1,"#fff")),.3))},
 pais:(G,k,m)=>G.faixa(3*k,-8*k,"#1c446e")+G.faixa(3*k,-6.500*k,"#2f6ca8")+G.fio(6,(i,q)=>[1*k,1*k,3.200],"#ffc861",1.300)+G.fio(6,(i,q)=>[-4.700*k,-4.700*k,3.200],"#ffc861",1.300)+G.cada(m?34:58,(q,i)=>G.gruda(q,-1.800*k,k,i%2&&!m?em(0,3.500,.3,p("M0-14C-6-21-18-20-20-10-24-8-28-11-28-15-28-4-8 0 0-8 8 0 28-4 28-15 28-11 24-8 20-10 18-20 6-21 0-14Z","#ffdb9a")):c(0,0,3.400,"#d99a2c")+c(-.8,-.8,1.300,"#fff3c8"))),
 independencia:(G,k,m)=>G.cada(m?9:11,(q,i)=>G.gruda(q,0,k*(i%3?.62:.8),`<path d="${FOLHA}" fill="${["#0f7a3a","#25a656","#176b3a"][i%3]}" transform="rotate(${[-48,20,54,-14][i%4]})"/>`))+G.cada(m?10:13,(q,i)=>G.gruda(q,1,k*.6,`<path d="${FOLHA}" fill="${i%2?"#2fb562":"#0f6a34"}" transform="rotate(${[150,205,175][i%3]})"/>`))+G.faixa(1.500,-1.500,"#0c5a2c")+G.cada(m?22:34,(q,i)=>G.gruda(q,2*k,k*.85,flor(0,0,1,i%3===2?"#5a8ff0":"#ffd92e",i%3===2?"#fff":"#e07a1c"))),
 criancas:(G,k,m)=>{const cs=["#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff","#ff9a3c"],L=m?12:16;return G.cada(L,(q,i,n)=>{const b=G.total/n+.6;return G.gruda(q,0,1,r(-b/2,-4*k,b,10*k,cs[i%6],1.500),[0].map(z=>r(z*b-3.500*k,-7.500*k,7*k,4*k,cs[i%6],1.200)+r(z*b-3.500*k,-7.500*k,7*k,1.300,"#fff7",.6)).join(""),r(-b/2,-4*k,b,1.600,"#fff5"),r(-b/2,4*k,b,2*k,"#0002"))})},
 bruxas:(G,k,m,sem)=>{const f=pingo(sem,m?14:19);return G.faixa(3*k,q=>-(5+f(q)*13)*k,"#2f8a2a","",2.500)+G.faixa(3*k,q=>-(3.500+f(q)*11)*k,"#6fe05a","",2.500)+G.faixa(2.500*k,.8*k,"#c8ffb8")+G.cada(m?30:52,(q,i)=>G.gruda(q,1,k,c(0,0,3,"#a8f590"),c(-1,-1,1,"#fff"),c(6,1,1.800,"#a8f590")))+(m?"":em(G.R*.3,G.R*.3,1,teia(1.050))+`<g transform="translate(${n1(G.w-G.R*.3)} ${n1(G.R*.3)}) scale(-1 1)">${teia(.85)}</g>`)},
 consciencia:(G,k,m)=>G.faixa(3*k,-9*k,"#1a0f0a")+G.faixa(3*k,1.300*k,"#e0a521")+G.faixa(-7.300*k,-9*k,"#e0a521")+G.cada(9*k,(q,i)=>G.gruda(q,-3*k,k,p(i%2?"M-4 3.500H4L0-3.500Z":"M-4-3.500H4L0 3.500Z",["#c8402c","#ffc94d","#2f8f52","#f3e3c0"][i%4])))+(m?"":G.cada(18,(q,i)=>G.gruda(q,-9,1,l("M0 0V4","#e0a521",1),c(0,5.500,2.300,["#c8402c","#2f8f52","#ffc94d"][i%3])))),
 verao:(G,k,m,sem)=>G.faixa(3*k,q=>-(9+2*Math.sin(q*.2+sem))*k,"#e3bf80","",3)+G.faixa(3*k,q=>-(5.500+2.200*Math.sin(q*.2+sem))*k,"#fff","",3)+G.faixa(3*k,q=>-(3.800+2.200*Math.sin(q*.2+sem))*k,"#2fc6d4","",3)+G.faixa(3.500*k,q=>-(.3+1.300*Math.sin(q*.31+sem))*k,"#0f86a0","",3)+G.cada(m?17:25,q=>G.gruda(q,3*k,k*.95,p("M-10 1C-7-9 4-12 9-5 5-7 1-4 3 1Z","#0f86a0"),l("M-9-1C-6-9 4-11 9-5q-4-1-5 2","#fff",1.700)))+(m?"":G.cada(92,(q,i)=>G.gruda(q,4,.42,i%2?P.estrelamar[2]:p("M0 0C-18-4-20-24 0-28 20-24 18-4 0 0Z","#ffc2a8")+l("M0-1V-26M-2-2-12-22M2-2 12-22","#ff8f6b",2)),.35))};
function borda(t,w,raio,alto,sem){const f=BORDA[t];if(!f)return"";const G=guia(w,raio);G.w=w;G.R=Math.min(raio,w/2);return f(G,alto/10,alto<8,sem)}

/* ---------- recheio do varal. n arcos de largura s, Y(t) = altura do fio ---------- */
function recheio(t,n,s,Y){
 const w=n*s,ao=(passo,f)=>seq(Math.floor(w/passo),i=>{const x=i*passo,q=(x%s)/s;return f(x,Y(q),i)}),tuf=(passo,cor,lw,a=5,b=4)=>{let d="";ao(passo,(x,y,i)=>{for(const z of[-1,1])d+=`M${n1(x)} ${n1(y)}l${a+i*7%4} ${z*(b+i*5%5)}`;return""});return l(d,cor,lw)},nos=f=>seq(n+1,i=>f(i*s,i));
 const curva=(dy)=>{let d=`M0 ${6+dy}`;for(let a=0;a<n;a++)d+=`Q${n1((a+.5)*s)} ${34+dy} ${n1((a+1)*s)} ${6+dy}`;return d};
 const cacho=(x,h,cor,z=1)=>{let d=`M${x} 6`;for(let i=0;i<h/9;i++)d+=`q${(i%2?-9:9)*z} 4.500 0 9`;return l(d,cor,3)};
 const palma=(x,k,a)=>g(`transform="translate(${n1(x)} 2) rotate(${a}) scale(${k})"`,p("M0 0C10 14 12 38 0 62-12 38-10 14 0 0Z","#1f8a48"),l("M0 2V58","#7fd08a",1.300),l(seq(6,i=>`M0 ${12+i*8}l9-6M0 ${12+i*8}l-9-6`),"#0c5a2c",1.300));
 const R={
  anonovo:()=>tuf(3,"#a87a1c",2.200)+tuf(3.300,"#ffe9a0",1)+nos(x=>seq(5,i=>l(`M${n1(x-14+i*7)} 8q${i%2?4:-4} 14 0 ${30+i*13%22}`,["#ffd977","#c9d4ff","#fff3cf"][i%3],1.800))),
  carnaval:()=>nos((x,a)=>cacho(n1(x-16),46+a*17%26,"#35d6c2")+cacho(n1(x+16),58-a*13%24,"#ff9640",-1)+seq(7,i=>`<path d="${PENA}" fill="${["#35d6c2","#ff5fa8","#ffe066","#8f6bff","#ff9640"][i%5]}" transform="translate(${n1(x)} 8) rotate(${96+i*28}) scale(1.300)"/>`))+ao(s/2,(x,y,i)=>i%2?cacho(n1(x),30,"#ff5fa8"):""),
  pascoa:()=>tuf(3.200,"#2f7a48",2.200)+tuf(3.600,"#8fdc94",1.100)+ao(s/7,(x,y,i)=>flor(n1(x),n1(y),.75,["#fff","#ffc2d9","#ffe89a"][i%3])),
  maes:()=>tuf(3.400,"#2f6e3e",2.800,6,5)+tuf(4,"#7cc074",1.300,5,5)+ao(s/9,(x,y,i)=>flor(n1(x),n1(y+(i%2?3:-2)),.8+i%3*.25,["#ff7fa6","#fff","#ffc37a","#ffd0dc"][i%4])),
  namorados:()=>ao(9,(x,y)=>c(n1(x),n1(y+2),6.500,"#fff")+c(n1(x),n1(y+4.500),1.600,"#c8203c"))+l(curva(-1),"#d3203f",7)+l(curva(-2),"#ff7a92",2)+nos((x,a)=>l(`M${n1(x-9)} 10V${44+a%3*8}M${n1(x+9)} 10V${58-a%3*8}`,"#ffb8c6",1)+cora(n1(x-9),42+a%3*8,.8,"#ff5b78")+cora(n1(x+9),56-a%3*8,.6,"#ffb8c6")),
  junina:()=>{const y2=q=>14+90*q*(1-q);return l(seq(n,a=>`M${n1(a*s)} 12Q${n1((a+.5)*s)} 60 ${n1((a+1)*s)} 12`),"#fff7",1.200)+seq(n*6,i=>{const a=i/6|0,q=(i%6+.5)/6,x=n1((a+q)*s),y=n1(y2(q)-1);return p(`M${x-6} ${y}h12v15l-6-5-6 5Z`,["#46b56a","#f58ac0","#ffc93d","#3f9be0","#f0503c"][i%5])})+ao(s/5,(x,y,i)=>c(n1(x),n1(y+3),8,"#ffc861",`class="brilho g${i%3}"`)+c(n1(x),n1(y+3),3.200,"#ffe9a8",`class="lampada g${i%3}"`))},
  orgulho:()=>ARC.map((f,i)=>l(curva(-4+i*3.200),f,3.800)).join("")+l(curva(2),"#fff",1,'opacity=".35"')+nos(x=>ARC.map((f,i)=>l(`M${n1(x-8+i*3.200)} 8q${i%2?3:-3} 22 0 ${46-Math.abs(i-2.500)*4}`,f,3.500)).join("")),
  pais:()=>l(curva(0),"#8f5e2c",5)+l(curva(0),"#d9a868",2.600,'stroke-dasharray="4 5"')+ao(s/5,(x,y,i)=>c(n1(x),n1(y+7),9,"#ffdb9a",`class="brilho g${i%3}"`)+c(n1(x),n1(y+7),3.500,"#fff0c8",`class="lampada g${i%3}"`)),
  independencia:()=>tuf(3.600,"#0f5a2e",3,7,5)+tuf(4.200,"#3cc06c",1.400,6,5)+nos((x,i)=>palma(x,.95,-38)+palma(x,.95,38)+palma(x,.8,0)+flor(n1(x-12),16,1.100,"#ffd92e","#e07a1c")+flor(n1(x+12),16,1.100,"#ffd92e","#e07a1c"))+ao(s/6,(x,y,i)=>i%6?flor(n1(x),n1(y),.7,"#ffd92e","#e07a1c"):""),
  criancas:()=>ao(9,(x,y,i)=>o(n1(x),n1(y),7,4.500,"none",`stroke="${["#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff","#ff9a3c"][i%6]}" stroke-width="3"`))+nos((x,a)=>em(n1(x),52,.42,P[a%2?"pirulito":"sorvete"][2])),
  bruxas:()=>nos(x=>`<g transform="translate(${n1(x)} 4)">${teia(1.200,"#fff9")}<g transform="scale(-1 1)">${teia(1.200,"#fff9")}</g></g>`)+tuf(6,"#0f0817",2.600,5,7)+ao(s/4,(x,y,i)=>i%4===2?l(`M${n1(x)} ${n1(y)}v26`,"#fff7",1)+em(n1(x),n1(y+38),1,p("M0-6C6-14 14-10 26-6 20-3 19 1 19 5 14 2 10 3 8 8 5 5 3 5 0 9-3 5-5 5-8 8-10 3-14 2-19 5-19 1-20-3-26-6-14-10-6-14 0-6Z","#0f0817"),c(-2,-2,1.100,"#ff5548"),c(2,-2,1.100,"#ff5548")):""),
  consciencia:()=>ao(6.500,(x,y,i)=>c(n1(x),n1(y),3.600,["#c8402c","#ffc94d","#2f8f52","#f3e3c0","#1a0f0a"][i%5]))+nos(x=>seq(5,i=>l(`M${n1(x-12+i*6)} 14V${40-Math.abs(i-2)*5}`,["#c8402c","#ffc94d","#2f8f52"][i%3],3)+c(n1(x-12+i*6),43-Math.abs(i-2)*5,3,"#f3e3c0"))),
  verao:()=>nos(x=>palma(x,1,-46)+palma(x,1.050,46)+palma(x,.9,-12)+palma(x,.9,16)+flor(n1(x),10,2,"#ff6f8f"))+tuf(5,"#1f8a48",2.400,6,4)+ao(s/6,(x,y,i)=>c(n1(x),n1(y+2),8,"#ffe08a",`class="brilho g${i%3}"`)+c(n1(x),n1(y+2),3,"#fff3c0",`class="lampada g${i%3}"`))};
 return R[t]?R[t]():""}

/* ---------- cenarios ---------- */
const povo=(cor,n,f=()=>"",y=152)=>{let d="",b="";const ex=seq(n,i=>{const x=n1(i*1200/n+i*7%9),h=15+i*5%10,Y=y-h;d+=`M${x-8} ${y+6}V${Y}q8-8 16 0V${y+6}ZM${x-5.500} ${Y-8}a5.500 5.500 0 1 0 11 0 5.500 5.500 0 1 0-11 0Z`;if(i%3!==1)b+=`M${x-6} ${Y+2}l-6-14M${x+6} ${Y+2}l5-15`;return f(i,x,Y)});return p(d,cor)+l(b,cor,3.200)+ex};
const roda=(x,y,s,a,cs)=>em(x,y,s,l("M0 0-22 56M0 0 22 56",a,4),c(0,0,40,"none",`stroke="${a}" stroke-width="3"`),c(0,0,33,"none",`stroke="${a}" stroke-width="1.500"`),l(seq(6,i=>`M${n1(-40*Math.cos(i*.524))} ${n1(-40*Math.sin(i*.524))}L${n1(40*Math.cos(i*.524))} ${n1(40*Math.sin(i*.524))}`),a,1.300),seq(12,i=>{const X=n1(40*Math.cos(i*.524)),Y=n1(40*Math.sin(i*.524));return p(`M${X-5} ${Y+2}h10l-2 7h-6Z`,cs[i%cs.length])+c(X,Y,2,"#fff3c0",`class="lampada g${i%3}"`)}),c(0,0,5,cs[0]));
const casa=(x,y,s,f,te)=>em(x,y,s,r(-20,-26,40,26,f),p("M-26-25 0-44 26-25Z",te),r(-5,-15,10,15,"#5a3420"),r(-16,-20,8,8,"#ffd977",0,'class="lampada g0"'),r(8,-20,8,8,"#ffd977",0,'class="lampada g1"'));
const cerca=(cor)=>l("M0 128H1200M0 138H1200",cor,3)+seq(60,i=>p(`M${i*20+3} 148v-24l5-5 5 5v24Z`,cor));
const pinheiro=(x,y,s,f)=>p("M0-60 14-38H8L20-18H11L26 4H-26L-11-18H-20L-8-38H-14Z",f,`transform="translate(${x} ${y}) scale(${s})"`);
const coqueiro=(x,y,s,f)=>em(x,y,s,l("M0 0Q-4-30 6-60",f,5),seq(7,i=>p("M0 0C10-10 24-8 32 6 20 0 10 2 0 0Z",f,`transform="translate(6 -60) rotate(${-190+i*36})"`)));
Object.assign(FUNDO,{
 predios:(ant=>t=>ant(t)+em(600,150,.92,p("M-34 0-9-104H9L34 0H22L6-80H-6L-22 0Z","#2a3470"),l("M-24-34H24M-17-62H17","#2a3470",4),l("M0-104v-22","#ffd977",2.500),seq(9,i=>c(-26+i*2.800,-8-i*11,1.700,"#ffd977",`class="lampada g${i%3}"`)+c(26-i*2.800,-8-i*11,1.700,"#ffd977",`class="lampada g${i%3}"`)))+povo("#0a0e2a",58,(i,x,y)=>i%5===2?l(`M${x+11} ${y-14}v-9`,"#ffd977",1.500)+c(x+11,y-25,5,"#ffe9a0",`class="brilho g${i%3}"`)+c(x+11,y-25,2,"#fff",`class="lampada g${i%3}"`):""))(FUNDO.predios),
 sambodromo:()=>[[0,1],[1200,-1]].map(([x,z])=>g(`transform="translate(${x} 0) scale(${z} 1)"`,p("M-10 40 330 92V150H-10Z","#3a1060"),seq(6,j=>p(`M-10 ${50+j*15}L330 ${97+j*8.500}v2.500L-10 ${54+j*15}Z`,"#ffffff1c")),seq(120,i=>{const X=i*47%326+2,j=i%6,Y=47+j*15+X*(.139-j*.02);return c(X,n1(Y),2.700,["#ffe066","#ff5fa8","#35d6c2","#ff9640","#fff","#8f6bff"][i*5%6])}),p("M-10 34 330 84v8L-10 44Z","#ffe066"),seq(17,i=>c(4+i*20,41+i*2.940,2.300,"#fff",`class="lampada g${i%3}"`)))).join("")
  +p("M470 150C480 40 560 12 600 78 640 12 720 40 730 150H706C700 70 650 50 612 122H588C550 50 500 70 494 150Z","#c23bd0")+p("M470 150C480 40 560 12 600 78 560 24 490 50 482 150Z","#fff3")+seq(9,i=>c(478+i*7,136-i*11,2.200,"#ffe066",`class="lampada g${i%3}"`)+c(722-i*7,136-i*11,2.200,"#ffe066",`class="lampada g${i%3}"`))
  +[370,830].map(x=>l(`M${x} 150V26`,"#2a0c48",5)+r(x-16,16,32,14,"#2a0c48",3)+seq(3,i=>c(x-9+i*9,23,3.600,"#fff3c0",`class="lampada g${i}"`)+c(x-9+i*9,23,9,"#fff3c0",`class="brilho g${i}"`))).join("")
  +povo("#1c0733",50,(i,x,y)=>i%4===0?seq(5,q=>`<path d="${PENA}" fill="${["#35d6c2","#ff5fa8","#ffe066","#ff9640","#8f6bff"][(q+i)%5]}" transform="translate(${x} ${y-11}) rotate(${-56+q*28}) scale(.75)"/>`):i%7===3?em(x+11,y-18,.32,P.pandeiro[2]):""),
 parada:()=>seq(24,i=>{const h=46+i*47%78,x=i*52-14,w=44;return r(x,150-h,w,h,i%2?"#2c1c5c":"#38246e")+seq(Math.floor(h/12),j=>r(x+5,155-h+j*12,w-10,6,ARC[j%6],1,`opacity="${i%3?.4:.8}"${i%3?"":` class="lampada g${j%3}"`}`))+(i%6===1?p(`M${x} ${150-h}h${w}l-${w/2}-16Z`,"#38246e"):"")})
  +g('opacity=".95"',ARC.map((f,i)=>p(`M330 ${92+i*6}q68-20 135 0t135 0 135 0 135 0v6.300q-67 20-135 0t-135 0-135 0-135 0Z`,f)).join(""))+l("M330 88V146M870 88V146","#e9e0ff",4)
  +povo("#1a0f38",52,(i,x,y)=>i%4===0?l(`M${x+11} ${y-12}v-20`,"#fff",1.400)+seq(6,q=>r(x+12,y-32+q*2,17,2.100,ARC[q])):i%7===2?l(`M${x-11} ${y-12}q-3-8 0-14`,"#fff8",1)+cora(x-11,y-42,.9,ARC[i%6]):""),
 jardim:t=>p("M0 96C180 44 330 104 560 76S980 44 1200 90V180H0Z","#2f7a56",'opacity=".8"')+em(880,92,.9,p("M-15 0-9-48H9L15 0Z","#fff3e0"),p("M-12-46 0-62 12-46Z","#e0709a"),g('transform="translate(0 -46)"',seq(4,i=>g(`transform="rotate(${i*90+20})"`,r(-1,-36,2,36,"#a8743c"),r(1,-35,9,24,"#ffffffcc",1))),c(0,0,3,"#a8743c")),r(-4,-12,8,12,"#a8743c",3))+[[90,98,"#ffb3d0"],[250,82,"#ffd0e2"],[400,96,"#e2b9ff"],[650,82,"#ffb3d0"],[1040,80,"#e2b9ff"],[1140,92,"#ffd0e2"]].map(([x,y,f],i)=>em(x,y+8,.85,l("M0 4V-20","#7a5236",5),galhada(0,-34,1,"#fff6",f),c(-12,-30,2.500,"#ffe89a"),c(8,-38,2.500,"#8fd8ff"),c(2,-26,2.500,"#ffe89a"))).join("")+casa(520,88,.95,"#fff0d8","#d9709a")+p("M0 126C240 92 480 134 700 116S1060 100 1200 122V180H0Z","#3f9060")+cerca("#fff8ee"),
 estufa:()=>p("M0 92C200 40 360 96 580 70S1000 40 1200 84V180H0Z","#4a3a5c",'opacity=".8"')+p("M0 112C240 76 480 124 700 104S1060 88 1200 108V180H0Z","#3f6448")+em(600,140,1.050,p("M-62 0V-46C-62-90 62-90 62-46V0Z","#dff3f033"),l("M-62 0V-46C-62-90 62-90 62-46V0M-62-46H62M-31 0V-72M0 0V-79M31 0V-72","#f3efe6",3),[[-46,-8],[-20,-8],[16,-8],[46,-8]].map(([x,y],i)=>flor(x,y-12,1.800,["#ff7fa6","#ffc37a","#fff","#ffd0dc"][i])+l(`M${x} ${y-8}V0`,"#5aa05c",2.500)).join(""))+casa(230,116,1.300,"#fff0e4","#b8486c")+casa(975,112,1.150,"#ffe3d0","#b8486c")+[70,130,350,420,800,860,1090,1150].map((x,i)=>em(x,134,1,p("M0 0C-14-12-12-46 0-62 12-46 14-12 0 0Z",i%2?"#2f6e3e":"#3f8a4e"))).join("")+[300,480,720,900].map((x,i)=>em(x,146,1,l("M-24 0V-34C-24-62 24-62 24-34V0","#f3efe6",4),seq(9,q=>flor(-24*Math.cos(q*.39),-34-21*Math.sin(q*.39),.95,["#ff7fa6","#fff","#ffc37a"][(q+i)%3])))).join("")+cerca("#f3e6e0"),
 mirante:()=>p("M0 92C200 44 360 104 580 74S1000 40 1200 88V180H0Z","#4a0f28",'opacity=".85"')+em(600,146,1.150,p("M-32 0C-14-34-8-70-3-112H3C8-70 14-34 32 0H18C12-16-12-16-18 0Z","#8c2a48"),l("M-19-26H19M-10-56H10","#ffb8c6",3),l("M-24-6 13-46M24-6-13-46M-9-56 6-84M9-56-6-84","#c85a78",1.500),seq(8,i=>c(-24+i*3,-8-i*13,1.800,"#ffe0a8",`class="lampada g${i%3}"`)+c(24-i*3,-8-i*13,1.800,"#ffe0a8",`class="lampada g${i%3}"`)),cora(0,-130,1,"#ff5b78"))+roda(205,86,1.200,"#c85a78",["#ff5b78","#ffb8c6","#fff"])+[[60,.9],[340,1],[430,.8],[770,.9],[860,1.100],[1090,1],[1160,.8]].map(([x,s],i)=>em(x,142,s,l("M0 2V-34","#5c2418",5),p(CORA,i%2?"#e8345a":"#c8203c",'transform="translate(0 -70) scale(2.600)"'),p("M-8 4.500A3 3 0 0 1-4.500 2","none",'stroke="#fff8" stroke-width="1.300" stroke-linecap="round" transform="translate(0 -70) scale(2.600)"'))).join("")+casa(960,142,1.100,"#7a2440","#4a0f22")+casa(1020,146,.9,"#8c2a48","#4a0f22")+[290,500,700,920].map((x,i)=>l(`M${x} 150V104`,"#2c0812",3)+c(x,99,16,"#ffd9a0",`class="brilho g${i%3}"`)+c(x,99,5,"#ffe9c0",`class="lampada g${i%3}"`)).join(""),
 arraial:()=>p("M0 88C110 40 190 50 270 84 340 30 420 24 500 78 590 44 660 48 740 84 830 30 930 34 1000 80 1080 50 1150 54 1200 76V180H0Z","#2c1a44")+p("M0 118C160 82 280 114 420 106S700 84 860 112 1100 96 1200 114V180H0Z","#3c2030")+em(600,146,1.080,P.capela[2])+[[90,"#3f8fc0","#a8482c"],[200,"#f0c050","#a8482c"],[330,"#d9709a","#8c3a24"],[440,"#5aa870","#a8482c"],[770,"#f0c050","#8c3a24"],[880,"#3f8fc0","#a8482c"],[1000,"#e07a4c","#8c3a24"],[1120,"#5aa870","#a8482c"]].map(([x,f,te],i)=>casa(x,148,1.150-i%2*.15,f,te)).join("")+[20,270,520,680,930,1180].map((x,i,L)=>l(`M${x} 150V52`,"#8f5530",4)+(L[i+1]?bandeirola(x,54,L[i+1],54,["#f0503c","#ffc93d","#3f9be0","#46b56a","#f58ac0","#fff"],14)+seq(5,q=>c(x+(q+.5)*(L[i+1]-x)/5,72-Math.abs(q-2)*2,7,"#ffc861",`class="brilho g${q%3}"`)+c(x+(q+.5)*(L[i+1]-x)/5,72-Math.abs(q-2)*2,2.600,"#fff0c0",`class="lampada g${q%3}"`)):"")).join("")+povo("#1a0e1c",26,(i,x,y)=>i%2?o(x,y-13,9,2.500,"#d9a441")+p(`M${x-5} ${y-13}q5-9 10 0Z`,"#edc268"):""),
 lago:()=>seq(7,i=>{const x=i*190-20,h=70+i*31%36;return p(`M${x-130} 130L${x} ${130-h}L${x+130} 130Z`,i%2?"#24507a":"#1c4068")+p(`M${x} ${130-h}l${26} ${h*.2}-10-3-8 8-9-7-8 6-8-6-9 4Z`,"#e6f1fa")})+r(0,118,1200,34,"#2f7ab0")+l(seq(22,i=>`M${i*56+8} ${124+i*7%22}h${18+i*5%22}`),"#8cc4ff",1.800,'opacity=".7"')+seq(26,i=>i>8&&i<17?"":pinheiro(i*48,132+i*5%8,.8+i*7%5*.14,i%2?"#12402f":"#185440"))+em(330,142,1.250,r(-30,-28,60,28,"#8f5e38"),l("M-30-22H30M-30-15H30M-30-8H30","#6e4424",1.400),p("M-38-26 0-56 38-26Z","#5a2f1c"),r(-6,-18,12,18,"#4a2814"),r(-23,-21,11,10,"#ffdb9a",1,'class="lampada g0"'),r(12,-21,11,10,"#ffdb9a",1,'class="lampada g1"'),fumaca(20,-60))+l("M560 140H760","#a8743c",6)+l("M570 140V152M620 140V154M670 140V154M720 140V152","#7a5028",4)+em(850,136,.75,P.barco[2])+em(645,137,.62,l("M0 0V-16M0-16h12v14","#1e3a5a",6),c(0,-34,7,"#8a5636"),p("M-6-28H8L10-12H-6Z","#c8402c"),o(1,-39,12,2.600,"#d9a441"),p("M-6-39q7-10 13 0Z","#edc268"),l("M8-24 40-52 62-20","#d9c090",1.600),l("M62-20V0","#fff8",1)),
 rio:()=>p("M0 110C70 104 110 60 170 58 230 58 250 104 330 100 400 40 452 14 480 14 520 14 552 70 620 100 690 84 730 90 780 98 800 40 836 18 862 18 900 20 912 70 930 100 1010 74 1080 60 1200 88V160H0Z","#0f5a3c")+p("M780 98C800 40 836 18 862 18 850 36 846 70 850 100ZM400 62C430 26 460 14 480 14 470 40 440 70 430 100Z","#fff1")+em(480,16,1,r(-3.500,-3,7,5,"#dfe8e0"),p("M-3-1V-20H-17V-24H17V-20H3V-1Z","#f3f7f0"),c(0,-27,3,"#f3f7f0"))+l("M730 92Q800 46 858 20","#dfe8e0",1.400)+em(796,56,1,r(-8,0,16,9,"#ffd92e",2),r(-6,2,12,4,"#23489e"),l("M0 0v-4","#dfe8e0",1.500))+r(0,108,1200,42,"#1f6fa8")+l(seq(20,i=>`M${i*61+9} ${114+i*7%22}h${16+i*5%22}`),"#9fd6ff",1.600,'opacity=".7"')+em(640,128,.6,P.barco[2])+em(250,126,.45,P.barco[2])+seq(16,i=>coqueiro(i*78+10,150,.75+i*5%4*.12,i%2?"#0c4a2c":"#126a3c"))+seq(30,i=>p(FOLHA,i%2?"#148a48":"#0f6a38",`transform="translate(${i*41} 154) rotate(${-34+i*29%68}) scale(${1.500+i%3*.4})"`)),
 parque:()=>p("M0 104C180 56 330 110 560 86S980 58 1200 96V180H0Z","#256a78",'opacity=".8"')+roda(250,84,1.300,"#fff",["#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff"])+[[600,1.250,"#ff5f57"],[980,1,"#4aa3ff"]].map(([x,s,f])=>em(x,146,s,p("M-52-40H52V0H-52Z","#fff"),seq(5,i=>r(-52+i*23,-40,11.500,40,f)),p("M-60-40C-30-50-8-66 0-90 8-66 30-50 60-40Z",f),p("M-28-40C-14-54-4-70 0-90 2-70 2-52 0-40ZM30-40C20-54 8-68 0-90 14-66 34-48 60-40Z","#fff"),seq(9,i=>c(-56+i*14,-37,7,i%2?"#ffd43d":f)),p("M-12 0V-20Q0-32 12-20V0Z","#5a2a6a"),l("M0-90v-14","#fff",2),p("M0-104h14l-4 4 4 4H0Z","#ffd43d"))).join("")
  +l("M690 146C700 60 740 40 770 90S820 146 850 80 900 60 915 146","#ffb340",5)+l("M690 146C700 60 740 40 770 90S820 146 850 80 900 60 915 146","#fff8",1.500,'stroke-dasharray="3 5"')+l("M715 74V150M745 56V150M785 114V150M850 80V150M880 72V150","#ffffff88",2)+[[728,58,-30],[742,54,-2],[756,62,34]].map(([x,y,a],i)=>gi(a,x,y,r(x-7,y-10,14,9,["#ff5f57","#4aa3ff","#46c46f"][i],3))).join("")
  +[60,400,1110].map((x,i)=>em(x,148,1,l("M0 0V-70","#fff",3),r(-24,-30,48,30,["#ff9ac0","#ffd43d","#8fe0c0"][i],2),seq(6,q=>p(`M${-27+q*9}-40h9v9a4.500 4.500 0 0 1-9 0Z`,q%2?"#fff":"#ff5f57")),r(-27,-43,54,5,"#ff5f57",2))).join("")+l("M0 40Q200 90 400 78M400 78Q500 70 600 32M600 32Q800 110 1110 78","#fff8",1.200)+seq(24,i=>{const x=20+i*46,y=x<400?40+x*.17-Math.sin(x/400*3.14)*-8:x<600?80-(x-400)*.23:x<1110?36+Math.sin((x-600)/510*3.14)*34+(x-600)*.075:80;return c(x,n1(y),3,["#ff5f57","#ffd43d","#46c46f","#4aa3ff"][i%4],`class="lampada g${i%3}"`)}),
 cemiterio:()=>p("M0 96C110 40 190 50 270 88 340 20 420 14 500 82 590 48 660 52 740 90 830 22 930 26 1000 84 1080 50 1150 54 1200 80V180H0Z","#241038")+em(600,118,1,p("M-70 0V-52H-58V-60H-50V-52H-42V-78L-30-100-18-78V-44H-8V-60L0-78 8-60V-44H20V-88L34-112 48-88V-40H58V-48H66V-40H76V0Z","#150820"),seq(9,i=>r([-62,-34,-34,-3,30,30,-50,40,62][i],[-40,-70,-50,-40,-80,-58,-22,-26,-26][i],6,10,"#ffc24d",3,`class="lampada g${i%3}"`)))+seq(11,i=>em(i*118+14,146,.9+i%3*.18,l("M0 0C-3-24 4-44 0-66M0-36C-14-44-18-54-28-58M-16-48-20-66M0-46C12-52 18-62 30-64M14-54 24-74M0-66-8-88M0-64 10-90","#120719",5)))+seq(3,i=>g('opacity=".16"',o(200+i*400,128+i*5%9,240,12,"#c9a8ff")))+l("M0 124H1200M0 142H1200","#0f0617",2.500)+l(seq(80,i=>`M${i*15+4} 152V${116-i%2*4}`),"#0f0617",2.500)+seq(80,i=>i%2?p(`M${i*15+1} 112l3-6 3 6Z`,"#0f0617"):"")+seq(12,i=>c(48+i*100,100+i*17%26,1.900,"#ffe066",`class="lampada g${i%3}"`)+c(55+i*100,100+i*17%26,1.900,"#ffe066",`class="lampada g${i%3}"`)),
 quilombo:()=>p("M0 92C110 36 190 40 270 80 350 20 450 12 540 74 640 30 720 34 800 80 900 26 1000 28 1080 76 1130 56 1170 58 1200 70V180H0Z","#5c2a18",'opacity=".9"')+p("M0 114C160 80 280 112 420 104S700 82 860 110 1100 94 1200 112V180H0Z","#2f4a2c")+seq(9,i=>coqueiro(i*146+30,140,1+i%3*.15,"#1c3a22"))+[110,240,420,560,700,860,1010,1130].map((x,i)=>em(x,148,1.150-i%2*.2,r(-22,-28,44,28,i%2?"#b8703c":"#a85c30",2),l("M-22-20H22M-22-10H22","#8a4522",1.200),p("M-34-24C-20-34-8-50 0-58 8-50 20-34 34-24L28-20 22-24 14-19 6-24-2-19-10-24-18-19-26-23Z","#d9a24a"),l("M-22-30-4-52M-8-28-1-54M8-28 1-54M22-30 4-52","#a8742c",1.500),r(-6,-18,12,18,"#4a2010",2),p("M-17-17h7v8h-7ZM10-17h7v8h-7Z","#ffc94d",'class="lampada g1"'))).join("")+em(640,150,.75,P.fogueira[2])+em(330,150,.75,P.fogueira[2])+r(0,146,1200,3,"#e0a521")+seq(75,i=>p(`M${i*16} 158l8-9 8 9Z`,["#c8402c","#ffc94d","#2f8f52","#f3e3c0"][i%4])),
 mar:(ant=>t=>p("M40 70C70 40 100 20 130 20 160 22 176 52 190 70ZM860 70C900 44 930 34 960 40 1000 24 1040 40 1080 70Z","#1f7a68")+p("M130 20C160 22 176 52 190 70H140C146 50 142 34 130 20Z","#fff2")+[70,170,900,1040].map(x=>coqueiro(x,66,.4,"#0f5a48")).join("")+ant(t)+em(600,84,.62,P.barco[2])+seq(5,i=>em(150+i*230,112+i%2*8,.34,P.flamingo[2]))+p("M0 140C100 130 200 146 300 138S500 130 600 140 800 130 900 138 1100 132 1200 140V150H0Z","#fff",'opacity=".75"'))(FUNDO.mar)});

/* ---------- ceu proprio de cada tema, por tras de tudo ---------- */
const ramo=(k,cs,f1="#2f7a42")=>em(0,0,k,l("M-10-6C40 30 90 40 170 34M50 22C70 50 90 66 128 78M96 36C120 20 140 12 168 4","#5a3a22",5),seq(16,i=>p(FOLHA,i%2?f1:"#56a862",`transform="translate(${20+i*10} ${20+i*13%40}) rotate(${i*67}) scale(.8)"`)),seq(13,i=>flor([30,58,84,110,140,168,76,100,126,122,146,168,48][i],[20,30,36,40,38,34,52,66,78,24,14,4,12][i],1.600+i%3*.3,cs[i%cs.length])));
const CEU={
 anonovo:(w,h)=>[[.47,.4,1,"#ffd977"],[.52,.12,.75,"#ff9ac0"],[.66,.3,.9,"#8cc4ff"],[.93,.42,1.100,"#ffd977"],[.24,.62,.8,"#9af0c0"]].map(([x,y,s,f],k)=>em(n1(w*x),n1(h*y),s,g(`class="lampada g${k%3}" opacity=".5"`,l(seq(18,i=>`M${n1(24*Math.cos(i*.349))} ${n1(24*Math.sin(i*.349))}L${n1((54+i%2*14)*Math.cos(i*.349))} ${n1((54+i%2*14)*Math.sin(i*.349))}`),f,1.800),seq(18,i=>c(n1((60+i%2*14)*Math.cos(i*.349)),n1((60+i%2*14)*Math.sin(i*.349)),2.200,"#fff"))))).join(""),
 carnaval:(w,h)=>seq(6,i=>p(`M${n1(w*(.1+i*.16))} ${h}L${n1(w*(.1+i*.16)+(i%2?-1:1)*w*.2-70)} -10h150Z`,["#ff5fa8","#35d6c2","#ffe066","#8f6bff","#ff9640","#35d6c2"][i],'opacity=".1"'))+(w>800?[.445,.6,.99]:[.02,.98]).map((x,j)=>{let d=`M${n1(w*x)} -5`;for(let i=0;i<14+j*5;i++)d+=`q${i%2?-26:26} 9 0 18`;return l(d,["#ffe066","#ff5fa8","#35d6c2","#ff9640"][j],5,'opacity=".42"')}).join("")+(w>800?em(w*.5,214,1.300,g('opacity=".9"',P.mascara[2])):""),
 pascoa:(w,h)=>em(w>800?w*.5:w*.7,130,1,c(0,0,90,"#ffe9a0",'opacity=".08"'),c(0,0,60,"#ffe9a0",'opacity=".12"'),c(0,0,38,"#ffe9a0",'opacity=".5"'))+seq(4,i=>g('opacity=".35"',nuvem(n1(w*(.24+i*.22)),90+i*53%110,1.300+i%2*.5)))+(w>800?em(w*.6,30,.9,ramo(1,["#ffc2d9","#fff","#e2b9ff"])):""),
 maes:(w,h)=>(w>800?em(w*.6,26,.85,ramo(1,["#ff7fa6","#ffd0dc","#fff"])):"")+`<g transform="translate(${w+6} ${n1(h*(w>800?.5:.62))}) scale(-1 1)">${ramo(1.100,["#ff9ebb","#fff","#ffc37a"])}</g>`+seq(4,i=>em(n1(w*(.26+i*.19)),n1(h*(.2+i*.17%.4)),.8,P.borboleta[2])),
 namorados:(w,h)=>em(w>800?w*.54:w*.62,w>800?126:h*.1,w>800?.72:.6,g('opacity=".14"',p(CORA,"#ff5b78",'transform="translate(0 -40) scale(9)"')),g('opacity=".3"',p(CORA,"#ff5b78",'transform="translate(0 -12) scale(6.500)"')),p(CORA,"#ffd0d8",'transform="translate(0 6) scale(4.600)"'),p("M-8 4.500A3 3 0 0 1-4.500 2","none",'stroke="#fff" stroke-width="1" stroke-linecap="round" transform="translate(0 6) scale(4.600)"'))+seq(12,i=>cora(n1(w*(i*.137%1)),n1(h*(.1+i*.23%.6)),.5+i%3*.25,i%2?"#ff5b7866":"#ffb8c655")),
 junina:(w,h)=>[[.42,.2,1.250],[.62,.1,.8],[.3,.34,.7],[.97,.4,1.100],[.2,.75,.8]].map(([x,y,s])=>em(n1(w*x),n1(h*y+50),s,P.balaojunino[2])).join(""),
 orgulho:(w,h)=>{const R=Math.min(w*.5,760);return g('opacity=".34"',ARC.map((f,i)=>l(`M${n1(w*.56-R+i*17)} ${n1(h*.98)}A${n1(R-i*17)} ${n1(R-i*17)} 0 0 1 ${n1(w*.56+R-i*17)} ${n1(h*.98)}`,f,17.500,'style="stroke-linecap:butt"')).join(""))+seq(5,i=>g('opacity=".5"',nuvem(n1(w*(.2+i*.19)),n1(h*(.16+i*.29%.5)),1+i%3*.4,["#ffd0e2","#e2d0ff","#d0eaff"][i%3])))},
 pais:(w,h)=>seq(4,i=>g('opacity=".3"',nuvem(n1(w*(.24+i*.23)),90+i*67%150,1.200+i%2*.6)))+l(seq(6,i=>{const x=n1(w*(.36+i*.035)),y=70+i*23%50;return`M${x-9} ${y-4}q5-5 9 2 4-7 9-2`}),"#fff9",2),
 independencia:(w,h)=>em(w>800?w*.535:w*.6,w>800?110:h*.1,.95,[[0,-60,1.300],[4,62,1.400],[-44,-4,1.100],[42,-12,1.200],[18,18,.6]].map(([x,y,s],i)=>c(x,y,11*s,"#fff",`class="brilho g${i%3}"`)+est(x,y,s,"#fff")).join(""))+seq(4,i=>g('opacity=".2"',nuvem(n1(w*(.2+i*.25)),100+i*71%160,1.400))),
 criancas:(w,h)=>seq(5,i=>g('opacity=".4"',nuvem(n1(w*(.22+i*.2)),80+i*67%190,1.200+i%2*.6)))+[[.48,.2,1.100,0],[.24,.5,.8,1],[.97,.45,1,2],[.61,.09,.6,3]].map(([x,y,s,k])=>em(n1(w*x),n1(h*y),s,p("M0-54C34-54 40-18 14 10H-14C-40-18-34-54 0-54Z",["#ff5f57","#4aa3ff","#c77dff","#46c46f"][k]),p("M0-54C14-54 16-18 6 10H-6C-16-18-14-54 0-54Z","#ffd43d"),p("M-35-24Q0-12 35-24L31-14Q0-3-31-14Z","#fff"),l("M-12 10-7 24M12 10 7 24","#fff9",1.300),r(-8,24,16,11,"#a8743c",2),c(-3,22,3.500,"#8a5636"),c(4,22,3.500,"#e8bf94"))).join(""),
 bruxas:(w,h)=>`<g transform="translate(${w} 0) scale(${w>800?-6:-4} ${w>800?6:4})" opacity=".45">${teia(1,"#fff8")}</g>`+seq(5,i=>g('opacity=".22"',o(n1(w*(.2+i*.2)),n1(h*(.16+i*.13%.5)),150,13,"#b98cff")))+l(`M${n1(w*.27)} 0V${n1(h*.3)}`,"#fff8",1.300)+em(n1(w*.27),n1(h*.3-24),1.700,g("",NO.aranha())),
 consciencia:(w,h)=>seq(26,i=>g(`opacity=".5" transform="translate(${n1(w-16)} ${i*36+20})"`,p("M0-16 14 0 0 16-14 0Z",["#c8402c","#e0a521","#2f8f52"][i%3]),p("M0-8 7 0 0 8-7 0Z","#1a0f0a"),c(0,0,2.500,"#ffc94d")))+l(seq(7,i=>{const x=n1(w*(.32+i*.03)),y=80+i*31%60;return`M${x-9} ${y-4}q5-5 9 2 4-7 9-2`}),"#ffc94daa",2),
 verao:(w,h)=>`<g transform="translate(${w+8} ${n1(h*.36)})">${seq(5,i=>g(`transform="rotate(${118+i*24}) scale(${w>800?2.700:1.700})"`,p("M0 0C10-12 12-44 0-70-12-44-10-12 0 0Z",i%2?"#1f8a5a":"#2fa86c"),l("M0-2V-64","#8fe0a8",1),l(seq(6,j=>`M0 ${-14-j*8}l9-5M0 ${-14-j*8}l-9-5`),"#0f5a3c",1.200)))}</g>`+seq(4,i=>g('opacity=".4"',nuvem(n1(w*(.22+i*.2)),80+i*59%130,1.200+i%2*.5)))};

/* ---------- moldura da foto na entrada ---------- */
function anel(t){const R=(n,r0,f)=>seq(n,i=>g(`transform="translate(80 80) rotate(${n1(i*360/n)}) translate(0 ${-r0})"`,f(i))),fl=(a,b,cs)=>c(80,80,64,"none",`stroke="${a}" stroke-width="7"`)+R(34,60,i=>p(FOLHA,i%2?a:b,`transform="rotate(${i%2?50:-40}) scale(.85)"`))+R(12,64,i=>flor(0,0,i%2?1.500:1.050,cs[i%cs.length]));
 const A={
  anonovo:()=>R(44,58,i=>l("M0 0V-15",i%2?"#ffe9a0":"#c8962c",2.500))+R(10,65,i=>est(0,0,i%2?1:.6,i%2?"#ffd34d":"#fff")),
  carnaval:()=>R(26,56,i=>p(PENA,["#35d6c2","#ff5fa8","#ffe066","#8f6bff","#ff9640"][i%5],'transform="scale(1.350)"')+l("M0-3V-21","#fff6",1))+c(80,80,60,"none",'stroke="#7a1fa8" stroke-width="7"')+R(24,60,i=>c(0,0,1.900,i%2?"#ffe066":"#fff")),
  pascoa:()=>fl("#3f9a55","#86d98a",["#ffc2d9","#fff","#ffe89a","#e2b9ff"]),maes:()=>fl("#2f6e3e","#74bd6c",["#ff7fa6","#fff","#ffc37a"]),independencia:()=>fl("#0f6a34","#2fb562",["#ffd92e","#ffe98a","#5a8ff0"]),verao:()=>fl("#1f8a48","#4fc07c",["#ff6f8f","#ffe08a","#fff"]),
  namorados:()=>R(30,65,()=>c(0,0,7.500,"#fff")+c(0,-3.500,1.700,"#e8345a"))+c(80,80,60,"none",'stroke="#d3203f" stroke-width="6"')+R(10,72,i=>cora(0,-6,i%2?.75:1,i%2?"#ffb8c6":"#ff4467")),
  junina:()=>R(64,58,i=>l("M0 0V"+(-9-i*5%7),i%2?"#f5d27a":"#c8923a",3))+R(18,62,i=>p("M-5-1H5V-14L0-9-5-14Z",["#f0503c","#ffc93d","#3f9be0","#46b56a","#f58ac0","#fff"][i%6]))+c(80,80,60,"none",'stroke="#c8302c" stroke-width="5"'),
  orgulho:()=>ARC.map((f,i)=>c(80,80,75-i*3,"none",`stroke="${f}" stroke-width="3.400"`)).join("")+R(8,67,i=>i%2?est(0,0,.7,"#fff"):cora(0,-7,.8,"#fff")),
  pais:()=>c(80,80,65,"none",'stroke="#2f6ca8" stroke-width="13"')+c(80,80,69,"none",'stroke="#ffc861" stroke-width="1.500" stroke-dasharray="5 4"')+c(80,80,61,"none",'stroke="#ffc861" stroke-width="1.500" stroke-dasharray="5 4"')+R(6,65,()=>c(0,0,4,"#d99a2c")+c(-1,-1,1.500,"#fff3c8"))+em(80,152,.9,P.bigode[2].slice(P.bigode[2].lastIndexOf("<path"))),
  criancas:()=>R(16,57,i=>{const f=["#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff","#ff9a3c"][i%6];return r(-12.500,-13,25,14,f,2)+r(-8,-17,6,5,f,1)+r(2,-17,6,5,f,1)}),
  bruxas:()=>R(22,57,i=>p(`M-9 2Q-8-${8+i*5%7} 0-${11+i*7%10} 8-${8+i*3%7} 9 2Z`,"#6fe05a"))+c(80,80,59,"none",'stroke="#2f8a2a" stroke-width="6"')+em(24,142,.42,P.abobora[2])+em(136,142,.42,P.abobora[2])+em(80,162,.5,P.abobora[2]),
  consciencia:()=>c(80,80,65,"none",'stroke="#1a0f0a" stroke-width="14"')+R(32,65,i=>p("M-5 5H5L0-5Z",["#c8402c","#ffc94d","#2f8f52","#f3e3c0"][i%4]))+c(80,80,73,"none",'stroke="#e0a521" stroke-width="2.500"')+c(80,80,58,"none",'stroke="#e0a521" stroke-width="2.500"')};
 return A[t]?A[t]():""}
return{borda,recheio,anel,P,T,ilustra,topo,chao,astros,no:(t,f)=>NO[T[t].no](f),tem:t=>!!T[t]}})();
FIM_MVOS_ARQUIVO
cat > "$PASTA/extras.js" <<'FIM_MVOS_ARQUIVO'
"use strict";
/* MV OS 2.0: busca rapida, notas, musica, desenhos dos temas, rotinas e relatorio. Usa as funcoes do app.js, por isso nada roda antes de ele carregar */

/* ---------- busca rapida ---------- */
const semAcento=t=>t.normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();
function comandos(){
 const vai=(h,antes)=>()=>{fechar();antes?.();location.hash===h?mostrar():location.hash=h},aj=k=>vai("#ajustes",()=>aba=k),l=[];
 for(const[k,n,i]of SECOES)if(!membro()||!SO_DONO.includes(k))l.push([n,"Ir pra",i,vai("#"+k)]);
 for(const a of listaApps())if(!a.off)l.push([a.nome,"Abrir",a.icone||"elo",a.jan?vai("#abrir/"+a.jan):()=>{fechar();window.open(a.ir,"_blank","noopener,noreferrer")}]);
 l.push(["Nova nota","Criar","notas",()=>{fechar();editarNota()}],["Enviar arquivos","Fazer","enviar",()=>{fechar();P="";$("escolher").click()}],["Lixeira","Ir pra","lixo",vai("#arquivos/.lixeira")],
  [epocaAtual()?"Desligar o tema de época":"Ligar o tema de época","Fazer","pincel",()=>{fechar();salvarVisual({epoca:epocaAtual()?"desligado":"auto"})}],
  [V.modo==="claro"?"Modo escuro":"Modo claro","Fazer","pincel",()=>{fechar();salvarVisual({modo:V.modo==="claro"?"escuro":"claro"})}]);
 for(const[k,n]of ABAS)if(!membro()||["visual","sistema"].includes(k))l.push([n,"Ajustes","ajustes",aj(k)]);
 if(!membro())l.push(["Procurar atualização","Ajustes","recarregar",aj("sistema")],["Relatório de problema","Ajustes","escudo",()=>{fechar();relatorio()}],["Voltar pra versão anterior","Ajustes","volta",aj("sistema")]);
 return l}
function buscaRapida(){
 if(!E||$("painel").hidden)return;const base=comandos(),campoB=el("input.busca",{type:"search",placeholder:"Apps, telas, ajustes e arquivos","aria-label":"Buscar no MV OS",autocomplete:"off"}),lista=el("div.achados",{role:"listbox"});let arqs=[],vez=0,foco=0,t;
 const linhas=()=>{const q=semAcento(campoB.value.trim()),ps=q.split(/\s+/);
  const nota=x=>{const n=semAcento(x[0]);return n.startsWith(q)?0:n.includes(" "+q)?1:2};
  return[...(q?base.filter(x=>ps.every(p=>semAcento(x[0]+" "+x[1]).includes(p))).sort((a,b)=>nota(a)-nota(b)):base).slice(0,q?7:9),
   ...arqs.slice(0,12).map(i=>[i.nome,i.p.split("/").slice(0,-1).join(" / ")||"Meus arquivos",i.tipo,()=>{fechar();i.pasta?irPara(i.p):EXT_MUSICA.test(i.nome)?tocarLista([i],0):ver({...i,fixa:true})}])]};
 const pinta=()=>{const l=linhas();foco=Math.min(foco,Math.max(0,l.length-1));lista.replaceChildren(...l.length?l.map(([n,s,i,f],k)=>el("button"+(k===foco?".on":""),{type:"button",role:"option","aria-selected":k===foco,onclick:f},ic(i),el("span",{},n),el("small",{},s))):[el("p.sub",{},campoB.value.trim().length<2?"Escreve pelo menos 2 letras pra procurar nos arquivos.":"Nada com esse nome.")]);lista.querySelector(".on")?.scrollIntoView({block:"nearest"})};
 campoB.oninput=()=>{foco=0;arqs=[];pinta();clearTimeout(t);const q=campoB.value.trim(),eu=++vez;if(q.length>1)t=setTimeout(()=>api("buscar?q="+encodeURIComponent(q)).then(r=>{if(eu===vez&&campoB.isConnected){arqs=r;pinta()}},()=>{}),260)};
 campoB.onkeydown=e=>{const l=linhas();if(e.key==="ArrowDown"||e.key==="ArrowUp"){e.preventDefault();foco=(foco+(e.key==="ArrowDown"?1:-1)+l.length)%(l.length||1);pinta()}else if(e.key==="Enter"){e.preventDefault();l[foco]?.[3]()}};
 abrir(false,el("div.corpo.rapida",{},el("h2",{},"Buscar"),campoB,lista,el("div.acoes",{},cancelar("Fechar"))));pinta();campoB.focus()}
document.addEventListener("keydown",e=>{if((e.ctrlKey||e.metaKey)&&!e.altKey&&!e.shiftKey&&e.key.toLowerCase()==="k"){e.preventDefault();if(!$("caixa").open)buscaRapida()}});

/* ---------- notas ---------- */
const CORES_NOTA=["","#8a5a1a","#a23b4a","#2f7d52","#2f6299","#6f4a9c","#a34f7a"];
const quandoNota=s=>new Date(s*1000).toLocaleString("pt-BR",{weekday:"short",day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"});
let notas=[];
async function verNotas(id){const r=await api("notas");notas=r.notas;desenharNotas();if(id){history.replaceState(null,"","#notas");const n=notas.find(x=>x.id===id);n?editarNota(n):avisar("Essa nota não existe mais.")}}
function desenharNotas(q=""){
 const s=semAcento(q),l=notas.filter(n=>!s||semAcento([n.titulo,n.texto,...n.itens.map(i=>i.t)].join(" ")).includes(s)),busca=el("input.busca",{type:"search",placeholder:"Buscar nas notas","aria-label":"Buscar nas notas"});
 const grade=l=>l.length?el("div.notas",{},l.map(n=>cartaoNota(n))):el("div.vidro.vazio",{},"Nenhuma nota com isso.");
 busca.oninput=()=>{const z=semAcento(busca.value.trim());$("gradeNotas").replaceChildren(grade(notas.filter(n=>semAcento([n.titulo,n.texto,...n.itens.map(i=>i.t)].join(" ")).includes(z))))};
 pagina(el("div.topo",{},el("div",{},el("h1",{},"Notas"),el("p.sub",{},notas.length?plural(notas.length,"nota","notas"):"Ideias, listas e lembretes")),notas.length>3&&busca,el("button.botao.forte.fab",{onclick:()=>editarNota()},ic("mais"),"Nova nota")),
  notas.length?el("div",{id:"gradeNotas"},grade(l)):el("div.vidro.convite.alto",{},ic("notas"),el("p",{},"Nenhuma nota ainda. Guarda uma ideia, uma lista ou um lembrete com hora."),el("button.botao.forte",{onclick:()=>editarNota()},"Escrever a primeira")))}
async function marcarItem(n,i,f){const t=n.itens[i].t,r=await tentar(()=>api("notas",{acao:"marcar",id:n.id,i,t,f}));if(r){notas=r.notas;if(vista==="notas")desenharNotas();else atualizar()}else if(vista==="notas")verNotas()}
function cartaoNota(n,curta){const abre=()=>curta?location.hash="notas/"+n.id:editarNota(n),tem=n.lista&&n.itens.length;
 return el("article.nota"+(curta?".curta":".vidro"),{style:n.cor?{"--tinta":n.cor}:{},"data-cor":n.cor?1:0},
  el("button.abrenota",{onclick:abre,"aria-label":"Abrir nota "+(n.titulo||n.texto.slice(0,40)||"sem título")},n.titulo&&el("b",{},n.titulo),!n.lista&&n.texto&&el("p",{},n.texto.length>420?n.texto.slice(0,420)+"…":n.texto)),
  tem&&el("div.itens",{},n.itens.slice(0,curta?3:8).map((x,i)=>el("label.check"+(x.f?".feito":""),{},el("input",{type:"checkbox",checked:x.f,onchange:e=>marcarItem(n,i,e.target.checked)}),el("span",{},x.t))),(n.n??n.itens.length)>(curta?3:8)&&el("small",{},`e mais ${(n.n??n.itens.length)-(curta?3:8)}`)),
  (n.fixa||n.lembrete>0)&&el("small.pes",{},n.fixa&&el("span",{},ic("alfinete"),"Fixada"),n.lembrete>0&&el("span",{},ic("sino"),quandoNota(n.lembrete))))}
function editarNota(n){
 const o=n||{titulo:"",texto:"",itens:[],lista:false,cor:"",fixa:false,lembrete:0};let cor=o.cor,lista=o.lista;
 const ti=el("input",{value:o.titulo,maxLength:120,placeholder:"Título","aria-label":"Título"}),tx=el("textarea.texto",{rows:8,maxLength:20000,placeholder:"Escreve aqui","aria-label":"Texto"});tx.value=o.lista?"":o.texto;
 const cx=el("div.itens.edita"),fixa=el("input",{type:"checkbox",checked:o.fixa}),lz=x=>String(x).padStart(2,"0"),local=s=>{const d=new Date(s*1000);return`${d.getFullYear()}-${lz(d.getMonth()+1)}-${lz(d.getDate())}T${lz(d.getHours())}:${lz(d.getMinutes())}`},lem=campo("Lembrar em (opcional)",{type:"datetime-local",value:o.lembrete?local(o.lembrete):""});
 const linha=(t="",f=false)=>{const c=el("input",{type:"checkbox",checked:f,"aria-label":"Feito"}),i=el("input",{value:t,maxLength:300,placeholder:"Item","aria-label":"Item"}),d=el("div",{},c,i,el("button.botao.leve",{type:"button","aria-label":"Tirar item",onclick:()=>d.remove()},ic("fechar")));i.onkeydown=e=>{if(e.key==="Enter"){e.preventDefault();const x=linha();d.after(x);x.children[1].focus()}else if(e.key==="Backspace"&&!i.value&&cx.children.length>1){e.preventDefault();const a=d.previousElementSibling||d.nextElementSibling;d.remove();a.children[1].focus()}};return d};
 const mais=el("button.botao",{type:"button",style:{justifySelf:"start"},onclick:()=>{const x=linha();cx.append(x);x.children[1].focus()}},ic("mais"),"Item"),itens=()=>[...cx.children].map(d=>({t:d.children[1].value,f:d.children[0].checked}));
 const tipos=el("div.temas"),pinta=()=>{tx.hidden=lista;cx.hidden=mais.hidden=!lista;tipos.replaceChildren(...[[false,"Texto"],[true,"Lista"]].map(([k,t])=>el("button.botao",{type:"button","aria-pressed":lista===k,onclick:()=>{if(lista===k)return;lista=k;if(k){cx.replaceChildren(...(tx.value.trim()?tx.value.split("\n").filter(x=>x.trim()):[""]).map(x=>linha(x)))}else tx.value=itens().map(x=>x.t).filter(Boolean).join("\n");pinta()}},t)))};
 const paleta=el("div.paleta",{role:"group","aria-label":"Cor"}),cores=()=>paleta.replaceChildren(...CORES_NOTA.map((c,i)=>el("button",{type:"button","aria-pressed":cor===c,"aria-label":c?"Cor "+i:"Sem cor",style:{background:c||"transparent"},onclick:()=>{cor=c;cores()}})));
 if(lista)cx.replaceChildren(...o.itens.map(i=>linha(i.t,i.f)));pinta();cores();
 const junta=()=>JSON.stringify([ti.value,lista?itens():tx.value,cor,fixa.checked,lem.campo.value,lista]),erro=el("p.erro",{role:"alert"}),b=el("button.botao.forte",{},"Salvar");let limpo=junta(),certeza=false;
 const sair=()=>junta()===limpo||certeza?fechar():(certeza=true,erro.textContent="Tem mudança sem salvar. Aperta de novo pra descartar.");
 abrir(false,el("form.formNota",{onsubmit:async e=>{e.preventDefault();b.disabled=true;erro.textContent="";try{const r=await api("notas",{acao:"salvar",...(n?{id:n.id,v:n.v}:{}),titulo:ti.value,texto:lista?"":tx.value,itens:lista?itens():[],lista,cor,fixa:fixa.checked,lembrete:lem.campo.value?Math.floor(new Date(lem.campo.value)/1000):0});notas=r.notas;fechar();avisar("Nota salva.");vista==="notas"?desenharNotas():atualizar()}catch(x){erro.textContent=x.message}b.disabled=false}},
  el("h2",{},n?"Nota":"Nova nota"),ti,tipos,tx,cx,mais,paleta,lem,el("label.check",{},fixa,"Fixar no começo"),erro,
  el("div.acoes",{},n&&el("button.botao",{type:"button",style:{marginRight:"auto"},onclick:()=>formulario("Apagar essa nota?",[el("p",{},"Ela não vai pra lixeira, some de vez.")],"Apagar",async()=>{notas=(await api("notas",{acao:"apagar",id:n.id})).notas;if(vista==="notas")desenharNotas()},true)},"Apagar"),el("button.botao",{type:"button",onclick:sair},"Cancelar"),b)));
 $("caixa").classList.add("fixa");$("caixa").oncancel=e=>{if(junta()!==limpo&&!certeza&&ti.isConnected){e.preventDefault();sair()}};(n?b:ti).focus()}
function pintarBlocoNotas(){redesenhar("blocoNotas",E.notas,()=>E.notas.notas.length?[el("div.notas.mini",{},E.notas.notas.map(n=>cartaoNota(n,true)))]:[el("div.convite",{},ic("notas"),el("p",{},"Suas notas e listas aparecem aqui."),el("button.botao",{onclick:()=>editarNota()},"Nova nota"))])}
const lembreteVisto=async id=>{if(await tentar(()=>api("notas",{acao:"avisado",id})))atualizar()};
const cartaoLembrete=l=>el("div.alerta.lembrete",{role:"status"},ic("sino"),el("span",{},l.t),el("button.botao",{onclick:()=>location.hash="notas/"+l.id},"Abrir"),el("button.botao",{onclick:()=>lembreteVisto(l.id)},"Feito"));
const lembrados=new Set();
function avisarLembretes(){for(const l of E.notas?.lembretes||[])if(!lembrados.has(l.id+l.t)){lembrados.add(l.id+l.t);if(vista!=="inicio")avisar("Lembrete: "+l.t)}}

/* ---------- musica: continua tocando quando voce troca de tela ---------- */
const EXT_MUSICA=/\.(mp3|flac|wav|ogg|m4a|opus|aac)$/i;
let som=null,tocando=[],faixaAtual=-1,ordemTocar=[],musicas=[],musicasQuando=0,misturado=false,repete=false,falhasSom=0;
const daFaixa=i=>{const n=i.nome.replace(/\.[^.]+$/,"").replace(/^\d{1,3}\s*[-._]\s*/,"").replaceAll("_"," "),p=n.split(" - ");return p.length>1?[p.slice(1).join(" - "),p[0]]:[n,i.p.split("/").slice(-2,-1)[0]||"Músicas"]};
async function pegarMusicas(){const r=await api("musicas");musicas=r.itens;musicasQuando=Date.now();return r}
async function verMusicas(){const r=await pegarMusicas();
 const busca=el("input.busca",{type:"search",placeholder:"Buscar música","aria-label":"Buscar música"});
 const lista=l=>l.length?el("div.vidro.tabela.faixas",{},l.slice(0,600).map((i,k)=>{const[t,a]=daFaixa(i);return el("button.faixa",{"data-p":i.p,onclick:()=>tocarLista(l,k)},el("span.lad",{style:{background:TINTA["Músicas"]}},ic("Músicas")),el("span.nome",{},t,el("small",{},a)),el("small",{},tam(i.t)))})):el("div.vidro.vazio",{},"Nenhuma música com esse nome.");
 busca.oninput=()=>{const q=semAcento(busca.value.trim());$("faixas").replaceChildren(lista(musicas.filter(i=>semAcento(i.p).includes(q))));marcarFaixa()};
 const envia=()=>{P="Músicas";$("escolher").click()};
 pagina(el("div.topo",{},el("div",{},el("h1",{},"Músicas"),el("p.sub",{},r.total?plural(r.total,"música","músicas"):"O que você tem guardado no servidor")),r.total>5&&busca,r.total>0&&el("button.botao",{onclick:envia},ic("enviar"),"Enviar"),r.total>0&&el("button.botao.forte",{onclick:()=>{misturado=true;tocarLista(musicas,Math.random()*musicas.length|0)}},ic("misturar"),"Tocar misturado")),
  r.total?el("div",{id:"faixas"},lista(musicas)):el("div.vidro.convite.alto",{},ic("Músicas"),el("p",{},"Nenhuma música ainda. Envia seus arquivos MP3, FLAC ou M4A pra pasta Músicas e toca daqui, sem anúncio."),el("button.botao.forte",{onclick:envia},"Enviar músicas")));marcarFaixa()}
function embaralhar(){ordemTocar=tocando.map((_,i)=>i);if(misturado){for(let i=ordemTocar.length-1;i>0;i--){const j=Math.random()*(i+1)|0;[ordemTocar[i],ordemTocar[j]]=[ordemTocar[j],ordemTocar[i]]}ordemTocar=[faixaAtual,...ordemTocar.filter(i=>i!==faixaAtual)]}}
function tocarLista(l,k){tocando=l;faixaAtual=k;falhasSom=0;embaralhar();tocarFaixa()}
async function tocarFaixa(){let i=tocando[faixaAtual];if(!i)return;
 if(!som){som=new Audio();som.onended=()=>pularFaixa(1,true);som.ontimeupdate=pintarTempo;som.onplay=som.onpause=()=>pintarTocador();som.onplaying=()=>falhasSom=0;
  som.onerror=()=>{if(!som.src||faixaAtual<0)return;avisar("Não deu pra tocar "+daFaixa(tocando[faixaAtual])[0]+".");if(++falhasSom<4&&tocando.length>1)setTimeout(()=>pularFaixa(1,true),600)}}
 // os links vencem: depois de 4 horas pega outros
 if(musicasQuando&&Date.now()-musicasQuando>4*36e5){try{await pegarMusicas();const novo=new Map(musicas.map(x=>[x.p,x]));tocando=tocando.map(x=>novo.get(x.p)||x);i=tocando[faixaAtual]}catch{}}
 som.src=link(i,true);som.play().catch(()=>{});montarTocador();marcarFaixa();
 if("mediaSession"in navigator){const[t,a]=daFaixa(i);navigator.mediaSession.metadata=new MediaMetadata({title:t,artist:a,album:"MV OS",artwork:[{src:"icone.png"}]});
  for(const[n,f]of[["play",()=>som.play()],["pause",()=>som.pause()],["previoustrack",()=>pularFaixa(-1)],["nexttrack",()=>pularFaixa(1)]])try{navigator.mediaSession.setActionHandler(n,f)}catch{}}}
function pularFaixa(d,sozinho){if(!tocando.length)return;if(d<0&&som.currentTime>4){som.currentTime=0;return}
 let k=ordemTocar.indexOf(faixaAtual)+d;if(k<0)k=0;if(k>=ordemTocar.length){if(sozinho&&!repete)return pintarTocador();k=0}faixaAtual=ordemTocar[k];tocarFaixa()}
const relogioSom=s=>isFinite(s)?`${Math.floor(s/60)}:${String(Math.floor(s%60)).padStart(2,"0")}`:"0:00";
function montarTocador(){const c=$("tocador"),[t,a]=daFaixa(tocando[faixaAtual]),b=(i,n,f,p)=>el("button.botao.leve"+(p?".liga":""),{title:n,"aria-label":n,"data-b":i,onclick:f},ic(i));
 const regua=el("input",{type:"range",id:"somRegua",min:0,max:1000,value:0,"aria-label":"Posição da música"});regua.oninput=()=>{if(isFinite(som.duration))som.currentTime=regua.value/1000*som.duration};
 c.replaceChildren(el("button.quemtoca",{onclick:()=>location.hash="musicas",title:"Ver músicas"},el("span.lad",{style:{background:TINTA["Músicas"]}},ic("Músicas")),el("span.nome",{},t,el("small",{},a))),
  el("div.controles",{},b("misturar","Misturar",()=>{misturado=!misturado;embaralhar();pintarTocador()},1),b("anterior","Anterior",()=>pularFaixa(-1)),el("button.botao.forte",{id:"somPlay",onclick:()=>som.paused?som.play().catch(()=>{}):som.pause()}),b("proxima","Próxima",()=>pularFaixa(1)),b("repetir","Repetir",()=>{repete=!repete;pintarTocador()},1)),
  el("button.botao.leve.fechasom",{title:"Fechar","aria-label":"Fechar o tocador",onclick:pararMusica},ic("fechar")),el("div.andasom",{},el("small",{id:"somAgora"},"0:00"),regua,el("small",{id:"somTotal"},"0:00")));
 c.hidden=false;document.documentElement.classList.add("comsom");pintarTocador()}
function pintarTocador(){const b=$("somPlay");if(!b||!som)return;b.replaceChildren(ic(som.paused?"tocar":"pausa"));b.setAttribute("aria-label",som.paused?"Tocar":"Pausar");$("tocador").querySelectorAll(".liga").forEach(x=>x.setAttribute("aria-pressed",x.dataset.b==="misturar"?misturado:repete))}
function pintarTempo(){if(!$("somRegua"))return;const d=som.duration;$("somAgora").textContent=relogioSom(som.currentTime);$("somTotal").textContent=relogioSom(d);if(document.activeElement!==$("somRegua")||!$("somRegua").matches(":active"))$("somRegua").value=d?1000*som.currentTime/d:0}
function marcarFaixa(){const p=tocando[faixaAtual]?.p;document.querySelectorAll(".faixa").forEach(x=>{x.dataset.p===p?x.setAttribute("aria-current","true"):x.removeAttribute("aria-current")})}
function pararMusica(){faixaAtual=-1;tocando=[];if(som){som.pause();som.removeAttribute("src");som.load()}$("tocador").hidden=true;document.documentElement.classList.remove("comsom");marcarFaixa()}

/* ---------- desenhos dos temas: troca as pecas pelas imagens do dono ---------- */
let provaTema=null,prova={},pecasAgora="{}",temaDesenho="";const ORIGINAL={};
const NOME_PECA={arvore:"Árvore de Natal",boneco:"Boneco de neve",presentes:"Presentes",rena:"Rena",bengala:"Bengala doce",gingerbread:"Biscoito",presente1:"Presente",casinha:"Casinha",meia:"Meia",relogio:"Relógio",baloesano:"Ano em balões",tacas:"Taças",garrafa:"Garrafa",chapeufesta:"Chapéu de festa",foguete:"Foguete",lanterna:"Lanterna",globo:"Globo de luz",passista:"Passista",mascara:"Máscara",trio:"Trio elétrico",surdo:"Surdo",trombone:"Trombone",pandeiro:"Pandeiro",arlequim:"Arlequim",sombrinha:"Sombrinha",serpentina:"Serpentina",coelhinho:"Coelhinho",cesta:"Cesta",ovochoco:"Ovo de chocolate",pintinho:"Pintinho",tulipas:"Tulipas",ovos:"Ovos",cenoura:"Cenoura",cogumelo:"Cogumelo",ovo:"Ovo",vaso:"Vaso de flores",buque:"Buquê",bolo:"Bolo",xicara:"Xícara",regador:"Regador",borboleta:"Borboleta",carta:"Carta",urso:"Urso",coracoes:"Balões de coração",bombons:"Bombons",rosa:"Rosa",anel:"Anel",flecha:"Coração flechado",fogueira:"Fogueira",barraca:"Barraca",caipira:"Caipira",sanfona:"Sanfona",macas:"Maçãs do amor",milho:"Milho",balaojunino:"Balão junino",arcoiris:"Arco-íris",unicornio:"Unicórnio",cartaz:"Cartaz",bolas6:"Balões",leque:"Leque",coracaoarco:"Coração arco-íris",bota:"Bota",bandeira:"Bandeira",bandeiratrans:"Bandeira trans",churrasqueira:"Churrasqueira",carro:"Carro",trofeu:"Troféu",caneca:"Caneca",bigode:"Bigode",bola:"Bola",ferramentas:"Ferramentas",camisa:"Camisa",pesca:"Pesca",ipe:"Ipê",brasil:"Bandeira do Brasil",tucano:"Tucano",capivara:"Capivara",arara:"Arara",tambor:"Tambor",pipa:"Pipa",castelinho:"Castelinho",robo:"Robô",baloes:"Balões",trem:"Trem",sorvete:"Sorvete",piao:"Pião",blocos:"Blocos",pirulito:"Pirulito",casarao:"Casarão",bruxinha:"Bruxinha",abobora:"Abóbora",gato:"Gato",pocao:"Poção",caldeirao:"Caldeirão",caveira:"Caveira",fantasma:"Fantasma",velas:"Velas",arvoreseca:"Árvore seca",lapide:"Lápide",turbante:"Turbante",baoba:"Baobá",atabaque:"Atabaque",punho:"Punho",girassol:"Girassol",berimbau:"Berimbau",pilao:"Pilão",palmeira:"Palmeira",flamingo:"Flamingo",guardasol:"Guarda-sol",casteloareia:"Castelo de areia",coco:"Coco",caranguejo:"Caranguejo",oculos:"Óculos",prancha:"Prancha",estrelamar:"Estrela-do-mar"};
const pecasDoTema=t=>{const x=EN.T[t];return[...new Set([...x.ilustra,...x.topo,...x.chao,...(x.miudo||[])])]};
function porPeca(n,r,url){ORIGINAL[n]??=[...EN.P[n]];const h=ORIGINAL[n][1],w=h*r;EN.P[n]=[w,h,`<image href="${url}" x="${(-w/2).toFixed(1)}" y="${-h}" width="${w.toFixed(1)}" height="${h}" preserveAspectRatio="xMidYMax meet"/>`]}
function montarPecas(){for(const n in ORIGINAL)EN.P[n]=[...ORIGINAL[n]];for(const[n,p]of Object.entries(JSON.parse(pecasAgora)))if(EN.P[n])porPeca(n,p.r,p.url);for(const n in prova)porPeca(n,prova[n].r,prova[n].url)}
function redesenharTema(){vestido="";document.querySelectorAll("[data-enf]").forEach(x=>{if(x!==document.documentElement)delete x.dataset.enf});if(V.cores)aplicar(V);if(!$("login").hidden)pintarLogin()}
let pecasChave="{}";
function aplicarPecas(e){const k=JSON.stringify(e.pecas||{});const com={};for(const[n,p]of Object.entries(e.pecas||{}))com[n]={r:p.r,url:`/peca?n=${n}&v=${p.v}&b=${e.pecaB}`.replaceAll("&","&amp;")};pecasAgora=JSON.stringify(com);if(k===pecasChave&&!e.forca){montarPecas();return}pecasChave=k;montarPecas();redesenharTema()}
const miniPeca=(p,cls="peca")=>{const[w,h,d]=p,m=6;return svg(cls,`${-w/2-m} ${-h-m} ${w+2*m} ${h+2*m}`,d)};
function abaDesenhos(){
 if(!EPOCAS[temaDesenho])temaDesenho=provaTema||epocaAtual()||"natal";const guardadas=E.pecas||{},um=n=>{const i=el("input",{type:"file",accept:"image/*",hidden:true,onchange:e=>{const f=[...e.target.files];e.target.value="";if(f.length)provarDesenhos([[n,f[0]]])}});
  const meu=!!guardadas[n],teste=!!prova[n];return el("div.vidro.cartaPeca",{},miniPeca(EN.P[n]),el("b",{},NOME_PECA[n]||n),el("small",{},teste?"Testando":meu?"Seu desenho":"Original"),i,
   el("div.acoes",{},el("button.botao",{onclick:()=>i.click(),"aria-label":"Trocar "+(NOME_PECA[n]||n)},"Trocar"),el("button.botao.leve",{title:"Baixar modelo","aria-label":"Baixar modelo de "+(NOME_PECA[n]||n),onclick:()=>tentar(()=>baixarModelo(n))},ic("baixar")),meu&&!teste&&el("button.botao.leve",{title:"Voltar ao original","aria-label":"Voltar ao original: "+(NOME_PECA[n]||n),onclick:async()=>{if(await tentar(()=>api("peca",{acao:"tirar",nome:n}),"Voltou ao original.")){await atualizar();verAjustes()}}},ic("volta"))))};
 const varios=el("input",{type:"file",accept:"image/*",multiple:true,hidden:true,onchange:e=>{const fs=[...e.target.files];e.target.value="";const limpa=t=>semAcento(t.replace(/\.[^.]+$/,"")).replace(/\(\d+\)|[^a-z0-9]/g,""),ns=pecasDoTema(temaDesenho),todos=Object.keys(NOME_PECA),acha=f=>{const k=limpa(f.name),ig=n=>n===k||limpa(NOME_PECA[n]||"")===k;return ns.find(ig)||todos.find(ig)},l=fs.map(f=>[acha(f),f]),fora=l.filter(x=>!x[0]).map(x=>x[1].name);if(fora.length)avisar("Não reconheci pelo nome: "+fora.slice(0,3).join(", "));const bons=l.filter(x=>x[0]);if(bons.length)provarDesenhos(bons)}});
 return[el("div.vidro.quadro",{style:{marginBottom:"16px"}},el("div.opcoes",{},opcao("Tema",grupo(temaDesenho,Object.entries(EPOCAS).map(([k,x])=>[k,x.nome,x.ponto]),k=>{temaDesenho=k;verAjustes()})),
   el("p.sub",{},"Baixa o modelo, redesenha por cima e envia de volta. Nada muda pros outros até você testar e salvar. Usa PNG com fundo transparente. A base do desenho encosta no chão."),
   el("div.temas",{},varios,el("button.botao",{onclick:()=>varios.click(),title:"Os arquivos precisam ter o mesmo nome dos modelos"},ic("enviar"),"Enviar vários de uma vez"),Object.keys(guardadas).length>0&&el("button.botao.leve",{onclick:()=>formulario("Voltar todos ao original?",[el("p",{},"Os seus desenhos de todos os temas saem do MV OS. Guarda uma cópia deles antes.")],"Voltar todos",async()=>{await api("peca",{acao:"tirar-todas"});await atualizar();verAjustes()},true)},"Voltar todos ao original")))),
  el("div.pecas",{},pecasDoTema(temaDesenho).map(um))]}
async function baixarModelo(n){
 const s=miniPeca(ORIGINAL[n]||EN.P[n]),[w,h]=ORIGINAL[n]||EN.P[n],k=1024/Math.max(w,h);s.setAttribute("xmlns","http://www.w3.org/2000/svg");s.setAttribute("width",Math.round((w+12)*k));s.setAttribute("height",Math.round((h+12)*k));
 const u=URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(s)],{type:"image/svg+xml"})),im=new Image();await new Promise((ok,no)=>{im.onload=ok;im.onerror=()=>no(new Error("O modelo não ficou pronto. Tenta de novo."));im.src=u});
 const c=el("canvas",{width:im.width,height:im.height});c.getContext("2d").drawImage(im,0,0,c.width,c.height);URL.revokeObjectURL(u);const b=await new Promise(r=>c.toBlob(r,"image/png")),a=el("a",{href:URL.createObjectURL(b),download:n+".png"});a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000)}
/* corta a sobra transparente em volta e diminui, pra o desenho encostar no chao e nao pesar */
async function prepararDesenho(f){
 let im;const u=URL.createObjectURL(f);try{im=new Image();await new Promise((ok,no)=>{im.onload=ok;im.onerror=no;im.src=u})}catch{throw new Error(f.name+" não abriu. Tenta um PNG.")}finally{setTimeout(()=>URL.revokeObjectURL(u),3000)}
 const L=im.naturalWidth||512,A=im.naturalHeight||512,k=Math.min(1,1200/Math.max(L,A)),c=el("canvas",{width:Math.max(1,Math.round(L*k)),height:Math.max(1,Math.round(A*k))}),x=c.getContext("2d",{willReadFrequently:true});x.drawImage(im,0,0,c.width,c.height);
 const d=x.getImageData(0,0,c.width,c.height).data,W=c.width,H=c.height;let x0=W,y0=H,x1=-1,y1=-1,opaco=0;for(let y=0;y<H;y++)for(let q=0;q<W;q++){const a=d[(y*W+q)*4+3];if(a>250)opaco++;if(a>12){if(q<x0)x0=q;if(q>x1)x1=q;if(y<y0)y0=y;if(y>y1)y1=y}}
 if(x1<0)throw new Error(f.name+" está vazio.");const w=x1-x0+1,h=y1-y0+1,r=w/h;if(r<.2||r>5)throw new Error(f.name+" é comprido demais. Deixa o desenho mais quadrado.");
 const z=Math.min(1,640/Math.max(w,h)),s=el("canvas",{width:Math.max(1,Math.round(w*z)),height:Math.max(1,Math.round(h*z))}),g=s.getContext("2d");g.imageSmoothingQuality="high";g.drawImage(c,x0,y0,w,h,0,0,s.width,s.height);
 return{r:+r.toFixed(4),blob:await new Promise(q=>s.toBlob(q,"image/png")),fundo:opaco>W*H*.985}}
async function provarDesenhos(l){await tentar(async()=>{
 let fundo=false;for(const[n,f]of l){const p=await prepararDesenho(f);if(prova[n])URL.revokeObjectURL(prova[n].url);prova[n]={...p,url:URL.createObjectURL(p.blob)};fundo||=p.fundo}
 provaTema=pecasDoTema(temaDesenho).includes(l[0][0])?temaDesenho:Object.keys(EPOCAS).find(t=>pecasDoTema(t).includes(l[0][0]));temaDesenho=provaTema;montarPecas();redesenharTema();barraProva(fundo);if(vista==="ajustes")await verAjustes()})}
function barraProva(fundo){const q=Object.keys(prova).length,b=el("button.botao.forte",{onclick:salvarProva},"Ficou bom, salvar");
 $("prova").replaceChildren(el("div",{},el("b",{},`Testando ${plural(q,"desenho","desenhos")}`),el("small",{},fundo?"Esse arquivo não tem fundo transparente, então vai aparecer um quadrado em volta.":"Só você vê, e só neste aparelho, até salvar.")),el("div.acoes",{},vista!=="inicio"&&el("a.botao",{href:"#inicio",onclick:()=>setTimeout(()=>barraProva(fundo),60)},"Ver na tela inicial"),el("button.botao",{onclick:()=>{descartarProva();avisar("Descartado. Continua como estava.");if(vista==="ajustes")verAjustes()}},"Descartar"),b));$("prova").hidden=false;document.documentElement.classList.add("provando")}
function limparProva(){for(const n in prova)URL.revokeObjectURL(prova[n].url);prova={};provaTema=null;$("prova").hidden=true;document.documentElement.classList.remove("provando")}
function descartarProva(){if(!Object.keys(prova).length)return;limparProva();montarPecas();redesenharTema()}
async function salvarProva(e){const b=e.currentTarget;b.disabled=true;const ok=await tentar(async()=>{for(const[n,p]of Object.entries(prova)){const r=await fetch(`/api/peca?n=${n}&r=${p.r}`,{method:"PUT",headers:{"X-Liquid":sessao||""},body:p.blob}),j=await r.json().catch(()=>({}));if(!r.ok)throw new Error(j.erro||"Não salvou. Tenta de novo.")}},"Desenhos salvos. Agora aparecem em todos os aparelhos.");
 if(!ok){b.disabled=false;return}const x=await api("estado");limparProva();pecasChave="";chegou(x);pintar();if(vista==="ajustes")verAjustes()}

/* ---------- rotinas ---------- */
const DIAS=["seg","ter","qua","qui","sex","sáb","dom"],OQUE={app:"Reiniciar um app",servico:"Reiniciar um serviço",imagens:"Limpar sobras do Docker",lixeira:"Apagar o que está há mais de 30 dias na lixeira"};
const nomeRotina=r=>r.acao==="app"||r.acao==="servico"?"Reiniciar "+(r.nome||r.alvo):OQUE[r.acao];
const diasTexto=d=>d.length===7?"todo dia":d.join()==="0,1,2,3,4"?"de segunda a sexta":d.join()==="5,6"?"no fim de semana":d.map(x=>DIAS[x]).join(", ");
function novaRotina(){
 const alvos=[...E.servicos.filter(s=>s.reinicia).map(s=>["servico",s.id,s.nome]),...E.apps.map(a=>["app",a.id,a.nome])];
 const ops=[...alvos.map(a=>[a[0]+"|"+a[1],"Reiniciar "+a[2],a[2]]),["imagens|",OQUE.imagens,""],["lixeira|",OQUE.lixeira,""]],q=el("select",{},ops.map(o=>el("option",{value:o[0]},o[1]))),h=campo("Que horas",{type:"time",value:"05:00",required:true});
 let dias=[0,1,2,3,4,5,6];const ds=el("div.temas"),pinta=()=>ds.replaceChildren(...DIAS.map((n,i)=>el("button.botao",{type:"button","aria-pressed":dias.includes(i),onclick:()=>{dias=dias.includes(i)?dias.filter(x=>x!==i):[...dias,i].sort();pinta()}},n)));pinta();
 const nota=el("p.sub"),avisa=()=>nota.textContent=q.value==="servico|crafty"?"Atenção: quem estiver no Minecraft nessa hora vai cair.":"";q.onchange=avisa;avisa();
 formulario("Nova rotina",[el("label",{},"O que fazer",q),nota,h,el("div",{style:{display:"grid",gap:"8px"}},"Quais dias",ds)],"Criar rotina",async()=>{const o=ops.find(o=>o[0]===q.value),[oque,alvo]=q.value.split("|");await api("rotinas",{acao:"criar",oque,alvo,nome:o[2],hora:h.campo.value.slice(0,5),dias,fuso:Intl.DateTimeFormat().resolvedOptions().timeZone});await verAjustes()})}
async function abaRotinas(){const l=(await api("rotinas")).rotinas;
 const faz=(d,ok)=>async e=>{e.currentTarget.disabled=true;await tentar(()=>api("rotinas",d),ok);verAjustes()};
 return[el("div.quadros",{},bloco("Rotinas",el("button.botao.forte",{onclick:novaRotina},ic("mais"),"Nova rotina"),l.length?el("div",{},l.map(r=>el("div.item.rotina",{},el("input",{type:"checkbox",checked:r.ligada,"aria-label":"Ligar "+nomeRotina(r),onchange:e=>faz({acao:"ligar",id:r.id,ligada:e.target.checked})({currentTarget:e.target})}),el("div.nome",{},nomeRotina(r),el("small",{},`Às ${r.hora}, ${diasTexto(r.dias)}`),r.quando&&el("small"+(r.ok?"":".erro"),{},`Última vez ${haQuanto(r.quando)}: ${r.texto}`)),el("div.acoes",{},el("button.botao",{onclick:faz({acao:"agora",id:r.id}),"aria-label":"Fazer agora: "+nomeRotina(r)},"Fazer agora"),el("button.botao.leve",{"aria-label":"Apagar rotina "+nomeRotina(r),onclick:faz({acao:"apagar",id:r.id},"Rotina apagada.")},ic("lixo")))))):
   el("div.convite",{},ic("relogio"),el("p",{},"O servidor faz sozinho o que você marcar, na hora que você escolher, mesmo com o painel fechado."))),
  bloco("Ideias",null,el("ul.pontos",{},["Reiniciar o Crafty de madrugada, se o Minecraft vai ficando lento com os dias.","Limpar as sobras do Docker no domingo, pra ganhar espaço no SSD.","Esvaziar da lixeira só o que já está lá há mais de 30 dias."].map(x=>el("li",{},x)))))]}

/* ---------- relatorio e voltar versao ---------- */
function blocoProblema(){return bloco("Algo deu errado?",null,el("div.pilhaf",{},el("p",{},"Confere o servidor inteiro e monta um texto pronto pra você colar numa conversa com o Claude. Não leva senha nem seus arquivos."),el("div",{},el("button.botao.forte",{onclick:relatorio},"Fazer relatório"))))}
async function copiarTexto(t,area){try{await navigator.clipboard.writeText(t);return true}catch{area.hidden=false;area.focus();area.select();try{return document.execCommand("copy")}catch{return false}}}
async function relatorio(){abrir(true,el("div.corpo",{},el("h2",{},"Conferindo o servidor…"),el("div.barra.viva",{},el("i",{style:{width:"60%"}}))));const r=await tentar(()=>api("diagnostico"));if(!r)return fechar();if(!$("caixa").open)return;
 const ruins=r.itens.filter(i=>i.ok===false).length,area=el("textarea.editor.relato",{readOnly:true,"aria-label":"Texto do relatório"});area.value="Meu MV OS está com um problema. O código fica em https://github.com/"+(E.atualizacao.repo||"rickelmimiguel7-afk/mv-os")+" (lê o GUIA.md primeiro).\nO que aconteceu: \n\n"+r.texto;
 abrir(true,el("div.corpo",{},el("h2",{},ruins?plural(ruins,"problema encontrado","problemas encontrados"):"Nenhum problema encontrado"),el("div.checagem",{},r.itens.map(i=>el("div",{},el("i.ponto"+(i.ok?".ok":i.ok===null?".neutro":"")),el("span",{},i.nome),el("small",{},i.info)))),area,
  el("div.acoes",{},cancelar("Fechar"),el("button.botao.forte",{onclick:async()=>avisar(await copiarTexto(area.value,area)?"Copiado. Cola na conversa e conta o que aconteceu.":"Segura o texto e escolhe Copiar.")},"Copiar relatório"))))}
function blocoVoltar(){return bloco("Versão anterior",null,el("div.pilhaf",{},el("p",{},`A ${E.anterior} está guardada no servidor. Se uma atualização der problema, você volta pra ela daqui.`),el("div",{},el("button.botao",{onclick:()=>formulario(`Voltar pra versão ${E.anterior}?`,[el("p",{},"O painel sai do ar por uns segundos. O Minecraft, os apps e seus arquivos continuam como estão."),el("p.sub",{},"O “Atualizar sozinho” desliga, senão a versão nova se instalaria de novo. Pra voltar pra nova, liga ele outra vez.")],"Voltar versão",async()=>{await api("atualizar",{acao:"voltar"});avisar("Voltando. A página recarrega sozinha.")})},`Voltar pra ${E.anterior}`))))}

document.addEventListener("DOMContentLoaded",()=>{$("lupa").replaceChildren(ic("lupa"),el("span",{},"Buscar"),el("kbd",{},/Mac|iP/.test(navigator.platform)?"⌘ K":"Ctrl K"));$("lupa").onclick=buscaRapida});
FIM_MVOS_ARQUIVO
cat > "$PASTA/app.js" <<'FIM_MVOS_ARQUIVO'
"use strict";
const $=id=>document.getElementById(id);
// el("tag.classe", {props}, filhos...) - texto sempre entra como texto, nunca como HTML
function el(t,p={},...f){const[n,...c]=t.split(".");const e=document.createElement(n||"div");if(c.length)e.className=c.join(" ");
 for(const[k,v]of Object.entries(p)){if(k.startsWith("on"))e[k]=v;else if(k==="style")Object.assign(e.style,v);else if(k in e&&!k.includes("-"))e[k]=v;else e.setAttribute(k,v)}
 e.append(...f.flat().filter(x=>x!=null&&x!==false));return e}
const D={
 psmove:'<circle cx="12" cy="7" r="4.500"/><path d="M9.500 11.500 10 20a2 2 0 0 0 4 0l.500-8.500M12 14v2"/>',
 inicio:'<path d="M4 11 12 4l8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1Z"/>',pasta:'<path d="M3 7a2 2 0 0 1 2-2h4l2 2.500h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>',
 loja:'<rect x="4" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="13.500" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="4" y="13.500" width="6.500" height="6.500" rx="1.500"/><path d="M16.750 13.500v6.500M13.500 16.750H20"/>',
 disco:'<rect x="3" y="13" width="18" height="6.500" rx="2"/><path d="m4 13 2.500-7.500h11L20 13M7 16.250h.01M11 16.250h6"/>',ajustes:'<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
 enviar:'<path d="M12 16V5M7.500 9 12 4.500 16.500 9M5 19.500h14"/>',mais:'<path d="M12 5v14M5 12h14"/>',lixo:'<path d="M4.500 7h15M9.500 7V4.500h5V7M6.500 7l1 12.500h9l1-12.500"/>',
 Fotos:'<rect x="3.500" y="5" width="17" height="14" rx="2"/><circle cx="9" cy="10" r="1.500"/><path d="m4 17 5-4 3.500 2.500L16 12l4.500 4"/>',"Vídeos":'<rect x="3.500" y="5" width="17" height="14" rx="2"/><path d="m10.500 9.500 4.500 2.500-4.500 2.500Z"/>',
 "Músicas":'<path d="M9 17.500V6l10-2v11.500"/><circle cx="6.500" cy="17.500" r="2.500"/><circle cx="16.500" cy="15.500" r="2.500"/>',Documentos:'<path d="M6 3.500h8l4 4V20.500H6ZM14 3.500v4h4M9 12h6M9 15.500h6"/>',Outros:'<path d="M6 3.500h8l4 4V20.500H6ZM14 3.500v4h4"/>',
 cubo:'<path d="m12 3 8 4.500v9L12 21l-8-4.500v-9ZM4 7.500l8 4.500 8-4.500M12 12v9"/>',nuvem:'<path d="M7 18.500a4.500 4.500 0 0 1-.500-9A6 6 0 0 1 18 9.500a4.500 4.500 0 0 1-.500 9Z"/>',
 livro:'<path d="M12 6.500C10 5 7 4.500 4 5v13c3-.500 6 0 8 1.500 2-1.500 5-2 8-1.500V5c-3-.500-6 0-8 1.500ZM12 6.500v13"/>',jornal:'<rect x="4" y="5" width="16" height="14" rx="2"/><path d="M7.500 9h5v4h-5ZM15 9h2M15 13h2M7.500 16h9.500"/>',
 fone:'<path d="M4.500 14v-2a7.500 7.500 0 0 1 15 0v2"/><rect x="3.500" y="13.500" width="4" height="6" rx="1.500"/><rect x="16.500" y="13.500" width="4" height="6" rx="1.500"/>',ramo:'<circle cx="7" cy="6" r="2"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="8" r="2"/><path d="M7 8v8M17 10c0 4-6 3-9.500 6.500"/>',
 recarregar:'<path d="M19.500 12a7.500 7.500 0 1 1-2.300-5.400M19.500 4v4h-4"/>',cheia:'<path d="M4.500 9V4.500H9M15 4.500h4.500V9M19.500 15v4.500H15M9 19.500H4.500V15"/>',fora:'<path d="M13.500 4.500h6v6M19.500 4.500 11 13M17 14v4.500a1 1 0 0 1-1 1H5.500a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1H10"/>',volta:'<path d="M19 12H5.500M11 6l-6 6 6 6"/>',fechar:'<path d="m6.500 6.500 11 11M17.500 6.500l-11 11"/>',
 pontos:'<path d="M12 5.500h.01M12 12h.01M12 18.500h.01" stroke-width="2.800"/>',menu:'<path d="M4.500 7h15M4.500 12h15M4.500 17h15"/>',baixar:'<path d="M12 4.500v11M7.500 11.500 12 16l4.500-4.500M5 19.500h14"/>',elo:'<path d="M10 14a4 4 0 0 0 5.700 0l3-3A4 4 0 0 0 13 5.300l-1 1M14 10a4 4 0 0 0-5.700 0l-3 3a4 4 0 0 0 5.700 5.700l1-1"/>',caixote:'<path d="M4 8h16v11.500H4ZM3 4.500h18V8H3ZM10 12h4"/>',certo:'<path d="m5 12.500 4.500 4.500L19 7.500"/>',
 seta:'<path d="m9 6 6 6-6 6"/>',escudo:'<path d="M12 3.500 19 6v5.500c0 4.500-3 7.500-7 9-4-1.500-7-4.500-7-9V6ZM9 12l2.200 2.200L15.500 10"/>',cpu:'<rect x="7" y="7" width="10" height="10" rx="2"/><path d="M10 3.500V7M14 3.500V7M10 17v3.500M14 17v3.500M3.500 10H7M3.500 14H7M17 10h3.500M17 14h3.500"/>',ram:'<rect x="3.500" y="7.500" width="17" height="9" rx="1.500"/><path d="M7.500 10.500v3M12 10.500v3M16.500 10.500v3M6 16.500V19M12 16.500V19M18 16.500V19"/>',rede:'<path d="M8 19V6M4.500 9.500 8 6l3.500 3.500M16 5v13M12.500 14.500 16 18l3.500-3.500"/>',relogio:'<circle cx="12" cy="12" r="8.500"/><path d="M12 7.500V12l3 2"/>',pessoa:'<circle cx="12" cy="8.500" r="3.500"/><path d="M5 19.500c.500-3.500 3.500-5 7-5s6.500 1.500 7 5"/>',energia:'<path d="M12 4v8M7.500 6.800a7.500 7.500 0 1 0 9 0"/>',pincel:'<path d="M12 3.500a8.500 8.500 0 1 0 0 17c1.500 0 2-1 1.500-2-.700-1.500.200-2.700 1.800-2.700H17a3.500 3.500 0 0 0 3.500-3.500c0-5-4-8.800-8.500-8.800ZM8 11h.01M11 7.500h.01M15.500 8.500h.01"/>',grade:'<rect x="4" y="4" width="7" height="7" rx="1.500"/><rect x="13" y="4" width="7" height="7" rx="1.500"/><rect x="4" y="13" width="7" height="7" rx="1.500"/><rect x="13" y="13" width="7" height="7" rx="1.500"/>',lista:'<path d="M8.500 6.500H20M8.500 12H20M8.500 17.500H20M4.500 6.500h.01M4.500 12h.01M4.500 17.500h.01"/>',
 lupa:'<circle cx="10.500" cy="10.500" r="6"/><path d="m15 15 5 5"/>',notas:'<path d="M5 4.500h14V14l-5.500 5.500H5ZM19 14h-5.500v5.500M8.500 9h7M8.500 12.500h4"/>',sino:'<path d="M6 16.500V11a6 6 0 0 1 12 0v5.500l1.500 1.500h-15ZM10 20.500h4"/>',alfinete:'<path d="M9 4.500h6l-1 5.500 3 3v1.500H7V13l3-3ZM12 14.500V20"/>',tocar:'<path d="m8 5.500 10.500 6.500L8 18.500Z"/>',pausa:'<path d="M8.500 6v12M15.500 6v12" stroke-width="2.600"/>',proxima:'<path d="m6 6 8.500 6L6 18ZM17.500 6v12"/>',anterior:'<path d="m18 6-8.500 6 8.500 6ZM6.500 6v12"/>',misturar:'<path d="M4 7h3.500l8 10H20M4 17h3.500l2-2.500M13.500 9.500l2-2.500H20M17.500 4.500 20 7l-2.500 2.500M17.500 14.500 20 17l-2.500 2.500"/>',repetir:'<path d="M5 11V9.500a3 3 0 0 1 3-3h11M16.500 4 19 6.500 16.500 9M19 13v1.500a3 3 0 0 1-3 3H5M7.500 20 5 17.500 7.500 15"/>',
 lapis:'<path d="m5 19 1-4L16 5l3 3L9 18ZM14 7l3 3"/>',chave:'<path d="M14.500 6.500a4 4 0 0 0-5 5L4 17l3 3 5.500-5.500a4 4 0 0 0 5-5L15 12l-3-3Z"/>',pulso:'<path d="M3 12h4l2.500-6 4.500 12 2.500-6H21"/>',terminal:'<rect x="3" y="4" width="18" height="16" rx="2.500"/><path d="m7 9 3 3-3 3M13 15h4"/>'};
D.filme=D["Vídeos"];D.nota=D["Músicas"];D.papel=D.Documentos;D.Pasta=D.pasta;
function ic(n){const t=document.createElement("template");t.innerHTML=`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.700" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${D[n]||D.cubo}</svg>`;return t.content.firstChild}
const mem={ler(k){try{return localStorage.getItem(k)}catch{return null}},por(k,v){try{v==null?localStorage.removeItem(k):localStorage.setItem(k,v)}catch{}}};
let sessao=null,E=null,catalogo=null,vista="",editando=false,relogio;
const ocupado=new Set();
/* visual: fica salvo no servidor, igual em todos os aparelhos */
let V={},papelUrl="";
/* temas de epoca: mudam cor, varal, enfeites e o que cai do ceu conforme a data. cor = fundo, a, b, c, janelas, destaque */
const pascoa=y=>{const a=y%19,b=Math.floor(y/100),c=y%100,h=(19*a+b-Math.floor(b/4)-Math.floor((b-Math.floor((b+8)/25)+1)/3)+15)%30,l=(32+2*(b%4)+2*Math.floor(c/4)-h-c%4)%7,q=Math.floor((a+11*h+22*l)/451),n=h+l-7*q+114;return new Date(y,Math.floor(n/31)-1,n%31+1)};
const domingo2=(y,m)=>8+(7-new Date(y,m-1,8).getDay())%7;
const ARCO=["#e8453c","#f58a2c","#f7d23e","#3fae5a","#3b7be0","#9250c8"];
const EPOCAS={
 natal:{nome:"Natal",de:"de Natal",ponto:"#d3222f",icone:"presente",cor:["#4a0a12","#a81a28","#1c6b3c","#7d1220","#4d0f18","#ffd98a"],varal:["luz","#ff5548","#ffd34d","#4fd07a","#5aa8ff","#ff8ad0"],cai:"neve",cores:["#ffffff"],passa:"treno",chapeu:"natal"},
 anonovo:{nome:"Ano Novo",de:"de Ano Novo",ponto:"#e8bf5a",icone:"fogos",cor:["#0a0d22","#23306e","#6b5420","#1a1446","#171b3c","#ffd977"],varal:["estrela","#ffd977","#fff3cf","#c9d4ff"],cai:["confete","brilho","brilho"],cores:["#ffd977","#fff3cf","#c9d4ff"],fogos:1,chapeu:"festa"},
 carnaval:{nome:"Carnaval",de:"de Carnaval",ponto:"#c23bd0",icone:"estrela",cor:["#240a3c","#7a1f9c","#b8276e","#0f6b70","#33124d","#ffe066"],varal:["estrela","#ffe066","#ff5fa8","#35d6c2","#8f6bff","#ff9640"],cai:["pena","pena","serpentina","confete","confete","brilho"],passa:"trio",cores:["#ffe066","#ff5fa8","#35d6c2","#8f6bff","#ff9640"],chapeu:"penas"},
 pascoa:{nome:"Páscoa",de:"de Páscoa",ponto:"#b48be0",icone:"presente",cor:["#251a3a","#6a4c94","#3f7f6a","#94587a","#32254b","#ffe3a3"],varal:["ovo","#ffc2d9","#ffe89a","#a9e6c8","#b9c9ff","#e2b9ff"],cai:["petala","petala","flor"],cores:["#ffc2d9","#ffffff","#e2b9ff"],passa:"coelho",chapeu:"orelhas"},
 maes:{nome:"Dia das Mães",de:"do Dia das Mães",ponto:"#e0709a",icone:"coracao",cor:["#33101f","#9a3560","#a8603f","#5c1f47","#42182a","#ffd0dc"],desce:12,varal:["coracao","#ff9ebb","#ffd0dc","#ffc37a","#fff"],passa:"borboleta",cai:["petala","flor"],chapeu:"flores",cores:["#ff9ebb","#ffd0dc","#ffffff"]},
 namorados:{nome:"Dia dos Namorados",de:"dos Namorados",ponto:"#e8345a",icone:"coracao",cor:["#38060f","#a3152f","#8c2a5c","#5c0c25","#460f1b","#ffb8c6"],varal:["coracao","#ff5b78","#ffb8c6","#ff8aa0","#fff"],passa:"coracoes",cai:["coracao","coracao","petala"],chapeu:"coracoes",cores:["#ff5b78","#ffb8c6","#ff8aa0"]},
 junina:{nome:"Festa junina",de:"de festa junina",ponto:"#e8842c",icone:"fogueira",cor:["#1d1026","#3b2a72","#a84a16","#6b2417","#2c1a36","#ffc861"],varal:["bandeira","#f0503c","#ffc93d","#3f9be0","#46b56a","#f58ac0","#fff"],cai:["brasa","brasa","brasa","bandeirinha"],cores:["#ffb340","#ff7a2c","#ffd98a"],passa:"balaojunino",chapeu:"palha"},
 orgulho:{nome:"Orgulho",de:"do Orgulho",ponto:"linear-gradient(135deg,#e8453c,#f7d23e,#3fae5a,#3b7be0,#9250c8)",icone:"coracao",cor:["#1c1030","#2f4fb0","#a82c5c","#5a2a94","#2b1b44","#ffe27a"],varal:["coracao",...ARCO],desce:17,passa:"arcoiris",cai:["coracao","coracao","bolha","brilho","borboleta"],chapeu:"arco",cores:ARCO},
 pais:{nome:"Dia dos Pais",de:"do Dia dos Pais",ponto:"#3f7fc4",icone:"coracao",cor:["#0a1a2c","#1d558c","#7a5a2c","#123a5e","#14293f","#ffdb9a"],varal:["estrela","#ffdb9a","#8cc4ff","#fff"],cai:["brilho","confete","folha"],passa:"aviao",chapeu:"bone",cores:["#8cc4ff","#ffdb9a","#ffffff"]},
 independencia:{nome:"7 de Setembro",de:"de 7 de Setembro",ponto:"#2f9e4f",icone:"estrela",cor:["#062417","#12753c","#8f7a14","#123f86","#103524","#ffe15a"],varal:["triangulo","#2fae58","#ffe15a","#4c86e8","#fff"],passa:"pipa",cai:["folha","confete","flor"],chapeu:"boneverde",cores:["#2fae58","#ffe15a","#4c86e8"]},
 criancas:{nome:"Dia das Crianças",de:"do Dia das Crianças",ponto:"#ff9a3c",icone:"presente",cor:["#0c2140","#1f74b8","#c4562c","#6a3a9c","#163055","#ffe066"],varal:["bola","#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff"],passa:"pipa",cai:["bola","bola","bolha","confete","brilho"],cores:["#ff5f57","#ffd43d","#46c46f","#4aa3ff","#c77dff"],chapeu:"helice"},
 bruxas:{nome:"Dia das Bruxas",de:"do Dia das Bruxas",ponto:"#e8701c",icone:"lua",cor:["#150a20","#4a1f73","#a34a10","#2a1140","#24132f","#ffab4d"],varal:["abobora","#f07c1e","#ff9a3c"],cai:["folha","folha","morcego","brilho"],cores:["#e8701c","#b5521a","#7a4a9c"],passa:"morcegos",chapeu:"bruxa"},
 consciencia:{nome:"Consciência Negra",de:"da Consciência Negra",ponto:"#d99a1c",icone:"estrela",cor:["#1a0f0a","#7a2a18","#8a6414","#1c5234","#2c1a12","#ffc94d"],varal:["geometrico","#e0a521","#c8402c","#2f8f52"],cai:["brasa","brasa","folha"],chapeu:"turbante",cores:["#ffc94d","#e0a521"]},
 verao:{nome:"Verão",de:"de verão",ponto:"#19a7b8",icone:"sol",cor:["#04263a","#0f86a0","#d0743c","#0b5480","#0c3750","#ffe08a"],varal:["bola","#ffe08a","#ff8f6b","#7fe0e6","#fff"],passa:"gaivotas",cai:["bolha","bolha","flor"],chapeu:"sol",cores:["#ffffff","#b9f2f5"]}};
function epocaDe(d){
 const y=d.getFullYear(),m=d.getMonth()+1,x=d.getDate(),k=m*100+x,pas=Math.round((new Date(y,m-1,x)-pascoa(y))/864e5),mae=domingo2(y,5),pai=domingo2(y,8);
 return k>=1201&&k<=1226?"natal":k>=1227||k<=106?"anonovo":pas>=-52&&pas<=-46?"carnaval":pas>=-7&&pas<=0?"pascoa":m===5&&x>mae-7&&x<=mae?"maes":k>=608&&k<=612?"namorados":k===628?"orgulho":k>=613&&k<=630?"junina":m===8&&x>pai-7&&x<=pai?"pais":k>=905&&k<=907?"independencia":k>=1008&&k<=1012?"criancas":k>=1024&&k<=1031?"bruxas":k>=1118&&k<=1120?"consciencia":null}
const epocaDoDia=()=>epocaDe(new Date());
const epocaAtual=()=>provaTema?provaTema:V.epoca==="desligado"?null:EPOCAS[V.epoca]?V.epoca:epocaDoDia();
const clarear=(c,q)=>"#"+[1,3,5].map(i=>{const n=parseInt(c.slice(i,i+2),16);return Math.round(n+(255-n)*q).toString(16).padStart(2,"0")}).join("");
let epoca=null,vestido="null|null";
const svg=(cls,caixa,dentro,extra="")=>{const t=document.createElement("template");t.innerHTML=`<svg class="${cls}" viewBox="${caixa}" aria-hidden="true" ${extra}>${dentro}</svg>`;return t.content.firstChild};
const CORACAO="M0 18C-9 11-11 8-11 4.500A5.500 5.500 0 0 1 0 2.500 5.500 5.500 0 0 1 11 4.500C11 8 9 11 0 18Z",ESTRELA="m0 2 2.800 6 6.500.700-4.900 4.400 1.400 6.500L0 16.300l-5.800 3.300 1.400-6.500-4.900-4.400L-2.800 8Z";
const PENDURA={
 luz:(c,i)=>`<circle class="brilho g${i%3}" cy="11" r="15" fill="${c}"/><path d="M-3 0h6v5h-6Z" fill="#20372a"/><path class="lampada g${i%3}" d="M-3.500 5C-7 10-4 17 0 20 4 17 7 10 3.500 5Z" fill="${c}"/>`,
 bandeira:c=>`<path d="M-9 0H9V22L0 14-9 22Z" fill="${c}"/>`,triangulo:c=>`<path d="M-10 0H10L0 21Z" fill="${c}"/>`,
 geometrico:(c,i,l)=>`<path d="M-10 0H10L0 21Z" fill="${c}"/><path d="M-5 3H5L0 14Z" fill="${l[(i+1)%l.length]}"/><path d="M-2 4.500H2L0 9Z" fill="#1a0f0a"/>`,
 coracao:c=>`<path d="${CORACAO}" fill="${c}"/>`,estrela:(c,i)=>`<path class="lampada g${i%3}" d="${ESTRELA}" fill="${c}"/>`,
 ovo:c=>`<path d="M0 1C6 1 9 9 9 14A9 8.500 0 0 1-9 14C-9 9-6 1 0 1Z" fill="${c}"/><path d="M-8.500 11.500l4.200 3 4.300-3 4.300 3 4.200-3" fill="none" stroke="#fff" stroke-width="2"/>`,
 flor:(c,i)=>[0,72,144,216,288].map(a=>`<ellipse cy="5" rx="4" ry="5.500" transform="rotate(${a} 0 10.500)" fill="${c}"/>`).join("")+`<circle cy="10.500" r="3" fill="#ffc83d"/>`,
 bola:c=>`<ellipse cy="10" rx="8" ry="9.500" fill="${c}"/><ellipse cx="-3" cy="6.500" rx="1.800" ry="3" fill="#fff" opacity=".55"/><path d="m-2 21 2-2.500 2 2.500Z" fill="${c}"/>`,
 abobora:c=>`<path d="M-1.500 0h3v5h-3Z" fill="#4f7a34"/><ellipse cy="13" rx="11" ry="9" fill="${c}"/><ellipse cy="13" rx="5" ry="9" fill="#fff" opacity=".1"/><path d="m-6 12 2-4 2 4ZM2 12l2-4 2 4ZM-6 15h12c-1 4-3.500 5-6 5s-5-1-6-5Z" fill="#2b1002"/>`};
const CHAPEUS={
 flores:'<path d="M2 16Q12 8 22 16" stroke="#3f8a4e" stroke-width="3" fill="none"/>'+[[3,15,"#ff7fa6"],[8,11.500,"#fff"],[13,10.500,"#ffc37a"],[18,12.500,"#ff7fa6"],[21.500,16,"#fff"]].map(([x,y,f])=>[0,72,144,216,288].map(a=>`<circle cx="${x}" cy="${y-2.200}" r="1.700" fill="${f}" transform="rotate(${a} ${x} ${y})"/>`).join("")+`<circle cx="${x}" cy="${y}" r="1.300" fill="#ffc83d"/>`).join(""),
 coracoes:'<path d="M7 18 5 9M17 18l2-9" stroke="#fff" stroke-width="1.200"/><path d="M3 18q9-7 18 0" stroke="#e8345a" stroke-width="2.600" fill="none"/><path d="M5 10C1 7 0 5.500 0 4a2.500 2.500 0 0 1 5-1 2.500 2.500 0 0 1 5 1C10 5.500 9 7 5 10ZM19 10c-4-3-5-4.500-5-6a2.500 2.500 0 0 1 5-1 2.500 2.500 0 0 1 5 1c0 1.500-1 3-5 6Z" fill="#ff4467"/>',
 arco:ARCO.map((f,i)=>`<path d="M${1+i*1.500} 18a${11-i*1.500} ${11-i*1.500} 0 0 1 ${22-i*3} 0" stroke="${f}" stroke-width="1.700" fill="none"/>`).join("")+'<circle cx="2.500" cy="18" r="2.500" fill="#fff"/><circle cx="5.500" cy="17.500" r="2.200" fill="#fff"/><circle cx="21.500" cy="18" r="2.500" fill="#fff"/><circle cx="18.500" cy="17.500" r="2.200" fill="#fff"/>',
 bone:'<path d="M3 16C3 6 20 5 20 16Z" fill="#c8402c"/><path d="M12 7.500C9 9 8 12 8 16h8c0-4-1-7-4-8.500Z" fill="#fff"/><path d="M12 14h11c1 0 1 4-1 4H4Z" fill="#8f2a1c"/><circle cx="12" cy="7.500" r="1.300" fill="#8f2a1c"/>',
 boneverde:'<path d="M3 16C3 6 20 5 20 16Z" fill="#1f9e4a"/><path d="M11.500 8.500 16.500 12l-5 3.500-5-3.500Z" fill="#ffd92e"/><circle cx="11.500" cy="12" r="1.700" fill="#23489e"/><path d="M12 15h11c1 0 1 3.500-1 3.500H4Z" fill="#ffd92e"/>',
 turbante:'<path d="M2 18C0 8 6 3 12 4c8-2 12 6 10 14-6-4-14-4-20 0Z" fill="#c8402c"/><path d="M2.500 14C8 8 16 8 22 14M4 9.500C9 5 15 5 20 9" stroke="#ffc94d" stroke-width="1.700" fill="none"/><circle cx="12" cy="4" r="3.500" fill="#2f8f52"/><circle cx="12" cy="4" r="1.300" fill="#ffc94d"/>',
 sol:'<ellipse cx="12" cy="15.500" rx="12" ry="3.200" fill="#f0c878"/><path d="M6 15C6 5 18 5 18 15Z" fill="#fbe0a0"/><path d="M6 12.500h12V15.500H6Z" fill="#ff6f8f"/><circle cx="16.500" cy="13" r="2.500" fill="#fff"/><circle cx="16.500" cy="13" r="1" fill="#ffc83d"/>',
 natal:'<path d="M4 15C5 7 11 2 17 4c3 1 4 4 4 6l-3-1c1 2 1 4 1 6Z" fill="#e02f3c"/><rect x="1.500" y="14" width="20" height="4.500" rx="2.200" fill="#fff"/><circle cx="21" cy="11" r="2.600" fill="#fff"/>',
 festa:'<path d="M12 3 18 18H6Z" fill="#e8bf5a"/><path d="m9.300 9.800 5.900 1.600M7.600 14l9.300 2.600" stroke="#23306e" stroke-width="1.800"/><circle cx="12" cy="3" r="2.200" fill="#fff"/>',
 penas:'<g><ellipse cx="6" cy="10" rx="2.600" ry="7.500" transform="rotate(-28 6 10)" fill="#35d6c2"/><ellipse cx="18" cy="10" rx="2.600" ry="7.500" transform="rotate(28 18 10)" fill="#ff5fa8"/><ellipse cx="12" cy="8.500" rx="2.800" ry="8" fill="#ffe066"/></g>',
 orelhas:'<g fill="#fff"><ellipse cx="7.500" cy="9.500" rx="3" ry="8.500" transform="rotate(-10 7.500 9.500)"/><ellipse cx="16.500" cy="9.500" rx="3" ry="8.500" transform="rotate(10 16.500 9.500)"/></g><g fill="#ffa9c8"><ellipse cx="7.500" cy="10" rx="1.300" ry="6" transform="rotate(-10 7.500 10)"/><ellipse cx="16.500" cy="10" rx="1.300" ry="6" transform="rotate(10 16.500 10)"/></g>',
 palha:'<ellipse cx="12" cy="15.500" rx="11.500" ry="3" fill="#d9a441"/><path d="M6 15c0-9 12-9 12 0Z" fill="#edc268"/><path d="M6 13.500h12V15.500H6Z" fill="#d3402f"/>',
 helice:'<path d="M4 18a8 8 0 0 1 16 0Z" fill="#4aa3ff"/><path d="M9.500 18c0-5 1-7.500 2.500-8 1.500.500 2.500 3 2.500 8Z" fill="#ffd43d"/><path d="M12 10V7" stroke="#fff"/><ellipse cx="8" cy="6.500" rx="4.500" ry="1.700" fill="#ff5f57"/><ellipse cx="16" cy="6.500" rx="4.500" ry="1.700" fill="#46c46f"/>',
 bruxa:'<path d="M13.500 0 17.500 15h-11Z" fill="#6b3a9c"/><path d="M7 12.500h10l.700 2.700H6.300Z" fill="#f07c1e"/><ellipse cx="12" cy="16.200" rx="11" ry="2.500" fill="#532a7d"/>'};
function enfeitar(){
 document.querySelectorAll("#varal,#cena,#astros,.chapeu").forEach(x=>x.remove());const e=EPOCAS[epoca];if(!e){ceu.trocar(null);return}
 const w=document.documentElement.clientWidth,n=Math.max(2,Math.round(w/190)),s=w/n,[tipo,...cs]=e.varal,muito=V.enfeites!=="pouco";let fio="M0 6",it="",mato="",nos="",i=0;
 const Y=t=>6+56*t*(1-t);
 for(let a=0;a<n;a++){fio+=`Q${(a+.5)*s} 34 ${(a+1)*s} 6`;for(const t of [.1,.3,.5,.7,.9]){const c=cs[i%cs.length];it+=`<g class="pende" transform="translate(${((a+t)*s).toFixed(1)} ${(Y(t)+(muito&&e.desce||0)).toFixed(1)}) rotate(${((.5-t)*22).toFixed(1)}) scale(.86)"><g class="mexe">${PENDURA[tipo](c,i,cs)}</g></g>`;i++}
  if(muito){if(a)nos+=`<g transform="translate(${a*s} 7) scale(.9)">${EN.no(epoca,cs[a%cs.length])}</g>`;
   // no Natal o fio vira um galho de pinheiro
   if(tipo==="luz")for(let q=0;q<s/3.200;q++){const t=q*3.200/s,x=(a+t)*s,y=Y(t);for(const d of [-1,1])mato+=`M${x.toFixed(1)} ${y.toFixed(1)}l${(5+q*7%4).toFixed(1)} ${(d*(4+q*5%5)).toFixed(1)}`}}}
 // o galho em dois tons, com frutinhas
 const galho=mato?`<path d="${mato}" stroke="#0e4427" stroke-width="2.200" stroke-linecap="round" fill="none"/><path d="${mato}" stroke="#2f8a50" stroke-width="1" stroke-linecap="round" fill="none" transform="translate(0 -1.200)"/>`+Array.from({length:n*4},(_,k)=>{const t=(k%4+.8)/4.400;return`<circle cx="${((k/4|0)+t)*s}" cy="${Y(t)-1}" r="2.300" fill="#e8343f"/><circle cx="${((k/4|0)+t)*s-.7}" cy="${Y(t)-1.700}" r=".700" fill="#fff"/>`}).join(""):"";
 const v=svg("",`0 0 ${w} 60`,`<path d="${fio}" fill="none" stroke="${tipo==="luz"?"#1f4d33":"#fff8"}" stroke-width="1.600"/>${galho}${muito?EN.recheio(epoca,n,s,Y):""}${it}${nos}`,`id="varal" width="${w}" height="60"`);
 v.onclick=ev=>festejar(ev.clientX,ev.clientY);
 if(muito){const h=Math.max(innerHeight,500);document.body.append(svg("",`0 0 ${w} ${h}`,EN.astros(epoca,w,h),`id="astros" width="${w}" height="${h}"`))}
 const[cw,ch,cd]=EN.chao(epoca,w);document.body.append(svg("",`0 0 ${cw} ${ch}`,cd,'id="cena"'),v);
 if(e.chapeu)document.querySelector(".marca").append(svg("chapeu","0 0 24 20",CHAPEUS[e.chapeu]));ceu.trocar(e)}
/* neve acumulada: acompanha a borda de cima e os cantos redondos do bloco, afina nas pontas e escorre um pouco */
function neve(w,raio,alto,sem){
 const R=Math.min(raio,w/2),A=Math.PI*.36,arco=R*A,total=w-2*R+2*arco,ru=(x,f)=>Math.sin(x*f+sem)+.6*Math.sin(x*f*2.300+sem*1.700)+.35*Math.sin(x*f*4.100+sem*.600),cima=[],baixo=[],n=Math.max(14,Math.round(total/5));
 for(let i=0;i<=n;i++){const q=i/n*total,ponta=Math.min(1,Math.min(q,total-q)/Math.min(26,total*.3)),e=Math.sin(ponta*Math.PI/2);let x,y,nx=0,ny=-1;
  if(q<arco){const a=A-q/R;nx=-Math.sin(a);ny=-Math.cos(a);x=R+R*nx;y=R+R*ny}else if(q>total-arco){const a=A-(total-q)/R;nx=Math.sin(a);ny=-Math.cos(a);x=w-R+R*nx;y=R+R*ny}else{x=R+q-arco;y=0}
  const h=e*alto*(.72+.17*ru(q,2.600/alto*.32)),b=e*alto*(.42+.5*Math.pow(Math.max(0,ru(q,3.400/alto*.38)/1.950),2.200));
  cima.push([x+nx*h,y+ny*h]);baixo.push([x-nx*b,y-ny*b])}
 const curva=(l,ini)=>l.reduce((d,p,i)=>{if(!i)return ini+p.map(v=>v.toFixed(1)).join(" ");const a=l[i-1];return d+`Q${a[0].toFixed(1)} ${a[1].toFixed(1)} ${((a[0]+p[0])/2).toFixed(1)} ${((a[1]+p[1])/2).toFixed(1)}`},"");
 const f=curva(cima,"M")+curva(baixo.slice().reverse(),"L")+"Z",luz=curva(cima.slice(3,-3).map(([x,y])=>[x,y+alto*.28]),"M");
 return`<path d="${f}" fill="#000" opacity=".22" transform="translate(0 ${(alto*.16).toFixed(1)})"/><path d="${f}" fill="#c3d6ea"/><path d="${f}" fill="#fff" transform="translate(0 ${(-alto*.14).toFixed(1)})"/><path d="${luz}" fill="none" stroke="#e6eff8" stroke-width="${(alto*.1).toFixed(1)}" stroke-linecap="round"/>`}
function nevar(){
 const on=!!epoca&&(epoca==="natal"||V.enfeites!=="pouco");document.querySelectorAll(".quadro,.medidor,#menu,.app .icone,#fLogin").forEach((b,i)=>{
  const w=on&&!b.closest(".quadros")&&!(b.id==="menu"&&innerWidth<781)?b.offsetWidth:0,mini=b.classList.contains("icone"),raio=w?parseFloat(getComputedStyle(b).borderTopLeftRadius)||0:0,k=w?epoca+w+"|"+raio:"";
  if((b.dataset.neve||"")===k)return;b.dataset.neve=k;b.querySelector(":scope>.neve")?.remove();if(!w)return;
  const q=svg("neve",`0 0 ${w} 30`,epoca==="natal"?neve(w,raio,mini?6.500:10,i*1.900+w%7):EN.borda(epoca,w,raio,mini?6.500:10,i+w%7));q.setAttribute("width",w);q.setAttribute("height",30);b.append(q)})}
/* o que fica em cima dos blocos e o desenho grande da tela inicial. Roda a cada pintura e so mexe quando muda */
function vestirBlocos(){nevar();
 const muito=epoca&&V.enfeites!=="pouco",larg=innerWidth>780,k=muito?epoca+larg:"";
 const por=(alvo,cls,f)=>{if(!alvo||(alvo.dataset.enf||"")===k)return;alvo.dataset.enf=k;alvo.querySelector(":scope>."+cls)?.remove();if(!k)return;const[w,h,d]=f(),q=svg(cls,`0 0 ${w} ${h}`,d);q.style.aspectRatio=w+"/"+h;q.onclick=e=>festejar(e.clientX,e.clientY);alvo.append(q)};
 document.querySelectorAll("#casa>.quadro,#move>.quadro").forEach((b,i)=>por(b,"emcima",()=>EN.topo(epoca,i)));
 document.querySelectorAll("#fLogin .canto").forEach((b,i)=>por(b,"emcima",()=>EN.topo(epoca,i)));
 por(document.querySelector("#maquina .pe"),"emcima",()=>EN.topo(epoca,5));
 por(document.querySelector(".heroi>div"),"ilustra",()=>EN.ilustra(epoca,!larg))}
/* o ceu: uma tela so, atras dos blocos. Para quando a aba some, quando um app esta aberto ou com efeitos desligados */
const ceu=(()=>{
 let c=null,x,w=0,h=0,e=null,ps=[],fs=[],pas=null,prox=0,fogo=0,ult=0,roda=0,frente=0,foto=null,guardados={};const R=(a,b)=>a+Math.random()*(b-a),um=l=>l[Math.random()*l.length|0],PI2=6.2832;
 const cp=new Path2D(CORACAO),es=new Path2D(ESTRELA),MORC=new Path2D("M0 0C6-8 14-10 26-6 20-3 19 1 19 5 14 2 10 3 8 8 5 5 3 5 0 9-3 5-5 5-8 8-10 3-14 2-19 5-19 1-20-3-26-6-14-10-6-8 0 0Z"),COE=new Path2D("M-20 8C-22-4-10-10 0-6 2-10 5-12 8-12L4-26C6-30 10-26 11-14L14-26C18-28 18-20 15-12 20-10 21-4 16-1 12 1 10 4 11 9H4L2 6-6 9H-18ZM-22 0a4 4 0 1 0 .1 0Z"),
  TRE=new Path2D("M-46-2h34c4 0 5-6 9-8 3 6-1 18-8 18h-28c-6 0-9-4-7-10ZM-44 13h38c5 0 7-3 7-5M-34 8v5M-14 8v5"),REN=new Path2D("M0 0c4-2 14-2 18 0l5-8 6 1-1 4-4 1-3 8 5 7-2 1-7-6H6L1 15l-2-1 3-8ZM24-8l-3-7M24-8l3-7M22-12l-4-2M26-12l4-1");
 const nivelA=()=>document.documentElement.dataset.efeitos,parado=()=>!e||nivelA()==="desligado"||document.hidden||vista==="abrir";
 /* cada figura e desenhada uma vez so, com detalhe, e depois carimbada: fica bonito e leve */
 function carimbo(t,cor,v){const k=t+cor+v;if(guardados[k])return guardados[k];const q=el("canvas",{width:96,height:96}),g=q.getContext("2d");g.translate(48,48);g.lineCap=g.lineJoin="round";g.fillStyle=g.strokeStyle=cor;
  const luz=(a,b,r,o)=>{const d=g.createRadialGradient(a,b,0,a,b,r);d.addColorStop(0,`rgba(255,255,255,${o})`);d.addColorStop(1,"rgba(255,255,255,0)");g.fillStyle=d};
  if(t==="floco"){for(let i=0;i<6;i++){g.save();g.rotate(i*PI2/6);g.lineWidth=4.500;g.beginPath();g.moveTo(0,0);g.lineTo(0,-40);const b=[[-26,12],[-14,8],[-34,7]].slice(0,v+1);for(const[y,s]of b){g.moveTo(-s,y-s*.8);g.lineTo(0,y);g.lineTo(s,y-s*.8)}g.stroke();if(v===1){g.beginPath();g.arc(0,-41,4,0,PI2);g.fill()}g.restore()}g.beginPath();g.arc(0,0,v===2?9:5,0,PI2);v===2?g.stroke():g.fill()}
  else if(t==="neve"||t==="brasa"){const d=g.createRadialGradient(0,0,0,0,0,44),b=t==="brasa";d.addColorStop(0,b?"#fff":cor);d.addColorStop(b?.14:.5,cor);if(b)d.addColorStop(.3,cor+"66");d.addColorStop(1,cor+"00");g.fillStyle=d;g.fillRect(-48,-48,96,96)}
  else if(t==="confete"){if(v===0)g.fillRect(-34,-17,68,34);else if(v===1){g.beginPath();g.arc(0,0,24,0,PI2);g.fill()}else if(v===2){g.lineWidth=10;g.beginPath();for(let i=0;i<=40;i++)g.lineTo(-40+i*2,Math.sin(i*.55)*16);g.stroke()}else{g.scale(3.600,3.600);g.translate(0,-10.500);g.fill(es)}if(v<2){g.fillStyle="#fff4";g.fillRect(-34,-17,v?0:68,v?0:12)}}
  else if(t==="petala"){g.beginPath();g.moveTo(-42,0);g.bezierCurveTo(-22,-34,22,-34,40,-8);g.lineTo(32,0);g.lineTo(40,8);g.bezierCurveTo(22,34,-22,34,-42,0);g.fill();luz(-20,0,50,.55);g.fill();g.strokeStyle="#0002";g.lineWidth=2;g.beginPath();g.moveTo(-38,0);g.quadraticCurveTo(0,-6,28,0);g.stroke()}
  else if(t==="coracao"){g.scale(3.600,3.600);g.translate(0,-8);g.fill(cp);luz(-5,3,13,.7);g.fill(cp)}
  else if(t==="folha"){g.beginPath();g.moveTo(-40,0);for(const[a,b]of[[-26,-14],[-20,-10],[-8,-26],[0,-14],[14,-24],[18,-10],[42,0],[18,10],[14,24],[0,14],[-8,26],[-20,10],[-26,14]])g.lineTo(a,b);g.closePath();g.fill();luz(-10,-12,36,.35);g.fill();g.strokeStyle="#0004";g.lineWidth=2.500;g.beginPath();g.moveTo(-46,0);g.lineTo(34,0);g.moveTo(-14,0);g.lineTo(-6,-16);g.moveTo(-14,0);g.lineTo(-6,16);g.moveTo(4,0);g.lineTo(13,-14);g.moveTo(4,0);g.lineTo(13,14);g.stroke()}
  else if(t==="pena"){g.beginPath();g.moveTo(-44,4);g.bezierCurveTo(-24,-20,20,-22,44,-4);g.bezierCurveTo(24,18,-14,18,-36,6);g.fill();luz(-6,-8,34,.5);g.fill();g.strokeStyle="#fffb";g.lineWidth=2;g.beginPath();g.moveTo(-46,5);g.quadraticCurveTo(0,-5,38,-3);for(let i=0;i<6;i++){g.moveTo(-22+i*10,1-i*.6);g.lineTo(-14+i*10,-10);g.moveTo(-22+i*10,1-i*.6);g.lineTo(-14+i*10,9)}g.stroke()}
  else if(t==="serpentina"){g.lineWidth=7;g.beginPath();for(let i=0;i<=60;i++)g.lineTo(-42+i*1.4,Math.sin(i*.42)*20);g.stroke();g.strokeStyle="#fff7";g.lineWidth=2;g.stroke()}
  else if(t==="brilho"){g.beginPath();g.moveTo(0,-42);g.quadraticCurveTo(4,-4,42,0);g.quadraticCurveTo(4,4,0,42);g.quadraticCurveTo(-4,4,-42,0);g.quadraticCurveTo(-4,-4,0,-42);g.fill();luz(0,0,20,1);g.fill()}
  else if(t==="flor"){for(let i=0;i<6;i++){g.beginPath();g.ellipse(0,-22,11,18,0,0,PI2);g.fill();g.rotate(PI2/6)}g.fillStyle="#ffc83d";g.beginPath();g.arc(0,0,11,0,PI2);g.fill()}
  else if(t==="bandeirinha"){g.fillStyle=["#f0503c","#ffc93d","#3f9be0","#46b56a"][Object.keys(guardados).length%4];g.beginPath();g.moveTo(-22,-30);g.lineTo(22,-30);g.lineTo(22,32);g.lineTo(0,14);g.lineTo(-22,32);g.fill()}
  else if(t==="morcego"){g.scale(1.6,1.6);g.fill(MORC);g.fillStyle="#ff5548";g.fillRect(-3,1,2,2);g.fillRect(1.5,1,2,2)}
  else if(t==="borboleta"){for(const z of[-1,1]){g.beginPath();g.moveTo(0,0);g.bezierCurveTo(z*14,-40,z*48,-34,z*36,-8);g.bezierCurveTo(z*46,4,z*26,34,0,6);g.fill()}luz(0,-6,40,.45);g.fillStyle="#fff9";for(const z of[-1,1]){g.beginPath();g.arc(z*25,-17,5,0,PI2);g.fill()}g.fillStyle="#2b1b44";g.beginPath();g.ellipse(0,0,3,20,0,0,PI2);g.fill()}
  else if(t==="bola"){g.beginPath();g.ellipse(0,-14,24,29,0,0,PI2);g.fill();luz(-9,-26,22,.75);g.fill();g.fillStyle=cor;g.beginPath();g.moveTo(-5,20);g.lineTo(0,13);g.lineTo(5,20);g.fill();g.strokeStyle="#fff9";g.lineWidth=1.500;g.beginPath();g.moveTo(0,20);g.quadraticCurveTo(8,32,0,46);g.stroke()}
  else{g.lineWidth=3;g.beginPath();g.arc(0,0,40,0,PI2);g.stroke();luz(-14,-16,20,.7);g.beginPath();g.arc(0,0,38,0,PI2);g.fill();g.lineWidth=4;g.beginPath();g.arc(0,0,30,.2,1.100);g.stroke()}
  return guardados[k]=q}
 function nasce(p={},tudo){const t=Array.isArray(e.cai)?um(e.cai):e.cai,sobe=t==="brasa"||t==="bola"||t==="bolha";
  p.x=R(-20,w+20);p.y=tudo?R(-10,h):sobe?h+30:-20;p.g=0;p.vida=1e9;p.t=t;p.c=um(e.cores);p.f=R(0,PI2);p.fv=R(.5,1.600);p.r=R(0,PI2);p.rv=R(-1.500,1.500);p.k=0;
  const[v,s]={neve:[[22,62],[1.500,4]],confete:[[34,80],[5,8.500]],petala:[[22,46],[6,11]],coracao:[[20,42],[7,15]],folha:[[28,60],[8,14]],brasa:[[-70,-26],[3,8]],bola:[[-44,-22],[16,30]],bolha:[[-48,-18],[3,11]],pena:[[16,36],[11,18]],serpentina:[[26,50],[13,20]],brilho:[[8,24],[4,9]],flor:[[18,40],[7,12]],bandeirinha:[[24,44],[6,9]],morcego:[[14,34],[8,15]],borboleta:[[10,26],[8,13]]}[t];p.s=R(...s);p.vy=R(...v);p.vx=R(-8,8);p.o=t==="bola"?.75:t==="bolha"?.6:R(.55,.95);
  if(t==="morcego")p.c="#0c0512";if(t==="morcego"||t==="borboleta"){p.vx=R(18,42)*(Math.random()<.5?-1:1);p.fv=R(7,11);p.rv=0;p.r=R(-.3,.3)}
  if(t==="neve"){if(Math.random()<.36){p.t="floco";p.k=Math.random()*3|0;p.s=R(5,11);p.o=R(.6,.95);p.rv=R(-.7,.7)}p.vy=14+p.s*(p.t==="floco"?4:12)}
  if(t==="confete"){p.k=um([0,0,1,2,3]);if(p.k>1)p.s*=1.400}return p}
 function encher(){ps=[];if(!e)return;const n=Math.round(Math.min(110,w*h/9e3)*(e.n||1)*(e.cai.includes("bola")?.45:1)*(nivelA()==="leve"?.4:1)*(V.enfeites==="pouco"?.5:1));for(let i=0;i<n;i++)ps.push(nasce({},true))}
 function forma(p){x.globalAlpha=p.o*Math.min(1,p.vida*1.600);if(p.t==="ponto"){x.fillStyle=p.c;x.beginPath();x.arc(p.x,p.y,p.s,0,PI2);x.fill();return}
  const i=carimbo(p.t,p.c,p.k||0),s=p.s/42;x.save();x.translate(p.x,p.y);if(p.t==="coracao")x.rotate(Math.sin(p.f)*.35);else if(p.t==="bola")x.rotate(Math.sin(p.f)*.08);else if(p.t==="pena")x.rotate(Math.sin(p.f)*.9+1.2);else if(p.t!=="bolha"&&p.t!=="brilho"&&p.t!=="neve"&&p.t!=="brasa")x.rotate(p.r);
  const vira=p.t==="confete"||p.t==="petala"||p.t==="folha"?Math.max(.18,Math.abs(Math.cos(p.f))):1;if(p.t==="morcego"||p.t==="borboleta")x.scale(p.t==="morcego"?s:s*(.3+.7*Math.abs(Math.sin(p.f))),p.t==="morcego"?s*(.5+.5*Math.abs(Math.sin(p.f))):s);else if(p.t==="brilho"){const z=s*(.35+.65*Math.abs(Math.sin(p.f)));x.scale(z,z)}else x.scale(s,s*vira);x.drawImage(i,-48,-48);x.restore()}
 /* quem atravessa a tela: silhueta desenhada aqui ou uma peca dos enfeites */
 function revelar(n){foto=null;const pc=EN.P[n==="arcoiris"?"unicornio":n];if(!pc)return;const[a,b,d]=pc,im=new Image(),u=URL.createObjectURL(new Blob([`<svg xmlns="http://www.w3.org/2000/svg" width="${a*2}" height="${b*2+16}" viewBox="${-a/2} ${-b-4} ${a} ${b+8}">${d}</svg>`],{type:"image/svg+xml"}));im.onload=()=>{const q=el("canvas",{width:a*2,height:b*2+16});q.getContext("2d").drawImage(im,0,0);if(e?.passa===n)foto=q;URL.revokeObjectURL(u)};im.src=u}
 function passar(dt){if(!pas)return;if((e.passa==="arcoiris"||e.passa==="aviao")&&foto){const s=pas.v>0?1:-1,y=pas.y+Math.sin(pas.f*1.4)*10;if(e.passa==="arcoiris")ARCO.forEach((f,i)=>{x.globalAlpha=.7;x.strokeStyle=f;x.lineWidth=5.5;x.beginPath();for(let q=0;q<=20;q++)x.lineTo(pas.x-s*(24+q*13),y-13+i*5.2+Math.sin(pas.f*3-q*.45)*(1+q*.35));x.stroke()});pas.x+=pas.v*dt;pas.f+=dt;x.globalAlpha=1;x.save();x.translate(pas.x,y);x.scale(s*.62*pas.k,.62*pas.k);x.drawImage(foto,-foto.width/2,-foto.height/2);x.restore();if(pas.x<-420||pas.x>w+420){pas=null;prox=R(14,30)}return}pas.x+=pas.v*dt;pas.f+=dt;const s=pas.v>0?1:-1;x.save();x.globalAlpha=.9;x.translate(pas.x,pas.y+Math.sin(pas.f*1.400)*10);x.lineCap="round";x.lineWidth=2;
  if(foto){const n=e.passa==="borboleta"?4:1;for(let i=0;i<n;i++){x.save();x.translate(-s*i*52,Math.sin(pas.f*2.200+i*1.700)*22+i*31%40);x.rotate(Math.sin(pas.f*1.300+i)*.14);const k=(n>1?.5-i*.05:.62)*pas.k;x.scale(n>1?k*(.35+.65*Math.abs(Math.sin(pas.f*7+i))):k,k);x.drawImage(foto,-foto.width/2,-foto.height/2);x.restore()}x.restore()}
  else{x.scale(s*pas.k,pas.k);
  if(e.passa==="treno"){x.fillStyle="#ffe7b0";x.strokeStyle="#ffe7b0";x.fill(TRE);x.stroke(TRE);x.beginPath();x.arc(-28,-14,8,0,PI2);x.arc(-24,-25,5,0,PI2);x.fill();for(let i=0;i<4;i++){x.save();x.translate(18+i*38,-6-i*4+Math.sin(pas.f*6+i)*2);x.fill(REN);x.stroke(REN);if(i===3){x.fillStyle="#ff4a3d";x.beginPath();x.arc(30,-6,2.600,0,PI2);x.fill()}x.restore()}x.lineWidth=1;x.beginPath();x.moveTo(-4,-4);x.lineTo(150,-18);x.stroke();if(Math.random()<.6)fs.push({t:"ponto",x:pas.x-s*50*pas.k,y:pas.y+R(-8,12),vx:-s*R(4,20),vy:R(4,24),g:0,s:R(.8,2.200),c:um(["#ffe7b0","#fff","#ffd34d"]),o:.9,vida:1.600,f:0,fv:0,r:0,rv:0})}
  else if(e.passa==="morcegos"){x.fillStyle="#0c0512";for(let i=0;i<7;i++){x.save();x.translate(-i*40,Math.sin(pas.f*2+i*2)*14+i*17%30);x.scale(.9,.55+.45*Math.sin(pas.f*11+i));x.fill(MORC);x.fillStyle="#ff5548";x.fillRect(-2.500,1,1.600,1.600);x.fillRect(1,1,1.600,1.600);x.fillStyle="#0c0512";x.restore()}}
  else if(e.passa==="gaivotas"){x.strokeStyle="#fff";x.lineWidth=2.600;for(let i=0;i<5;i++){const a=Math.sin(pas.f*5+i)*6,X=-i*34,Y=i*19%34;x.beginPath();x.moveTo(X-15,Y-a);x.quadraticCurveTo(X-6,Y-7,X,Y);x.quadraticCurveTo(X+6,Y-7,X+15,Y-a);x.stroke()}}
  else if(e.passa==="coelho"){x.translate(0,-Math.abs(Math.sin(pas.f*5))*26);x.fillStyle="#fff";x.fill(COE);x.fillStyle="#2b1b33";x.beginPath();x.arc(13,-7,1.500,0,PI2);x.fill();x.fillStyle="#ffb3cf";x.beginPath();x.arc(18,-4,1.500,0,PI2);x.fill()}
  x.restore()}
  if(pas.x<-230||pas.x>w+230){pas=null;prox=R(14,30)}}
 function estourar(X,Y,n,cores,t,forca){for(let i=0;i<n;i++){const a=R(0,PI2),v=forca*Math.sqrt(R(.1,1));fs.push({t,k:t==="confete"?um([0,0,1,2,3]):0,x:X,y:Y,vx:Math.cos(a)*v,vy:Math.sin(a)*v-(t==="ponto"?0:forca*.5),g:t==="ponto"?46:260,s:t==="coracao"?R(8,16):t==="ponto"?R(1,2.200):R(5,9),c:um(cores),o:1,vida:R(1,2),f:R(0,6),fv:R(3,9),r:R(0,6),rv:R(-6,6)})}}
 function passo(t){roda=0;if(parado()){x?.clearRect(0,0,w,h);return}roda=requestAnimationFrame(passo);const min=frente>0?15:nivelA()==="leve"?48:30;if(t-ult<min)return;const dt=Math.min(.1,(t-ult)/1000);ult=t;x.clearRect(0,0,w,h);
  for(const p of ps){p.f+=p.fv*dt;p.r+=p.rv*dt;p.x+=(p.vx+Math.sin(p.f)*14)*dt;p.y+=p.vy*dt;if(p.y>h+30||p.y<-40)nasce(p);forma(p)}
  if(nivelA()!=="leve"){if(e.passa){if(!pas&&(prox-=dt)<0){const d=Math.random()<.5?1:-1;pas={x:d>0?-180:w+180,y:e.passa==="coelho"?h-60:e.passa==="trio"?h-(w<781?150:78):R(h*.12,h*.42),v:d*(e.passa==="morcegos"?120:foto?46:80),k:w<600?.75:1.100,f:0}}passar(dt)}
   if(e.fogos&&(fogo-=dt)<0){fogo=R(.900,2.400);const cc=um([["#ffd977","#fff3cf"],["#ff8a8a","#ffd0d0"],["#8cc4ff","#dcecff"],["#9af0c0","#fff"],["#e2a6ff","#fff"]]),X=R(w*.08,w*.95),Y=R(h*.08,h*.45);estourar(X,Y,46,cc,"ponto",R(90,170));estourar(X,Y,20,["#fff"],"ponto",60)}}
  fs=fs.filter(p=>(p.vida-=dt)>0);for(const p of fs){p.vy+=p.g*dt;p.vx*=1-.9*dt;p.x+=p.vx*dt;p.y+=p.vy*dt;p.f+=p.fv*dt;p.r+=p.rv*dt;forma(p)}
  if(frente>0&&(frente-=dt)<=0)c.classList.remove("frente");x.globalAlpha=1}
 const ligar=()=>{if(!roda&&!parado()){ult=performance.now();roda=requestAnimationFrame(passo)}};
 function medida(){if(!c)return;const q=Math.min(devicePixelRatio||1,nivelA()==="leve"?1:1.500);w=innerWidth;h=innerHeight;c.width=w*q;c.height=h*q;x.setTransform(q,0,0,q,0,0)}
 return{ligar,medida(){medida();encher();ligar()},trocar(n){e=n||null;fs=[];pas=null;prox=3;fogo=1;frente=0;foto=null;guardados={};if(!e){c?.remove();c=null;x=null;ps=[];return}
  if(!c){c=el("canvas",{id:"ceu"});c.setAttribute("aria-hidden","true");x=c.getContext("2d")}document.body.append(c);c.classList.remove("frente");if(e.passa)revelar(e.passa);medida();encher();ligar()},
  festa(X,Y){if(parado())return;const T0=[].concat(e.cai);c.classList.add("frente");frente=2.200;estourar(X,Y,70,T0[0]==="neve"?["#ffffff","#ffd98a","#ff6a5c","#4fd07a"]:e.cores,T0[0]==="coracao"?"coracao":T0[0]==="pena"?"pena":"confete",320);ligar()}}})();
const festejar=(X,Y)=>ceu.festa(X,Y);
/* fora das datas comemorativas, as cores acompanham o relogio. cor = fundo, a, b, c, janelas, destaque */
const HORAS={manha:{nome:"manhã",modo:"claro",cor:["#e8f1f2","#a9dbe6","#ffd9b0","#cfe6c9","#f7fbfb","#8a5300"]},
 tarde:{nome:"tarde",modo:"claro",cor:["#e3ecf5","#a8cdf0","#b9e3d8","#f2e3a8","#f6f9fc","#14558f"]},
 entardecer:{nome:"entardecer",modo:"escuro",cor:["#241024","#a3463a","#7a3566","#3a2a6b","#3a2136","#ffc48a"]},
 noite:{nome:"noite",modo:"escuro",cor:["#0a0e1a","#1d2b57","#32235c","#0d3346","#161d33","#b8c8ff"]}};
const horaDe=d=>{const h=d.getHours();return h>=5&&h<12?"manha":h>=12&&h<17?"tarde":h>=17&&h<19?"entardecer":"noite"};
const horaAtual=()=>V.hora==="desligado"||epocaAtual()?null:horaDe(new Date());
let horaVestida=null;
function vestir(){
 const h=document.documentElement,n=epocaAtual(),e=EPOCAS[n],K=["--fundo","--a","--b","--c","--solido","--luz"];
 if(e){h.dataset.fundo="epoca";h.dataset.epoca=n;h.dataset.enf=V.enfeites==="pouco"?"pouco":"muito";const cl=V.modo==="claro";e.cor.forEach((c,i)=>h.style.setProperty(K[i],cl&&i<5?clarear(e.cor[i===0||i===4?1:i],[.84,.55,.6,.66,.93][i]):c))}
 else{delete h.dataset.epoca;delete h.dataset.enf;h.style.removeProperty("--fundo");h.style.removeProperty("--solido")}
 const t=HORAS[horaVestida=horaAtual()];
 h.dataset.modo=t?t.modo:V.modo;
 if(t){if(V.fundo!=="papel"){h.dataset.fundo="hora";t.cor.forEach((c,i)=>h.style.setProperty(K[i],c))}else h.style.setProperty("--luz",t.cor[5])}
 const ch=n+"|"+(n&&V.enfeites);if(ch!==vestido){vestido=ch;epoca=n;enfeitar()}vestirBlocos()}
function pintarEpoca(){vestirBlocos();const b=$("epoca");if(!b)return;const n=epocaAtual()||epocaDoDia();b.hidden=!n;if(!n)return;const on=!!epocaAtual(),t=(on?"Tema ":"Ligar tema ")+EPOCAS[n].de;if(b.dataset.t===t)return;b.dataset.t=t;b.setAttribute("aria-pressed",on);b.title=on?"Desligar o tema":"Ligar o tema";b.replaceChildren(ic(EPOCAS[n].icone),t)}
let larguraAnt=innerWidth,tamanho;addEventListener("resize",()=>{clearTimeout(tamanho);tamanho=setTimeout(()=>{if(!epoca)return;if(innerWidth!==larguraAnt){larguraAnt=innerWidth;enfeitar();vestirBlocos()}else ceu.medida()},200)});
document.addEventListener("visibilitychange",()=>ceu.ligar());addEventListener("hashchange",()=>setTimeout(()=>ceu.ligar(),50));
new MutationObserver(()=>epoca&&ceu.medida()).observe(document.documentElement,{attributes:true,attributeFilter:["data-efeitos"]});
setInterval(()=>{if(epocaAtual()!==epoca||horaAtual()!==horaVestida)aplicar(V);pintarEpoca()},60000);
let pisca=0;setInterval(()=>{const d=document.documentElement.dataset;if(!epoca||document.hidden||vista==="abrir"||d.efeitos==="leve"||d.efeitos==="desligado"){if(d.pisca)delete d.pisca;return}d.pisca=pisca=(pisca+1)%3},750);
function aplicar(v,papel){
 V=v;const h=document.documentElement,d=h.dataset,st=h.style;
 d.fundo=v.fundo;d.modo=v.modo;d.icones=v.icones;d.fonte=v.fonte;d.menu=v.menu;
 const p={"--luz":v.destaque,"--raio":v.cantos+"px","--vidro":v.vidro/100,"--escurecer":v.escurecer/100,"--a":v.cores[0],"--b":v.cores[1],"--c":v.cores[2]};
 for(const k in p){if(["--a","--b","--c"].includes(k)&&v.fundo!=="cores")st.removeProperty(k);else st.setProperty(k,p[k])}
 vestir();
 if(papel!==undefined){papelUrl=papel;papel?st.setProperty("--papel",`url("${papel}")`):st.removeProperty("--papel")}
 document.querySelector("meta[name=theme-color]").content=getComputedStyle(h).getPropertyValue("--fundo").trim().startsWith("#")?getComputedStyle(h).getPropertyValue("--fundo").trim():"#071d22";$("marca").textContent=$("tituloLogin").textContent=v.nome;titulo();mem.por("visual",JSON.stringify({...v,fundo:v.fundo==="papel"?"noite":v.fundo}))}
const titulo=()=>document.title=vista?`${vista==="abrir"?janelas.find(j=>j.id===atual)?.nome||"App":SECOES.find(x=>x[0]===vista)[1]} · ${V.nome}`:V.nome||"MV OS";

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
function abrir(larga,...f){caixa.className=larga?"larga":"";caixa.replaceChildren(...f);caixa.classList.toggle("foto",!!caixa.querySelector("#visor"));if(!caixa.open)caixa.showModal()}
const soltar=()=>caixa.oncancel=caixa.onkeydown=caixa.ontouchstart=caixa.ontouchend=null;
const fechar=()=>{soltar();caixa.close()};
// o aviso de fechou chega depois: se outra janela ja abriu no lugar, nao limpa
caixa.onclose=()=>{if(caixa.open)return;caixa.replaceChildren();soltar()};
caixa.onclick=e=>{if(e.target===caixa&&!caixa.querySelector(".editor"))fechar()};
const cancelar=(t="Cancelar")=>el("button.botao",{type:"button",onclick:fechar},t);
function formulario(titulo,campos,botao,enviar,perigo){
 const erro=el("p.erro",{role:"alert"}),b=el("button.botao."+(perigo?"perigo":"forte"),{},botao);
 abrir(false,el("form",{onsubmit:async e=>{e.preventDefault();b.disabled=true;erro.textContent="";try{await enviar();fechar()}catch(x){erro.textContent=x.message}b.disabled=false}},el("h2",{},titulo),...campos,erro,el("div.acoes",{},cancelar(),b)));
 const i=caixa.querySelector("input:not([type=checkbox])");if(i){i.focus();i.select()}}
const campo=(rot,p={})=>{const i=el(p.linhas?"textarea":"input",p.linhas?{rows:p.linhas,...p}:p);const l=el("label",{},rot,i);l.campo=i;return l};

/* navegacao */
const SECOES=[["inicio","Início","inicio"],["arquivos","Arquivos","pasta"],["fotos","Fotos","Fotos"],["musicas","Músicas","Músicas"],["notas","Notas","notas"],["apps","Apps","loja"],["monitor","Monitor","pulso"],["terminal","Terminal","terminal"],["psmove","PS Move","psmove"],["ajustes","Ajustes","ajustes"]];
const NO_MAIS=["musicas","notas","monitor","terminal","psmove","ajustes"];
const SO_DONO=["apps","monitor","terminal","psmove"],membro=()=>!!E?.conta;
function montarMenu(){$("secoes").replaceChildren(...SECOES.filter(s=>!membro()||!SO_DONO.includes(s[0])).map(([k,n,i])=>el("a"+(!membro()&&NO_MAIS.includes(k)?".sogrande"+(k==="ajustes"?"":".guardado"):""),{href:"#"+k,"data-k":k},ic(i),n)),membro()?"":el("button",{id:"mais",onclick:abrirMais},ic("menu"),"Mais"))}
function abrirMais(){const l=(h,i,n,cor)=>el("a",{href:h,onclick:fechar},cor?el("span.lad",{style:{background:cor}},ic(i)):ic(i),n);
 abrir(false,el("div.corpo",{},el("h2",{},V.nome),el("div.folha",{},el("button",{onclick:()=>{fechar();buscaRapida()}},ic("lupa"),"Buscar"),l("#musicas","Músicas","Músicas"),l("#notas","notas","Notas"),!membro()&&l("#monitor","pulso","Monitor"),!membro()&&l("#terminal","terminal","Terminal"),!membro()&&l("#psmove","psmove","PS Move"),l("#ajustes","ajustes","Ajustes"+(E.atualizacao.tem?" (tem atualização)":"")),janelas.length>0&&el("p.sub",{},"Apps abertos"),janelas.map(j=>l("#abrir/"+j.id,j.icone,j.nome,j.cor||"#4a5a63"))),el("p.sub",{},`${tam(E.disco.total-E.disco.usado)} livres · versão ${E.versao}`),el("div.acoes",{},cancelar("Fechar"))))}
const rota=()=>{const[k,...r]=location.hash.slice(1).split("/");if(k==="abrir")return["abrir",r[0]||""];return[SECOES.some(s=>s[0]===k)&&!(membro()&&SO_DONO.includes(k))?k:"inicio",r.map(x=>{try{return decodeURIComponent(x)}catch{return x}}).join("/")]};
const irPara=p=>location.hash="arquivos"+(p?"/"+p.split("/").map(encodeURIComponent).join("/"):"");
async function mostrar(){
 if($("painel").hidden)return;const[k,r]=rota();vista=k;editando=false;document.documentElement.classList.remove("selecionando");chaves={};chegando=true;
 $("navegador").hidden=k!=="abrir";$("conteudo").hidden=k==="abrir";document.documentElement.classList.toggle("navegando",k==="abrir");if(k!=="abrir"){cheia(false);pintarAbertos()}
 document.querySelectorAll("#secoes a").forEach(a=>a.dataset.k===k?a.setAttribute("aria-current","page"):a.removeAttribute("aria-current"));
 titulo();if($("mais"))NO_MAIS.includes(k)&&(k!=="ajustes"||innerWidth<=780)?$("mais").setAttribute("aria-current","page"):$("mais").removeAttribute("aria-current");scrollTo(0,0);
 await tentar(()=>({inicio:verInicio,abrir:()=>verJanela(r),arquivos:()=>verArquivos(r),apps:verApps,fotos:verFotos,musicas:verMusicas,notas:()=>verNotas(r),monitor:verMonitor,terminal:verTerminal,psmove:verPSMove,ajustes:verAjustes})[k]())}
window.onhashchange=mostrar;
let guardado=null;try{guardado=JSON.parse(mem.ler("visual"))}catch{}
aplicar(guardado||{nome:"MV OS",modo:"escuro",fundo:"mare",cores:["#0e5d66","#7d3b30","#0a3a50"],destaque:"#ffd3a0",vidro:50,escurecer:30,cantos:22,icones:"m",menu:"lado",fonte:"padrao",epoca:"auto",hora:"auto",enfeites:"muito"});
let chegando=false;
const pagina=(...f)=>{const c=$("conteudo");c.replaceChildren(...f.flat().filter(Boolean));if(!chegando)return;chegando=false;
 c.classList.remove("entra");if(nivel==="desligado")return;void c.offsetWidth;c.classList.add("entra");clearTimeout(pagina.t);pagina.t=setTimeout(()=>c.classList.remove("entra"),750);medir()};
/* efeitos: escolha guardada em cada aparelho. No automatico, mede a fluidez a cada troca de tela */
const NIVEIS={auto:"Automáticos",desligado:"Desligados",leve:"Leves",normal:"Normais",completo:"Completos"};
let efeitos=mem.ler("efeitos"),nivel="normal",lentas=0;
if(!NIVEIS[efeitos])efeitos="auto";
const calmo=matchMedia("(prefers-reduced-motion:reduce)");
function aplicarEfeitos(){let n=efeitos;
 if(n==="auto"){const[v,q]=(mem.ler("ritmo")||"").split("|");n=calmo.matches?"desligado":v==="leve"&&Date.now()-q<7*864e5?"leve":"normal"}
 nivel=document.documentElement.dataset.efeitos=n}
aplicarEfeitos();calmo.onchange=aplicarEfeitos;
function medir(){if(efeitos!=="auto"||nivel!=="normal")return;let ant=0,q=[];const passo=t=>{if(document.hidden)return;if(ant)q.push(t-ant);ant=t;if(q.length<28&&q.reduce((a,b)=>a+b,0)<1500)return requestAnimationFrame(passo);
 // descarta os primeiros quadros, que incluem a montagem da tela
 const r=q.slice(3),ruins=r.filter(x=>x>30).length/(r.length||1);lentas=ruins>.35?lentas+1:0;if(lentas>=2){mem.por("ritmo","leve|"+Date.now());aplicarEfeitos()}};requestAnimationFrame(passo)}
let chaves={};
// So redesenha quando muda, pra nao perder o foco do teclado
function redesenhar(id,dados,f){const c=JSON.stringify(dados);if(!$(id)||chaves[id]===c)return;chaves[id]=c;$(id).replaceChildren(...[f()].flat().filter(Boolean))}

/* inicio */
const endereco=p=>`http://${location.hostname}:${p}`;
const FIXOS=[{jan:"crafty",ini:"/panel/dashboard",nome:"Crafty",url:`https://${location.hostname}:8443/panel/dashboard`,icone:"cubo",cor:"#4a5a63"},{jan:"nextcloud",ini:"/",nome:"Nextcloud",url:`http://${location.hostname}`,icone:"nuvem",cor:"#1b679c"}];
const icone=(a,p)=>el("div.icone"+(p?".p":""),{style:a.cor?{background:a.cor}:{}},a.icone?ic(a.icone):a.simbolo||[...a.nome][0].toUpperCase());
const chaveApp=a=>a.id?(a.url?"l-":"a-")+a.id:"f-"+a.nome.toLowerCase();
let chaveInicio="";
/* frase da tela inicial: sorteada ao abrir, de acordo com a data e a hora. O "@" vira ", apelido" */
const SOIS={sol:'<circle cx="12" cy="12" r="4"/><path d="M12 3.500v2M12 18.500v2M3.500 12h2M18.500 12h2M6 6l1.400 1.400M16.600 16.600 18 18M18 6l-1.400 1.400M7.400 16.600 6 18"/>',lua:'<path d="M19.500 14A8 8 0 1 1 10 4.500 6.500 6.500 0 0 0 19.500 14Z"/>',tarde:'<path d="M5 17a7 7 0 0 1 14 0M2.500 17h19M12 4.500V7M5 8.500l1.500 1.500M19 8.500 17.500 10M7.500 20.500h9"/>',cafe:'<path d="M5 9.500h11.500v5a5 5 0 0 1-5 5H10a5 5 0 0 1-5-5ZM16.500 11H18a2.500 2.500 0 0 1 0 5h-1.800M8.500 3.500v2.500M12.500 3.500v2.500"/>',
 presente:'<path d="M4 9h16v3.500H4ZM5.500 12.500h13v7.500h-13ZM12 9v11M12 9C9 9 7 7.800 7 6.200S9.500 3.800 12 9c2.500-5.200 5-4.400 5-2.800S15 9 12 9Z"/>',fogos:'<path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.600 5.600l2.800 2.800M15.600 15.600l2.800 2.800M18.400 5.600l-2.800 2.800M8.400 15.600l-2.800 2.800M12 11.900h.01"/>',coracao:'<path d="M12 19.500C6 15.500 3.500 12.300 3.500 9A4.300 4.300 0 0 1 12 7.500 4.300 4.300 0 0 1 20.500 9c0 3.300-2.500 6.500-8.500 10.500Z"/>',estrela:'<path d="m12 3.500 2.500 5.600 6 .600-4.500 4 1.300 6-5.300-3.200-5.300 3.200 1.300-6-4.500-4 6-.600Z"/>',fogueira:'<path d="M12 3.500c.500 3.500 4.500 4.800 4.500 9a4.500 4.500 0 0 1-9 0c0-1.800 1-2.800 1.800-3.800.500 1.200 1.200 1.600 1.700 1.800C11.500 8.500 11 6 12 3.500ZM5 20.500l14-2M5 18.500l14 2"/>'};
Object.assign(D,SOIS);
function dataEspecial(d){
 const y=d.getFullYear(),m=d.getMonth()+1,x=d.getDate(),k=m*100+x,dif=(a)=>Math.round((new Date(y,d.getMonth(),x)-a)/864e5);
 const pas=dif(pascoa(y));
 const seg=mes=>m===mes&&d.getDay()===0&&x>7&&x<15;
 // [icone, chance de aparecer, frases]
 if(k===1224)return["estrela",1,["Feliz véspera de Natal@","A noite é de festa@","Já separou a roupa da ceia@?"]];
 if(k===1225)return["presente",1,["Feliz Natal@","Um Natal lindo pra você@","Ho ho ho@"]];
 if(k>=1218&&k<=1230)return["presente",.6,["Boas festas@","O ano tá quase acabando@","Clima de fim de ano por aqui","Que venham as festas@","Dezembro passou voando@"]];
 if(k===1231)return["fogos",1,["Último dia do ano@","Bora fechar o ano bem@","Falta pouco pra virada@"]];
 if(k===101)return["fogos",1,["Feliz Ano Novo@",`Bem-vindo a ${y}@`,"Ano novo, tudo novo@"]];
 if(k<=106)return["fogos",.5,[`${y} tá só começando@`,"Ano novo, projetos novos@"]];
 if(pas>=-50&&pas<=-47)return["fogos",.9,["Bom Carnaval@","Hoje tem bloquinho@?","Glitter liberado@"]];
 if(pas===0)return["estrela",1,["Feliz Páscoa@","Hoje chocolate não conta@"]];
 if(seg(5))return["coracao",1,["Feliz Dia das Mães","Já ligou pra sua mãe hoje@?"]];
 if(seg(8))return["coracao",1,["Feliz Dia dos Pais"]];
 if(k===501)return["estrela",1,["Feliz Dia do Trabalho@","Hoje é dia de descansar@"]];
 if(k===612)return["coracao",1,["Feliz Dia dos Namorados@","O amor tá no ar@"]];
 if(k===628)return["coracao",1,["Feliz Dia do Orgulho@","Orgulho de ser quem é@"]];
 if(k===613||k===624||k===629)return["fogueira",1,["Viva São João@","Olha a quadrilha@","Hoje tem canjica@?"]];
 if(m===6)return["fogueira",.3,["Clima de festa junina@","Olha a cobra! É mentira@"]];
 if(k===907)return["estrela",1,["Bom feriado@"]];
 if(k===1012)return["presente",1,["Feliz Dia das Crianças@"]];
 if(k===1031)return["lua",1,["Doces ou travessuras@?","Feliz Dia das Bruxas@"]];
 if(k===1120)return["estrela",1,["Feliz Dia da Consciência Negra@"]];
 return null}
function sortearFrase(){
 const d=new Date(),h=d.getHours(),w=d.getDay(),esp=dataEspecial(d);let ico,l;
 if(esp&&Math.random()<esp[1])[ico,,l]=esp;
 else if(h<5){ico="lua";l=["Boa madrugada@","Ainda por aí@?","Madrugada produtiva@?","Só mais cinco minutinhos@","O mundo dorme, você cria@"]}
 else if(h<12){ico=h<9?"cafe":"sol";l=["Bom dia@","Bora começar@?","Um café e vamos@","Dia novo, ideia nova@","Que bom te ver@"];if(w===1)l.push("Boa segunda@","Semana nova, bora@");if(w===0)l.push("Bom domingo@")}
 else if(h<18){ico="tarde";l=["Boa tarde@","Bora criar alguma coisa@?","O que vamos fazer hoje@?","Tudo pronto por aqui@","De volta ao trabalho@?"];if(w===5)l.push("Sextou@","Quase fim de semana@");if(w===6)l.push("Bom sábado@");if(w===0)l.push("Bom domingo@")}
 else{ico="lua";l=["Boa noite@","Que bom te ver@","Como foi o dia@?","Hora de relaxar@","Uma ideia antes de dormir@?"];if(w===5)l.push("Sextou@","Boa sexta@");if(w===6)l.push("Sabadou@");if(w===0)l.push("Domingo acabando@")}
 const ant=mem.ler("frase");if(l.length>1)l=l.filter(x=>x!==ant);const f=l[Math.floor(Math.random()*l.length)];mem.por("frase",f);return{ico,f,dia:d.toDateString()+(h<5?0:h<12?1:h<18?2:3)}}
let frase=null;
function pintarFrase(){
 const c=$("saud");if(!c)return;const d=new Date(),h=d.getHours(),dia=d.toDateString()+(h<5?0:h<12?1:h<18?2:3);
 if(!frase||frase.dia!==dia)frase=sortearFrase();
 const minha=V.frase==="minha"&&V.saudacao,nome=V.apelido||E.conta,t=minha?V.saudacao:frase.f.replace("@",nome?", "+nome:"");
 if(c.dataset.t===t)return;c.dataset.t=t;c.classList.toggle("longa",t.length>30);
 // uma palavra por vez aparece; o leitor de tela le a frase inteira
 c.setAttribute("aria-label",t);c.replaceChildren(el("span.simbolo",{"aria-hidden":"true",onclick:e=>festejar(e.clientX,e.clientY)},ic(minha?"estrela":frase.ico)),el("span.palavras",{"aria-hidden":"true"},t.split(" ").flatMap((p,i)=>[i?" ":"",el("span",{style:{animationDelay:.12+i*.07+"s"}},p)])))}
let casa=null,vivo=[],casaQuando=0;
const bloco=(titulo,acao,...f)=>el("section.vidro.quadro",{},el("header",{},el("h2",{},titulo),acao),...f);
const ir=(txt,h)=>el("a.vai",{href:h},txt,ic("seta"));
const TINTA={Pasta:"#c98a3a",Fotos:"#3f8a6a","Vídeos":"#b04f43","Músicas":"#8a559c",Documentos:"#3f74ad",Outros:"#65757d"};
const ladrilho=(i,g)=>el("span.lad"+(g?".g":""),{style:{background:TINTA[i.tipo]||TINTA.Outros}},i.tipo==="Fotos"&&!/\.svg$/i.test(i.nome)?el("img",{src:mini(i),alt:"",loading:"lazy",decoding:"async",onerror:e=>e.target.replaceWith(ic("Fotos"))}):ic(i.tipo));
const haQuanto=s=>{const d=Date.now()/1000-s;return d<90?"agora":d<3600?`há ${Math.round(d/60)} min`:d<86400?`há ${Math.round(d/3600)} h`:d<7*86400?`há ${plural(Math.round(d/86400),"dia","dias")}`:data(s)};
const BLOCOS={relogio:"Relógio e resumo",sistema:"Desempenho",apps:"Seus apps",servicos:"Serviços",notas:"Notas",recentes:"Arquivos recentes",espaco:"Espaço em disco",fotos:"Últimas fotos",backup:"Backup"};
const DO_MEMBRO=["relogio","notas","apps","recentes","espaco","fotos"];
function faisca(id){return el("div.faisca",{id,"aria-hidden":"true"})}
function desenharFaisca(id,v,teto){const c=$(id);if(!c||v.length<2)return;const mx=teto||Math.max(20480,...v),W=200,A=44,p=v.map((x,i)=>(W*i/(v.length-1)).toFixed(1)+","+(A-3-(A-6)*Math.min(1,x/mx)).toFixed(1)).join(" ");
 const t=document.createElement("template");t.innerHTML=`<svg viewBox="0 0 ${W} ${A}" preserveAspectRatio="none"><polygon points="0,${A} ${p} ${W},${A}" fill="var(--luz)" opacity=".16"/><polyline points="${p}" fill="none" stroke="var(--luz)" stroke-width="1.600" vector-effect="non-scaling-stroke" stroke-linejoin="round"/></svg>`;c.replaceChildren(t.content.firstChild)}
function verInicio(){
 const medida=(id,n,i)=>el("div.vidro.medidor",{},el("header",{},ic(i),n),el("b",{id:"v"+id},"…"),el("small",{id:"s"+id}),id==="Disco"?el("div.barra",{},el("i",{id:"bDisco"})):faisca("f"+id));
 const B={relogio:()=>el("section.heroi"+(V.relogio==="pequeno"?".pequeno":""),{},el("div",{},el("p.saud",{id:"saud",role:"heading","aria-level":"1"}),el("div.hora",{id:"hora"}),el("p.data",{id:"data"}),el("button.epoca",{id:"epoca",hidden:true,onclick:async e=>{const r=e.currentTarget.getBoundingClientRect(),ligou=!epocaAtual();if(await salvarVisual({epoca:ligou?"auto":"desligado"})&&ligou)festejar(r.left+r.width/2,r.top)}})),
   el("div.resumo",{},el("p.estado",{id:"resumo",role:"status"}),el("div.atalhos",{},el("button.botao.forte",{onclick:()=>{P="";$("escolher").click()}},ic("enviar"),"Enviar arquivos"),el("a.botao",{href:"#arquivos"},ic("pasta"),"Meus arquivos"),!membro()&&el("a.botao",{href:"#apps"},ic("loja"),"Instalar app")))),
  sistema:()=>el("section.medidores",{"aria-label":"Desempenho"},medida("Cpu","Processador","cpu"),medida("Ram","Memória","ram"),medida("Disco","Disco","disco"),medida("Rede","Rede","rede")),
  apps:()=>bloco("Seus apps",el("button.vai",{id:"editar",onclick:()=>{editando=!editando;pintar()}},"Organizar"),el("div.apps",{id:"apps"})),
  servicos:()=>bloco("Serviços",el("span.sub",{id:"noar"}),el("div",{id:"servicos"})),
  notas:()=>bloco("Notas",ir("Ver todas","#notas"),el("div",{id:"blocoNotas"})),
  recentes:()=>bloco("Arquivos recentes",ir("Ver todos","#arquivos"),el("div",{id:"recentes"})),
  espaco:()=>bloco(membro()?"Seu espaço":"Espaço em disco",!membro()&&el("a.vai",{href:"#monitor",onclick:()=>abaM="espaco"},"Detalhes",ic("seta")),el("div",{id:"espaco"})),
  fotos:()=>bloco("Últimas fotos",ir("Ver galeria","#fotos"),el("div",{id:"ultimas"})),
  backup:()=>bloco("Backup",el("a.vai",{href:"#ajustes",onclick:()=>aba="backup"},"Configurar",ic("seta")),el("div",{id:"copia"}))};
 const blocos=V.blocos.filter(b=>B[b]&&(!membro()||DO_MEMBRO.includes(b)));
 chaveInicio=JSON.stringify([V.blocos,V.relogio]);chaves={};
 pagina(el("div",{id:"alertas"}),el("div.casa"+(membro()?".dela":""),{id:"casa"},blocos.map(b=>{const x=B[b]();x.dataset.b=b;return x})),!blocos.length&&el("div.vidro.vazio",{},"Você escondeu todos os blocos. Liga de novo em Ajustes, na aba Aparência."));
 pintar();carregarCasa()}
async function carregarCasa(){casaQuando=Date.now();try{const c=await api("inicio");casa=c;if(c.passado&&vivo.length<5)vivo=c.passado.map(p=>p.slice(1));if(vista==="inicio")pintar()}catch{}}
function listaApps(){
 const l=[...FIXOS.filter(a=>!membro()||a.nome==="Nextcloud").map(a=>({...a,ir:a.url})),...E.apps.map(a=>({...a,jan:a.id,ini:"/",url2:endereco(a.porta),ir:a.estado==="running"?endereco(a.porta):"#apps",off:a.estado!=="running"})),...E.links.map(a=>({...a,ir:a.url,link:true}))].map(a=>({...a,k:chaveApp(a)}));
 const o=k=>{const i=V.ordem.indexOf(k);return i<0?999:i};return l.sort((x,y)=>o(x.k)-o(y.k))}
async function salvarVisual(d,refazer=true){const r=await tentar(()=>api("visual",d));if(r){E.visual=r.visual;aplicar(r.visual);if(refazer)pintar()}return r}
async function andar(k,passo){const ks=listaApps().map(a=>a.k),vis=ks.filter(x=>!V.ocultos.includes(x)||editando),i=vis.indexOf(k),j=i+passo;if(j<0||j>=vis.length)return;
 [vis[i],vis[j]]=[vis[j],vis[i]];await salvarVisual({ordem:vis});document.querySelector(`[data-app="${k}"] .setas button:nth-child(${passo<0?1:3})`)?.focus()}
function pintarInicio(){
 if(chaveInicio!==JSON.stringify([V.blocos,V.relogio]))return verInicio();
 if(Date.now()-casaQuando>60000)carregarCasa();
 redesenhar("alertas",[E.avisos,E.notas.lembretes],()=>[...E.notas.lembretes.map(cartaoLembrete),...E.avisos.map(a=>el("div.alerta",{role:"status"},a))]);
 pintarBlocoNotas();
 const e=E,por=(id,t)=>{if($(id)&&$(id).textContent!==t)$(id).textContent=t};
 if($("hora")){const n=new Date(),h=n.getHours(),d=n.toLocaleDateString("pt-BR",{weekday:"long",day:"numeric",month:"long"});
  por("hora",n.toLocaleTimeString("pt-BR",{hour:"2-digit",minute:"2-digit"}));por("data",d[0].toUpperCase()+d.slice(1));
  pintarFrase();pintarEpoca();
  const ruins=e.servicos.filter(s=>!s.ok&&!ocupado.has(s.id));$("resumo").classList.toggle("ruim",ruins.length>0||e.avisos.length>0);
  por("resumo",membro()?"Conectado ao servidor da família":ruins.length?(ruins.length===1?`${ruins[0].nome} está parado`:`${ruins.length} serviços parados`):e.avisos.length?plural(e.avisos.length,"aviso pra olhar","avisos pra olhar"):`Tudo funcionando há ${tempo(e.ligado)}`)}
 if($("vCpu")){const pr=100*e.ram.usado/e.ram.total,pd=100*e.disco.usado/e.disco.total;
  vivo.push([e.cpu,pr,e.rede.baixa,e.rede.sobe]);if(vivo.length>90)vivo.shift();
  por("vCpu",Math.round(e.cpu)+"%");por("sCpu",plural(e.nucleos,"núcleo","núcleos")+(e.temp==null?"":` · ${e.temp} °C`));
  por("vRam",Math.round(pr)+"%");por("sRam",`${tam(e.ram.usado)} de ${tam(e.ram.total)}`);
  por("vDisco",Math.round(pd)+"%");por("sDisco",tam(e.disco.total-e.disco.usado)+" livres");$("bDisco").style.width=pd+"%";$("bDisco").parentNode.classList.toggle("alta",pd>90);
  por("vRede",tam(e.rede.baixa)+"/s");por("sRede","Enviando "+tam(e.rede.sobe)+"/s");
  desenharFaisca("fCpu",vivo.map(x=>x[0]),100);desenharFaisca("fRam",vivo.map(x=>x[1]),100);desenharFaisca("fRede",vivo.map(x=>x[2]+x[3]))}
 por("noar",`${e.servicos.filter(s=>s.ok).length} de ${e.servicos.length} no ar`);
 if(casa){
  redesenhar("recentes",casa.recentes.map(i=>[i.p,i.data]),()=>casa.recentes.length?casa.recentes.slice(0,5).map(i=>el("button.rec",{onclick:()=>ver(i)},ladrilho(i),el("span.nome",{},i.nome,el("small",{},i.p.split("/").slice(0,-1).join(" / ")||"Meus arquivos")),el("span.n",{},tam(i.t)))):
   [el("div.convite",{},ic("enviar"),el("p",{},"Seus arquivos mais novos aparecem aqui."),el("button.botao",{onclick:()=>{P="";$("escolher").click()}},"Enviar o primeiro"))]);
  redesenhar("ultimas",casa.fotos.map(i=>i.p),()=>casa.fotos.length?[el("div.tira",{},casa.fotos.map((i,k)=>el("button",{"aria-label":i.nome,onclick:()=>{album=casa.fotos;verFoto(k)}},el("img",{src:mini(i),alt:"",loading:"lazy",onerror:e=>e.target.replaceWith(ic("Fotos"))}))))]:
   [el("div.convite",{},ic("Fotos"),el("p",{},"Envia fotos pra pasta Fotos e elas aparecem aqui."),el("a.botao",{href:"#arquivos/Fotos"},"Abrir pasta Fotos"))]);
  if(membro())redesenhar("espaco",e.cota,()=>{const lim=e.cota.limite;return[el("p.grande",{},tam(e.cota.usado)),el("p.sub",{},lim?`usados de ${tam(lim)}`:"usados, sem limite"),lim>0&&el("div.barra",{},el("i",{style:{width:Math.min(100,100*e.cota.usado/lim)+"%"}}))]});
  else{
   redesenhar("espaco",[casa.espaco.dados,Math.round(casa.espaco.livre/1e8),casa.espaco.medindo],()=>{const p=partesDisco(casa.espaco),q=[...p].sort((x,y)=>y[1]-x[1]).slice(0,5);return[el("p.grande",{},tam(casa.espaco.livre)),el("p.sub",{style:{marginBottom:"14px"}},`livres de ${tam(casa.espaco.total)}`),
    p.length?[el("div.pilha.fina",{},p.map(([k,b])=>el("i",{style:{width:100*b/casa.espaco.total+"%",background:CORES[k]}}))),el("div.legenda.uma",{},q.map(([k,b])=>el("div",{},el("i",{style:{background:CORES[k]}}),k,el("b",{},tam(b)))))]:el("p.sub",{},"Medindo o que ocupa espaço. Pode levar alguns minutos.")].flat()});
   const b=casa.backup||{},st=b.estado||{},ok=b.config?.uuid;
   redesenhar("copia",[ok,st,b.config],()=>ok?[el("div.selo"+(st.erro?".ruim":""),{},ic("escudo"),el("div",{},el("b",{},st.rodando?"Copiando agora":st.erro?"O último falhou":st.ultimo_ok?"Em dia":"Ainda sem cópia"),el("small",{},st.ultimo_ok?"Última cópia "+haQuanto(st.ultimo_ok):"Nenhuma cópia completa"))),el("p.sub",{},st.erro||`${b.config.nome}${b.config.auto?", todo dia às 4h":", só quando você pedir"}`),el("button.botao",{disabled:!!st.rodando,onclick:async()=>{if(await tentar(()=>api("backup",{acao:"iniciar"}),"Backup começou."))setTimeout(carregarCasa,1500)}},"Fazer backup agora")]:
    [el("div.convite",{},ic("escudo"),el("p",{},"Sem backup, um defeito no SSD leva tudo embora. Liga um HD externo no servidor."),el("a.botao",{href:"#ajustes",onclick:()=>aba="backup"},"Configurar backup"))])}}
 if($("editar")){$("editar").textContent=editando?"Pronto":"Organizar"}
 $("apps")?.classList.toggle("org",editando);
 redesenhar("apps",[e.links,e.apps.map(a=>[a.id,a.estado,a.porta]),editando,V.ordem,V.ocultos],()=>[
  ...listaApps().filter(a=>editando||!V.ocultos.includes(a.k)).map(a=>{const c=atalho(a,a.ir,a.off||V.ocultos.includes(a.k));c.dataset.app=a.k;if(!editando)return c;
   const oc=V.ocultos.includes(a.k);c.append(el("div.setas",{},el("button",{"aria-label":"Mover "+a.nome+" pra trás",onclick:()=>andar(a.k,-1)},"←"),
    el("button",{onclick:async()=>{if(a.link&&!membro()){if(await tentar(()=>api("links/remover",{id:a.id})))atualizar()}else salvarVisual({ocultos:oc?V.ocultos.filter(x=>x!==a.k):[...V.ocultos,a.k]})},"aria-label":(a.link&&!membro()?"Remover ":oc?"Mostrar ":"Esconder ")+a.nome},a.link&&!membro()?"Tirar":oc?"Mostrar":"Ocultar"),
    el("button",{"aria-label":"Mover "+a.nome+" pra frente",onclick:()=>andar(a.k,1)},"→")));return c}),
  !membro()&&el("div.app",{},el("button",{onclick:novoLink},el("div.icone",{},ic("mais")),"Atalho"))]);
 redesenhar("servicos",[e.servicos,[...ocupado]],()=>e.servicos.map(s=>{const o=ocupado.has(s.id);return el("div.item",{},el("i.ponto"+(s.ok&&!o?".ok":"")),el("div.nome",{},s.nome,el("small",{},o?"Reiniciando…":s.ok?"Funcionando":"Parado")),s.reinicia&&el("button.botao",{disabled:o,"aria-label":"Reiniciar "+s.nome,onclick:()=>reiniciar(s)},"Reiniciar"))}))}
function atalho(a,url,off){const fora=!url.startsWith("#");if(a.jan&&fora&&a.porta!==undefined||a.jan&&fora&&!a.id)return el("div.app"+(off?".off":""),{},el("a",{href:"#abrir/"+a.jan},icone(a),a.nome));return el("div.app"+(off?".off":""),{},el("a",{href:url,...(fora?{target:"_blank",rel:"noopener noreferrer"}:{})},icone(a),a.nome))}
function novoLink(){const sb=campo("Letra ou emoji (opcional)",{maxLength:4}),cr=campo("Cor",{type:"color",value:"#3d5566"}),n=campo("Nome",{maxLength:24,required:true}),u=campo("Endereço",{type:"url",placeholder:"http://192.168.0.10:8080",required:true});
 formulario("Novo atalho",[n,u,el("div.par",{},sb,cr)],"Adicionar",async()=>{await api("links/criar",{nome:n.campo.value,url:u.campo.value,simbolo:sb.campo.value,cor:cr.campo.value});await atualizar()})}
function reiniciar(s){formulario(`Reiniciar o ${s.nome}?`,[el("p",{},s.id==="crafty"?"O Minecraft roda dentro do Crafty. Quem estiver jogando vai cair.":"Os arquivos do Nextcloud ficam fora do ar por alguns instantes.")],"Reiniciar",async()=>{
 ocupado.add(s.id);pintar();api("servico",{id:s.id}).then(()=>avisar(`${s.nome} reiniciado. Pode levar um minutinho pra voltar.`),e=>avisar(e.message)).finally(()=>{ocupado.delete(s.id);atualizar()})})}

/* navegador: os apps continuam abertos quando voce troca de tela, ate fechar a aba */
let janelas=[],atual="";
const acharApp=id=>{const a=FIXOS.find(x=>x.jan===id&&(!membro()||id==="nextcloud"))||E.apps.find(x=>x.id===id);return a&&{id,nome:a.nome,icone:a.icone,cor:a.cor,ini:a.ini||"/",fora:a.jan?a.url:endereco(a.porta)}};
const quadro=j=>j&&$("quadros").querySelector(`[data-j="${j.id}"]`);
function cheia(on){document.documentElement.classList.toggle("cheia",on);const b=$("bCheia");if(b){b.setAttribute("aria-pressed",on);b.title=on?"Sair da tela cheia":"Tela cheia"}}
async function verJanela(id){
 let j=janelas.find(x=>x.id===id);
 if(!j){j=acharApp(id);if(!j){location.hash="inicio";throw new Error("Esse app não está instalado.")}
  if(janelas.length>=6)throw location.hash="inicio",new Error("Já tem 6 apps abertos. Fecha um antes de abrir outro.");
  janelas.push(j)}
 atual=id;pintarAbertos();titulo();if(!quadro(j))await carregarJanela(j)}
async function carregarJanela(j){
 const velho=quadro(j),aviso=el("div.abrindo",{"data-j":j.id},el("span.gira"),el("p",{},`Abrindo o ${j.nome}…`));velho?velho.replaceWith(aviso):$("quadros").append(aviso);pintarAbertos();
 try{const r=await api("abrir",{id:j.id});if(!janelas.includes(j))return aviso.remove();
  const f=el("iframe",{title:j.nome,"data-j":j.id,allow:"fullscreen; clipboard-write; clipboard-read"});
  f.setAttribute("sandbox","allow-scripts allow-same-origin allow-forms allow-popups allow-popups-to-escape-sandbox allow-downloads allow-modals");
  f.style.opacity=0;f.onload=()=>{f.style.opacity="";aviso.remove()};f.src=`http://${location.hostname}:${r.porta}${j.ini}`;aviso.after(f);pintarAbertos();
  setTimeout(()=>{f.style.opacity="";aviso.remove()},12000)}
 catch(e){aviso.replaceChildren(el("p",{},e.message),el("div.acoes",{},el("button.botao",{onclick:()=>carregarJanela(j)},"Tentar de novo"),el("a.botao",{href:j.fora,target:"_blank",rel:"noopener noreferrer"},"Abrir em outra aba")))}}
function fecharJanela(id){const i=janelas.findIndex(j=>j.id===id);if(i<0)return;$("quadros").querySelectorAll(`[data-j="${id}"]`).forEach(x=>x.remove());janelas.splice(i,1);
 if(vista==="abrir"&&atual===id){const p=janelas[Math.max(0,i-1)];location.replace(p?"#abrir/"+p.id:"#inicio")}else pintarAbertos()}
function fecharTodas(){janelas=[];atual="";$("quadros").replaceChildren();pintarAbertos()}
function pintarAbertos(){
 $("quadros").querySelectorAll("[data-j]").forEach(x=>x.hidden=x.dataset.j!==atual||vista!=="abrir");
 $("abertos").replaceChildren(...janelas.length?[el("p",{},"Abertos"),...janelas.map(j=>el("a",{href:"#abrir/"+j.id,...(vista==="abrir"&&j.id===atual?{"aria-current":"page"}:{})},el("span.lad",{style:{background:j.cor||"#4a5a63"}},ic(j.icone)),j.nome))]:[]);
 const j=janelas.find(x=>x.id===atual);if(vista!=="abrir"||!j)return;
 $("barraNav").replaceChildren(el("a.botao.leve.sair",{href:"#inicio","aria-label":"Voltar ao MV OS"},ic("inicio")),el("div.abasnav",{role:"tablist"},janelas.map(x=>el("div.abanav"+(x===j?".on":""),{},el("a",{href:"#abrir/"+x.id,role:"tab","aria-selected":x===j},el("span.lad",{style:{background:x.cor||"#4a5a63"}},ic(x.icone)),el("span",{},x.nome)),el("button",{"aria-label":"Fechar "+x.nome,title:"Fechar",onclick:()=>fecharJanela(x.id)},ic("fechar"))))),
  el("div.ferramentas",{},[["volta","Voltar",()=>history.back()],["recarregar","Recarregar o app",()=>carregarJanela(j)]].map(([i,t,f])=>el("button.botao.leve",{title:t,"aria-label":t,onclick:f},ic(i))),
   el("button.botao.leve",{id:"bCheia",title:"Tela cheia","aria-label":"Tela cheia","aria-pressed":document.documentElement.classList.contains("cheia"),onclick:()=>cheia(!document.documentElement.classList.contains("cheia"))},ic("cheia")),
   el("a.botao.leve",{href:j.fora,target:"_blank",rel:"noopener noreferrer",title:"Abrir em outra aba","aria-label":"Abrir em outra aba"},ic("fora"))))}

/* arquivos */
let modoArq=mem.ler("modoArq")==="grade"?"grade":"lista";
let P="",itens=[],livre=0,sel=new Set();
async function verArquivos(p){
 if(p===".lixeira")return verLixeira();
 if(p===".raiz"||p.startsWith(".raiz/"))return verRaiz(p.slice(6));
 if(p.startsWith(".busca/"))return verBusca(p.slice(7));
 const r=await api("arquivos?p="+encodeURIComponent(p));P=r.p;itens=r.itens;livre=r.livre;sel.clear();desenharArquivos()}
async function verBusca(q){
 const r=await api("buscar?q="+encodeURIComponent(q));P=".busca/"+q;itens=r.map(i=>({...i,fixa:true}));sel.clear();
 pagina(el("div.topo",{},el("h1",{},"Busca"),el("button.botao",{onclick:()=>irPara("")},"Voltar"),caixaBusca(q)),el("p.sub",{style:{marginBottom:"14px"}},r.length>=200?"Mostrando os primeiros 200":plural(r.length,"resultado","resultados")),
  r.length?el("div.vidro.tabela",{},r.map(i=>el("div.arq",{},el("span"),ladrilho(i),el("button.abre",{title:i.p,onclick:()=>i.pasta?irPara(i.p):ver(i)},i.nome,el("small",{},i.p.split("/").slice(0,-1).join(" / ")||"Meus arquivos")),el("span.n",{},i.pasta?"":tam(i.t)),el("span.n.d",{},data(i.data))))):el("div.vidro.vazio",{},"Nada com esse nome."))}
function caixaBusca(v=""){const i=el("input.busca",{type:"search",placeholder:"Buscar em tudo",value:v,"aria-label":"Buscar arquivos"});i.onkeydown=e=>{if(e.key==="Enter"&&i.value.trim())irPara(".busca/"+i.value.trim().replaceAll("/"," "))};return i}
function migalhas(){const ps=P?P.split("/"):[];const f=[el("button",{onclick:()=>irPara(""),...(ps.length?{}:{"aria-current":"page"})},"Meus arquivos")];
 ps.forEach((n,i)=>f.push("/",el("button",{onclick:()=>irPara(ps.slice(0,i+1).join("/")),...(i===ps.length-1?{"aria-current":"page"}:{})},n)));return el("div.migalhas",{},f)}
/* no celular: toque abre, tres pontinhos mostram as opcoes, segurar o dedo comeca a selecionar */
let segurou=false;
function tocar(i){if(segurou){segurou=false;return}if(sel.size&&matchMedia("(max-width:780px)").matches){if(i.fixa)return;sel.has(i.p)?sel.delete(i.p):sel.add(i.p);return marcar()}i.pasta?irPara(i.p):ver(i)}
const trespontos=i=>el("button.tresp",{"aria-label":"Opções de "+i.nome,onclick:()=>opcoes(i)},ic("pontos"));
function acoesDe(um){return[um&&["Baixar","baixar",null,link(um)],um&&["Compartilhar","elo",()=>compartilhar(um)],um&&["Renomear","lapis",()=>renomear(um)],["Mover","pasta",mover],um&&/\.zip$/i.test(um.nome)?["Extrair","caixote",()=>tarefa("extrair",{p:um.p})]:["Compactar","caixote",()=>tarefa("compactar",{itens:[...sel],pasta:P})],["Excluir","lixo",excluir]].filter(Boolean)}
function opcoes(i){sel=new Set([i.p]);const ac=acoesDe(i);sel.clear();
 abrir(false,el("div.corpo",{},el("div.quem",{},ladrilho(i),el("div",{},el("h2",{},i.nome),el("small",{},i.pasta?"Pasta":tam(i.t)+" · "+data(i.data)))),el("div.folha",{},ac.map(([n,ico,f,h])=>h?el("a",{href:h,download:"",onclick:fechar},ic(ico),n):el("button",{onclick:()=>{sel=new Set([i.p]);marcar();fechar();f()}},ic(ico),n)),el("button",{onclick:()=>{sel=new Set([i.p]);marcar();fechar()}},ic("certo"),"Selecionar vários")),el("div.acoes",{},cancelar())))}
{let t,x,y;const para=()=>clearTimeout(t);
 document.addEventListener("touchstart",e=>{segurou=false;const l=e.target.closest?.(".arq[data-p]");if(!l||e.touches.length>1)return para();const i=itens.find(z=>z.p===l.dataset.p);if(!i||i.fixa)return;x=e.touches[0].clientX;y=e.touches[0].clientY;
  t=setTimeout(()=>{segurou=true;sel.has(i.p)?sel.delete(i.p):sel.add(i.p);marcar();navigator.vibrate?.(12)},480)},{passive:true});
 document.addEventListener("touchmove",e=>{if(Math.hypot(e.touches[0].clientX-x,e.touches[0].clientY-y)>10)para()},{passive:true});
 document.addEventListener("touchend",()=>{para();if(segurou)setTimeout(()=>segurou=false,350)});document.addEventListener("touchcancel",para);
 document.addEventListener("contextmenu",e=>{if(segurou)e.preventDefault()})}
const caixinha=i=>el("label",{},el("input",{type:"checkbox","aria-label":"Selecionar "+i.nome,onchange:e=>{e.target.checked?sel.add(i.p):sel.delete(i.p);marcar()}}));
function desenharArquivos(){
 const editaveis=itens.filter(i=>!i.fixa);
 pagina(el("div",{id:"tarefa",className:"vidro",hidden:true}),el("div.topo",{},migalhas(),caixaBusca(),el("div.par2",{role:"group","aria-label":"Jeito de mostrar"},[["lista","Lista"],["grade","Grade"]].map(([k,n])=>el("button.botao",{"aria-pressed":modoArq===k,"aria-label":n,title:n,onclick:()=>{modoArq=k;mem.por("modoArq",k);desenharArquivos()}},ic(k)))),el("button.botao.leve.so",{onclick:()=>irPara(".lixeira")},ic("lixo"),el("span",{},"Lixeira")),!membro()&&el("button.botao.leve.so",{onclick:()=>irPara(".raiz")},ic("disco"),el("span",{},"Pasta raiz")),el("button.botao.so",{onclick:criar},ic("mais"),el("span",{},"Adicionar")),el("button.botao.forte.fab",{onclick:()=>$("escolher").click()},ic("enviar"),"Enviar")),
  el("div",{id:"barraSel"}),
  itens.length&&modoArq==="grade"?el("div.grade",{},itens.map(i=>el("div.arq.cartao",{"data-p":i.p},!i.fixa&&caixinha(i),!i.fixa&&trespontos(i),el("button.abre",{title:i.nome,onclick:()=>tocar(i)},ladrilho(i,true),el("span.nome",{},i.nome),el("small",{},i.pasta?"Pasta":tam(i.t))))))
  :itens.length?el("div.vidro.tabela",{},
   el("div.arq.cab",{},editaveis.length?el("label",{},el("input",{type:"checkbox",id:"todos","aria-label":"Selecionar tudo",onchange:e=>{sel=new Set(e.target.checked?editaveis.map(i=>i.p):[]);marcar()}})):el("span"),el("span"),el("span",{},"Nome"),el("span.n",{},"Tamanho"),el("span.n.d",{},"Alterado")),
   itens.map(i=>el("div.arq",{"data-p":i.p},i.fixa?el("span"):caixinha(i),ladrilho(i),el("button.abre",{title:i.nome,onclick:()=>tocar(i)},i.nome,el("small.sobre",{},i.pasta?"Pasta":tam(i.t)+" · "+data(i.data))),el("span.n",{},i.pasta?"Pasta":tam(i.t)),el("span.n.d",{},data(i.data)),i.fixa?el("span.tresp"):trespontos(i))))
  :el("div.vidro.convite.alto",{},ic("enviar"),el("p",{},matchMedia("(hover:none)").matches?"Essa pasta está vazia. Escolhe os arquivos no seu aparelho.":"Essa pasta está vazia. Arrasta os arquivos pra cá ou escolhe no aparelho."),el("button.botao.forte",{onclick:()=>$("escolher").click()},"Enviar arquivos")),
  el("p.dica",{},"Segura o dedo num arquivo pra escolher vários."),el("div.rodape",{},el("span",{},[[itens.filter(i=>i.pasta).length,"pasta","pastas"],[itens.filter(i=>!i.pasta).length,"arquivo","arquivos"]].filter(x=>x[0]).map(x=>plural(...x)).concat(itens.some(i=>i.t)?tam(itens.reduce((a,i)=>a+i.t,0)):[]).join(" · ")),el("span",{},`${tam(livre)} livres pra enviar`)));
 marcar();chaves={};pintarTarefa()}
function marcar(){
 document.querySelectorAll(".arq[data-p]").forEach(l=>{const s=sel.has(l.dataset.p);l.classList.toggle("sel",s);const c=l.querySelector("input");if(c)c.checked=s});
 const t=$("todos"),q=itens.filter(i=>!i.fixa).length;if(t){t.checked=q&&sel.size===q;t.indeterminate=sel.size>0&&sel.size<q}
 const um=sel.size===1?itens.find(i=>sel.has(i.p)):null;
 document.documentElement.classList.toggle("selecionando",sel.size>0);
 $("barraSel").replaceChildren(...(sel.size?[el("div.selecao.solido",{},el("span",{},plural(sel.size,"selecionado","selecionados")),el("div.botoes",{},acoesDe(um).map(([n,ico,f,h])=>h?el("a.botao",{href:h,download:""},ic(ico),n):el("button.botao",{onclick:f},ic(ico),n))),el("button.botao.leve.limpa",{"aria-label":"Cancelar seleção",onclick:()=>{sel.clear();marcar()}},ic("fechar")))]:[]));
 $("barraSel").style.display=sel.size?"contents":"none"}
const link=(i,ver)=>`/arquivo?p=${encodeURIComponent(i.p)}&b=${i.b}${ver?"&ver=1":""}`;
const recarregar=()=>{const[k,r]=rota();if(k==="arquivos")return verArquivos(r)};
function ver(i){
 const x=i.nome.split(".").pop().toLowerCase(),u=link(i,true);let c;
 if(EDITAVEIS.includes(x)&&i.t<=1e6)return editar(i);
 if(x==="pdf")return void window.open(u,"_blank","noopener");
 if(["jpg","jpeg","png","gif","webp","avif","bmp"].includes(x))c=el("img",{src:u,alt:i.nome});
 else if(["heic","heif"].includes(x))c=el("img",{src:mini(i,true),alt:i.nome});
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
const EDITAVEIS="txt md csv json xml html css js ts py sh yml yaml ini conf cfg log gd properties toml srt lua sql".split(" ");
const mini=(i,g)=>`/mini?p=${encodeURIComponent(i.p)}&b=${i.b}${g?"&g=1":""}`;
async function tarefa(rota,d){if(await tentar(()=>api(rota,d))){fechar();sel.clear();marcar();await tentar(atualizar)}}
let tarefaVista="";
function pintarTarefa(){const t=E.tarefa,c=$("tarefa");if(t?.fase==="pronto"&&t.id!==tarefaVista){tarefaVista=t.id;api("tarefa",{}).catch(()=>{});E.tarefa=null;avisar(t.nome+": pronto.");if(vista==="arquivos"&&!sel.size)tentar(recarregar);return}
 if(!c)return;c.hidden=!t;if(t)redesenhar("tarefa",t,()=>t.fase==="erro"?[el("p",{},t.nome),el("p.erro",{},t.erro),el("button.botao",{onclick:async()=>{await tentar(()=>api("tarefa",{}));atualizar()}},"Entendi")]:[el("div.linha",{},el("span",{},t.nome),el("span",{},t.pct?t.pct+"%":"")),el("div.barra",{},el("i",{style:{width:t.pct+"%"}}))])}
async function editar(i){const r=await tentar(()=>api("texto?p="+encodeURIComponent(i.p)));if(!r)return;let versao=r.versao,limpo=r.texto.replaceAll("\r\n","\n");const crlf=r.texto.includes("\r\n");
 const t=el("textarea.editor",{spellcheck:false,"aria-label":"Texto de "+i.nome});t.value=limpo;
 const salvar=async()=>{const x=await tentar(()=>api("texto",{p:i.p,texto:crlf?t.value.replaceAll("\n","\r\n"):t.value,versao}),"Salvo.");if(x){versao=x.versao;limpo=t.value}};
 t.onkeydown=e=>{if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==="s"){e.preventDefault();salvar()}};
 const sair=()=>t.value===limpo||confirmaSaida?fechar():(confirmaSaida=true,avisar("Tem mudança sem salvar. Clica de novo em Fechar pra descartar."));let confirmaSaida=false;
 abrir(true,el("div.corpo",{},el("h2",{},i.nome),t,el("div.acoes",{},el("a.botao",{href:link(i),download:"",style:{marginRight:"auto"}},"Baixar"),el("button.botao",{onclick:sair},"Fechar"),el("button.botao.forte",{onclick:salvar},"Salvar"))));
 caixa.oncancel=e=>{if(t.isConnected&&t.value!==limpo){e.preventDefault();sair()}};t.focus()}
function criar(){abrir(false,el("div.corpo",{},el("h2",{},"Adicionar nessa pasta"),el("div.escolha",{},el("button",{onclick:novaPasta},ic("pasta"),"Pasta"),el("button",{onclick:novoTexto},ic("Documentos"),"Arquivo de texto"),el("button",{onclick:()=>{fechar();$("escolherPasta").click()}},ic("enviar"),"Enviar uma pasta inteira"),!membro()&&el("button",{onclick:porLink},ic("enviar"),"Baixar de um link pro servidor")),el("div.acoes",{},cancelar())))}
function novoTexto(){const n=campo("Nome do arquivo",{required:true,maxLength:120,value:"nota.txt"});formulario("Novo arquivo de texto",[n],"Criar",async()=>{let v=n.campo.value.trim();if(!v.includes("."))v+=".txt";await api("texto",{p:(P?P+"/":"")+v,texto:"",novo:true});await recarregar()})}
function porLink(){const u=campo("Link do arquivo",{type:"url",required:true,placeholder:"https://"});formulario("Baixar de um link",[el("p.sub",{},"O servidor baixa sozinho, mesmo se você fechar essa página. Precisa ser o link direto do arquivo."),u],"Baixar",async()=>{await api("baixar-link",{url:u.campo.value,p:P});await atualizar()})}
/* fotos */
let album=[],quantas=0;
async function verFotos(){const r=await api("fotos");album=r.itens;quantas=120;
 pagina(el("div.topo",{},el("div",{},el("h1",{},"Fotos"),el("p.sub",{},r.total?plural(r.total,"foto ou vídeo","fotos e vídeos"):"Suas fotos e vídeos, separados por mês")),el("button.botao",{onclick:()=>irPara("Fotos")},ic("pasta"),"Pasta"),r.total>0&&el("button.botao.forte.fab",{onclick:()=>{P="Fotos";$("escolherFotos").click()}},ic("enviar"),"Enviar")),
  album.length?el("div",{id:"album"}):el("div.vidro.convite.alto",{},ic("Fotos"),el("p",{},"Nenhuma foto ainda. Envia fotos e vídeos do celular ou do computador e eles aparecem aqui, separados por mês."),el("button.botao.forte",{onclick:()=>{P="Fotos";$("escolherFotos").click()}},"Enviar fotos")),el("p.sub",{style:{marginTop:"16px"}},r.total>album.length?`Mostrando os ${album.length} mais novos`:""));
 if(album.length)desenharAlbum()}
function desenharAlbum(){const c=$("album");c.replaceChildren();let mes="",g;
 album.slice(0,quantas).forEach((i,k)=>{const m=new Date(i.data*1000).toLocaleDateString("pt-BR",{month:"long",year:"numeric"});if(m!==mes){mes=m;c.append(el("h2",{},m[0].toUpperCase()+m.slice(1)),g=el("div.fotos"))}
  const v=i.tipo==="Vídeos",b=el("button",{"aria-label":i.nome,onclick:()=>verFoto(k)},v?[ic("Vídeos"),el("span",{},i.nome)]:el("img",{loading:"lazy",decoding:"async",src:mini(i),alt:"",onerror:e=>e.target.replaceWith(ic("Fotos"),el("span",{},i.nome))}));g.append(b)});
 if(quantas<album.length)c.append(el("div",{style:{textAlign:"center",marginTop:"20px"}},el("button.botao",{onclick:()=>{quantas+=240;desenharAlbum()}},"Mostrar mais")))}
function verFoto(k){const i=album[k],v=i.tipo==="Vídeos",m=v?el("video",{src:link(i,true),controls:true,autoplay:true}):el("img",{src:mini(i,true),alt:i.nome});
 m.onerror=()=>m.replaceWith(el("p",{},"O navegador não abre esse formato. Baixa pra ver no seu aparelho."));
 abrir(true,el("div.corpo",{id:"visor"},el("h2",{},i.nome),m,el("div.acoes",{},el("span.sub",{style:{marginRight:"auto",alignSelf:"center"}},data(i.data)),el("button.botao",{disabled:k===0,"aria-label":"Foto anterior",onclick:()=>verFoto(k-1)},"←"),el("button.botao",{disabled:k===album.length-1,"aria-label":"Próxima foto",onclick:()=>verFoto(k+1)},"→"),el("a.botao",{href:link(i),download:""},"Baixar"),cancelar("Fechar"))));
 let x0=null,y0=0;caixa.ontouchstart=e=>{x0=e.touches.length===1&&e.target.tagName!=="VIDEO"&&(visualViewport?.scale||1)<1.05?e.touches[0].clientX:null;y0=e.touches[0].clientY};
 caixa.ontouchend=e=>{if(x0===null||!$("visor"))return;const dx=e.changedTouches[0].clientX-x0,dy=e.changedTouches[0].clientY-y0;x0=null;if(Math.abs(dx)<55||Math.abs(dy)>Math.abs(dx))return;if(dx>0&&k>0)verFoto(k-1);if(dx<0&&k<album.length-1)verFoto(k+1)};
 caixa.onkeydown=e=>{if(!$("visor"))return;if(e.key==="ArrowLeft"&&k>0)verFoto(k-1);if(e.key==="ArrowRight"&&k<album.length-1)verFoto(k+1)}}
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

/* pasta raiz do servidor: so o dono, confirmando a senha. So envia e olha, nao apaga */
async function verRaiz(p){
 let r;P=".raiz-fechada";
 try{r=await api("raiz?p="+encodeURIComponent("/"+p))}catch(x){
  pagina(el("div.topo",{},el("h1",{},"Pasta raiz"),el("button.botao",{onclick:()=>irPara("")},"Voltar")),el("div.vidro.convite.alto",{},ic("disco"),el("p",{},x.message),el("button.botao.forte",{onclick:()=>{const s=campo("Senha do painel",{type:"password",autocomplete:"current-password"});formulario("Abrir a pasta raiz",[el("p",{},"Aqui são os arquivos do sistema do servidor. Fica aberta por 15 minutos."),s],"Abrir",async()=>{await api("raiz",{senha:s.campo.value});await verRaiz(p)},true)}},"Digitar a senha")));return}
 p=r.p.slice(1);P=".raiz/"+p;const ps=p?p.split("/"):[],vai=c=>irPara(".raiz"+(c?"/"+c:""));
 pagina(el("div.topo",{},el("div.migalhas",{},el("button",{onclick:()=>vai("")},"/"),ps.map((n,i)=>[i?"/":"",el("button",{onclick:()=>vai(ps.slice(0,i+1).join("/"))},n)])),el("button.botao",{onclick:()=>irPara("")},"Meus arquivos"),el("button.botao.forte.fab",{onclick:()=>$("escolher").click()},ic("enviar"),"Enviar aqui")),
  el("div.vidro.lista",{},r.itens.length?r.itens.map(i=>el("div.item",{},el("div.nome",{},i.pasta?el("button.botao.leve",{onclick:()=>vai([...ps,i.nome].join("/"))},ic("pasta"),i.nome):i.nome,el("small",{},i.pasta?"Pasta":tam(i.t))))):el("p.sub",{},"Pasta vazia.")))}

/* envio de arquivos: um de cada vez, pra nao pesar no servidor */
const fila=[];let enviando=false;
function enfileirar(arqs){const raiz=P===".raiz"||P.startsWith(".raiz/"),p=raiz?"/"+P.slice(6):P.startsWith(".")?"":P;for(const a of arqs){const f=a.f||a,sub=raiz?"":a.sub??(f.webkitRelativePath||"").split("/").slice(0,-1).join("/");fila.push({f,p,sub,raiz,pct:0,st:"espera"})};desenharEnvios();proximo()}
async function proximo(){
 if(enviando)return;const t=fila.find(x=>x.st==="espera");if(!t){return}
 enviando=true;t.st="indo";
 await new Promise(ok=>{const x=t.x=new XMLHttpRequest();x.open("PUT",`/api/${t.raiz?"raiz":"enviar"}?p=${encodeURIComponent(t.p)}&nome=${encodeURIComponent(t.f.name)}&data=${Math.floor(t.f.lastModified/1000)}${t.sub?"&sub="+encodeURIComponent(t.sub):""}`);
  x.setRequestHeader("X-Liquid",sessao||"");x.setRequestHeader("Content-Type","application/octet-stream");
  x.upload.onprogress=e=>{t.pct=e.total?100*e.loaded/e.total:100;desenharEnvios()};
  x.onload=()=>{if(x.status===200)t.st="ok";else{t.st="erro";try{t.erro=JSON.parse(x.response).erro}catch{t.erro="Não deu pra enviar."}if(x.status===401)telaLogin()}ok()};
  x.onerror=()=>{t.st="erro";t.erro="A conexão caiu no meio do envio.";ok()};x.onabort=()=>{t.st="erro";t.erro="Cancelado.";ok()};
  if(!t.raiz&&t.f.size>livre&&livre){t.st="erro";t.erro="Não cabe no servidor.";return ok()}
  x.send(t.f)});
 enviando=false;desenharEnvios();
 if(t.st==="ok"&&!fila.some(x=>x.st==="espera")){if(t.raiz&&vista==="arquivos"&&P.startsWith(".raiz"))tentar(recarregar);if(vista==="arquivos"&&t.p===P&&!sel.size)tentar(recarregar);if(vista==="fotos"&&!caixa.open)tentar(verFotos);if(vista==="inicio")carregarCasa()}
 proximo()}
function desenharEnvios(){
 const c=$("envios"),falta=fila.filter(t=>t.st==="espera"||t.st==="indo").length;c.hidden=!fila.length;if(!fila.length)return c.replaceChildren();
 const mostra=[...fila.filter(t=>t.st==="indo"||t.st==="erro"),...fila.filter(t=>t.st==="espera"),...fila.filter(t=>t.st==="ok")].slice(0,6);
 c.replaceChildren(el("div.linha",{style:{alignItems:"center",marginBottom:"8px"}},el("b",{},falta?`Enviando, ${plural(falta,"restante","restantes")}`:"Envio terminado"),
  el("button.botao.leve",{onclick:()=>{if(falta){fila.filter(t=>t.st==="espera").forEach(t=>{t.st="erro";t.erro="Cancelado."});fila.find(t=>t.st==="indo")?.x.abort()}else{fila.length=0}desenharEnvios()}},falta?"Cancelar":"Fechar")),
  ...mostra.map(t=>el("div.e",{},el("div.linha",{},el("span",{},t.f.name),el("span",{},{espera:"Na fila",indo:Math.round(t.pct)+"%",ok:"Pronto",erro:""}[t.st])),t.st==="indo"&&el("div.barra",{},el("i",{style:{width:t.pct+"%"}})),t.st==="erro"&&el("small.erro",{},t.erro))))}
$("escolher").onchange=$("escolherFotos").onchange=$("escolherPasta").onchange=e=>{enfileirar([...e.target.files]);e.target.value=""};
async function abrirPasta(ent,sub){const l=[];if(ent.isFile){l.push({f:await new Promise((a,b)=>ent.file(a,b)),sub});return l}
 const lei=ent.createReader(),cam=sub?sub+"/"+ent.name:ent.name;for(;;){const x=await new Promise((a,b)=>lei.readEntries(a,b));if(!x.length)return l;for(const e of x)l.push(...await abrirPasta(e,cam))}}
const temArquivo=e=>vista==="arquivos"&&!P.startsWith(".lixeira")&&P!==".raiz-fechada"&&!P.startsWith(".busca/")&&[...e.dataTransfer?.types||[]].includes("Files");
addEventListener("dragover",e=>{if([...e.dataTransfer?.types||[]].includes("Files"))e.preventDefault();if(temArquivo(e))$("conteudo").classList.add("soltar")});
addEventListener("dragleave",e=>{if(!e.relatedTarget)$("conteudo").classList.remove("soltar")});
addEventListener("drop",e=>{if([...e.dataTransfer?.types||[]].includes("Files"))e.preventDefault();$("conteudo").classList.remove("soltar");if(!temArquivo(e))return;
 const ents=[...e.dataTransfer.items].filter(i=>i.kind==="file").map(i=>i.webkitGetAsEntry?.()||i.getAsFile()).filter(Boolean);
 Promise.all(ents.map(x=>x instanceof File?[x]:abrirPasta(x,""))).then(l=>enfileirar(l.flat()),()=>avisar("Não consegui ler essa pasta."))});
addEventListener("beforeunload",e=>{if(fila.some(t=>t.st==="indo"))e.preventDefault()});

/* apps */
let filtro="Todos";
async function verApps(){
 catalogo??=await api("loja");
 pagina(el("div.topo",{},el("div",{},el("h1",{},"Apps"),el("p.sub",{id:"contaApps"})),el("button.botao",{onclick:outraImagem},ic("mais"),"Outra imagem Docker")),el("div",{id:"docker"}),el("div",{id:"instalados"}),el("div.topo.meio",{},el("h2",{},"Loja"),el("div.temas",{id:"filtros"})),el("div.loja",{id:"loja"}));pintar()}
function pintarApps(){
 redesenhar("docker",E.docker,()=>E.docker?[el("div.vidro.bloco",{style:{marginBottom:"18px"}},el("p.erro",{},E.docker))]:[]);
 const novo=E.jobs["x-novo"];$("contaApps").textContent=E.apps.length?`${plural(E.apps.length,"instalado","instalados")}, ${E.apps.filter(a=>a.estado==="running").length} funcionando`:"Nenhum instalado ainda. Escolhe um na loja.";
 redesenhar("instalados",[E.apps,E.jobs],()=>E.apps.length||novo?[el("h2",{style:{marginTop:"0"}},"Instalados"),el("div.vidro.lista.duas",{},novo&&el("div.item",{},icone(novo,true),el("div.nome",{},novo.nome,andamento("x-novo",novo))),E.apps.map(a=>{const j=E.jobs[a.id],on=a.estado==="running";return el("div.item",{},icone(a,true),el("div.nome",{},a.nome,j?andamento(a.id,j):el("small",{},on?`Funcionando na porta ${a.porta}`:a.estado==="restarting"?"Com problema, tentando ligar de novo. Olha o registro.":"Parado")),!j&&el("div.acoes",{},on&&el("a.botao.forte",{href:"#abrir/"+a.id},"Abrir"),el("button.botao",{onclick:()=>gerenciar(a),"aria-label":"Gerenciar "+a.nome},"Gerenciar")))}))]:[]);
 redesenhar("filtros",filtro,()=>["Todos",...new Set(catalogo.map(a=>a.tipo))].map(t=>el("button.botao",{"aria-pressed":filtro===t,onclick:()=>{filtro=t;pintar()}},t)));
 redesenhar("loja",[E.apps.map(a=>a.id),E.jobs,filtro],()=>catalogo.filter(a=>filtro==="Todos"||a.tipo===filtro).map(a=>{const tem=E.apps.some(x=>x.id===a.id),j=E.jobs[a.id];return el("article.vidro.carta",{},el("div",{style:{display:"grid",gap:"12px"}},el("header",{},icone(a,true),el("div",{},el("b",{},a.nome),el("small",{},a.tipo))),el("p",{},a.desc),a.nota&&el("small",{},a.nota)),j&&!tem?andamento(a.id,j):el("button.botao"+(tem?"":".forte"),{disabled:tem,"aria-label":(tem?"Instalado: ":"Instalar ")+a.nome,onclick:()=>instalar(a)},tem?"Instalado":"Instalar"))}))}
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
const CORES={Fotos:"#f2b36b","Vídeos":"#e2705c","Músicas":"#c98bd0",Documentos:"#7fb2ea",Outros:"#9fb0b8","Contas da família":"#d9d26a",Lixeira:"#6d7b83",Nextcloud:"#3f8fd0",Minecraft:"#74b85a","Apps Docker":"#45b5ac",Sistema:"#c9d3d6"};
let abaM="desempenho";
function partesDisco(r){const d=r.dados,p=[];if(!d)return p;for(const[k,v]of Object.entries(d.tipos))p.push([k,v]);p.push(["Lixeira",d.lixeira],["Nextcloud",d.nextcloud||0],["Minecraft",d.minecraft||0],["Apps Docker",d.docker||0]);
 p.push(["Sistema",Math.max(0,r.usado-p.reduce((a,x)=>a+x[1],0))]);return p.filter(x=>x[1]>0)}
async function verMonitor(){
 const abas=()=>el("div.abas",{role:"tablist"},[["desempenho","Desempenho"],["espaco","Espaço"]].map(([k,n])=>el("button.botao",{role:"tab","aria-selected":abaM===k,onclick:()=>{abaM=k;tentar(verMonitor)}},n)));
 if(abaM==="espaco")return verDiscos(abas);
 const r=await api("monitor");if(vista!=="monitor"||abaM!=="desempenho")return;
 pagina(el("div.topo",{},el("h1",{},"Monitor"),el("button.botao",{onclick:()=>tentar(verMonitor)},"Atualizar")),abas(),
  r.passado.length>1?el("div.graficos",{},grafico("Processador",r.passado,1,100,v=>Math.round(v)+"%"),grafico("Memória",r.passado,2,100,v=>Math.round(v)+"%"),grafico("Baixando",r.passado,3,0,v=>tam(v)+"/s"),grafico("Enviando",r.passado,4,0,v=>tam(v)+"/s")):el("div.vidro.vazio",{},"Os gráficos aparecem depois de uns 2 minutos com o painel ligado."),
  el("h2",{},"Quem usa mais memória"),el("div.vidro.lista.duas",{},r.processos.map(p=>el("div.item",{style:{minHeight:"50px"}},el("div.nome",{},p.nome==="java"?"java (Minecraft)":p.nome,p.n>1&&el("small",{},p.n+" processos")),el("span",{},tam(p.ram))))),el("p.sub",{style:{marginTop:"12px"}},"Programas que dividem memória aparecem um pouco maiores do que são."))}
function grafico(nome,l,c,teto,f){const v=l.map(p=>p[c]),mx=teto||Math.max(1024,...v),W=600,A=130,t0=l[0][0],t1=l.at(-1)[0],X=t=>W*(t-t0)/(t1-t0||1),Y=x=>A-A*Math.min(1,x/mx);
 const pts=l.map((p,i)=>X(p[0]).toFixed(1)+","+Y(v[i]).toFixed(1)).join(" "),h=t=>new Date(t*1000).toLocaleTimeString("pt-BR",{hour:"2-digit",minute:"2-digit"});
 const t=document.createElement("template");t.innerHTML=`<svg viewBox="0 0 ${W} ${A}" preserveAspectRatio="none" role="img"><path d="M0 ${A/2}H${W}M0 ${A}H${W}" stroke="rgb(var(--t)/.16)" vector-effect="non-scaling-stroke"/><polyline points="${pts}" fill="none" stroke="var(--luz)" stroke-width="1.6" vector-effect="non-scaling-stroke" stroke-linejoin="round"/></svg>`;
 const s=t.content.firstChild;s.setAttribute("aria-label",`${nome}: agora ${f(v.at(-1))}, máximo ${f(Math.max(...v))}`);
 return el("div.vidro.bloco.grafico",{},el("div.linha",{},el("b",{},nome),el("span",{},f(v.at(-1)))),s,el("div.linha",{},el("small",{},h(t0)),el("small",{},"máximo "+f(Math.max(...v))),el("small",{},h(t1))))}
async function verDiscos(abas){
 const r=await api("armazenamento"),d=r.dados;if(vista!=="monitor"||abaM!=="espaco")return;
 const v=partesDisco(r);
 pagina(el("div.topo",{},el("h1",{},"Monitor"),el("button.botao",{disabled:r.medindo,onclick:async()=>{await tentar(()=>api("medir",{}));verDiscos(abas)}},r.medindo?"Medindo…":"Medir de novo")),abas(),
  el("div.vidro.bloco",{},el("p.grande",{},tam(r.livre)+" livres"),el("p.sub",{style:{marginBottom:"18px"}},`${tam(r.usado)} usados de ${tam(r.total)}`),
   d?[el("div.pilha",{role:"img","aria-label":v.map(x=>x[0]+" "+tam(x[1])).join(", ")},v.map(([k,b])=>el("i",{style:{width:100*b/r.total+"%",background:CORES[k]}}))),el("div.legenda",{},v.map(([k,b])=>el("div",{},el("i",{style:{background:CORES[k]}}),k,el("b",{},tam(b)))))]:el("p",{},"Medindo o disco pela primeira vez. Pode levar alguns minutos.")),
  el("h2",{},"Liberar espaço"),el("div.vidro.lista",{},
   el("div.item",{},el("div.nome",{},"Lixeira",el("small",{},d?tam(d.lixeira):"")),el("button.botao",{onclick:()=>irPara(".lixeira")},"Abrir")),
   el("div.item",{},el("div.nome",{},"Sobras do Docker",el("small",{},"Versões antigas de apps que ninguém usa mais")),el("button.botao",{onclick:async e=>{e.target.disabled=true;const x=await tentar(()=>api("limpar",{}));e.target.disabled=false;if(x)avisar("Limpo. "+(x.texto||"").replace("Total reclaimed space","Espaço liberado"))}},"Limpar"))),
  d?.grandes.length>0&&[el("h2",{},"Maiores arquivos"),el("div.vidro.lista",{},d.grandes.map(g=>{const q=g.p.split("/");return el("div.item",{},el("div.nome",{},q.at(-1),el("small",{},q.slice(0,-1).join(" / ")||"Meus arquivos")),el("span",{},tam(g.t)),el("button.botao",{onclick:()=>irPara(q.slice(0,-1).join("/"))},"Ver pasta"))}))]||"",
  r.discos.length>0&&[el("h2",{},"Discos do computador"),el("div.vidro.lista",{},r.discos.map(x=>el("div.item",{},ic("disco"),el("div.nome",{},x.nome,el("small",{},x.usb?"USB externo":x.ssd?"SSD":"HD")),el("span",{},tam(x.t)))))]||"");
 if(r.medindo){clearTimeout(verDiscos.t);verDiscos.t=setTimeout(()=>{if(vista==="monitor"&&abaM==="espaco"&&!caixa.open)tentar(()=>verDiscos(abas))},4000)}}

/* ajustes */
const ABAS=[["visual","Aparência"],["contas","Contas"],["backup","Backup"],["rede","Rede"],["rotinas","Rotinas"],["desenhos","Desenhos"],["sistema","Sistema"]];
let aba="visual";
async function verAjustes(){
 if(membro()&&!["visual","sistema"].includes(aba))aba="visual";
 const c=el("div",{id:"aba"});
 pagina(el("div.topo",{},el("h1",{},"Ajustes")),el("div.abas",{role:"tablist"},ABAS.filter(a=>!membro()||["visual","sistema"].includes(a[0])).map(([k,n])=>el("button.botao",{role:"tab","aria-selected":aba===k,onclick:()=>{aba=k;tentar(verAjustes)}},n))),c);
 c.className=nivel==="desligado"?"":"troca";const f=await({visual:abaVisual,contas:abaContas,backup:abaBackup,rede:abaRede,rotinas:abaRotinas,desenhos:abaDesenhos,sistema:abaSistema})[aba]();
 if($("aba")===c){document.querySelector(".abas [aria-selected=true]")?.scrollIntoView({inline:"center",block:"nearest"});chaves={};c.replaceChildren(...f.flat(2).filter(Boolean));if(aba==="sistema"&&!membro())pintarAtual()}}
const grupo=(atual,ops,ao)=>el("div.temas",{},ops.map(([k,n,cor])=>el("button.botao",{"aria-pressed":atual===k,onclick:()=>ao(k)},cor&&el("i",{style:{background:cor}}),n)));
const opcao=(n,...f)=>el("div.opcao",{},el("span",{},n),...f);
function abaVisual(){
 /* quem escolhe cor na mao desliga o horario, senao a escolha nao apareceria */
 const por=async d=>{if(["modo","fundo","cores","destaque"].some(k=>k in d))d={hora:"desligado",...d};if(await salvarVisual(d))verAjustes()};
 const regua=(k,max,passo=1)=>{const i=el("input",{type:"range",min:0,max,step:passo,"aria-label":k});i.value=V[k];i.oninput=()=>aplicar({...V,[k]:+i.value});i.onchange=()=>salvarVisual({[k]:+i.value});return i};
 const cor=(v,rot,ao)=>{const i=el("input",{type:"color",value:v,"aria-label":rot});i.onchange=()=>ao(i.value);return i};
 const texto=(k,p)=>{const i=el("input",{value:V[k],maxLength:40,"aria-label":p,placeholder:p});i.onchange=()=>salvarVisual({[k]:i.value});return i};
 const nomes=Object.fromEntries(Object.entries(BLOCOS).filter(([b])=>!membro()||DO_MEMBRO.includes(b)));
 return[el("div.quadros",{},
  bloco("Temas de época",null,el("div.opcoes",{},
   opcao("Mudar sozinho nas datas",grupo(V.epoca==="desligado"?"desligado":EPOCAS[V.epoca]?"":"auto",[["auto","Automático"],["desligado","Desligado"]],k=>por({epoca:k})),el("small",{},EPOCAS[V.epoca]?`O tema ${EPOCAS[V.epoca].de} está fixo. Ele fica até você mudar.`:V.epoca==="desligado"?"Sem enfeite, em data nenhuma.":epocaDoDia()?`Hoje é época ${EPOCAS[epocaDoDia()].de}.`:"Hoje não tem data especial. O próximo tema entra sozinho.")),
   opcao("Quantidade de enfeites",grupo(V.enfeites==="pouco"?"pouco":"muito",[["muito","Caprichado"],["pouco","Discreto"]],k=>por({enfeites:k}))),
   opcao("Ou escolher um e deixar",grupo(V.epoca,Object.entries(EPOCAS).map(([k,x])=>[k,x.nome,x.ponto]),k=>por({epoca:k}))))),
  bloco("Tema pelo horário",null,el("div.opcoes",{},opcao("Mudar sozinho ao longo do dia",grupo(V.hora==="desligado"?"desligado":"auto",[["auto","Automático"],["desligado","Desligado"]],k=>por({hora:k})),el("small",{},V.hora==="desligado"?"Ficam as cores que você escolher.":epocaAtual()?"Volta quando a data comemorativa passar.":`Agora é o tema da ${HORAS[horaDe(new Date())].nome}.`.replace("da entardecer","do entardecer"))))),
  bloco("Cores e fundo",null,el("div.opcoes",{},epocaAtual()&&el("p.sub",{},`O tema ${EPOCAS[epocaAtual()].de} está por cima das suas cores e da sua foto. Desligue o tema para ver as suas.`),opcao("Modo",grupo(V.modo,[["escuro","Escuro"],["claro","Claro"]],k=>por({modo:k}))),
  opcao("Fundo",grupo(V.fundo,[["mare","Maré","#0f7f86"],["brasa","Brasa","#c9402d"],["mata","Mata","#2b7a45"],["noite","Noite","#3a4a6b"],["cores","Minhas cores",V.cores[0]],["papel","Minha foto"]],k=>k==="papel"&&!papelUrl?$("escolherPapel").click():por({fundo:k}))),
  V.fundo==="cores"&&opcao("Suas três cores",el("div.temas",{},V.cores.map((c,i)=>cor(c,"Cor "+(i+1),x=>por({cores:V.cores.map((y,j)=>j===i?x:y)}))))),
  V.fundo==="papel"&&opcao("Foto de fundo",el("button.botao",{style:{justifySelf:"start"},onclick:()=>$("escolherPapel").click()},"Trocar foto")),
  V.fundo==="papel"&&opcao(V.modo==="claro"?"Clarear a foto":"Escurecer a foto",regua("escurecer",90)),
  opcao("Cor de destaque",el("div",{},cor(V.destaque,"Cor de destaque",x=>por({destaque:x})))))),
  bloco("Tela inicial",null,el("div.opcoes",{},opcao("Nome do sistema",texto("nome","MV OS")),opcao("Sua foto",el("div.minhaFoto",{},el("span",{id:"meuRetrato"},retrato()),el("button.botao",{onclick:()=>$("escolherAvatar").click()},E.avatar?"Trocar foto":"Escolher foto"),E.avatar&&el("button.botao.leve",{onclick:async()=>{if(await tentar(()=>api("avatar",{}),"Foto tirada.")){await atualizar();verAjustes()}}},"Tirar"))),opcao("Como te chamar",texto("apelido",membro()?E.conta:"Seu nome ou apelido")),opcao("Frase na tela inicial",grupo(V.frase==="minha"?"minha":"auto",[["auto","Automática"],["minha","A minha"]],k=>por({frase:k}))),V.frase==="minha"&&opcao("Sua frase",texto("saudacao","Tipo: Bem-vindo de volta")),
  opcao("Relógio",grupo(V.relogio,[["grande","Grande"],["pequeno","Pequeno"]],k=>por({relogio:k}))),
   el("div",{},el("p",{style:{marginBottom:"10px"}},"Blocos, na ordem em que aparecem"),el("div",{style:{display:"grid",gap:"8px"}},[...V.blocos.filter(b=>nomes[b]),...Object.keys(nomes).filter(b=>!V.blocos.includes(b))].map(b=>{const tem=V.blocos.includes(b),i=V.blocos.indexOf(b);
   return el("div",{style:{display:"flex",gap:"8px",alignItems:"center"}},el("label.check",{style:{marginRight:"auto"}},el("input",{type:"checkbox",checked:tem,onchange:()=>por({blocos:tem?V.blocos.filter(x=>x!==b):[...V.blocos,b]})}),nomes[b]),tem&&i>0&&el("button.botao",{"aria-label":"Subir "+nomes[b],onclick:()=>{const l=[...V.blocos];[l[i-1],l[i]]=[l[i],l[i-1]];por({blocos:l})}},"Subir"))}))))),
  bloco("Formato",null,el("div.opcoes",{},opcao("Força do vidro",regua("vidro",100)),opcao("Cantos arredondados",regua("cantos",32)),
  opcao("Tamanho dos ícones",grupo(V.icones,[["p","Pequeno"],["m","Médio"],["g","Grande"]],k=>por({icones:k}))),
  opcao("Letra",grupo(V.fonte,[["padrao","Padrão"],["redonda","Redonda"],["serifa","Serifa"],["mono","Código"]],k=>por({fonte:k}))),
  opcao("Menu",grupo(V.menu,[["lado","Do lado"],["baixo","Embaixo"]],k=>por({menu:k}))))),
  bloco("Efeitos",null,el("div.opcoes",{},opcao("Efeitos neste aparelho",el("div",{style:{display:"grid",gap:"8px"}},grupo(efeitos,Object.entries(NIVEIS),k=>{efeitos=k;mem.por("efeitos",k);if(k==="auto"){mem.por("ritmo",null);lentas=0}aplicarEfeitos();chegando=true;verAjustes()}),
   el("small",{},{auto:`Mede a fluidez e se adapta sozinho. Agora está em: ${NIVEIS[nivel].toLowerCase()}.`,desligado:"Sem animação e sem desfoque. É o mais rápido.",leve:"Só transições simples, sem desfoque. Bom pra notebook mais fraco.",normal:"Animações nas telas, janelas e botões.",completo:"Tudo, com o fundo em movimento. Gasta mais bateria."}[efeitos])))))),
  el("button.botao",{style:{marginTop:"28px"},onclick:()=>formulario("Voltar ao visual original?",[el("p",{},"Suas cores, a ordem dos apps e os textos voltam ao padrão. A foto enviada continua guardada.")],"Voltar ao original",async()=>{await salvarVisual({padrao:true});verAjustes()})},"Voltar ao original")]}
$("escolherPapel").onchange=async e=>{const f=e.target.files[0];e.target.value="";if(!f)return;
 await tentar(async()=>{const im=await createImageBitmap(f).catch(()=>{throw new Error("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")}),k=Math.min(1,2560/Math.max(im.width,im.height)),c=el("canvas",{width:Math.round(im.width*k),height:Math.round(im.height*k)}),x=c.getContext("2d");x.fillStyle="#fff";x.fillRect(0,0,c.width,c.height);x.drawImage(im,0,0,c.width,c.height);
  const b=await new Promise(r=>c.toBlob(r,"image/jpeg",.86)),r=await fetch("/api/papel",{method:"PUT",headers:{"X-Liquid":sessao||""},body:b}),j=await r.json();if(!r.ok)throw new Error(j.erro);await atualizar();if(vista==="ajustes")await verAjustes()},"Foto aplicada.")};
const quando=s=>s?new Date(s*1000).toLocaleString("pt-BR",{day:"2-digit",month:"2-digit",hour:"2-digit",minute:"2-digit"}):"nunca";
async function abaContas(){
 const l=await api("contas"),cota=v=>campo("Espaço em GB (0 é sem limite)",{type:"number",min:0,max:100000,value:v,required:true});
 const nova=()=>{const n=campo("Nome, que ela usa pra entrar",{required:true,minLength:2,maxLength:24}),s=campo("Senha",{type:"password",required:true,minLength:8,autocomplete:"new-password"}),c=cota(20);formulario("Nova conta",[n,s,c],"Criar conta",async()=>{await api("contas",{acao:"criar",nome:n.campo.value,senha:s.campo.value,cota:+c.campo.value});await verAjustes()})};
 const mudar=m=>{const s=campo("Senha nova (vazio mantém a atual)",{type:"password",minLength:8,autocomplete:"new-password"}),c=cota(m.cota);formulario("Conta de "+m.nome,[c,s],"Salvar",async()=>{await api("contas",{acao:"editar",id:m.id,cota:+c.campo.value,senha:s.campo.value});await verAjustes()})};
 return[el("div.quadros",{},bloco("Contas",el("button.botao.forte",{onclick:nova},ic("mais"),"Nova conta"),
   l.length?el("div",{},l.map(m=>el("div.item",{},el("span.lad",{style:{background:"#3f74ad",borderRadius:"50%"}},[...m.nome][0].toUpperCase()),el("div.nome",{},m.nome,el("small",{},tam(m.usado)+(m.cota?` de ${m.cota} GB`:", sem limite")),m.cota>0&&el("div.barra",{style:{maxWidth:"220px"}},el("i",{style:{width:Math.min(100,100*m.usado/(m.cota*1073741824))+"%"}}))),el("button.botao",{onclick:()=>mudar(m),"aria-label":"Editar "+m.nome},"Editar"),el("button.botao.leve",{"aria-label":"Apagar conta de "+m.nome,onclick:()=>formulario(`Apagar a conta de ${m.nome}?`,[el("p",{},"Ela não entra mais. Os arquivos dela vão pra sua lixeira, e a lixeira dela é apagada pra sempre.")],"Apagar conta",async()=>{await api("contas",{acao:"apagar",id:m.id,nome:m.nome});await verAjustes()},true)},"Apagar")))):el("div.convite",{},ic("pessoa"),el("p",{},"Só você usa o painel por enquanto. Cria uma conta pra alguém da família guardar as fotos e os arquivos aqui."))),
  bloco("Como funciona",null,el("ul.pontos",{},["Cada pessoa tem os próprios arquivos, fotos, senha e aparência.","Todos dividem a pasta Compartilhado.","Elas não mexem nos apps nem no servidor.","No painel você não vê os arquivos delas, mas quem tem acesso ao terminal do servidor consegue."].map(x=>el("li",{},x)))))]}
async function abaBackup(){
 const r=await api("backup"),c=r.config,st=r.estado,N={arquivos:["Meus arquivos","Tudo que você enviou pelo painel"],minecraft:["Minecraft","Mundos e backups do Crafty"],nextcloud:["Nextcloud","Fotos, contas e configurações. Ele pausa por alguns minutos durante a cópia"]};
 if(st.rodando){clearTimeout(abaBackup.t);abaBackup.t=setTimeout(()=>{if(vista==="ajustes"&&aba==="backup"&&!caixa.open)tentar(verAjustes)},4000)}
 const discos=[...r.discos];if(c.uuid&&!discos.some(d=>d.uuid===c.uuid))discos.unshift({uuid:c.uuid,nome:c.nome+" (desconectado)",t:0});
 const sel=el("select",{required:true},discos.map(d=>el("option",{value:d.uuid},d.nome+(d.t?", "+tam(d.t):""))));if(c.uuid)sel.value=c.uuid;
 const cs=r.tem.map(k=>{const i=el("input",{type:"checkbox",checked:c.itens?c.itens.includes(k):true});i.k=k;return i}),auto=el("input",{type:"checkbox",checked:c.auto??true});
 return[el("div.quadros",{},c.uuid&&bloco("Situação",null,el("div.pilhaf",{},el("div",{},el("b",{},st.rodando?"Backup rodando: "+st.etapa:st.erro?"O último backup falhou":st.ultimo_ok?"Backup em dia":"Ainda sem backup"),el("small",{},"Última cópia completa: "+quando(st.ultimo_ok)+(st.livre!=null&&!st.erro?` · ${tam(st.livre)} livres no HD`:""))),
   st.erro&&el("p.erro",{},st.erro),!st.erro&&(st.avisos||[]).map(a=>el("p",{},"Atenção: "+a)),el("div",{},el("button.botao.forte",{disabled:st.rodando,onclick:async()=>{if(await tentar(()=>api("backup",{acao:"iniciar"}),"Backup começou."))setTimeout(()=>tentar(verAjustes),1200)}},"Fazer backup agora")))),
  discos.length?bloco("O que copiar e pra onde",null,el("form.pilhaf",{onsubmit:async e=>{e.preventDefault();if(await tentar(()=>api("backup",{acao:"config",uuid:sel.value,itens:cs.filter(i=>i.checked).map(i=>i.k),auto:auto.checked}),"Backup configurado."))verAjustes()}},
   el("label",{},"HD externo",sel),el("div",{style:{display:"grid",gap:"12px"}},"O que copiar",cs.map(i=>el("label.check",{},i,el("span",{},N[i.k][0],el("small",{},N[i.k][1]))))),el("label.check",{},auto,"Copiar sozinho todo dia às 4h"),
   el("p.sub",{},"Nada que já está no HD é apagado fora da pasta MV OS Backup. Arquivos trocados ou excluídos ficam guardados por 30 dias em “_versoes antigas”. O HD não é criptografado, então guarda ele num lugar seguro."),el("div",{},el("button.botao.forte",{},"Salvar"))))
  :bloco("HD externo",null,el("div.convite",{},ic("disco"),el("p",{},"Nenhum HD externo encontrado. Liga um HD ou pendrive na entrada USB do servidor. Ele precisa estar formatado em exFAT, NTFS ou ext4."),el("button.botao",{onclick:()=>tentar(verAjustes)},"Procurar de novo"))),!c.uuid&&bloco("O que ele guarda",null,el("ul.pontos",{},["Seus arquivos e os das contas da família.","Os mundos e backups do Minecraft.","As fotos, contas e configurações do Nextcloud.","O que mudar ou for apagado fica guardado por 30 dias."].map(x=>el("li",{},x)))))]}
async function abaRede(){
 const r=await api("backup"),h=location.hostname,s=campo(r.rede?"Trocar a senha da pasta":"Crie uma senha pra pasta",{type:"password",required:true,minLength:8,autocomplete:"new-password"}),b=el("button.botao.forte",{},r.rede?"Trocar senha":"Ligar pasta de rede");
 return[el("div.quadros",{},bloco("Pasta de rede",null,el("div.pilhaf",{},el("div",{},el("b",{},r.rede?"Pasta de rede ligada":"Pasta de rede desligada"),el("small",{},"Seus arquivos do MV OS aparecem como uma pasta normal no Windows e no iPhone.")),
   r.rede&&el("div",{style:{display:"grid",gap:"6px"}},el("p",{},"Windows, na barra do Explorador: ",el("b",{},`\\\\${h}\\MVOS`)),el("p",{},"iPhone, em Arquivos > Conectar ao Servidor: ",el("b",{},`smb://${h}/MVOS`)),el("p",{},"Usuário: ",el("b",{},"mvos"))),
   el("form",{style:{display:"grid",gap:"14px"},onsubmit:async e=>{e.preventDefault();b.disabled=true;b.textContent="Preparando, pode levar uns minutos…";if(await tentar(()=>api("rede",{ligar:true,senha:s.campo.value}),"Pasta de rede pronta."))verAjustes();else{b.disabled=false;b.textContent="Tentar de novo"}}},s,el("div.acoes",{style:{justifyContent:"flex-start"}},b,r.rede&&el("button.botao",{type:"button",onclick:async()=>{if(await tentar(()=>api("rede",{ligar:false}),"Pasta de rede desligada."))verAjustes()}},"Desligar"))))),
  bloco("Bom saber",null,el("ul.pontos",{},["Só entra quem está na sua rede de casa ou no seu Tailscale.","Dá pra arrastar arquivos direto pelo Explorador do Windows.","No iPhone, a pasta aparece no app Arquivos.","O que você apaga pela pasta de rede não passa pela lixeira."].map(x=>el("li",{},x)))))]}
function abaSistema(){
 const a=campo("Senha atual",{type:"password",required:true,autocomplete:"current-password"}),n=campo("Senha nova",{type:"password",required:true,minLength:8,autocomplete:"new-password"}),erro=el("p.erro",{role:"alert"});
 const energia=(acao,t,txt)=>()=>{const s=campo("Senha do painel",{type:"password",required:true,autocomplete:"current-password"});formulario(t,[el("p",{},txt),s],acao==="desligar"?"Desligar":"Reiniciar",async()=>{await api("energia",{acao,senha:s.campo.value});avisar(acao==="desligar"?"Desligando o servidor.":"Reiniciando. Volta em alguns minutos.")},true)};
 const ficha=l=>el("dl.fatos",{},l.map(([k,v])=>[el("dt",{},k),el("dd",{},v)]).flat());
 return[el("div.quadros",{},!membro()&&bloco("Atualizações",null,el("div.pilhaf",{id:"atual"})),!membro()&&blocoProblema(),!membro()&&E.anterior&&blocoVoltar(),
  bloco(membro()?"Sua conta":"Sobre o servidor",null,ficha(membro()?[["Conta",E.conta],["Usado",tam(E.cota.usado)],["Limite",E.cota.limite?tam(E.cota.limite):"Sem limite"],["Versão","MV OS "+E.versao]]:
   [["Nome",E.host],["Versão","MV OS "+E.versao],["Ligado há",tempo(E.ligado)],["Processador",plural(E.nucleos,"núcleo","núcleos")],["Memória",tam(E.ram.total)],["Disco",tam(E.disco.total)],["Endereço",location.host]])),
  bloco("Trocar a senha",null,el("form.pilhaf",{onsubmit:async e=>{e.preventDefault();erro.textContent="";try{await api("senha",{atual:a.campo.value,nova:n.campo.value});e.target.reset();avisar("Senha trocada. Os outros aparelhos vão ter que entrar de novo.")}catch(x){erro.textContent=x.message}}},a,n,erro,el("button.botao.forte",{},"Trocar senha"))),
  bloco(membro()?"Sessão":"Energia e sessão",null,!membro()&&el("div.temas",{},el("button.botao",{onclick:energia("reiniciar","Reiniciar o servidor?","O Minecraft, o Nextcloud e os apps saem do ar por alguns minutos. Se o Acer não voltar sozinho, alguém precisa ir até ele.")},"Reiniciar servidor"),el("button.botao",{onclick:energia("desligar","Desligar o servidor?","Depois disso não dá pra ligar pela internet. Alguém precisa apertar o botão no Acer.")},"Desligar servidor")),el("button.botao",{style:{marginTop:"12px"},onclick:async()=>{await tentar(()=>api("sair",{}));telaLogin()}},"Sair do painel")))]}
let atualizando=false;
function pintarAtual(){const{quando,...u}=E.atualizacao;redesenhar("atual",[u,atualizando,E.versao],()=>{
 if(atualizando)return[el("div.linha",{style:{alignItems:"baseline"}},el("b",{id:"upEtapa",role:"status"},"Começando"),el("span.porcento",{id:"upPct"},"0%")),el("div.barra.viva",{role:"progressbar","aria-label":"Progresso da atualização","aria-valuemin":0,"aria-valuemax":100,id:"upBarra"},el("i",{id:"upCheio"})),el("p.sub",{},"Pode deixar aberto que a página recarrega sozinha. O Minecraft e os apps continuam ligados.")];
 if(u.visto&&!u.repo&&!u.erro)return[el("p",{},"Falta dizer de qual GitHub vêm as atualizações."),el("p.sub",{},"Isso é feito uma vez só, no terminal do servidor, com a opção --repo do instalador.")];
 return[el("div",{},el("b",{},u.tem?`Versão ${u.nova} disponível`:u.erro?"Não deu pra procurar":!u.visto?"Procurando…":"Você está na versão mais nova"),el("small",{},`Instalada: ${E.versao}${u.repo?" · "+u.repo:""}`)),
  !u.tem&&E.novidades?.length>0&&el("button.vai",{style:{justifySelf:"start",marginLeft:"-8px"},onclick:novidades},"Ver o que mudou nessa versão",ic("seta")),
  u.erro&&el("p.erro",{},u.erro),u.tem&&u.notas.length>0&&el("ul",{style:{paddingLeft:"20px"}},u.notas.map(n=>el("li",{},n))),
  el("div.acoes",{style:{justifyContent:"flex-start"}},u.tem&&el("button.botao.forte",{onclick:atualizarPainel},"Atualizar agora"),el("button.botao",{onclick:async e=>{e.target.disabled=true;const r=await tentar(()=>api("atualizar",{acao:"procurar"}));e.target.disabled=false;if(r){E.atualizacao=r;pintar();if(!r.tem&&!r.erro)avisar("Você está na versão mais nova.")}}},"Procurar agora")),
  el("label.check",{},el("input",{type:"checkbox",checked:u.auto,onchange:async e=>{const r=await tentar(()=>api("atualizar",{acao:"auto",ligado:e.target.checked}),e.target.checked?"O painel vai se atualizar sozinho.":"Atualização automática desligada.");if(r)E.atualizacao=r}}),"Atualizar sozinho quando sair versão nova"),el("small",{id:"upQuando"})].filter(Boolean)});
 const q=$("upQuando");if(q)q.textContent=(u.auto?"Procura a cada minuto, sem parar, mesmo com o painel fechado.":"Procura a cada minuto e só avisa. Quem instala é você.")+(quando?" Última procura: "+new Date(quando*1000).toLocaleTimeString("pt-BR",{hour:"2-digit",minute:"2-digit"})+".":"")}
async function atualizarPainel(){
 if(fila.some(t=>t.st==="indo"||t.st==="espera"))return avisar("Espera os envios terminarem antes de atualizar.");
 const antes=E.versao;let real=0,mostra=0,erro="",fim=false;atualizando=true;pintarAtual();
 // a barra anda ate a etapa real e avanca devagar enquanto espera a proxima
 const TETOS=[0,25,28,32,50,60,78,88,99],desenhar=()=>{const teto=TETOS.find(t=>t>real)??100;mostra=real>mostra?Math.min(real,mostra+Math.max(.6,(real-mostra)*.12)):Math.min(teto-1,mostra+.03);
  if($("upPct")){const p=Math.floor(mostra);$("upPct").textContent=p+"%";$("upCheio").style.width=mostra+"%";$("upBarra").setAttribute("aria-valuenow",p)}};
 const anda=setInterval(desenhar,50),dizer=t=>{if($("upEtapa")&&$("upEtapa").textContent!==t)$("upEtapa").textContent=t};
 const pedir=async r=>{const x=await fetch("/api/"+r,{headers:{"X-Liquid":sessao||""}});if(!x.ok)throw 0;return x.json()};
 const base=(await pedir("progresso").catch(()=>({}))).quando;let comecou=false;
 api("atualizar",{acao:"instalar"}).then(()=>comecou=true,e=>{if(!comecou&&real<78)erro=e.message});
 for(let i=0;i<450&&!erro&&!fim;i++){await new Promise(r=>setTimeout(r,800));
  try{const p=await pedir("progresso");if(p.quando&&p.quando!==base){if(p.erro)erro=p.erro;else{real=Math.max(real,p.pct);dizer(p.etapa)}}
   if(real>=100||i>60&&i%5===0)fim=(await pedir("estado")).versao!==antes}catch{if(real>=60)dizer("Reiniciando o painel")}}
 if(fim){real=100;dizer("Pronto");for(let i=0;i<60&&mostra<100;i++)await new Promise(r=>setTimeout(r,50));mem.por("atualizou","1");await new Promise(r=>setTimeout(r,500));clearInterval(anda);return location.reload()}
 clearInterval(anda);atualizando=false;await atualizar().catch(()=>{});pintarAtual();avisar(erro||"A atualização não terminou, então a versão antiga continua funcionando.")}

/* vigia: mostra a barra quando o painel se atualiza sozinho e troca a pagina antiga pela nova */
let versaoPagina="",vigiando=false,semServidor=0;
async function vigiar(){
 if(vigiando||atualizando||document.hidden||!sessao||$("painel").hidden)return;vigiando=true;let acompanhando=false,mostra=0;
 try{for(;;){let p=null;
  try{const x=await fetch("/api/progresso",{headers:{"X-Liquid":sessao||""}});if(x.ok)p=await x.json()}catch{}
  if(atualizando)break;
  if(p&&p.versao!==versaoPagina){if(acompanhando){faixaBarra("Pronto",100);await new Promise(r=>setTimeout(r,700))}paginaNova(p.versao);break}
  if(p?.ativo){acompanhando=true;mostra=Math.max(mostra,p.pct);faixaBarra(p.etapa,mostra);semServidor=0}
  else if(acompanhando&&!p&&++semServidor<60)faixaBarra("Reiniciando o painel",mostra);
  else{if(acompanhando){$("faixa").hidden=true;if(p?.erro)avisar(p.erro)}break}
  await new Promise(r=>setTimeout(r,700))}}finally{vigiando=false}}
function novidades(){abrir(false,el("div.corpo.festa",{},el("div.selo",{},ic("escudo"),el("div",{},el("h2",{},`MV OS ${E.versao}`),el("small",{},"Atualização concluída"))),el("ul.pontos",{},(E.novidades||[]).map(n=>el("li",{},n))),el("div.acoes",{},el("button.botao.forte",{onclick:fechar},"Continuar"))))}
function faixaBarra(etapa,pct){const c=$("faixa");if(!$("fxPct"))c.replaceChildren(el("div.linha",{},el("b",{},"Atualizando o MV OS"),el("span",{id:"fxPct"})),el("div.barra.viva",{role:"progressbar","aria-label":"Atualização"},el("i",{id:"fxBarra",style:{transition:"width .6s"}})),el("small",{id:"fxEtapa"}));
 c.hidden=false;$("fxPct").textContent=Math.round(pct)+"%";$("fxBarra").style.width=pct+"%";$("fxEtapa").textContent=etapa}
function paginaNova(v){
 // nao recarrega por cima do que a pessoa esta fazendo
 const ocupada=janelas.length||caixa.open||fila.some(t=>t.st==="indo"||t.st==="espera")||["INPUT","TEXTAREA"].includes(document.activeElement?.tagName)&&document.activeElement.value;
 if(!ocupada){mem.por("atualizou","1");return location.reload()}
 $("faixa").replaceChildren(el("b",{},`O MV OS ${v} já está instalado`),el("p",{},"Recarrega a página pra usar a versão nova."),el("div",{},el("button.botao.forte",{onclick:()=>{mem.por("atualizou","1");location.reload()}},"Recarregar")));$("faixa").hidden=false}
setInterval(vigiar,4000);document.addEventListener("visibilitychange",vigiar);

/* ciclo */
function pintarPe(){const u=membro()?E.cota.usado:E.disco.usado,t=membro()?E.cota.limite:E.disco.total;
 if(!$("peNome"))$("maquina").replaceChildren(el("div.pe",{},el("div.linha",{},el("span",{},"Espaço"),el("span",{id:"pePct"})),el("div.barra",{},el("i",{id:"peBarra"})),el("small",{id:"peLivre"})),el("p",{id:"peNome"}));
 const p=t?100*u/t:0;$("pePct").textContent=t?Math.round(p)+"%":"";$("peBarra").style.width=Math.min(100,p)+"%";$("peBarra").parentNode.hidden=!t;$("peLivre").textContent=t?tam(Math.max(0,t-u))+" livres":tam(u)+" usados";$("peNome").textContent=`${E.conta||E.host} · versão ${E.versao}`}
function pintar(){if(!E||$("painel").hidden)return;avisarLembretes();pintarPe();pintarTarefa();if(vista==="inicio"&&$("casa"))pintarInicio();if(vista==="apps"&&$("loja"))pintarApps();if(vista==="ajustes"&&$("atual"))pintarAtual();vestirBlocos();
 if(membro())return;const a=document.querySelector("#secoes [data-k=ajustes]");a.classList.toggle("novo",E.atualizacao.tem);$("mais")?.classList.toggle("novo",E.atualizacao.tem);E.atualizacao.tem?a.setAttribute("aria-label","Ajustes, tem atualização"):a.removeAttribute("aria-label")}
function chegou(e){const troca=!E||E.conta!==e.conta;E=e;aplicarPecas(e);lembrar(e);if(troca)montarMenu();const v=JSON.stringify(e.visual),mexendo=document.activeElement?.type==="range";if(!mexendo&&(v!==JSON.stringify(V)||e.papel.split("&")[0]!==papelUrl.split("&")[0]))aplicar(e.visual,e.papel)}
async function atualizar(){chegou(await api("estado"));pintar()}
/* porta de entrada: quem ja entrou neste navegador ve o proprio perfil e so aperta Entrar. A senha nunca fica guardada aqui, so a sessao */
let perfil=null,fotoUrl="",porta="outra",buscandoFoto=false;try{perfil=JSON.parse(mem.ler("perfil"))}catch{}
function trocarFotoUrl(){if(fotoUrl)URL.revokeObjectURL(fotoUrl);fotoUrl="";if(perfil?.f)try{fotoUrl=URL.createObjectURL(new Blob([Uint8Array.from(atob(perfil.f.split(",")[1]),c=>c.charCodeAt(0))],{type:"image/jpeg"}))}catch{}}
trocarFotoUrl();
const retrato=()=>fotoUrl?el("img",{src:fotoUrl,alt:""}):el("span",{},(n=>n.length<4?n:[...n][0].toUpperCase())(perfil?.n||"MV"));
function lembrar(e){
 const n=e.visual.apelido||e.conta||"MV",c=e.conta||"",v=e.avatar?new URLSearchParams(e.avatar.split("?")[1]).get("v"):"",mesma=perfil?.c===c;
 const guarda=p=>{perfil=p;mem.por("perfil",JSON.stringify(p));trocarFotoUrl();if(!$("login").hidden)pintarLogin()};
 if(!mesma||perfil.n!==n||(!v&&perfil.f))guarda({n,c,v:mesma&&v?perfil.v:"",f:mesma&&v?perfil.f:""});
 if(v&&perfil.v!==v&&!buscandoFoto){buscandoFoto=true;
  fetch(e.avatar).then(r=>{if(!r.ok)throw 0;return r.blob()}).then(b=>new Promise((ok,no)=>{const r=new FileReader();r.onload=()=>ok(r.result);r.onerror=no;r.readAsDataURL(b)})).then(f=>{if(perfil.c===c)guarda({...perfil,v,f});if($("meuRetrato"))$("meuRetrato").replaceChildren(retrato())}).catch(()=>{}).finally(()=>buscandoFoto=false)}}
const FESTA={natal:"Feliz Natal",anonovo:"Feliz Ano Novo",pascoa:"Feliz Páscoa",maes:"Feliz Dia das Mães",namorados:"Feliz Dia dos Namorados",pais:"Feliz Dia dos Pais",criancas:"Feliz Dia das Crianças",carnaval:"Bom Carnaval",junina:"Viva São João",orgulho:"Feliz Orgulho",bruxas:"Feliz Dia das Bruxas"};
function fraseFesta(){const n=epocaAtual(),d=new Date(),k=d.getMonth()===11?25-d.getDate():-1;
 return n==="natal"&&k>0?(k===1?"Falta 1 dia pro Natal":`Faltam ${k} dias pro Natal`):FESTA[n]?FESTA[n]+"!":""}
/* coroa em volta da foto: galho de pinheiro no Natal, so as luzes nas outras festas */
function coroa(){const cs=EPOCAS[epoca].varal.slice(1),pt=(a,r)=>[(80+r*Math.cos(a)).toFixed(1),(80+r*Math.sin(a)).toFixed(1)].join(" ");let m="",l="";
 if(epoca==="natal"){for(let i=0;i<150;i++){const a=i/150*6.2832,r=62+i*7%5;m+=`M${pt(a,r)}L${pt(a+.13,r+(i%2?9:-7))}`}m=`<circle cx="80" cy="80" r="64" fill="none" stroke="#0e4427" stroke-width="9"/><path d="${m}" stroke="#1b6338" stroke-width="3" stroke-linecap="round"/><path d="${m}" stroke="#3f9d61" stroke-width="1.100" stroke-linecap="round"/>`}
 else if(EN.anel(epoca))return svg("coroa","0 0 160 160",EN.anel(epoca));
 for(let i=0;i<14;i++){const[x,y]=pt((i+.5)/14*6.2832,65).split(" ");l+=`<circle class="brilho g${i%3}" cx="${x}" cy="${y}" r="10" fill="${cs[i%cs.length]}"/><circle class="lampada g${i%3}" cx="${x}" cy="${y}" r="4.200" fill="${cs[i%cs.length]}"/>`}
 return svg("coroa","0 0 160 160",m+l+(epoca==="natal"?`<g transform="translate(80 146) scale(1.150)"><path d="M0 0C-9-11-21-9-20 0s12 10 20 0C9-11 21-9 20 0S8 10 0 0Z" fill="#d3222f"/><path d="M-2 2-9 15l6-2 3 4 3-4 6 2L2 2Z" fill="#a81a28"/><circle r="4.500" fill="#ff5a63"/></g>`:""))}
function pintarLogin(){
 const meu=porta!=="outra"&&perfil,f=fraseFesta(),L=$("login");L.dataset.porta=porta;
 $("nomeLogin").textContent=meu?perfil.n:"Entrar";$("cargo").hidden=!meu;$("cargo").textContent=meu&&perfil.c?"Família":"ADM";
 $("cara").hidden=!meu;$("rotUsuario").hidden=!!meu;$("rotSenha").hidden=porta==="entrar";$("senha").required=porta!=="entrar";
 $("festaLogin").hidden=!f;$("festaLogin").textContent=f;
 $("outraConta").hidden=!perfil;$("outraConta").textContent=meu?"Entrar com outra conta":"Voltar pro meu perfil";
 const b=$("fotoLogin");b.replaceChildren(retrato());b.disabled=porta!=="entrar";b.title=b.disabled?"":fotoUrl?"Trocar foto":"Colocar foto";b.setAttribute("aria-label",b.title||"Foto do perfil");
 if(porta==="entrar"&&!fotoUrl)b.append(el("small",{},"Pôr foto"));
 document.querySelectorAll("#cara>svg").forEach(x=>x.remove());
 if(epoca&&V.enfeites!=="pouco"){$("cara").append(coroa());const c=EPOCAS[epoca].chapeu;if(c)$("cara").append(svg("gorro","0 0 24 20",CHAPEUS[c]))}
 vestirBlocos()}
function mostrarLogin(p){porta=p;$("painel").hidden=true;$("login").hidden=false;$("erroLogin").textContent="";$("usuario").value=p==="outra"?"":perfil.c||"dono";$("senha").value="";pintarLogin();ceu.ligar();$(p==="entrar"?"bEntrar":p==="senha"?"senha":"usuario").focus({preventScroll:true})}
function telaLogin(){fecharTodas();pararMusica();descartarProva();cheia(false);clearInterval(relogio);sessao=null;if(caixa.open)fechar();E=null;mostrarLogin(perfil?"senha":"outra")}
$("outraConta").onclick=()=>mostrarLogin(porta!=="outra"?"outra":sessao?"entrar":"senha");
$("fotoLogin").onclick=()=>$("escolherAvatar").click();
$("escolherAvatar").onchange=async e=>{const f=e.target.files[0];e.target.value="";if(!f)return;
 await tentar(async()=>{const im=await createImageBitmap(f).catch(()=>{throw new Error("Essa imagem não abriu. Tenta uma foto JPG ou PNG.")}),q=Math.min(im.width,im.height),c=el("canvas",{width:384,height:384}),x=c.getContext("2d");x.fillStyle="#fff";x.fillRect(0,0,384,384);x.imageSmoothingQuality="high";x.drawImage(im,(im.width-q)/2,(im.height-q)/2,q,q,0,0,384,384);
  const b=await new Promise(r=>c.toBlob(r,"image/jpeg",.88)),r=await fetch("/api/avatar",{method:"PUT",headers:{"X-Liquid":sessao||""},body:b}),j=await r.json();if(r.status===401)telaLogin();if(!r.ok)throw new Error(r.status===401?"Entra de novo com a senha.":j.erro);
  if($("painel").hidden)lembrar(await api("estado"));else{await atualizar();if(vista==="ajustes")await verAjustes()}},"Foto do perfil trocada.")};
async function comecar(){chegou(await api("estado"));versaoPagina||=E.versao;$("login").hidden=true;$("painel").hidden=false;await mostrar();pintar();if(mem.ler("atualizou")){mem.por("atualizou",null);novidades()}let falhou=0;clearInterval(relogio);
 relogio=setInterval(()=>{if(document.hidden||atualizando||!(["inicio","apps","ajustes"].includes(vista)||E?.tarefa))return;atualizar().then(()=>falhou=0,()=>{if(++falhou===3&&!$("painel").hidden)avisar("Sem conexão com o servidor. Tentando de novo…")})},3000)}
if(!V.nome)V={nome:"MV OS"};
const comemorar=()=>{if(!epoca)return;const r=$("fLogin").getBoundingClientRect();festejar(r.left+r.width/2,r.top+90)};
$("fLogin").onsubmit=async ev=>{ev.preventDefault();$("erroLogin").textContent="";
 if(porta==="entrar"){const b=$("bEntrar");b.disabled=true;try{comemorar();await comecar()}catch(e){if(sessao)$("erroLogin").textContent=e.message}finally{b.disabled=false}return}
 try{const r=await fetch("/api/entrar",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({usuario:$("usuario").value,senha:$("senha").value})}),j=await r.json();if(!r.ok)throw new Error(j.erro);
  sessao=j.sessao;$("senha").value="";comemorar();await comecar()}catch(e){$("erroLogin").textContent=e.message||"Não deu pra entrar.";$("senha").select()}};
/* toda vez que a pagina carrega, pede a senha. Encerra a sessao que versoes antigas deixavam guardada no aparelho */
const velha=mem.ler("sessao");
if(velha){mem.por("sessao",null);fetch("/api/sair",{method:"POST",headers:{"X-Liquid":velha},body:"{}"}).catch(()=>{})}
telaLogin();

/* teclado do celular: a janela sobe junto em vez de ficar escondida atras dele */
if(window.visualViewport){const f=()=>document.documentElement.style.setProperty("--teclado",Math.max(0,innerHeight-visualViewport.height-visualViewport.offsetTop)+"px");visualViewport.addEventListener("resize",f);visualViewport.addEventListener("scroll",f)}
addEventListener("scroll",()=>document.documentElement.classList.toggle("rolou",scrollY>12),{passive:true});
FIM_MVOS_ARQUIVO
cat > "$PASTA/icone.b64" <<'FIM_MVOS_ARQUIVO'
iVBORw0KGgoAAAANSUhEUgAAALQAAAC0CAIAAACyr5FlAAAeVElEQVR4Xu2deXQcxZ3H6+i5L8m2
JNsYH/EFtjFgiMN92BAw4IOXgwALmHuJA5tsFpL3suwuycvLJruwIbABO+FesxvCAjYLhCtgB4xj
joAvyViWT2zJlkaa++iuqn2/7pEsZE0fMz2Sk9TnzfM/Hk1XV1f/vr/fr6p+heu/dw+SSAaDyG6R
lEMODklZFCSE7B6JlBWJMxQkDYekDAqSo0NSdnBIyyEpg4xWJCbRijQdEikrEqdIWZGYyIpMgkmk
QypxipQViZQViXOk5ZCYWQ7ZO5LBkXMrEmk5JM6RPofExHLIuRVJWZ9DOqSScoNDjg2JieWQw0My
ONIhlZRFDg6JlBWJc6TlkJhZDtk7ksGRcysSaTkkzpE+h8TEcsj8uaSszyEdUkkZpKxIzBxSaTok
gyMth6QscnBIpKxInCMth8TMcsjekQyOnFuRSMshcY70OSTlLYeQ+XNJWZ9DOqSSMkhZkZg5pNJ0
SAZHWg5JWeTgkAyfrGCMCQYQQkIILoCj9oEQaC1B0FjEheBcmKyU079cuhUu4PtDeV8YQQP0foWg
ggvoXncboLj7cwOghBQ1LVMoCsbgvwgJeL0Br4frvX5UQfRuzhaKBVU1arMqHiXk8xGCj2ysMSay
Kito3Aj3FEpCXkIwPKQhgGJc5DxTYMK4HsYBDwkoBN499y5fq/NWMDQY92RyjdHwwjmzZ48/RiC0
r6v79Y3NbQcPhXw+SuBO3LuRqqCE5IpFzsWs8cdccMJxsUBA4/wPzdv/2LornS9EAn7Ged8FKMY5
lXMhZjUGL5gUjfmoxsUf9qb+uC+T1njER1ktB4jesagnzxqDysIpdbMbAwLjfYni622Jtp5CyEMp
cW2A1mRuBcPAQD2Z7G1fPvcHly8YW1/X17OpfP7JNeu///RzXHAPpUfD+KCEpPP5cSPrH7rxqvmz
jqPksB+2ee/+7zzxzJubm0dEwppu/CjGaVUbF/Y+dMmE+ZNi1EcQ3C5CKt98KPedV3a/uTs5IqBo
tRkfpVcur912SuMPzjlmbMSDFL21XKRy2pMfd37/93s5Rx6XXjwcW/p3Vb10g0Ew7slmV9xyzU3z
zkIIMXjNDOMHTwIhtH77zst++kBB1RRKXTWEjqGUpLK5kyeNX33XsqZYFCGkcV0pMIwDjDHjfNkj
Ty9/bc3IWEQInsyzOWNCq6+c1hT1ogLrGwTwZS9hAi1bvXP5nw6ODHpqMT6IbjNWXDLhptPHoAJj
rLdjEaIUI7+yvi1x2f9sz2vcQ3H1dtn9aIUSkszmln35/JvmnaWBcyEoIQqFDyVEIKQydtrUSfcv
/UY2XzCUfrjAGKsaiwUCj922tCkWVXXboBitJeDtMc4JIfddd8UZx0/N5AtM4FEBz2MLJzVFvWpW
07+MjQ/GiBUY4eK+SyaccWwkU2Su3xrFOFlgy05pvOn0MVpW5UxQXLo6JTAU1LR62uTY/V8erzLh
SrcS3dV17YMxKmpaQzR8zxWLuBAEQajS/9ljhDyUqoxdfdbc6847I55MKdTlNti/HUpwKpP517/5
yoxxYzTGPJQe6VAzxoJezw+/vkhjWiLPbpkzasb4iJrVPHRg/1OCmcaDfuWH54wtMI7d61WEBEai
yPmogHLPuWN5kekd+7nG6h2LtbR29ZyGs48Npwqa3kAHvXHkl0l1fz7wBwnC2Vx+3qzj6kNBIRC4
74MB3igXP736K5OaRuXyRRhAVd1FJZ2gEBJPppfMnXPj+WdqjCtHjAwDsHZCzJ0ycdqY0QrSFk+r
h2dTxuBSgnleO3185OSmIBiPap/O4fuiGGfy2qJpdfVRn1B5mX7V0wUYXT69nhnGo6Ke6fsrl2UF
Y8Q5P2nieKxnNcrpBcFYINEQDT/6zeuLGtjnIYYQnCuoE0aNWH7rNSaDWPeTwGJH/P6JTQ0xD5o+
0k8YWMRBG4wR4lwEQ57LptYV4BG6Yt2NZy4IwV89rh5+svyvYowwRyc2BSh1IRgkENO7/TEce3Mo
IRrj582Ydufii7oTKYXUpCVlbg06u1As3n/DlY3RCBe2niJjtgJveHiauGxKnd9D9ADYhe7FSOQ0
Prned/q4CCryckOzDz18cuG6LlsOA5svDIg05z+6YvH82TMSmSxE6EOCQkl3KnPXkgWLTj1RY7x/
7GqCglG2wA5mNESwyTChGAuVnTgmNKshkFO5K7cEmZUimz8xGol6GOMm3QuvOUZ7U0XOwP+rElca
XyF68hdTQn79zaWxYKCoajDkbb2flSLAYvWks2cdP/VH31jMOKfl1XsAXopzGfWVHQnksbDYjAtv
UFkwRVcWN+5I6BHf4un1RoxtAtFfzBea4yDpVYcsrhtzsNi9D9j6ORPdeExsGPmLG67M5gr6k3LB
HpYTSoyRqmn1ocDDt1xDwVvunZywAaQUFPzUxkO5jAqhY/k/MZRl4dQ6n0KYqFZZMEI5lU+q855x
rIWmQHjoJdv2Z15vS0R8hEPCpqrOHE7LYaA7H+yqs7907flGZDswnnQRSkgqDbHrzGPHMsbLBVOD
wgVSPPT9/em1O5PYZ5bbLSnL2NCc0cGsWWRhCwqDg10yORaJWGgKZGU95KmNh+JZ1WM6fG3icihb
ioIcQgn4bvctveKECcemc3mKa9IqhdCuROraeWfdOP9sjTHHLo7Qk0Icr9oWNxw+E0BZAsqVs0YW
Df+xipCSCeFX6LWzGxCz0BRKcDGrvbYj4VOI4QpX+aldAsoBxsRzfSj4wM1XwzQ5mOKqg/TPd4we
uxYmNY2697or9LCwApMpmBAhD35zZyKVUiklJvlpCGJVfvHkuliQqlU8KILBbMxq9J8wJiRURss7
mUwI7KGf7E9vOpgNeDA35Ky6T03eURvOxkAMcTl3xrR7rlwCka3R9W599DxBUdMe/dYNo6Jh0OYK
XHmBBBc+Be/oyr+7O4m8pDRbPxgwd6/yKY2BL44JZ/WEZmX3QhAqqHzB5HpvUDGf7IXuUvDqT7vz
RUYrvdyARsJkh7ufijHE5buLLpp30qzuVIZS6lbDKKE9ifSdixecN3O6/dh1AKVlP7CoBz328SEk
jHRCWbgQ2EsXTqvXNHCEK7sXTQifhy6cVof0HykH+MqUpJLF32zp8nuopucfq//USFYqwYgcPJQ+
smxpY12kqBZLwUt1t0kJSWQy806a8aOrljiKXY8AepsLEfSQtbsTHfE8UcxmPqHxKl8wpS4aqFBZ
SprS4D9xbNhcU8CGecm63ckd8XwAWlX9wIBfqI2sVAohMNE1sXHUw7dem8nkSmmPKu4UI1xU1Vgg
8Miy6/XYteTfVILeDCEg4dGeVN/cmUAeykynCLjKpjQG544NZwuVmHqCULHIL5lqrSlG/mPVtjiH
Cb8q36aaza1UD6VUY3zx3JOXXXZhdypdZWRLMM4WCr+4+eqJjaOM+ffqWwiCgtGqljji8HKbKgvC
XrLQmAZznq9kAvl0YUKmfy6Eviolpb6xI+E3Ha9OcT0J1pt1qQKY2+Tip9d+beaEY9LZHLjoFSVz
IE2eSF53/plXn3MaxK7VjozSrXHBdWVJdnTniWIds+jKoqjMWTaMIJQrarMaAqApRbM4pU9T2gxN
0Zcau/Jx401yG933ECGf9/Hbb/IolHFeWmTtBFj8l8vPmnjsfdd/Q3c1XLvTXmUpvgmpdHNlQb3K
EsoaQYRtCEZF1YmmtMSho2z/vh1c67LDWCfNrSF6ZHvqlIl3f31RMpWBR+vwZ2EHBBcP3npNfThk
zLxbX9Wc/g2AUAWtaulC3GRpBcBBWejC6SOY1rvAwh6MI4hTptvTlGTxjR09oCmurl2tjay4gaI7
H3ddfsnC0+bE9cyHfVPpoaSnJ/nDqy4/F2LX6gWll15zXVKWXcmOeMGWskytiwWUUjbMhs0HTVG1
WY2BE4+xqSmptq5cANaNuiMoRiNrYDncw0hV3X/TVaPrY/mivmDMBlSfkZ83Z9Z3l1zsrqD0HyRe
BbenCm+29dhSlqbQKcfoymLvFgxNWTC1zhuwyH3pcQpeta0LMqS2uscBtQllHUpAOWBDkeCTmhqW
L1taLPRO6JtGthC7FrXGWPSR22/0wIpsNwTFYMB1OVxrVXMXvGGWMYtCrj2xsbRcyDIyR0hjIupX
rprdgDSzhUi9cUrxjdYePzhn+ny4e58aJcHsjg7LfQlGWn3R3JO/veTL3T0JD2zTMLt7QlAmm3v4
m9dB7MqYZexq2YDPO1OHL80RD3rJ2l3J9q6cubKAtVDZgmn1oyPeIizVsXh6FKFMkc0dFz5+bBjW
q5YfeTAl7yXrdiVAU9zLffX1cG0sh23s+IlGWv2fr1zypRlTU5mcyZytQml3Ir1s4YWLvzQH0uRW
s/8CTLFtW/z5Zyo48hHcniy81ZZAXrOYBdbVarxxhP+cCdFswXqeBSPENL5w+ggE2xtNu1LAIvTV
EKe4sJz4yJdueHwOWIeC0DPvbNjbGbfcWm08v7Df/6tv3aCQspEtxK7Z3MwJ43669Oucw7YD8yHK
9Qh57ZZt7zZvN7ZN2x7SvToD68rwf288JMD4m/01PGOMFx8/0o6hUrmIBpQF0+qR6RJluLpCOuP5
l7bFA6ajs2JqJCsWGE/i/U/bbnvoCaLvHTL/A2M18gkTj733piuTqbT+4D/3IsPbxmHjyePfuTnk
88ESOVOTYGz1zxWL19+3PJXLGdO2Vq0eKAdMgLK81dbT2p4hHmrylhvKMn9yDJRFM1MWilG2yOYe
E57SFOKqmaZA5t5LX/00vjteE02p0dyK3Rp0jbHIS2/84Zk//FGhYA/Mn41CCWP8bxfMW3z6qfFk
WiG0/8OCbXbJ9N3fWHLqlEmaDVeDgWkh33vsN2279kUDAath0WcrBtpeD8bpnPbKtrj5wlJDWZpG
BkBZTGfwS5py3AgMK1XN2qW/IGL11i7Y5+GeE9q/V4dHVgxgUtvvX/bQk1v2fKZvc7IYHxg2/YkV
d9wwoWFkrlDoczYVSuPJ1MLTT73rK5eabE/qg3GuUPL02+898OLr3khEg8R2hQh9k+qLLXHTjUbG
zerKMsNCWUqaMn0EaEr5jCrstVFIR1du7a5kwFur/egOMkt2sjel79iLVsC2KzSZzd76wKOw2drK
thOMuRCNsegv/vaaYlGvoqEv28kXCqPrY/ff+jdQAcTKweR6Kn1XR+ftDz8RDfg5t95ic9jFOCLF
xDjMs2zYmywpS/lh1qssdaPDurIMto4aNKUAcUpJU8q/uYamvLmjpz2R9xJYSeDg6dhOlA2n5QAY
qw8F393ccvdTz+pRiYXwG87Hoi/Nuetrl/UkU/ruVlEsqstvv2FSUwNsTzL1DA1XQ2Xsxvt/lcjk
vIpiw9UwRSAPwcms9sqncfO1YYeVZVIMYpbBBnGvpozEXhuawsWqrV0Ooi3nDPfggEfFY5Hwz377
0tsbm8GxsBKX0laoa7565szj0rl8TzL97csXLILY1TpNbiRM733u5d9/sDEWCtrZmWeJnonCLzZ3
iaKNmIX0xiylhWWfQ2VGnDLCfFtbr6bk1+5MBL20dlWSaiMrlo6/gS4ksPVXIK9Cr79veWcyZWiH
ySMxFoxRTFbccQNG6NRpX/jnqy63kybXXQ26ZlPLPz35bF0sommstHrHZnN7WzvALIOyeG0rS5HN
n1J3OBvWz8KX4pRx4Smj9TjFUlNau0FTqB5n1eYz/JZDd9Z4wOfd1XHw71esxBhbeqawYEzwGeOP
efCb191/6zXhgN9y3tWQj+505lu/fFwvymK1ucAJurKoELN4qcmq415lCZ49MZotaEcWp2Aau+z4
kRgcTKs4haNVWw9Z+VfVMswZ0r7ASdPYiEj0qVfXPPLq2/p8rIWfaJQUu/Gi886YMc3YLWjeE4Zp
+fsVKzfv2B32+xnTH+Jgtr0s5cNFY47jxa2dwjTb3RuzoK+e0Dggh44RKmpiRMh72fGjkGnhl15N
ya5tSwa9CmhKbeJY2Kfjuknqvx/Sypn7nKXWOAtHgnf9+umtez5TKLW2HxDfA5ZOmSEoK99a9/jr
a+rqIirT+t+1zffLpKNKyrIv2dqehmyYecxS0C6dMfILowJZlemr0kESCEaZgjZ/av3ksWE7ua83
Wrvbk6ApevnAWn1qYzlsdvjA2QqhUJrIZJfeuzydy1tGtoaUWI4MI3bdsnvf7Q8+FvT7OBvsVbNJ
mXdU30ULyvKyDWVhTIQi3gum1BdgnqVkveDxcgFZEKtilRCNcbRqS6exeLJ2ZsPY4XcUwRiPhcPv
b9n2LyufsxPZWmLErozzW+5/JJHN+RRPtbFrGQRChJLVW7rM51H7PPElM0cZFUmMihVFJpqivgum
1GPTNR+GprSDpiQCXqWC+SBHDM/cSj8GDn5VU+vqoj//35dWvfehncjWytUAd+Qfn/jtus3NsXBQ
Y9pg75pNzN5TxnnYS9/d1f3Rrh7iM1uhA35oQTtjUmzSyEBOA2WB/SkF7ZxJsaaRQQ4zL2XbA7kv
n/LMJwc7EjmfEafU0nTURlbsM9jdCS48inLHLx8/2JO0jGxNMNLkb29s/tkzq6PhMMSug3amTawe
BMWoUGCrtnQiBfYRlgPqDjIRifounArKAjUFDE2ZOQpZ1ZclUDcOLkHc3S5a5taOLlkx4EIEfL49
B7tu/vmvoCSXVdp0UIwNsZ3J1PX//pBXUSxdk+rhCCle+nJLvJiFAh4WPyjQkhkNRC+UUNKUqfXI
fAsCR8RDW9vT7+9NBr0uryUelBolwex5pOW9bE3T6sOh1e9seOj/3qAUUuZOH56xXOM7Dz+160BH
wOvljJW9nE3/uUwS7PCqY8aDCtl8IPXJ3iQ2fXj9lMWvatympuj7U+jLzfFUtujRp2Rr/TkaLYcB
4zwSDn334Sc37dzj1PnQGFMo/fXv3vqv371VH41aZk1sYzX1g1GxyFZvtacsMd+FU0fkigwjtHhm
g01NebH5EGiK7RZXw9E7OITuS2qM3XTfimyhYG89jq5KelZj6+5931uxMhwJQ77LLayeiVH95+Xm
LpvKcvnMBs7F6Kjvgmn2NOVAesOeZNDt/SnlqI2s2MfENiLBGAsHAhu2bLtzxUqbka0Ru6Zz+aX/
9nAik1EIhVIw5hbYJjbMONdn8O0ry5mT6xrD3i+OizSNsohTSprS0pXKFD0QYtZcU472fSv6In1W
Xxf95fO/e2HdB3bExSi1/i9PPfv+5pZYOMTsL9dwiZKybDlkJ2YJxXznT62/cNoIBDVlzVpgxCkv
bjkEK91daqoltQllbTbfKjg0vsCZCAYDt/38162fdUB6sLy3a0ygvPDuBz//7Ut1dTFVLRO7Hnld
m9hosANl0UtDLTtj3MXTR9qKU/o0ZdAkr422Of1OjZJgbo4OLrjPo7Qf6vynJ35Dyq8mhEkWKJKk
3bniKQqvl53eMtLXlhjfsfOD/ZRlT8I8ZoEdV0V29hfqJo8KIH2epRyHNSWra4q9llT/tdpYDvvY
uwWNsUgk/NJ7H37waVu5OVtjXfGjr7y1Y1970Ofn/eddza9iE3tNhTq4UHSFrd7SiVwKK6DCWJG9
uFmPU2w3w36D/5ySYIMgYHVPtqBe+68PdqczxvhgnBsfjcG/HkXZ0LLjHx5+MgQrQ92LUJwD2TCI
WTq1vGadDbNCz30pO9vTG/bAui/LlZQuUgNZsZkBM7D9IuiRi2/HZ+1n33H3+q3bFUopgdN9jJN+
KCGPv/r2gu//WD8MCuvFKu2/Yjax+4Oc85CHbN6fend7HJvOs9gBNMVDnvm4Y4g1BSHh9gGAfR1o
h/69bQPGeNDn27b3wMXf+/GFp8xefNYXj20YiRD6ZMfu59/Z8M6mFo9CvYq+/sUmRgNs4qS1+jZ5
9vRHB849odHmz5cDSs/m1Gc+bvdA6Vm7e4JcobZHh7oO4zykn9X47Jr3nl3zHtF3w3JNw5RGgwH9
eFX7T7uGMCF8XuX32+OpRD7iUwSvsD4CbL7yK5+0xpvbM0MwRz8AxZkKWGIkZ+y+j/0yObbhDNb1
10WgXo8xEowlYZbL1gfBUWv7z61YIQQKKLjtUHZdW89FJzXxrGqzMscA4P4UsnrzoUJRC3qINrRD
/+hNn5sAQ4Fx8Eh1DOfU6nkNNfqpTfyFTR1OKoENRC9nrr689ZDiMSuYXCP+LAfHnwWGsrze0pVK
FMwLpZcDCit46Sd7kpsPpIPgSw31fddGVmzqvhNDXRNKMxQ2f9uZCIKyULyzM7tuR/dFJ4+uQFlK
mrKpo1jQQh5Si4NqzZGWo5boxyFWrCyHNQV2R9odwi6iuHtRB86ogQs1bSun5I/aw7g1R38Cp654
lNd0ZXEas5TilO3xTfvTAY9V2bjaUIMkmIPsgd20kpOMVgVftonjXxZCBJSSsiDTw52OxNCUVZsP
qkWNWpURq1H/1GZuxaYJrNVNOewrmzj9Wf37sJyP8ec3Oo5ZSpqy5SDEKUY9nCH/SJ+jtjAhvBCz
dKadxCwQp/joJ7sTm3VNGfo4xaBGsmKfIX8dBrmiTSppaklZDmXfaY0jv90SPCVN2dihwpH0lVzX
FTtTG1mxjzt3UV1X2KTiq+hn+Dz63j5kL4leOnapO/8/Hx7w+dwvPWv/RqSs1BzYhuOna1rjHZ1Z
olDL8BA8DD9dtyPe1pn12/h+7ahREsyeR9p/leyw4PR0GKff14HyXQQf7Mm/0dJ19bkTmMoUG4U1
nv+4Q/SVDhsmhtNyWG0KGyKGphlwivgn7ZaHOxmlZ9OJwustnV4fMTkmbAgYzsGhwXnaQ3CPZdAv
Lbjt6dwqmsq58Pvo2u3x/R1pc2UBTfHSNZ927TyUDQyrpkCepTZT9rYYEQ3DAaiOko5uAvWl/F4l
GgpCHQTrX3Y2t9IfgXRlSRVa2jNjm6A8S7kZfBiBFH+4JyE0hhFspLduV82oheUwNhaZYWxrnv2F
CdhDLb9cIzBGmqY11EUnjxtjWVLM/n67csAdM762tQuZnjIP+1MK7J0d8aHcn1KOmoSyHmprgVlp
53vFIaIbf4ihaJQNq4GgTnI1V4T9LAp9/k/tLKfqpZgHeSKMCeJTWven1rV2l9YSu3GPFf9IDZJg
BO9uP2huqI1aXns6OsF4ungQqpNuEKh0HvHBeI+5rcMYF1T1QGccDlF3con+7YFVxz6ycW/iB881
06iPwdK1wwNE6AfwUChGLG5ZuTGvalABz/bqa0c3bv/LLlsOxrjX53vlvQ8LqooxMZEMjPFzb793
eEWFgzbbvzvTb3LhoTTR3fO79R+Z1Lc0zqZs3rXv4207AlBSrF8ZQoctYVyE/cp9r7c9sKpFCXpo
wKNv+xZcT44pEW9a47c8+qe3mzvDPmXw2mUOr1jl9132OSBb7PXu/Kz9kRffIAQPWvvAqI/wQUvr
a+s/CoVC0AvDBOfcGwiseOHVnnRm0JM94IRJfWLj3qdf4MysUr0t9Hk4v5fcsXLTNQ+9v761SxOI
BDwkoCQL7KWP9l/4s3d/tWZ3XcgzlJtTTMDheV+3dWO2wQhKEHPG3n7oJ3NnTIWK933VIMEoQ8nA
7lTmzJvv3L7vQHC4NyAplPZ0J666ZN7Ke75r7Nvuc0GM8qYY4//835e/9ZMHY/V1bm3LpgQnsqqH
kNnjo00xPxKi9WDm0wNpqpCIjw79iq+yTnT4fJcHh7EcXGPM7/Hc++0bl146f8C112/eduOPf7F9
7/6gHzYZ2B51tQLOaslkLz3ziyu+v2zMqPr+lymq2t3L/+s//ntVwO+zjsGcAKduC5EtMuNUQK9C
Al7IrA/Liq8hHRwwPgguqpqqsbNPnLHkvNNOmjoJCbTnYOfqNetf2/BxJp8PBwJHw8gwoIQkUunx
oxsuPv2US888NRoKaYy99eGm/3tnw8btO8OhIJQms4rPKwDskh4q6UdiDJu8lh8c532tgruyg1FB
NpnJIsawAsGt0ItWh0JBO0fvDDGU0kKxmM/lYVzrJUKFxhSfNxTw6UdyHnVPbgiwlZCoDCNejcFr
p59TpFdjhbdE329S2W/WDsaYR1H8sUjfKWR6lUvYHVO7ix7l1HBwGBw92mGJbiwOW4i/3kHRS9VH
FUn+cnE5zyH5S8LtEgySvyAU2zviJX91SMshKYv0OSRlkbIiMRkcf42pP4ktpKxIzCyHNB2SwZGW
QyKjFYlz3N63IvkLQsqKRIayEufIJJhEWg6Jc6TPITGxHDJ/LimDnLKXlEXKisTMIZVzK5LBkZZD
Ut5ySLshMXFI5fCQSFmROESGshITWZFJMEkZpOWQlEWGshIpKxLnSFmRSFmROEcuMJZIyyFxjoxW
JCbRipxbkZRBWg6JmeWQvSMZHLlvRSIth8Q50ueQmFgOOWUvKetzSIdUIkNZiVP+H1mBMr8BbI1B
AAAAAElFTkSuQmCC
FIM_MVOS_ARQUIVO
if [ -n "$TESTE" ]; then
  export LIQUID_TESTE=1 LIQUID_DADOS="$T/dados" LIQUID_ARQUIVOS="$T/arquivos" LIQUID_PORTA=$PORTA
  mkdir -p "$LIQUID_DADOS"; chmod 700 "$T" "$LIQUID_DADOS"
  python3 "$PASTA/server.py" & P=$!
  trap 'kill $P 2>/dev/null; echo; echo "Teste desligado. Pra apagar tudo dele: rm -rf ~/mvos-teste"' EXIT
  trap 'exit 0' INT TERM
  sleep 3
  kill -0 $P 2>/dev/null || { echo "O teste nao ligou."; exit 1; }
  echo; echo "Teste do MV OS ligado. O seu painel normal continua funcionando na porta 8090."
  for ip in $(tailscale ip -4 2>/dev/null | head -n1) $(hostname -I); do case $ip in 100.*|192.168.*|10.*) echo "  Abre: http://$ip:$PORTA";; esac; done
  echo "  Senha do teste: $(cat "$LIQUID_DADOS/senha-de-teste.txt")"
  echo "Pra desligar, aperta Ctrl + C."
  wait $P
  exit 0
fi
chown -R root:root "$PASTA"; chmod 755 "$PASTA"; chmod 644 "$PASTA"/*; chmod 755 "$PASTA/ajudante.py"

# O painel so consegue pedir coisas de root por este ajudante, que confere cada pedido
TMP=$(mktemp)
cat > "$TMP" <<'FIM'
liquidos ALL=(root) NOPASSWD: /opt/liquidos/ajudante.py
FIM
visudo -cf "$TMP" >/dev/null
install -m 440 -o root -g root "$TMP" /etc/sudoers.d/liquidos
rm -f "$TMP"

# PS Move: deixa o painel falar com o controle e nao suspende a porta USB dele
cat > /etc/udev/rules.d/99-mvos-psmove.rules <<'FIM'
KERNEL=="hidraw*", KERNELS=="000[35]:054C:03D5.*", GROUP="liquidos", MODE="0660"
KERNEL=="hidraw*", KERNELS=="000[35]:054C:0C5E.*", GROUP="liquidos", MODE="0660"
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="054c", ATTR{idProduct}=="03d5|0c5e", TEST=="power/control", ATTR{power/control}="on"
FIM
if command -v udevadm >/dev/null; then
  modprobe hid_sony 2>/dev/null || true
  udevadm control --reload-rules 2>/dev/null || true
  udevadm trigger --subsystem-match=hidraw --subsystem-match=usb --action=add 2>/dev/null || true
fi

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
prog 78 "Reiniciando o painel"
systemctl restart liquidos
prog 88 "Conferindo se está tudo funcionando"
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
# guarda a versao anterior, pra dar pra voltar pelo painel
v() { sed -n 's/^VERSAO = "\(.*\)"/\1/p' "$1/server.py" 2>/dev/null; }
if [ -d "$PASTA.antigo" ] && [ "$(v "$PASTA.antigo")" != "$(v "$PASTA")" ]; then rm -rf "$PASTA.anterior"; mv "$PASTA.antigo" "$PASTA.anterior"; else rm -rf "$PASTA.antigo"; fi
FIM_OK=sim
prog 100 "Pronto"
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  echo "O firewall esta ligado. Libera o painel com: sudo ufw allow $PORTA/tcp && sudo ufw allow 20000:65535/tcp"
fi
echo
echo "MV OS instalado! Abre no navegador:"
TS=$(tailscale ip -4 2>/dev/null | head -n1 || true)
[ -z "$TS" ] || echo "  De qualquer lugar (Tailscale):  http://$TS:$PORTA"
for ip in $(hostname -I); do case $ip in 192.168.*|10.*) echo "  Em casa:                        http://$ip:$PORTA";; esac; done
# FIM DO MV OS
