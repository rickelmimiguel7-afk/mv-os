#!/usr/bin/env bash
# Junta os arquivos desta pasta no instalador unico que o MV OS baixa ao se atualizar.
# Pra lancar versao nova: muda VERSAO no server.py e o novidades.txt, e roda este arquivo.
set -euo pipefail
cd "$(dirname "$0")"
{
cat <<'TOPO'
#!/usr/bin/env bash
# MV OS @V@ - painel para Ubuntu Server
@NOVIDADES@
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
TOPO
for f in novidades.txt server.py janela.py psmove.py terminal.py xterm.js xterm-fit.js xterm.css terminal.js psmove.js ajudante.py catalogo.json index.html estilo.css enfeites.js extras.js app.js icone.b64; do
  echo "cat > \"\$PASTA/$f\" <<'FIM_MVOS_ARQUIVO'"; cat $f; echo FIM_MVOS_ARQUIVO
done
cat <<'BASE'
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
BASE
echo "# FIM DO MV OS"
} | sed "s/@V@/$(sed -n 's/^VERSAO = "\(.*\)"/\1/p' server.py)/" | sed -e "/^@NOVIDADES@$/{r /dev/stdin" -e "d;}" /dev/fd/3 3<&0 < <(sed "s/^/# Novidade: /" novidades.txt) > ../instalar-mv-os.sh
