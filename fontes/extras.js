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
