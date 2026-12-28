"use strict";
/* central do PS Move */
const CORES_MOVE=["#ff0000","#ff7a00","#ffd500","#00ff40","#00e5ff","#0040ff","#8000ff","#ff00aa","#ffffff"];
async function verPSMove(){
 const r=await api("psmove");if(vista!=="psmove")return;const c=r.luz;
 const mudar=async d=>{await tentar(()=>api("psmove",d));await tentar(verPSMove)};
 const cor=el("input",{type:"color",value:c.cor,"aria-label":"Outra cor",onchange:e=>mudar({cor:e.target.value,ligada:true})});
 const brilho=el("input",{type:"range",min:5,max:100,value:c.brilho,"aria-label":"Brilho",onchange:e=>mudar({brilho:+e.target.value})});
 const calibrar=m=>formulario("Calibrar o controle",[el("p",{},"Deixa o controle parado em cima da mesa e não encosta nele por uns segundos.")],"Calibrar",async()=>{await api("psmove",{acao:"calibrar",id:m.id});avisar("Calibrado.");await verPSMove()});
 pagina(el("section.heroi",{},el("div",{},el("h1",{},"PS Move"),el("button.botao",{onclick:()=>tentar(verPSMove)},"Atualizar"))),
  el("div",{id:"move"},r.controles.length?r.controles.map(m=>bloco(m.modelo,null,el("p",{},`${m.ligacao==="usb"?"No cabo USB":"No Bluetooth"} · bateria: ${m.bateria}`),
   el("p.sub",{},m.calibracao?`Calibrado em ${new Date(m.calibracao.quando*1000).toLocaleString("pt-BR")}`:"Ainda não foi calibrado."),
   m.ligacao==="bluetooth"?el("button.botao",{onclick:()=>calibrar(m)},"Calibrar"):el("p.sub",{},"Pelo cabo ele carrega e muda de cor. Pra calibrar e ver a porcentagem, precisa estar no Bluetooth.")))
  :el("div.vidro.vazio",{},"Nenhum PS Move conectado. Liga ele no servidor com um cabo de dados e toca em Atualizar."),
  bloco("Luz da esfera",null,el("div.opcoes",{},
   opcao("Luz",grupo(c.ligada?"sim":"nao",[["sim","Ligada"],["nao","Desligada"]],k=>mudar({ligada:k==="sim"}))),
   opcao("Cor",grupo(c.cor,CORES_MOVE.map((k,i)=>[k,["Vermelho","Laranja","Amarelo","Verde","Ciano","Azul","Roxo","Rosa","Branco"][i],k]),k=>mudar({cor:k,ligada:true}))),
   opcao("Outra cor",cor),opcao("Brilho",brilho),el("small",{},"Com a luz ligada a carga demora um pouco mais.")))));
 vestirBlocos();
}
