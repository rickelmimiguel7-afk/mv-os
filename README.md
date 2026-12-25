# MV OS

Painel web para Ubuntu Server: arquivos, fotos, contas pra família, loja de apps via Docker, monitor, backup em HD externo, pasta de rede e visual personalizável.

## Instalar

```
wget https://raw.githubusercontent.com/rickelmimiguel7-afk/mv-os/main/instalar-mv-os.sh
sudo bash instalar-mv-os.sh --repo rickelmimiguel7-afk/mv-os
```

Depois abre `http://IP-DO-SERVIDOR:8090`. As próximas versões aparecem em **Ajustes > Sistema**.

| O que fazer | Comando |
|---|---|
| Trocar a senha | `sudo bash instalar-mv-os.sh --senha` |
| Experimentar uma versão sem mexer no seu painel | `bash instalar-mv-os.sh --testar` |
| Remover | `sudo bash instalar-mv-os.sh --remover` |

## Lançar uma versão nova

1. Edita os arquivos em `fontes/`.
2. Aumenta `VERSAO` em `fontes/server.py` e escreve as novidades em `fontes/novidades.txt`, uma por linha.
3. Roda `bash fontes/montar.sh` e envia tudo, incluindo o `instalar-mv-os.sh` gerado.

O painel só se atualiza quando o número da versão aumenta.

O passo a passo pra mexer no código está no [GUIA.md](GUIA.md).
