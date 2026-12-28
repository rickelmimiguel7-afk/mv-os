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
