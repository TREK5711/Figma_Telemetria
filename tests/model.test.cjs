const test=require('node:test'),assert=require('node:assert/strict'),M=require('../model.js');
test('seed fixture matches 59 measured hours, 6 active equipment and estimated 5.56m',()=>{
 const d=M.seed(),a=M.aggregate(d.contracts);assert.equal(a.measured,59);assert.equal(a.real,59);assert.equal(a.income,5560000);assert.equal(new Set(d.contracts.filter(c=>c.status==='Vigente').map(c=>c.ppu)).size,6);
});
test('no-data is not zero; separate contracts for the same PPU',()=>{
 const d=M.seed(),c=d.contracts.find(c=>c.id==='4503');assert.equal(M.readings(c)[0].advance,null);assert.equal(M.readings(c)[0].quality,'SIN_TRANSMISION');assert.equal(M.summary(c).known,0);assert.equal(M.summary(c).unknown,4);
 assert.equal(M.summary(d.contracts.find(c=>c.id==='4498')).measured,16);assert.equal(M.summary(d.contracts.find(c=>c.id==='4505')).measured,7);
});
test('classification excludes justified hours from assigned income, without changing measured hours',()=>{
 const c=M.seed().contracts[0];assert.equal(M.assign(c,1,'NC'),true);const s=M.summary(c);assert.equal(s.measured,24);assert.equal(s.NC,8);assert.equal(s.real,16);assert.equal(s.income,1280000);
});
test('manual corrections preserve origin, recompute neighboring day and reject retrogression',()=>{
 const c=M.seed().contracts[0];assert.equal(M.applyChange(c,3,2841).ok,true);assert.equal(c.days[2].raw,2844);assert.equal(M.readings(c)[2].advance,6);assert.equal(M.readings(c)[3].advance,3);assert.equal(M.summary(c).measured,24);assert.equal(M.applyChange(c,3,2850).ok,false);assert.equal(M.applyChange(c,3,null).ok,true);assert.equal(M.readings(c)[2].advance,9);
});
test('closed contract remains read-only',()=>{
 const c=M.seed().contracts.find(c=>c.id==='4498');assert.equal(M.assign(c,1,'SB'),false);assert.equal(M.applyChange(c,1,3025).ok,false);
});
test('report severity change requires justification, case closure requires evidence',()=>{
 const d=M.seed(),a=d.alerts[4],r=d.reports[a.ppu];r.level='Crítica';r.justification='';assert.match(M.validateReport(r,a),/justificación/);r.justification='Caso de prueba';assert.equal(M.validateReport(r,a),null);
 const c=d.cases[0];assert.match(M.closeCase(c,'Resuelto',''),/evidencia/);assert.equal(c.state,'Pendiente de gestión');assert.equal(M.closeCase(c,'Resuelto','QA-EVIDENCIA'),null);assert.equal(c.state,'Resuelto');
});
