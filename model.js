/* Demo fixtures only. No credentials, production identifiers, API endpoints, or external calls. */
(function(root,factory){const api=factory();if(typeof module==='object'&&module.exports)module.exports=api;else root.TelemetryModel=api;})(typeof globalThis==='object'?globalThis:this,function(){
'use strict';
const fmtNum=(n,dec=0)=>n==null?'—':Number(n).toLocaleString('es-CL',{minimumFractionDigits:dec,maximumFractionDigits:dec});
const money=n=>n==null?'—':'$'+fmtNum(n);
const classes={REAL:'Avance real',SB:'Stand by',RT:'Revisión técnica',NC:'Negociación comercial'};
const mkDay=(day,raw,report,kind='REAL',inPeriod=true)=>({day,raw,manual:null,report,kind,inPeriod,closed:inPeriod});
const mkContract=(ppu,id,type,brand,model,year,initial,rate,provider,customer,site,branch,status,days)=>({ppu,id,type,brand,model,year,initial,rate,provider,customer,site,branch,status,days,history:[],standby:null,revision:0});
function seed(){
 const contracts=[
  mkContract('DEMO01','4501','Excavadora 30 T','Komatsu','PC300',2024,2820,80000,'Komtrax','Cliente C','Faena A','Calama','Vigente',[mkDay(1,2828,true),mkDay(2,2835,true),mkDay(3,2844,true),mkDay(4,2844,true),mkDay(5,2844,true)]),
  mkContract('DEMO02','4502','Motoniveladora','John Deere','770G',2023,4190,100000,'John Deere','Cliente A','Faena B','Calama','Vigente',[1,2,3,4,5].map(d=>mkDay(d,4190,true))),
  mkContract('DEMO03','4503','Camión tolva','Mercedes-Benz','Arocs',2026,1320,90000,'GPS Chile','Cliente B','Faena C','Antofagasta','Vigente',[1,2,3,4].map(d=>mkDay(d,null,false))),
  mkContract('DEMO04','4504','Excavadora 20 T','Komatsu','PC200',2022,2200,100000,'Komtrax','Cliente C','Faena A','Calama','Vigente',[mkDay(1,2207,true),mkDay(2,2212,true),mkDay(3,null,false,'SB'),mkDay(4,null,false,'SB'),mkDay(5,null,false,'SB')]),
  mkContract('DEMO05','4498','Retroexcavadora','JCB','3CX',2021,3016,100000,'Proveedor OEM','Cliente D','Faena D','Lampa','Cerrado',[mkDay(1,3024,true),mkDay(2,3032,true)]),
  mkContract('DEMO05','4505','Retroexcavadora','JCB','3CX',2021,3032,120000,'Proveedor OEM','Cliente E','Faena E','Lampa','Vigente',[mkDay(4,3039,true),mkDay(5,3039,true)]),
  mkContract('DEMO06','4506','Cargador frontal','CAT','950 GC',2025,1806,95000,'VisionLink','Cliente B','Faena C','Antofagasta','Vigente',[mkDay(1,null,true,'RT'),...([2,3,4,5].map(d=>mkDay(d,null,false)))])
 ];
 contracts[3].standby={start:3,end:null,reason:'Gestión comercial de prueba',next:8};
 const alerts=[
 {ppu:'DEMO11',type:'Bulldozer D155',brand:'Komatsu',model:'D155',source:'Komtrax',code:'PERSISTENT DATA LOST',level:'Crítica',fleet:'Arrendado',branch:'Calama',hm:1594,description:'Pérdida persistente de señal de ejemplo; verificar origen y conectividad.'},
 {ppu:'DEMO12',type:'Retroexcavadora',brand:'John Deere',model:'310P',source:'John Deere / Hamm',code:'971.6',level:'Crítica',fleet:'Reservado',branch:'Calama',hm:730,description:'Código técnico de ejemplo; diagnóstico pendiente de verificación.'},
 {ppu:'DEMO13',type:'Rodillo 11 ton',brand:'Hamm',model:'HC110',source:'John Deere / Hamm',code:'1347.5',level:'Crítica',fleet:'Reservado',branch:'Calama',hm:1567,description:'Alerta de ejemplo informada por el origen; revisión necesaria.'},
 {ppu:'DEMO14',type:'Excavadora 30 ton',brand:'Komatsu',model:'PC300',source:'Komtrax',code:'PERSISTENT DATA LOST',level:'Crítica',fleet:'Servicio técnico',branch:'Calama',hm:2384,description:'Pérdida persistente de datos de ejemplo; validar canal y reporte.'},
 {ppu:'DEMO15',type:'Motoniveladora',brand:'John Deere',model:'770G',source:'John Deere',code:'ECU 001180.00',level:'Alta',fleet:'Por verificar',branch:'Calama',hm:3094.95,description:'Temperatura extremadamente alta del colector de escape. Potencia limitada.'}
 ];
 const reports={};
 alerts.forEach(a=>reports[a.ppu]={ppu:a.ppu,version:1,status:'Borrador',level:a.level,justification:'Sin cambio respecto a fuente',owner:'Ingeniero de Telemetría 1',summary:'1 registro, 1 condición, 1 código distinto. Mayor severidad: '+a.level.toLowerCase()+'.',analysis:a.code+': '+a.description+' Condiciones y diagnóstico por confirmar con taller.',action:'Asegurar condición segura. Ante protección activa, aplicar procedimiento correspondiente. Coordinar diagnóstico, OT y responsable.',consequence:'Riesgo de degradación del equipo si la condición persiste.',conclusion:'Prioridad '+a.level.toLowerCase()+'. Requiere revisión técnica y seguimiento documentado.',history:[]});
 const cases=[
 {key:'HM-0001',contract:'4502',ppu:'DEMO02',reason:'Sin avance confirmado',priority:'Por validar',owner:'Ingeniero de Telemetría 1',state:'Pendiente de gestión',follow:'',notes:[],evidence:''},
 {key:'HM-0002',contract:'4503',ppu:'DEMO03',reason:'Sin información · 4 d',priority:'Por validar',owner:'Ingeniero de Telemetría 2',state:'En revisión',follow:'',notes:[],evidence:''}
 ];
 return {contracts,alerts,reports,cases,mails:[],threshold:3,thresholdEnabled:false};
}
function readings(c){
 const rows=[...c.days].sort((a,b)=>a.day-b.day);return rows.map((r,i)=>{
  const prev=rows[i-1],last=prev?(prev.manual??prev.raw):null;
  const initial=i===0?c.initial:(prev.day===r.day-1&&prev.closed?last:null);
  const final=r.manual??r.raw;let quality='CALCULADO',advance=null;
  if(!r.closed)quality='DIA_ABIERTO';else if(final==null)quality=r.report?'LECTURA_NO_VALIDA':'SIN_TRANSMISION';else if(initial==null)quality='SIN_LECTURA_ANTERIOR';else if(final<initial)quality='RETROCESO';else advance=final-initial;
  return {...r,initial,final,advance,quality};
 });
}
function summary(c){let measured=0,real=0,SB=0,RT=0,NC=0,known=0,unknown=0;for(const r of readings(c)){if(!r.closed)continue;if(r.advance==null){unknown++;continue}known++;measured+=r.advance;if(r.kind==='REAL')real+=r.advance;else if(r.kind==='SB')SB+=r.advance;else if(r.kind==='RT')RT+=r.advance;else if(r.kind==='NC')NC+=r.advance;}return {measured,real,SB,RT,NC,known,unknown,income:real*c.rate}}
function aggregate(rows){return rows.reduce((a,c)=>{const x=summary(c);for(const k of Object.keys(a)) a[k]+=x[k];return a},{measured:0,real:0,SB:0,RT:0,NC:0,known:0,unknown:0,income:0})}
function validateChange(c,day,manual){if(c.status!=='Vigente')return 'El contrato está cerrado. El historial es de solo lectura.';const r=c.days.find(x=>x.day===day);if(!r||!r.inPeriod||!r.closed)return 'Día fuera del período confirmado.';if(manual!==null&&(!Number.isFinite(manual)||manual<0))return 'Ingresa un horómetro válido, mayor o igual a cero.';const probe=structuredClone(c);probe.days.find(x=>x.day===day).manual=manual;const row=readings(probe).find(x=>x.day===day),next=readings(probe).find(x=>x.day===day+1);if([row,next].some(x=>x?.quality==='RETROCESO'))return 'La lectura produce un retroceso en el día editado o en el siguiente. Verifica las lecturas vecinas.';return null}
function applyChange(c,day,manual){const err=validateChange(c,day,manual);if(err)return {ok:false,error:err};c.days.find(x=>x.day===day).manual=manual;return {ok:true}}
function assign(c,day,kind){if(c.status!=='Vigente')return false;const r=c.days.find(x=>x.day===day);if(!r||!Object.hasOwn(classes,kind))return false;r.kind=kind;return true}
function validateReport(r,source){if(r.level!==source.level&&(!r.justification.trim()||r.justification.trim()==='Sin cambio respecto a fuente'))return 'La modificación de severidad requiere justificación técnica.';if(!r.analysis.trim()||!r.action.trim()||!r.conclusion.trim())return 'Completa análisis, acciones solicitadas y conclusión.';return null}
function closeCase(c,reason,evidence){if(!reason.trim()||!evidence.trim())return 'El cierre requiere motivo y evidencia.';if(['Resuelto','Archivado'].includes(c.state))return 'El caso ya está cerrado.';c.state='Resuelto';c.evidence=evidence;c.notes.push({event:'Cierre con evidencia',text:reason,at:'Simulación'});return null}
return {seed,classes,fmtNum,money,readings,summary,aggregate,validateChange,applyChange,assign,validateReport,closeCase};
});
