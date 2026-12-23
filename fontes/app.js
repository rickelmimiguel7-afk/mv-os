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
 recarregar:'<path d="M19.500 12a7.500 7.500 0 1 1-2.300-5.400M19.500 4v4h-4"/>',cheia:'<path d="M4.500 9V4.500H9M15 4.500h4.500V9M19.500 15v4.500H15M9 19.500H4.500V15"/>',fora:'<path d="M13.500 4.500h6v6M19.500 4.500 11 13M17 14v4.500a1 1 0 0 1-1 1H5.500a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1H10"/>',volta:'<path d="M19 12H5.500M11 6l-6 6 6 6"/>',fechar:'<path d="m6.500 6.500 11 11M17.500 6.500l-11 11"/>',
 pontos:'<path d="M12 5.500h.01M12 12h.01M12 18.500h.01" stroke-width="2.800"/>',menu:'<path d="M4.500 7h15M4.500 12h15M4.500 17h15"/>',baixar:'<path d="M12 4.500v11M7.500 11.500 12 16l4.500-4.500M5 19.500h14"/>',elo:'<path d="M10 14a4 4 0 0 0 5.700 0l3-3A4 4 0 0 0 13 5.300l-1 1M14 10a4 4 0 0 0-5.700 0l-3 3a4 4 0 0 0 5.700 5.700l1-1"/>',caixote:'<path d="M4 8h16v11.500H4ZM3 4.500h18V8H3ZM10 12h4"/>',certo:'<path d="m5 12.500 4.500 4.500L19 7.500"/>',
 seta:'<path d="m9 6 6 6-6 6"/>',escudo:'<path d="M12 3.500 19 6v5.500c0 4.500-3 7.500-7 9-4-1.500-7-4.500-7-9V6ZM9 12l2.200 2.200L15.500 10"/>',cpu:'<rect x="7" y="7" width="10" height="10" rx="2"/><path d="M10 3.500V7M14 3.500V7M10 17v3.500M14 17v3.500M3.500 10H7M3.500 14H7M17 10h3.500M17 14h3.500"/>',ram:'<rect x="3.500" y="7.500" width="17" height="9" rx="1.500"/><path d="M7.500 10.500v3M12 10.500v3M16.500 10.500v3M6 16.500V19M12 16.500V19M18 16.500V19"/>',rede:'<path d="M8 19V6M4.500 9.500 8 6l3.500 3.500M16 5v13M12.500 14.500 16 18l3.500-3.500"/>',relogio:'<circle cx="12" cy="12" r="8.500"/><path d="M12 7.500V12l3 2"/>',pessoa:'<circle cx="12" cy="8.500" r="3.500"/><path d="M5 19.500c.500-3.500 3.500-5 7-5s6.500 1.500 7 5"/>',energia:'<path d="M12 4v8M7.500 6.800a7.500 7.500 0 1 0 9 0"/>',pincel:'<path d="M12 3.500a8.500 8.500 0 1 0 0 17c1.500 0 2-1 1.500-2-.700-1.500.200-2.700 1.800-2.700H17a3.500 3.500 0 0 0 3.500-3.500c0-5-4-8.800-8.500-8.800ZM8 11h.01M11 7.500h.01M15.500 8.500h.01"/>',grade:'<rect x="4" y="4" width="7" height="7" rx="1.500"/><rect x="13" y="4" width="7" height="7" rx="1.500"/><rect x="4" y="13" width="7" height="7" rx="1.500"/><rect x="13" y="13" width="7" height="7" rx="1.500"/>',lista:'<path d="M8.500 6.500H20M8.500 12H20M8.500 17.500H20M4.500 6.500h.01M4.500 12h.01M4.500 17.500h.01"/>',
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
const fechar=()=>caixa.close();
caixa.onclose=()=>{caixa.replaceChildren();caixa.oncancel=caixa.onkeydown=caixa.ontouchstart=caixa.ontouchend=null};
caixa.onclick=e=>{if(e.target===caixa&&!caixa.querySelector(".editor"))fechar()};
const cancelar=(t="Cancelar")=>el("button.botao",{type:"button",onclick:fechar},t);
function formulario(titulo,campos,botao,enviar,perigo){
 const erro=el("p.erro",{role:"alert"}),b=el("button.botao."+(perigo?"perigo":"forte"),{},botao);
 abrir(false,el("form",{onsubmit:async e=>{e.preventDefault();b.disabled=true;erro.textContent="";try{await enviar();fechar()}catch(x){erro.textContent=x.message}b.disabled=false}},el("h2",{},titulo),...campos,erro,el("div.acoes",{},cancelar(),b)));
 const i=caixa.querySelector("input:not([type=checkbox])");if(i){i.focus();i.select()}}
