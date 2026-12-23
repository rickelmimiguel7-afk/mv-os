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
