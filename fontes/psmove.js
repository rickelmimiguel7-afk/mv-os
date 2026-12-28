"use strict";
/* central do PS Move */
const CORES_MOVE=["#ff0000","#ff7a00","#ffd500","#00ff40","#00e5ff","#0040ff","#8000ff","#ff00aa","#ffffff"];
async function verPSMove(){
 const r=await api("psmove");if(vista!=="psmove")return;const c=r.luz;
 const pedir=async(d,ok)=>{if(await tentar(()=>api("psmove",d),ok))await tentar(verPSMove)};
 const mudar=d=>pedir(d);
 const cor=el("input",{type:"color",value:c.cor,"aria-label":"Outra cor",onchange:e=>mudar({cor:e.target.value,ligada:true})});
 const brilho=el("input",{type:"range",min:5,max:100,value:c.brilho,"aria-label":"Brilho",onchange:e=>mudar({brilho:+e.target.value})});
 const calibrar=m=>formulario("Calibrar o controle",[el("p",{},"Deixa o controle parado em cima da mesa e não encosta nele por uns segundos.")],"Calibrar",async()=>{await api("psmove",{acao:"calibrar",id:m.id});avisar("Calibrado.");await verPSMove()});
 const testar=async m=>{const x=await tentar(()=>api("psmove",{acao:"testar",id:m.id}));if(x)abrir(false,el("div.corpo",{},el("h2",{},"Sensores agora"),el("p",{},"Acelerômetro: "+x.acel.join(" · ")),el("p",{},"Giroscópio: "+x.giro.join(" · ")),el("p",{},"Gatilho: "+x.gatilho),el("div.acoes",{},cancelar("Fechar"))))};
 const comSenha=(titulo,texto,acao,botao,ok)=>{const s=campo("Senha do painel",{type:"password",autocomplete:"current-password"});formulario(titulo,[el("p",{},texto),s],botao,async()=>{await api("psmove",{acao,senha:s.campo.value});avisar(ok);await verPSMove()})};
 const parear=()=>comSenha("Parear pelo Bluetooth","Deixa o cabo ligado. Pra o PS Move conectar, o servidor passa a aceitar controles Bluetooth sem vínculo, o que deixa ele menos protegido contra aparelhos por perto. Dá pra desfazer em Esquecer controles.","parear","Parear","Pareado. Tira o cabo e aperta o botão PS.");
 const esquecer=()=>comSenha("Esquecer os PS Move","Apaga o pareamento e volta a proteção do Bluetooth como era antes.","esquecer","Esquecer","Pronto.");
 const bateria=m=>{const n=m.nivel,u=m.ultimo;return[el("p",{},m.ligacao==="usb"?"No cabo USB · carregando":"No Bluetooth"+(n?"":" · esperando a leitura da bateria")),
  n&&el("div.linha",{},el("span",{},"Bateria"),el("b",{},n+"%")),n&&el("div.barra",{},el("i",{style:{width:n+"%"}})),
  !n&&u&&el("p",{},`Última leitura pelo Bluetooth: ${u.pct}% em ${new Date(u.quando*1000).toLocaleString("pt-BR")}`),
  el("p.sub",{},"O controle informa a bateria em degraus (20, 40, 60, 80 e 100%) e só pelo Bluetooth.")].filter(Boolean)};
 const acoes=m=>m.ligacao==="bluetooth"?el("div.temas",{},el("button.botao",{onclick:()=>calibrar(m)},"Calibrar"),el("button.botao",{onclick:()=>testar(m)},"Testar sensores"),m.calibracao&&el("button.botao.leve",{onclick:()=>pedir({acao:"apagar-calibracao",id:m.id},"Calibração apagada.")},"Apagar calibração"))
  :el("div.temas",{},el("button.botao.forte",{onclick:parear},"Parear pelo Bluetooth"),el("small",{},"Pra calibrar e ver a bateria, pareia primeiro."));
 pagina(el("section.heroi",{},el("div",{},el("h1",{},"PS Move"),el("button.botao",{onclick:()=>tentar(verPSMove)},"Atualizar"))),
  el("div",{id:"move"},r.controles.length?r.controles.map(m=>bloco(m.modelo,null,...bateria(m),el("p.sub",{},m.calibracao?`Calibrado em ${new Date(m.calibracao.quando*1000).toLocaleString("pt-BR")}`:"Ainda não foi calibrado."),acoes(m)))
  :el("div.vidro.vazio",{},"Nenhum PS Move conectado. Liga ele no servidor com um cabo de dados e toca em Atualizar."),
  bloco("Luz da esfera",null,el("div.opcoes",{},
   opcao("Luz",grupo(c.ligada?"sim":"nao",[["sim","Ligada"],["nao","Desligada"]],k=>mudar({ligada:k==="sim"}))),
   opcao("Cor",grupo(c.cor,CORES_MOVE.map((k,i)=>[k,["Vermelho","Laranja","Amarelo","Verde","Ciano","Azul","Roxo","Rosa","Branco"][i],k]),k=>mudar({cor:k,ligada:true}))),
   opcao("Outra cor",cor),opcao("Brilho",brilho),el("small",{},"Com a luz ligada a carga demora um pouco mais."))),
  el("div.temas",{},el("button.botao.leve",{onclick:esquecer},"Esquecer controles pareados"))));
 vestirBlocos();
}
