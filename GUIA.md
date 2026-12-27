# Guia do MV OS

Pra quem for mexer no código, pessoa ou Claude, sem precisar redescobrir tudo.

## Regras do dono

- **Nada vai pro `main` sem o dono testar e dizer que gostou.** O `main` é o que o painel dele instala sozinho, em cerca de um minuto.
- Trabalha num ramo, manda testar com `--testar` e só junta no `main` depois do ok.
- Desenho que ele manda é material de teste, não atualização. Tema precisa ser detalhado e diferente dos outros.
- Textos em português do Brasil, curtos e informais ("pra", "dá pra").

## Onde fica cada coisa

| Arquivo em `fontes/` | O que faz |
|---|---|
| `server.py` | Servidor do painel, só com a biblioteca padrão do Python. Tem as rotas `/api/...` e o número em `VERSAO` |
| `ajudante.py` | Única parte que roda como root. Só aceita uma lista fixa de ações |
| `janela.py` | Ponte que abre Crafty, Nextcloud e apps dentro do painel |
| `terminal.py` e `terminal.js` | Terminal do painel. `xterm*` é biblioteca de fora (MIT), não edita |
| `app.js` | Telas principais, menu, entrada e motor dos temas |
| `extras.js` | Busca rápida, notas, músicas, desenhos, rotinas, relatório e voltar versão |
| `enfeites.js` | Desenhos dos temas. `P` são as peças, `T` diz quais peças cada tema usa |
| `estilo.css` | Visual. O que é da 2.0 está no fim |
| `catalogo.json` | Apps da loja |
| `novidades.txt` | O que mudou, uma novidade por linha, até 10 |
| `montar.sh` | Junta tudo no `instalar-mv-os.sh`. **Nunca edita esse arquivo gerado na mão** |

No servidor, o programa fica em `/opt/liquidos`, a versão anterior em `/opt/liquidos.anterior`, as configurações em `/var/lib/liquidos` e os arquivos em `/srv/liquidos`. O painel usa a porta 8090.

## Cuidados

- O painel proíbe `eval`, scripts de fora e imagens de outros sites.
- Texto entra na tela por `el(...)`, nunca por `innerHTML`.
- Rota nova é só do dono. Pra liberar pra família, coloca em `LIVRES`.
- `extras.js` carrega antes do `app.js`, então ele não pode chamar nada do `app.js` fora de funções.
- Configuração nova precisa funcionar com um `config.json` antigo e não atrapalhar quem voltar de versão.

## Testar

Teste automático, com imagens das telas:

```
pip install playwright pillow && playwright install chromium
python3 testes/teste.py imagens
```

Experimentar no servidor, sem mexer no painel de verdade (porta 8091, sem sudo):

```
wget -O teste.sh https://raw.githubusercontent.com/rickelmimiguel7-afk/mv-os/NOME-DO-RAMO/instalar-mv-os.sh
bash teste.sh --testar
```

Apps, backup, atualização e reinício não funcionam nesse modo, de propósito.

## Lançar uma versão

1. Aumenta `VERSAO` em `fontes/server.py`. Sem isso, o painel não atualiza.
2. Reescreve `fontes/novidades.txt`.
3. Roda `bash fontes/montar.sh` e o teste automático.
4. Envia o ramo, abre um pull request e espera o ok do dono.
5. **Merge pull request** no GitHub publica a versão.

## Mudar pelo site do GitHub, sem Claude conectado

Edita os arquivos em `fontes/` **e** troca o `instalar-mv-os.sh` pelo que o `montar.sh` gerou. Se só o `fontes/` mudar, o painel não recebe nada.

## Se der problema

- **Ajustes > Sistema > Fazer relatório** monta um texto pra colar numa conversa.
- **Ajustes > Sistema > Voltar pra...** volta pra versão anterior e desliga o "Atualizar sozinho".
- Se o painel nem abrir, no terminal: `sudo /opt/liquidos/ajudante.py voltar-versao`
