/* Dependency-free JS runtime and render test; not an actual browser layout test. */
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
test('renders each tab and verifies simulated navigation/actions with stubbed DOM',()=>{
 const listeners={},elements={};
 function el(id){if(!elements[id])elements[id]={id,innerHTML:'',textContent:'',value:'',checked:false,className:'',classList:{remove(){},add(){}},addEventListener(k,f){listeners[id+':'+k]=f},showModal(){this.open=true},close(){this.open=false},focus(){},setSelectionRange(){}};return elements[id]}
 const context={console,structuredClone,setTimeout:()=>0,clearTimeout(){},window:{TelemetryModel:require('../model.js'),scrollTo(){},print(){}},document:{getElementById:el},Blob,URL,globalThis:null};
 context.globalThis=context;vm.createContext(context);vm.runInContext(fs.readFileSync(path.join(__dirname,'../app.js'),'utf8'),context);
 const markup=()=>el('app').innerHTML;
 const click=(action,ds={},where='app')=>listeners[where+':click']({target:{closest(){return {dataset:{action,...ds}}}},stopPropagation(){}});
 const input=(id,value,ds={})=>listeners['app:input']({target:{id,value,dataset:ds,selectionStart:value.length}});
 assert.match(markup(),/Ingeniería de Telemetría/);
 input('alertSearch','DEMO15');assert.match(markup(),/DEMO15/);assert.doesNotMatch(markup(),/data-ppu="DEMO11"/);
 click('review-alert',{ppu:'DEMO15'});assert.match(markup(),/Informe técnico · DEMO15/);
 input('analysis','Análisis QA',{report:'true'});click('preview-report');assert.match(markup(),/Análisis QA/);
 click('edit-report');click('validate-report');assert.match(markup(),/Correo consolidado · Calama/);
 click('simulate-send');assert.equal(el('modal').open,true);click('modal-confirm',{},'modal');assert.match(markup(),/MAIL-DEMO-001/);
 click('tab',{tab:'3'});assert.match(markup(),/5\.560\.000/);assert.match(markup(),/59 h/);
 click('open-contract',{id:'4501'});assert.match(markup(),/DEMO01 · Contrato 4501/);
 listeners['app:change']({target:{dataset:{assign:'1'},value:'NC'}});
 click('edit-reading',{day:'3'});el('manual').value='2850';click('modal-confirm',{},'modal');assert.match(el('modal-error').textContent,/retroceso/);
 el('manual').value='2841';click('modal-confirm',{},'modal');
 click('confirm-changes');el('changeNote').value='QA';click('modal-confirm',{},'modal');assert.match(markup(),/Revisión 1/);
 click('back-register');click('open-contract',{id:'4498'});assert.doesNotMatch(markup(),/data-action="edit-reading"/);
 click('tab',{tab:'4'});assert.match(markup(),/Casos abiertos de horómetros/);
 click('open-case',{key:'HM-0001'});click('close-case');el('closingReason').value='QA';el('closingEvidence').value='';click('modal-confirm',{},'modal');assert.match(el('modal-error').textContent,/evidencia/);el('closingEvidence').value='QA';click('modal-confirm',{},'modal');assert.match(markup(),/Resuelto/);
});
