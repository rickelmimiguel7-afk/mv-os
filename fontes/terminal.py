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