const campo=(rot,p={})=>{const i=el(p.linhas?"textarea":"input",p.linhas?{rows:p.linhas,...p}:p);const l=el("label",{},rot,i);l.campo=i;return l};

/* navegacao */
const SECOES=[["inicio","Início","inicio"],["arquivos","Arquivos","pasta"],["fotos","Fotos","Fotos"],["apps","Apps","loja"],["monitor","Monitor","pulso"],["ajustes","Ajustes","ajustes"]];
const SO_DONO=["apps","monitor"],membro=()=>!!E?.conta;
function montarMenu(){$("secoes").replaceChildren(...SECOES.filter(s=>!membro()||!SO_DONO.includes(s[0])).map(([k,n,i])=>el("a"+(!membro()&&(k==="monitor"||k==="ajustes")?".sogrande":""),{href:"#"+k,"data-k":k},ic(i),n)),membro()?"":el("button",{id:"mais",onclick:abrirMais},ic("menu"),"Mais"))}
function abrirMais(){const l=(h,i,n,cor)=>el("a",{href:h,onclick:fechar},cor?el("span.lad",{style:{background:cor}},ic(i)):ic(i),n);
 abrir(false,el("div.corpo",{},el("h2",{},V.nome),el("div.folha",{},l("#monitor","pulso","Monitor"),l("#ajustes","ajustes","Ajustes"+(E.atualizacao.tem?" (tem atualização)":"")),janelas.length>0&&el("p.sub",{},"Apps abertos"),janelas.map(j=>l("#abrir/"+j.id,j.icone,j.nome,j.cor||"#4a5a63"))),el("p.sub",{},`${tam(E.disco.total-E.disco.usado)} livres · versão ${E.versao}`),el("div.acoes",{},cancelar("Fechar"))))}
const rota=()=>{const[k,...r]=location.hash.slice(1).split("/");if(k==="abrir")return["abrir",r[0]||""];return[SECOES.some(s=>s[0]===k)&&!(membro()&&SO_DONO.includes(k))?k:"inicio",r.map(x=>{try{return decodeURIComponent(x)}catch{return x}}).join("/")]};
const irPara=p=>location.hash="arquivos"+(p?"/"+p.split("/").map(encodeURIComponent).join("/"):"");
async function mostrar(){
 if($("painel").hidden)return;const[k,r]=rota();vista=k;editando=false;document.documentElement.classList.remove("selecionando");chaves={};chegando=true;
 $("navegador").hidden=k!=="abrir";$("conteudo").hidden=k==="abrir";document.documentElement.classList.toggle("navegando",k==="abrir");if(k!=="abrir"){cheia(false);pintarAbertos()}
 document.querySelectorAll("#secoes a").forEach(a=>a.dataset.k===k?a.setAttribute("aria-current","page"):a.removeAttribute("aria-current"));
 titulo();if($("mais"))["monitor","ajustes"].includes(k)?$("mais").setAttribute("aria-current","page"):$("mais").removeAttribute("aria-current");scrollTo(0,0);
 await tentar(()=>({inicio:verInicio,abrir:()=>verJanela(r),arquivos:()=>verArquivos(r),apps:verApps,fotos:verFotos,monitor:verMonitor,ajustes:verAjustes})[k]())}
