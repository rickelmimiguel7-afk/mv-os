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
