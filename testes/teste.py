#!/usr/bin/env python3
"""Testa o MV OS inteiro numa copia separada. Uso: python3 testes/teste.py [pasta-das-imagens]
Precisa de: pip install playwright pillow && playwright install chromium"""
import io, json, os, struct, subprocess, sys, tempfile, time, urllib.error, urllib.request, wave
from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp()
CASA = tempfile.mkdtemp()
subprocess.run(["bash", RAIZ + "/fontes/montar.sh"], check=True)
proc = subprocess.Popen(["bash", RAIZ + "/instalar-mv-os.sh", "--testar"], env={**os.environ, "HOME": CASA}, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True)
U, D = "http://127.0.0.1:8091", CASA + "/mvos-teste/"
web = urllib.request.build_opener(urllib.request.ProxyHandler({}))
for _ in range(60):
    try:
        web.open(U).read(); break
    except OSError:
        time.sleep(.25)
senha = open(D + "dados/senha-de-teste.txt").read()
sessao = ""


def api(rota, d=None, metodo=None, corpo=None, espera=200):
    r = urllib.request.Request(U + "/api/" + rota, data=corpo if corpo is not None else json.dumps(d).encode() if d is not None else None, method=metodo, headers={"X-Liquid": sessao})
    try:
        x = web.open(r); st, c = x.status, x.read()
    except urllib.error.HTTPError as e:
        st, c = e.code, e.read()
    assert st == espera, (rota, st, c[:300])
    return json.loads(c)


def png(cor, t=(300, 400), fundo=(0, 0, 0, 0)):
    im = Image.new("RGBA", t, fundo); ImageDraw.Draw(im).ellipse((60, 90, t[0] - 40, t[1] - 50), fill=cor)
    b = io.BytesIO(); im.save(b, "PNG"); return b.getvalue()