window.onhashchange=mostrar;
try{const v=JSON.parse(mem.ler("visual"));if(v)aplicar(v)}catch{}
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
 const a=y%19,b=Math.floor(y/100),c=y%100,h=(19*a+b-Math.floor(b/4)-Math.floor((b-Math.floor((b+8)/25)+1)/3)+15)%30,l=(32+2*(b%4)+2*Math.floor(c/4)-h-c%4)%7,q=Math.floor((a+11*h+22*l)/451),pm=Math.floor((h+l-7*q+114)/31),pd=(h+l-7*q+114)%31+1,pas=dif(new Date(y,pm-1,pd));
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
 c.setAttribute("aria-label",t);c.replaceChildren(el("span.simbolo",{"aria-hidden":"true"},ic(minha?"estrela":frase.ico)),el("span.palavras",{"aria-hidden":"true"},t.split(" ").flatMap((p,i)=>[i?" ":"",el("span",{style:{animationDelay:.12+i*.07+"s"}},p)])))}
let casa=null,vivo=[],casaQuando=0;
const bloco=(titulo,acao,...f)=>el("section.vidro.quadro",{},el("header",{},el("h2",{},titulo),acao),...f);
const ir=(txt,h)=>el("a.vai",{href:h},txt,ic("seta"));
const TINTA={Pasta:"#c98a3a",Fotos:"#3f8a6a","Vídeos":"#b04f43","Músicas":"#8a559c",Documentos:"#3f74ad",Outros:"#65757d"};
const ladrilho=(i,g)=>el("span.lad"+(g?".g":""),{style:{background:TINTA[i.tipo]||TINTA.Outros}},i.tipo==="Fotos"&&!/\.svg$/i.test(i.nome)?el("img",{src:mini(i),alt:"",loading:"lazy",decoding:"async",onerror:e=>e.target.replaceWith(ic("Fotos"))}):ic(i.tipo));
const haQuanto=s=>{const d=Date.now()/1000-s;return d<90?"agora":d<3600?`há ${Math.round(d/60)} min`:d<86400?`há ${Math.round(d/3600)} h`:d<7*86400?`há ${plural(Math.round(d/86400),"dia","dias")}`:data(s)};
const BLOCOS={relogio:"Relógio e resumo",sistema:"Desempenho",apps:"Seus apps",servicos:"Serviços",recentes:"Arquivos recentes",espaco:"Espaço em disco",fotos:"Últimas fotos",backup:"Backup"};
const DO_MEMBRO=["relogio","apps","recentes","espaco","fotos"];
function faisca(id){return el("div.faisca",{id,"aria-hidden":"true"})}
function desenharFaisca(id,v,teto){const c=$(id);if(!c||v.length<2)return;const mx=teto||Math.max(20480,...v),W=200,A=44,p=v.map((x,i)=>(W*i/(v.length-1)).toFixed(1)+","+(A-3-(A-6)*Math.min(1,x/mx)).toFixed(1)).join(" ");
 const t=document.createElement("template");t.innerHTML=`<svg viewBox="0 0 ${W} ${A}" preserveAspectRatio="none"><polygon points="0,${A} ${p} ${W},${A}" fill="var(--luz)" opacity=".16"/><polyline points="${p}" fill="none" stroke="var(--luz)" stroke-width="1.600" vector-effect="non-scaling-stroke" stroke-linejoin="round"/></svg>`;c.replaceChildren(t.content.firstChild)}