try:
    api("notas", espera=401); api("diagnostico", espera=401)
    sessao = api("entrar", {"senha": senha})["sessao"]
    # notas
    n = api("notas", {"acao": "salvar", "titulo": "Feira", "lista": True, "itens": [{"t": "arroz"}, {"t": "café", "f": True}], "cor": "#2f7d52", "fixa": True})["notas"][0]
    api("notas", {"acao": "marcar", "id": n["id"], "i": 0, "t": "arroz", "f": True})
    api("notas", {"acao": "salvar", "id": n["id"], "v": 1, "titulo": "velha"}, espera=409)
    api("notas", {"acao": "salvar", "titulo": " "}, espera=400)
    api("notas", {"acao": "salvar", "titulo": "Regar as plantas", "lembrete": int(time.time()) - 5})
    api("notas", {"acao": "salvar", "titulo": "<img src=x onerror=alert(1)>", "texto": "Ideias pro MV OS\n- tema novo", "cor": "#6f4a9c"})
    e = api("estado")
    assert e["notas"]["total"] == 3 and len(e["notas"]["lembretes"]) == 1 and "notas" in e["visual"]["blocos"]
    # rotinas
    for ruim in ({"hora": "25:00"}, {"dias": []}, {"oque": "energia"}, {"oque": "servico", "alvo": "minecraft"}):
        api("rotinas", {"acao": "criar", "oque": "lixeira", "hora": "05:00", "dias": [0], **ruim}, espera=400)
    r = api("rotinas", {"acao": "criar", "oque": "lixeira", "hora": "05:00", "dias": [0, 1, 2, 3, 4, 5, 6], "fuso": "America/Sao_Paulo"})["rotinas"][0]
    for nome, dias in (("velho", 40), ("novo", 2)):
        p = f"{D}arquivos/lixeira/{(nome.encode().hex() * 2)[:16].ljust(16, '0')}"; os.mkdir(p)
        json.dump({"nome": nome, "de": ".", "quando": time.time() - dias * 86400}, open(p + "/info.json", "w")); open(p + "/item", "w").close()
    x = api("rotinas", {"acao": "agora", "id": r["id"]})["rotinas"][0]
    assert x["ok"] and x["texto"] == "1 item apagado." and [i["nome"] for i in api("lixeira")] == ["novo"], x
    # desenhos
    api("peca?n=../x&r=1", metodo="PUT", corpo=png("red"), espera=400); api("peca?n=arvore&r=1", metodo="PUT", corpo=b"<svg>", espera=400)
    # relatorio nao vaza segredo
    t = api("diagnostico")["texto"]; cfg = json.load(open(D + "dados/config.json"))
    assert "MV OS" in t and not any(s in t for s in (cfg["hash"], cfg["chave"], senha, sessao))
    api("atualizar", {"acao": "voltar"}, espera=400)
    # membro so mexe no que e dele
    api("contas", {"acao": "criar", "nome": "Tia", "senha": "senha-da-tia", "cota": 1}); dono = sessao
    sessao = api("entrar", {"usuario": "tia", "senha": "senha-da-tia"})["sessao"]
    assert api("notas")["notas"] == [] and api("estado")["notas"]["total"] == 0
    for rota in ("rotinas", "diagnostico"): api(rota, espera=403)
    api("peca", {"acao": "tirar-todas"}, espera=403); api("peca?n=arvore&r=1", metodo="PUT", corpo=png("red"), espera=403); sessao = dono
    print("servidor: ok")

    for nome in ("01 - Banda Teste - Primeira.wav", "Segunda música.wav"):
        with wave.open(f"{D}arquivos/arquivos/Músicas/{nome}", "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000); w.writeframes(struct.pack("<h", 0) * 8000 * 3)
    with sync_playwright() as pw:
        exe = next((p for p in ("/opt/pw-browsers/chromium",) if os.path.isfile(p)), None)
        nav = pw.chromium.launch(executable_path=exe, args=["--no-proxy-server", "--autoplay-policy=no-user-gesture-required"])
        for nome, op in (("pc", {"viewport": {"width": 1366, "height": 768}}), ("cel", {"viewport": {"width": 390, "height": 844}, "has_touch": True, "is_mobile": True, "device_scale_factor": 2})):
            c = nav.new_context(**op, accept_downloads=True); g = c.new_page(); erros = []
            g.on("pageerror", lambda e: erros.append(str(e))); g.on("console", lambda m: erros.append(m.text) if m.type == "error" and "ERR_ABORTED" not in m.text else None)
            foto = lambda x: g.screenshot(path=f"{FOTOS}/{nome}-{x}.png")

            def ate(expr):  # o painel proibe eval, entao pergunta de tempo em tempo
                for _ in range(60):
                    if g.evaluate(expr): return
                    g.wait_for_timeout(200)
                raise AssertionError((nome, expr))

            def cabe(onde):
                sobra = g.evaluate("document.documentElement.scrollWidth-innerWidth"); assert sobra <= 1, (nome, onde, sobra)
            g.goto(U); g.fill("#senha", senha); g.click("#bEntrar"); g.wait_for_selector("#blocoNotas .nota")
            assert g.locator(".lembrete").count() == (1 if nome == "pc" else 0); foto("inicio"); cabe("inicio")
            if nome == "pc":
                g.click(".lembrete >> text=Feito"); g.wait_for_selector(".lembrete", state="detached")
                g.keyboard.press("Control+k"); g.wait_for_selector(".achados button"); g.fill(".rapida input", "segunda"); g.wait_for_selector(".achados >> text=Segunda música"); foto("busca")
                g.keyboard.press("Enter"); g.wait_for_selector("#tocador:not([hidden])"); ate("som&&som.currentTime>.3")
                g.click(".fechasom")
            else:
                g.click("#mais"); g.click(".folha >> text=Buscar"); g.wait_for_selector(".achados button"); foto("busca"); g.click("text=Fechar")
            # notas
            g.evaluate("location.hash='notas'")
            g.wait_for_selector("#gradeNotas .nota"); foto("notas"); cabe("notas")
            g.click("text=Nova nota"); g.fill("[aria-label=Título]", "Compras " + nome); g.click("dialog >> text=Lista"); g.fill(".itens.edita input:not([type=checkbox])", "leite"); g.keyboard.press("Enter"); g.keyboard.type("pão"); foto("editar-nota"); g.click("dialog >> text=Salvar")
            g.wait_for_selector(f".nota:has-text('Compras {nome}')"); g.locator(f".nota:has-text('Compras {nome}') input").first.click(); g.wait_for_selector(".itens .feito >> text=leite")
            # musica continua entre telas
            g.evaluate("location.hash='musicas'"); g.wait_for_selector(".faixa"); g.click(".faixa >> nth=0"); g.wait_for_selector("#tocador:not([hidden])"); ate("som&&som.currentTime>.3"); foto("musicas"); cabe("musicas")
            g.evaluate("location.hash='arquivos'"); g.wait_for_selector(".arq[data-p]"); ate("som.currentSrc.includes('Segunda')"); foto("arquivos-com-som"); g.click(".fechasom")
            # desenhos: testar, descartar, salvar
            g.evaluate("aba='desenhos';location.hash='ajustes'"); g.wait_for_selector(".cartaPeca"); g.click(".temas >> text=Natal"); g.wait_for_selector(".cartaPeca:has-text('Árvore de Natal')"); g.wait_for_timeout(300); foto("desenhos"); cabe("desenhos")
            alvo = ".cartaPeca:has-text('Árvore de Natal')"
            with g.expect_download() as b: g.click(alvo + " >> [title='Baixar modelo']")
            m = Image.open(b.value.path()); assert max(m.size) >= 1000 and m.getpixel((2, 2))[3] == 0 and m.getbbox(), m.size; m.save(f"{FOTOS}/{nome}-modelo.png")
            envia = lambda dados: g.set_input_files(alvo + " input[type=file]", {"name": "x.png", "mimeType": "image/png", "buffer": dados})
            tem = lambda: g.locator("#cena image").count()
            envia(png((255, 80, 160, 255))); g.wait_for_selector("#prova:not([hidden])"); assert tem() > 0; g.wait_for_timeout(300); foto("testando"); cabe("testando")
            antes = len(api("estado")["pecas"]); g.wait_for_timeout(3500); assert tem() > 0, "o teste sumiu sozinho"
            g.click("#prova >> text=Descartar"); g.wait_for_selector("#prova", state="hidden"); assert len(api("estado")["pecas"]) == antes and tem() == 0
            envia(png((255, 80, 160, 255), fundo=(255, 255, 255, 255))); g.wait_for_selector("#prova >> text=fundo transparente"); g.click("#prova >> text=Descartar")
            envia(png((255, 80, 160, 255))); g.wait_for_selector("#prova:not([hidden])"); g.click("#prova >> text=Ver na tela inicial"); g.wait_for_selector("#casa"); g.wait_for_timeout(500); foto("testando-inicio"); assert g.evaluate("(m=>innerWidth>780||m.height<120&&m.top>600)(document.getElementById('menu').getBoundingClientRect())"), "menu cobrindo a tela"; g.click("#prova >> text=Ficou bom, salvar"); g.wait_for_selector("#prova", state="hidden")
            assert "arvore" in api("estado")["pecas"]; g.reload(); g.wait_for_selector("#senha"); g.fill("#senha", senha); g.click("#bEntrar"); g.wait_for_selector("#casa"); assert g.evaluate("EN.P.arvore[2]").startswith("<image")
            assert g.evaluate("(async()=>{const i=new Image();i.src=new DOMParser().parseFromString('<svg xmlns=\"http://www.w3.org/2000/svg\">'+EN.P.arvore[2]+'</svg>','text/xml').querySelector('image').getAttribute('href');await i.decode();return i.naturalWidth})()") > 50
            g.evaluate("aba='desenhos';location.hash='ajustes'"); g.click(alvo + " >> [title='Voltar ao original']"); ate("!EN.P.arvore[2].startsWith('<image')")
            # todos os temas abrem na tela de desenhos
            for t in g.evaluate("Object.keys(EPOCAS)"):
                g.evaluate("t=>{temaDesenho=t;return verAjustes()}", t); assert g.locator(".cartaPeca svg.peca").count() >= 7, t
                assert g.evaluate("pecasDoTema(temaDesenho).every(n=>NOME_PECA[n])"), t
            # rotinas, sistema e relatorio
            g.click("[role=tab] >> text=Rotinas"); g.wait_for_selector(".rotina"); g.click("text=Nova rotina"); g.wait_for_selector("dialog select"); foto("nova-rotina"); g.select_option("dialog select", "imagens|"); g.click("text=Criar rotina"); g.wait_for_selector(".rotina:has-text('Docker')"); foto("rotinas"); cabe("rotinas")
            g.click("[role=tab] >> text=Sistema"); g.click("text=Fazer relatório"); g.wait_for_selector(".checagem"); foto("relatorio"); g.click("dialog >> text=Fechar"); foto("sistema"); cabe("sistema")
            reais = [e for e in erros if "409" not in e and "400" not in e]; assert not reais, reais
            print(nome + ": ok"); c.close()
        nav.close()
    print("TUDO CERTO. Imagens em", FOTOS)
finally:
    os.killpg(proc.pid, 15); proc.wait()