function verInicio(){
 const medida=(id,n,i)=>el("div.vidro.medidor",{},el("header",{},ic(i),n),el("b",{id:"v"+id},"…"),el("small",{id:"s"+id}),id==="Disco"?el("div.barra",{},el("i",{id:"bDisco"})):faisca("f"+id));
 const B={relogio:()=>el("section.heroi"+(V.relogio==="pequeno"?".pequeno":""),{},el("div",{},el("p.saud",{id:"saud",role:"heading","aria-level":"1"}),el("div.hora",{id:"hora"}),el("p.data",{id:"data"})),
   el("div.resumo",{},el("p.estado",{id:"resumo",role:"status"}),el("div.atalhos",{},el("button.botao.forte",{onclick:()=>{P="";$("escolher").click()}},ic("enviar"),"Enviar arquivos"),el("a.botao",{href:"#arquivos"},ic("pasta"),"Meus arquivos"),!membro()&&el("a.botao",{href:"#apps"},ic("loja"),"Instalar app")))),
  sistema:()=>el("section.medidores",{"aria-label":"Desempenho"},medida("Cpu","Processador","cpu"),medida("Ram","Memória","ram"),medida("Disco","Disco","disco"),medida("Rede","Rede","rede")),
  apps:()=>bloco("Seus apps",el("button.vai",{id:"editar",onclick:()=>{editando=!editando;pintar()}},"Organizar"),el("div.apps",{id:"apps"})),
  servicos:()=>bloco("Serviços",el("span.sub",{id:"noar"}),el("div",{id:"servicos"})),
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
 redesenhar("alertas",E.avisos,()=>E.avisos.map(a=>el("div.alerta",{role:"status"},a)));
 const e=E,por=(id,t)=>{if($(id)&&$(id).textContent!==t)$(id).textContent=t};
 if($("hora")){const n=new Date(),h=n.getHours(),d=n.toLocaleDateString("pt-BR",{weekday:"long",day:"numeric",month:"long"});
  por("hora",n.toLocaleTimeString("pt-BR",{hour:"2-digit",minute:"2-digit"}));por("data",d[0].toUpperCase()+d.slice(1));
  pintarFrase();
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
 pagina(el("div",{id:"tarefa",className:"vidro",hidden:true}),el("div.topo",{},migalhas(),caixaBusca(),el("div.par2",{role:"group","aria-label":"Jeito de mostrar"},[["lista","Lista"],["grade","Grade"]].map(([k,n])=>el("button.botao",{"aria-pressed":modoArq===k,"aria-label":n,title:n,onclick:()=>{modoArq=k;mem.por("modoArq",k);desenharArquivos()}},ic(k)))),el("button.botao.leve.so",{onclick:()=>irPara(".lixeira")},ic("lixo"),el("span",{},"Lixeira")),el("button.botao.so",{onclick:criar},ic("mais"),el("span",{},"Adicionar")),el("button.botao.forte.fab",{onclick:()=>$("escolher").click()},ic("enviar"),"Enviar")),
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

/* envio de arquivos: um de cada vez, pra nao pesar no servidor */
const fila=[];let enviando=false;
function enfileirar(arqs){const p=P.startsWith(".")?"":P;for(const a of arqs){const f=a.f||a,sub=a.sub??(f.webkitRelativePath||"").split("/").slice(0,-1).join("/");fila.push({f,p,sub,pct:0,st:"espera"})};desenharEnvios();proximo()}
async function proximo(){
 if(enviando)return;const t=fila.find(x=>x.st==="espera");if(!t){return}
 enviando=true;t.st="indo";
 await new Promise(ok=>{const x=t.x=new XMLHttpRequest();x.open("PUT",`/api/enviar?p=${encodeURIComponent(t.p)}&nome=${encodeURIComponent(t.f.name)}&data=${Math.floor(t.f.lastModified/1000)}${t.sub?"&sub="+encodeURIComponent(t.sub):""}`);
  x.setRequestHeader("X-Liquid",sessao||"");x.setRequestHeader("Content-Type","application/octet-stream");
  x.upload.onprogress=e=>{t.pct=e.total?100*e.loaded/e.total:100;desenharEnvios()};
  x.onload=()=>{if(x.status===200)t.st="ok";else{t.st="erro";try{t.erro=JSON.parse(x.response).erro}catch{t.erro="Não deu pra enviar."}if(x.status===401)telaLogin()}ok()};
  x.onerror=()=>{t.st="erro";t.erro="A conexão caiu no meio do envio.";ok()};x.onabort=()=>{t.st="erro";t.erro="Cancelado.";ok()};
  if(t.f.size>livre&&livre){t.st="erro";t.erro="Não cabe no servidor.";return ok()}
  x.send(t.f)});
 enviando=false;desenharEnvios();
 if(t.st==="ok"&&!fila.some(x=>x.st==="espera")){if(vista==="arquivos"&&t.p===P&&!sel.size)tentar(recarregar);if(vista==="fotos"&&!caixa.open)tentar(verFotos);if(vista==="inicio")carregarCasa()}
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
const temArquivo=e=>vista==="arquivos"&&!P.startsWith(".lixeira")&&!P.startsWith(".busca/")&&[...e.dataTransfer?.types||[]].includes("Files");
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
const ABAS=[["visual","Aparência"],["contas","Contas"],["backup","Backup"],["rede","Rede"],["sistema","Sistema"]];
let aba="visual";
async function verAjustes(){
 if(membro()&&!["visual","sistema"].includes(aba))aba="visual";
 const c=el("div",{id:"aba"});
 pagina(el("div.topo",{},el("h1",{},"Ajustes")),el("div.abas",{role:"tablist"},ABAS.filter(a=>!membro()||["visual","sistema"].includes(a[0])).map(([k,n])=>el("button.botao",{role:"tab","aria-selected":aba===k,onclick:()=>{aba=k;tentar(verAjustes)}},n))),c);
 c.className=nivel==="desligado"?"":"troca";const f=await({visual:abaVisual,contas:abaContas,backup:abaBackup,rede:abaRede,sistema:abaSistema})[aba]();
 if($("aba")===c){document.querySelector(".abas [aria-selected=true]")?.scrollIntoView({inline:"center",block:"nearest"});chaves={};c.replaceChildren(...f.flat(2).filter(Boolean));if(aba==="sistema"&&!membro())pintarAtual()}}
const grupo=(atual,ops,ao)=>el("div.temas",{},ops.map(([k,n,cor])=>el("button.botao",{"aria-pressed":atual===k,onclick:()=>ao(k)},cor&&el("i",{style:{background:cor}}),n)));
const opcao=(n,...f)=>el("div.opcao",{},el("span",{},n),...f);
function abaVisual(){
 const por=async d=>{if(await salvarVisual(d))verAjustes()};
 const regua=(k,max,passo=1)=>{const i=el("input",{type:"range",min:0,max,step:passo,"aria-label":k});i.value=V[k];i.oninput=()=>aplicar({...V,[k]:+i.value});i.onchange=()=>salvarVisual({[k]:+i.value});return i};
 const cor=(v,rot,ao)=>{const i=el("input",{type:"color",value:v,"aria-label":rot});i.onchange=()=>ao(i.value);return i};
 const texto=(k,p)=>{const i=el("input",{value:V[k],maxLength:40,"aria-label":p,placeholder:p});i.onchange=()=>salvarVisual({[k]:i.value});return i};
 const nomes=Object.fromEntries(Object.entries(BLOCOS).filter(([b])=>!membro()||DO_MEMBRO.includes(b)));
 return[el("div.quadros",{},
  bloco("Cores e fundo",null,el("div.opcoes",{},opcao("Modo",grupo(V.modo,[["escuro","Escuro"],["claro","Claro"]],k=>por({modo:k}))),
  opcao("Fundo",grupo(V.fundo,[["mare","Maré","#0f7f86"],["brasa","Brasa","#c9402d"],["mata","Mata","#2b7a45"],["noite","Noite","#3a4a6b"],["cores","Minhas cores",V.cores[0]],["papel","Minha foto"]],k=>k==="papel"&&!papelUrl?$("escolherPapel").click():por({fundo:k}))),
  V.fundo==="cores"&&opcao("Suas três cores",el("div.temas",{},V.cores.map((c,i)=>cor(c,"Cor "+(i+1),x=>por({cores:V.cores.map((y,j)=>j===i?x:y)}))))),
  V.fundo==="papel"&&opcao("Foto de fundo",el("button.botao",{style:{justifySelf:"start"},onclick:()=>$("escolherPapel").click()},"Trocar foto")),
  V.fundo==="papel"&&opcao(V.modo==="claro"?"Clarear a foto":"Escurecer a foto",regua("escurecer",90)),
  opcao("Cor de destaque",el("div",{},cor(V.destaque,"Cor de destaque",x=>por({destaque:x})))))),
  bloco("Tela inicial",null,el("div.opcoes",{},opcao("Nome do sistema",texto("nome","MV OS")),opcao("Como te chamar",texto("apelido",membro()?E.conta:"Seu nome ou apelido")),opcao("Frase na tela inicial",grupo(V.frase==="minha"?"minha":"auto",[["auto","Automática"],["minha","A minha"]],k=>por({frase:k}))),V.frase==="minha"&&opcao("Sua frase",texto("saudacao","Tipo: Bem-vindo de volta")),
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
 return[el("div.quadros",{},!membro()&&bloco("Atualizações",null,el("div.pilhaf",{id:"atual"})),
  bloco(membro()?"Sua conta":"Sobre o servidor",null,ficha(membro()?[["Conta",E.conta],["Usado",tam(E.cota.usado)],["Limite",E.cota.limite?tam(E.cota.limite):"Sem limite"],["Versão","MV OS "+E.versao]]:
   [["Nome",E.host],["Versão","MV OS "+E.versao],["Ligado há",tempo(E.ligado)],["Processador",plural(E.nucleos,"núcleo","núcleos")],["Memória",tam(E.ram.total)],["Disco",tam(E.disco.total)],["Endereço",location.host]])),
  bloco("Trocar a senha",null,el("form.pilhaf",{onsubmit:async e=>{e.preventDefault();erro.textContent="";try{await api("senha",{atual:a.campo.value,nova:n.campo.value});e.target.reset();avisar("Senha trocada. Os outros aparelhos vão ter que entrar de novo.")}catch(x){erro.textContent=x.message}}},a,n,erro,el("button.botao.forte",{},"Trocar senha"))),
  bloco(membro()?"Sessão":"Energia e sessão",null,!membro()&&el("div.temas",{},el("button.botao",{onclick:energia("reiniciar","Reiniciar o servidor?","O Minecraft, o Nextcloud e os apps saem do ar por alguns minutos. Se o Acer não voltar sozinho, alguém precisa ir até ele.")},"Reiniciar servidor"),el("button.botao",{onclick:energia("desligar","Desligar o servidor?","Depois disso não dá pra ligar pela internet. Alguém precisa apertar o botão no Acer.")},"Desligar servidor")),el("button.botao",{style:{marginTop:"12px"},onclick:async()=>{await tentar(()=>api("sair",{}));telaLogin()}},"Sair do painel")))]}
let atualizando=false;
function pintarAtual(){const u=E.atualizacao;redesenhar("atual",[u,atualizando,E.versao],()=>{
 if(atualizando)return[el("div.linha",{style:{alignItems:"baseline"}},el("b",{id:"upEtapa",role:"status"},"Começando"),el("span.porcento",{id:"upPct"},"0%")),el("div.barra.viva",{role:"progressbar","aria-label":"Progresso da atualização","aria-valuemin":0,"aria-valuemax":100,id:"upBarra"},el("i",{id:"upCheio"})),el("p.sub",{},"Pode deixar aberto que a página recarrega sozinha. O Minecraft e os apps continuam ligados.")];
 if(u.visto&&!u.repo&&!u.erro)return[el("p",{},"Falta dizer de qual GitHub vêm as atualizações."),el("p.sub",{},"Isso é feito uma vez só, no terminal do servidor, com a opção --repo do instalador.")];
 return[el("div",{},el("b",{},u.tem?`Versão ${u.nova} disponível`:u.erro?"Não deu pra procurar":!u.visto?"Procurando…":"Você está na versão mais nova"),el("small",{},`Instalada: ${E.versao}${u.repo?" · "+u.repo:""}`)),
  !u.tem&&E.novidades?.length>0&&el("button.vai",{style:{justifySelf:"start",marginLeft:"-8px"},onclick:novidades},"Ver o que mudou nessa versão",ic("seta")),
  u.erro&&el("p.erro",{},u.erro),u.tem&&u.notas.length>0&&el("ul",{style:{paddingLeft:"20px"}},u.notas.map(n=>el("li",{},n))),
  el("div.acoes",{style:{justifyContent:"flex-start"}},u.tem&&el("button.botao.forte",{onclick:atualizarPainel},"Atualizar agora"),el("button.botao",{onclick:async e=>{e.target.disabled=true;const r=await tentar(()=>api("atualizar",{acao:"procurar"}));e.target.disabled=false;if(r){E.atualizacao=r;pintar();if(!r.tem&&!r.erro)avisar("Você está na versão mais nova.")}}},"Procurar agora")),
  el("label.check",{},el("input",{type:"checkbox",checked:u.auto,onchange:async e=>{const r=await tentar(()=>api("atualizar",{acao:"auto",ligado:e.target.checked}),e.target.checked?"O painel vai se atualizar sozinho.":"Atualização automática desligada.");if(r)E.atualizacao=r}}),"Atualizar sozinho quando sair versão nova")].filter(Boolean)})}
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
function pintar(){if(!E||$("painel").hidden)return;pintarPe();pintarTarefa();if(vista==="inicio"&&$("casa"))pintarInicio();if(vista==="apps"&&$("loja"))pintarApps();if(vista==="ajustes"&&$("atual"))pintarAtual();
 if(membro())return;const a=document.querySelector("#secoes [data-k=ajustes]");a.classList.toggle("novo",E.atualizacao.tem);$("mais")?.classList.toggle("novo",E.atualizacao.tem);E.atualizacao.tem?a.setAttribute("aria-label","Ajustes, tem atualização"):a.removeAttribute("aria-label")}
function chegou(e){const troca=!E||E.conta!==e.conta;E=e;if(troca)montarMenu();const v=JSON.stringify(e.visual),mexendo=document.activeElement?.type==="range";if(!mexendo&&(v!==JSON.stringify(V)||e.papel.split("&")[0]!==papelUrl.split("&")[0]))aplicar(e.visual,e.papel)}
async function atualizar(){chegou(await api("estado"));pintar()}
function telaLogin(){fecharTodas();cheia(false);clearInterval(relogio);sessao=null;mem.por("sessao",null);if(caixa.open)fechar();$("painel").hidden=true;$("login").hidden=false;E=null;($("usuario").value?$("senha"):$("usuario")).focus()}
async function comecar(){chegou(await api("estado"));versaoPagina||=E.versao;$("login").hidden=true;$("painel").hidden=false;await mostrar();pintar();if(mem.ler("atualizou")){mem.por("atualizou",null);novidades()}let falhou=0;clearInterval(relogio);
 relogio=setInterval(()=>{if(document.hidden||atualizando||!(["inicio","apps","ajustes"].includes(vista)||E?.tarefa))return;atualizar().then(()=>falhou=0,()=>{if(++falhou===3&&!$("painel").hidden)avisar("Sem conexão com o servidor. Tentando de novo…")})},3000)}
if(!V.nome)V={nome:"MV OS"};
$("fLogin").onsubmit=async ev=>{ev.preventDefault();$("erroLogin").textContent="";
 try{const r=await fetch("/api/entrar",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({usuario:$("usuario").value,senha:$("senha").value})}),j=await r.json();if(!r.ok)throw new Error(j.erro);
  sessao=j.sessao;mem.por("sessao",sessao);$("senha").value="";await comecar()}catch(e){$("erroLogin").textContent=e.message||"Não deu pra entrar.";$("senha").select()}};
sessao?comecar().catch(()=>telaLogin()):telaLogin();

/* teclado do celular: a janela sobe junto em vez de ficar escondida atras dele */
if(window.visualViewport){const f=()=>document.documentElement.style.setProperty("--teclado",Math.max(0,innerHeight-visualViewport.height-visualViewport.offsetTop)+"px");visualViewport.addEventListener("resize",f);visualViewport.addEventListener("scroll",f)}
addEventListener("scroll",()=>document.documentElement.classList.toggle("rolou",scrollY>12),{passive:true});
