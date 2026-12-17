const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const {lua,lauxlib,lualib,to_luastring,to_jsstring}=require('fengari');
const L=lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
function run(code){if(lauxlib.luaL_loadstring(L,to_luastring(code))!==lua.LUA_OK||lua.lua_pcall(L,0,1,0)!==lua.LUA_OK)throw Error(to_jsstring(lua.lua_tostring(L,-1)));const v=lua.lua_type(L,-1)===lua.LUA_TSTRING?to_jsstring(lua.lua_tostring(L,-1)):null;lua.lua_pop(L,1);return v;}
run(fs.readFileSync('src/finance.lua','utf8'));
function literal(v){if(v===null||v===undefined)return'nil';if(Array.isArray(v))return'{'+v.map(literal).join(',')+'}';if(typeof v==='object')return'{'+Object.entries(v).map(([k,x])=>'['+literal(k)+']='+literal(x)).join(',')+'}';if(typeof v==='string')return'"'+v.replace(/\\/g,'\\\\').replace(/"/g,'\\"').replace(/\n/g,'\\n').replace(/\r/g,'\\r').replace(/\t/g,'\\t')+'"';return String(v);}
function evaluate(d){return JSON.parse(run(`local o,e=Finance.calculate(${literal(d)});return Finance.json(o or {error=e})`));}
const clone=x=>JSON.parse(JSON.stringify(x));
const round=x=>Math.round((x+1e-8)*100)/100;
const cents=(a,b,message)=>assert(Math.abs(a-b)<0.005,`${message}: ${a} != ${b}`);
const base={price:28000,msrp:32000,fmv:0,down:2000,trade:0,payoff:0,prior_balance:0,rebates:0,tax:6.25,lease_term:36,loan_term:60,apr:8.5,lease_rate:.0025,rate_mode:'mf',residual:55,residual_mode:'percent',lease_exempt:0,security:0,disposition:0,purchase_fee:0,excess_mileage:.25,purchase_option:true,tax_down:true,down_tax_treatment:'upfront',trade_tax_credit:true,rebate_tax_credit:true,loan_tax_treatment:'financed',include_excise:false,year:'2023',contract_date:'2026-01-31',lease_first:'signing',loan_first:'next',items:[{id:'doc',amount:495,treatment:'financed',taxable:true},{id:'title',amount:95,treatment:'financed',taxable:false},{id:'registration',amount:80,treatment:'financed',taxable:false},{id:'acquisition',amount:799,treatment:'financed',taxable:true}]};
const o=evaluate(base);assert(!o.error);
cents(o.gross,29469,'lease gross');cents(o.cap,27469,'adjusted cap');cents(o.residual,17600,'residual');cents(o.principal,28450.94,'loan principal');
cents(o.scenarios.lease_monthly.payment,410.99,'monthly lease fixture');cents(o.scenarios.lease_weekly.payment,94.84,'weekly lease fixture');cents(o.scenarios.loan_monthly.payment,583.71,'monthly loan fixture');cents(o.scenarios.loan_weekly.payment,134.41,'weekly loan fixture');
assert.equal(o.scenarios.loan_monthly.first_due,'2026-02-28');assert.equal(o.scenarios.loan_monthly.schedule[1].date,'2026-03-31');assert.equal(o.scenarios.loan_weekly.first_due,'2026-02-07');
let d=clone(base);d.trade=10000;d.payoff=13000;d.prior_balance=1200;let t=evaluate(d);assert.equal(t.positive_equity,0);assert.equal(t.negative_equity,3000);assert.equal(t.rolled_prior_balance,4200);cents(t.gross-o.gross,4200,'prior debt once');
d=clone(base);d.trade=10000;d.payoff=7000;t=evaluate(d);assert.equal(t.positive_equity,3000);assert.equal(t.negative_equity,0);cents(o.cap-t.cap,3000,'positive equity reduces cap');
for(const id of ['service','warranty','maintenance','other','inspection']){d=clone(base);d.items.push({id,amount:1200,treatment:'financed',taxable:false});t=evaluate(d);cents(t.principal-o.principal,1200,`${id} included in principal`);cents(t.cap-o.cap,1200,`${id} capitalized`);}
d=clone(base);d.items.push({id:'service',amount:1200,treatment:'split',upfront:300,taxable:true});t=evaluate(d);cents(t.loan_fees.financed-o.loan_fees.financed,900,'split financed');cents(t.loan_fees.upfront,300,'split upfront');cents(t.principal-o.principal,956.25,'split financed tax');cents(t.loan_upfront_tax,18.75,'split upfront tax');
d=clone(base);d.loan_tax_treatment='upfront';t=evaluate(d);cents(o.principal-t.principal,1750,'vehicle tax upfront');cents(t.scenarios.loan_monthly.signing.cash-o.scenarios.loan_monthly.signing.cash,1750,'cash offsets tax');
d=clone(base);d.down_tax_treatment='financed';t=evaluate(d);cents(t.cap-o.cap,125,'lease reduction tax capitalized');assert.equal(t.lease_upfront_tax,0);
d=clone(base);d.security=500;d.disposition=395;d.purchase_fee=250;t=evaluate(d);cents(t.scenarios.lease_monthly.payment,o.scenarios.lease_monthly.payment,'end costs outside payment');cents(t.scenarios.lease_monthly.signing.cash-o.scenarios.lease_monthly.signing.cash,500,'deposit upfront');assert.equal(t.buyout,17850);cents(t.scenarios.lease_monthly.return_path_total-o.scenarios.lease_monthly.return_path_total,395,'deposit excluded return total');
d=clone(base);d.include_excise=true;d.excise_override=0;t=evaluate(d);assert.equal(t.excise.total,0);assert.equal(t.excise.overridden,true);
d=clone(base);d.include_excise=true;d.excise_override=10;t=evaluate(d);assert.equal(t.excise.total,360);cents(t.scenarios.lease_monthly.total_excise,360,'monthly excise reconciles');cents(t.scenarios.lease_weekly.total_excise,360,'weekly excise reconciles');
assert.equal(JSON.parse(run('return Finance.json(Finance.excise(20000,2026,"2026-01-01",12,nil))')).total,450);
assert.equal(JSON.parse(run('return Finance.json(Finance.excise(20000,2026,"2025-01-01",12,nil))')).total,250);
d=clone(base);d.apr=0;t=evaluate(d);assert.equal(t.scenarios.loan_monthly.interest,0);assert.equal(t.scenarios.loan_weekly.interest,0);
d=clone(base);d.loan_first='signing';t=evaluate(d);assert.equal(t.scenarios.loan_monthly.first_due,d.contract_date);assert.equal(t.scenarios.loan_monthly.schedule[0].interest,0);assert(t.scenarios.loan_monthly.payment<o.scenarios.loan_monthly.payment);cents(t.scenarios.loan_monthly.signing.first_payment,t.scenarios.loan_monthly.payment,'first collected');
d=clone(base);d.lease_first='next';t=evaluate(d);assert.equal(t.scenarios.lease_monthly.signing.first_payment,0);assert.equal(t.scenarios.lease_monthly.remaining_count,36);cents(o.scenarios.lease_monthly.signing.cash-t.scenarios.lease_monthly.signing.cash,o.scenarios.lease_monthly.first,'first not double counted');
d=clone(base);d.down=100000;t=evaluate(d);assert(t.lease_error&&t.loan_error);assert(!t.scenarios.lease_monthly&&!t.scenarios.loan_monthly);
for(const change of [{tax:101},{apr:-1},{contract_date:'2026-02-30'},{lease_term:37},{loan_term:0},{price:NaN},{rate_mode:'x'},{include_excise:true,year:'x'}]){d=clone(base);Object.assign(d,change);assert(evaluate(d).error,JSON.stringify(change));}
d=clone(base);d.items[0].treatment='split';d.items[0].upfront=500;assert(evaluate(d).error);
// Bi-weekly is a frequency-specific loan, every fourteen days, 26/year.
const bw=JSON.parse(run('return Finance.json(Finance.loan(10000,12,12,26,false,"2026-01-31"))'));
cents(bw.payment,409.04,'known bi-weekly PMT fixture');
assert.equal(bw.count,26);assert.equal(bw.first_due,'2026-02-14');assert.equal(bw.schedule[1].date,'2026-02-28');assert.equal(bw.ending_balance,0);
const bwDue=JSON.parse(run('return Finance.json(Finance.loan(10000,12,12,26,true,"2026-01-31"))'));
cents(bwDue.payment,407.16,'known annuity-due bi-weekly fixture');assert.equal(bwDue.schedule[0].interest,0);assert.equal(bwDue.first_due,'2026-01-31');
const bwZero=JSON.parse(run('return Finance.json(Finance.loan(15600,0,72,26,false,"2026-12-25"))'));
assert.equal(bwZero.count,156);assert.equal(bwZero.payment,100);assert.equal(bwZero.interest,0);assert.equal(bwZero.first_due,'2027-01-08');
assert.equal(run('return Finance.due_date("2028-02-29",26,1)'),'2028-03-14');
assert.equal(run('return Finance.due_date("2026-12-25",26,2)'),'2027-01-22');
d=clone(base);d.lease_term=72;d.loan_term=72;t=evaluate(d);
assert.equal(t.scenarios.lease_biweekly.count,156);assert.equal(t.scenarios.loan_biweekly.count,156);assert.equal(t.scenarios.loan_biweekly.frequency,26);
cents(t.scenarios.lease_biweekly.total_base,t.scenarios.lease_monthly.total_base,'same lease base charges across frequencies');
assert.equal(t.scenarios.lease_biweekly.calculation_method,'26_period_conversion_of_monthly_money_factor');
d=clone(base);d.loan_term=15;t=evaluate(d);assert(!t.error);assert(!t.scenarios.loan_biweekly);assert.match(t.scenario_errors.loan_biweekly,/multiples of 6/);assert(t.scenarios.loan_monthly&&t.scenarios.loan_weekly&&t.scenarios.lease_biweekly);
d=clone(base);d.lease_term=15;t=evaluate(d);assert(!t.error);assert(!t.scenarios.lease_biweekly);assert.match(t.scenario_errors.lease_biweekly,/multiples of 6/);assert(t.scenarios.lease_monthly&&t.scenarios.lease_weekly&&t.scenarios.loan_biweekly);

// Independent accounting invariants across mixed fees, taxes, debt, timing and schedules.
let seed=4021;const rand=()=>((seed=(seed*1664525+1013904223)>>>0)/2**32);
for(let i=0;i<120;i++){
 d=clone(base);d.trade=round(rand()*7000);d.payoff=round(rand()*11000);d.prior_balance=round(rand()*1000);d.rebates=round(rand()*1500);d.down=round(rand()*1500);d.tax=round(rand()*10);d.apr=i%10===0?0:round(rand()*25);d.lease_first=i%2?'next':'signing';d.loan_first=i%3?'next':'signing';d.loan_tax_treatment=i%2?'upfront':'financed';d.down_tax_treatment=i%3?'upfront':'financed';d.lease_term=[24,36,48,54,66][i%5];d.loan_term=[24,36,60,66,84][i%5];d.security=round(rand()*500);d.include_excise=true;d.excise_override=round(rand()*40);
 for(const id of ['service','warranty','other','inspection']){const amount=round(rand()*1000);d.items.push({id,amount,treatment:'split',upfront:round(amount*rand()),taxable:i%2===0});}
 t=evaluate(d);assert(!t.error&&!t.lease_error&&!t.loan_error,JSON.stringify({i,error:t.error,lease:t.lease_error,loan:t.loan_error,excise:d.excise_override}));
 assert.equal(Object.keys(t.scenarios).length,6,'all six frequencies available');
 const sum=(a,k)=>round(a.reduce((n,x)=>n+x[k],0));
 for(const f of t.loan_fees.items)cents(f.amount,f.upfront+f.financed,'fee allocation');
 cents(t.loan_itemization.total_charges-t.loan_itemization.total_credits,t.principal,'independent loan itemization');
 for(const [key,s]of Object.entries(t.scenarios)){
  if(key.endsWith('biweekly')){for(let k=1;k<s.schedule.length;k++)assert.equal((Date.parse(s.schedule[k].date)-Date.parse(s.schedule[k-1].date))/86400000,14,'bi-weekly date spacing');}
  cents(sum(s.schedule,'payment'),s.total,'schedule total');cents(s.signing.total,s.signing.cash+s.signing.trade+s.signing.rebates,'signing sources');cents(s.remaining_total+s.signing.first_payment,s.total,'first included once');assert.equal(s.signing.difference,0);assert.equal(s.rounding_difference,0);
  if(key.startsWith('loan')){cents(sum(s.schedule,'principal'),t.principal,'principal repaid');cents(sum(s.schedule,'interest'),s.interest,'interest sum');assert.equal(s.schedule.at(-1).balance,0);}else{cents(sum(s.schedule,'base'),s.total_base,'base distribution');cents(sum(s.schedule,'excise'),t.excise.total,'excise distribution');}
 }
}
// Transfer snapshot preserves values, escaped free text, selected frequency and full schedule.
d=clone(base);d.make='A "quote" \\ slash\nline';
const snapshot=JSON.parse(run(`local d=${literal(d)};local o=Finance.calculate(d);return Finance.json(Finance.snapshot(d,o,'loan_weekly'))`));assert.equal(snapshot.inputs.make,d.make);assert.equal(snapshot.contract_mapping_status,'review_required');assert.equal(snapshot.payment.count,260);assert.equal(snapshot.payment.schedule.length,260);
console.log('PASS: independent fixtures, 120 mixed-deal accounting/schedule cases, bi-weekly counts/dates/PMT, timing, fee splitting, negative equity, tax allocation, excise, zero APR, validation and snapshot serialization.');

// Execute the exact deployed browser runtime without Node globals.
const html=fs.readFileSync('dist/index.html','utf8');const elements=new Map();
function attr(a,n){return a.match(new RegExp('\\b'+n+'="([^"]*)"'))?.[1];}
for(const match of html.matchAll(/<([a-z][a-z0-9]*)\b([^>]*\bid="([^"]+)"[^>]*)>/g)){
 const[,tag,attrs,id]=match;assert(!elements.has(id),'unique '+id);
 const el={id,value:attr(attrs,'value')||'',checked:/\bchecked\b/.test(attrs),hidden:/\bhidden\b/.test(attrs),disabled:/\bdisabled\b/.test(attrs),textContent:'',min:attr(attrs,'min'),max:attr(attrs,'max'),step:attr(attrs,'step'),events:{},output:/\bdata-output\b/.test(attrs),attributes:{},getAttribute(n){return this.attributes[n]??attr(attrs,n)},setAttribute(n,v){this.attributes[n]=v},checkValidity(){if(this.disabled)return true;const n=Number(this.value),step=Number(this.step);return this.value!==''&&Number.isFinite(n)&&n>=Number(this.min||0)&&n<=Number(this.max||Infinity)&&(!step||Math.abs((n-Number(this.min||0))/step-Math.round((n-Number(this.min||0))/step))<1e-5)},addEventListener(t,f){(this.events[t]||=[]).push(f)}};
 if(tag==='select'){const block=html.slice(match.index).match(/^[\s\S]*?<\/select>/)[0];const opts=[...block.matchAll(/<option\b([^>]*)>/g)];el.value=attr((opts.find(x=>/\bselected\b/.test(x[1]))||opts[0])[1],'value')}
 elements.set(id,el);
}
const node=id=>{assert(elements.has(id),'missing DOM '+id);return elements.get(id)};
const errors=[],downloads=[],listeners=new Map(),blobs=new Map();
class HTMLScriptElement{constructor(src,type='text/javascript'){this.tagName='SCRIPT';this.src=new URL(src,'https://test.local/').href;this.type=type;this.async=true}hasAttribute(){return false}dispatchEvent(e){errors.push(e.error||e.type);return true}}
const luaTag=new HTMLScriptElement('./calculator.lua','application/lua');
class HTMLDocument{constructor(){this.readyState='complete';this.location='https://test.local/';this.body={appendChild(){}}}getElementById(id){return node(id)}querySelectorAll(s){return s==='[data-output]'?[...elements.values()].filter(x=>x.output):[luaTag]}createElement(){return {click(){downloads.push({name:this.download,blob:blobs.get(this.href)})},remove(){}}}}
class TestURL extends URL{static createObjectURL(blob){const k='blob:'+blobs.size;blobs.set(k,blob);return k}static revokeObjectURL(){}}
const context=vm.createContext({document:new HTMLDocument(),HTMLDocument,HTMLScriptElement,URL:TestURL,Blob:class{constructor(parts,options){this.parts=parts;this.options=options}},TextEncoder,TextDecoder,console:{log(){},warn(){},error(...a){errors.push(a.join(' '))}},MutationObserver:class{observe(){}},ErrorEvent:class{constructor(t,o){Object.assign(this,o);this.type=t}},Event:class{constructor(t){this.type=t}},addEventListener(t,f){listeners.set(t,f)},dispatchEvent(e){errors.push(e.error||e.message||e.type);return true},setTimeout(){return 1},clearTimeout(){},print(){},fetch:async()=>{const b=fs.readFileSync('dist/calculator.lua');return {ok:true,arrayBuffer:async()=>b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength)}}});context.window=context;
vm.runInContext(fs.readFileSync('dist/startup.js','utf8'),context);vm.runInContext(fs.readFileSync('dist/vendor/fengari-web.js','utf8'),context);
const fire=(id,t='input')=>{for(const f of node(id).events[t]||[])f.call(node(id),{preventDefault(){}})};
const change=(id,v,t='input')=>{node(id).value=v;fire(id,t)};
(async()=>{
 await new Promise(r=>setImmediate(r));assert.deepEqual(errors,[]);assert.equal(node('status').textContent,'Updated live');assert.equal(node('runtime-warning').hidden,true);assert.equal(node('lease-monthly').textContent,'$410.99');assert.equal(node('loan-weekly').textContent,'$134.41');
 // A comparison cell selects the same scenario used by the ledger and export.
 assert.equal(node('lease-preview-table').hidden,false);assert.equal(node('loan-preview-table').hidden,false);
 assert.equal(node('lease-preview-title').textContent,'Monthly lease schedule');assert.equal(node('loan-preview-title').textContent,'Monthly loan schedule');
 assert.equal(node('lease-schedule-payment-1').textContent,'$410.99');assert.equal(node('loan-schedule-payment-1').textContent,'$583.71');
 assert.equal(node('lease-schedule-number-5').textContent,'36');assert.equal(node('loan-schedule-number-5').textContent,'60');assert.equal(node('loan-schedule-extra-5').textContent,'$0.00');
 assert.notEqual(node('lease-schedule-date-1').textContent,node('loan-schedule-date-1').textContent,'each preview keeps its own first-payment timing');
 assert.equal(node('select-lease-monthly').getAttribute('aria-pressed'),'true');
 fire('select-loan-biweekly','click');assert.equal(node('scenario').value,'loan_biweekly');assert.equal(node('select-loan-biweekly').getAttribute('aria-pressed'),'true');assert.equal(node('select-lease-monthly').getAttribute('aria-pressed'),'false');assert.equal(node('selected-payment').textContent,'$269.00');assert.equal(node('selected-scenario-name').textContent,'Bi-weekly loan');assert.match(node('selected-payment-count').textContent,/130 payments/);assert.equal(node('fees-input-summary').textContent,'Loan: $670.00 financed · $0.00 upfront');
 fire('export-json','click');assert.equal(JSON.parse(downloads.at(-1).blob.parts.join('')).selected_scenario,'loan_biweekly');
 assert.equal(node('lease-preview-title').textContent,'Bi-weekly lease schedule');assert.equal(node('loan-preview-title').textContent,'Bi-weekly loan schedule');
 assert.equal(node('lease-schedule-number-5').textContent,'78');assert.equal(node('loan-schedule-number-5').textContent,'130');
 assert.equal(node('lease-schedule-payment-1').textContent,'$189.69');assert.equal(node('loan-schedule-payment-1').textContent,'$269.00');
 for(const key of ['lease-monthly','lease-biweekly','lease-weekly','loan-monthly','loan-biweekly','loan-weekly']){fire('select-'+key,'click');assert.equal(node('scenario').value,key.replace('-','_'));assert.equal(node('select-'+key).getAttribute('aria-pressed'),'true');assert.equal(node('selected-payment').textContent,node(key).textContent);}
 change('doc','');assert.equal(node('fees-details').open,true);assert.equal(node('export-json').disabled,true);assert.equal(node('select-loan-weekly').disabled,true);assert.equal(node('lease-preview-table').hidden,true);assert.equal(node('loan-preview-table').hidden,true);assert.equal(node('loan-schedule-payment-1').textContent,'—');change('doc','495');assert.equal(node('select-loan-weekly').disabled,false);
 change('scenario','loan_weekly','change');fire('export-json','click');const j=JSON.parse(downloads.at(-1).blob.parts.join(''));assert.equal(j.selected_scenario,'loan_weekly');assert.equal(j.payment.count,260);assert.equal(j.loan.amount_financed,28450.94);assert.equal(j.inputs.tax_down,true);assert.equal(j.inputs.include_excise,false);
 fire('export-csv','click');assert.equal(downloads.at(-1).blob.parts.join('').split('\r\n').length,261);
 change('scenario','loan_biweekly','change');fire('export-json','click');const biJson=JSON.parse(downloads.at(-1).blob.parts.join(''));assert.equal(biJson.selected_scenario,'loan_biweekly');assert.equal(biJson.payment.frequency,26);assert.equal(biJson.payment.count,130);assert.equal(biJson.payment.schedule.length,130);assert.equal(biJson.payment.schedule.at(-1).balance,0);assert.match(biJson.assumptions.biweekly,/14 days/);assert.equal(biJson.engine_version,'2.1.0');
 fire('export-csv','click');assert.equal(downloads.at(-1).blob.parts.join('').split('\r\n').length,131);assert.equal(downloads.at(-1).name,'auto-use-loan_biweekly-schedule.csv');
 change('scenario','lease_biweekly','change');fire('export-json','click');const bl=JSON.parse(downloads.at(-1).blob.parts.join(''));assert.equal(bl.payment.count,78);assert.equal(bl.payment.frequency,26);assert.equal(node('lease-biweekly').textContent,'$189.69');
 // Preview rows are the exact schedule rows, including adjusted final payments.
 const currency=n=>new Intl.NumberFormat('en-US',{style:'currency',currency:'USD'}).format(n);
 for(const [kind,snapshot] of [['lease',bl],['loan',biJson]]){for(const [i,n] of [0,1,2,snapshot.payment.count-2,snapshot.payment.count-1].entries()){const row=snapshot.payment.schedule[n];assert.equal(node(kind+'-schedule-number-'+(i+1)).textContent,String(row.number));assert.equal(node(kind+'-schedule-date-'+(i+1)).textContent,row.date);assert.equal(node(kind+'-schedule-payment-'+(i+1)).textContent,currency(row.payment));assert.equal(node(kind+'-schedule-extra-'+(i+1)).textContent,currency(kind==='lease'?row.tax:row.balance));}}
 change('lease_term','15');assert.equal(node('lease-biweekly').textContent,'—');assert.equal(node('selected-error').hidden,false);assert.equal(node('export-json').disabled,true);assert.match(node('selected-error').textContent,/multiples of 6/);assert.match(node('lease-weekly').textContent,/^\$/);
 assert.equal(node('lease-preview-table').hidden,true);assert.equal(node('lease-preview-error').hidden,false);assert.match(node('lease-preview-error').textContent,/multiples of 6/);assert.equal(node('loan-preview-table').hidden,false);assert.equal(node('loan-schedule-number-5').textContent,'130');
 change('lease_term','36');assert.equal(node('selected-error').hidden,true);assert.equal(node('export-json').disabled,false);
 change('scenario','loan_biweekly','change');change('loan_term','15');assert.equal(node('select-loan-biweekly').disabled,true);assert.equal(node('loan-biweekly').textContent,'—');assert.equal(node('export-json').disabled,true);assert.match(node('loan-weekly').textContent,/^\$/);
 assert.equal(node('loan-preview-table').hidden,true);assert.equal(node('loan-preview-error').hidden,false);assert.equal(node('lease-preview-table').hidden,false);assert.equal(node('lease-schedule-number-5').textContent,'78');
 change('scenario','loan_weekly','change');assert.equal(node('export-json').disabled,false);change('loan_term','60');
 assert.equal(node('lease-preview-title').textContent,'Weekly lease schedule');assert.equal(node('loan-preview-title').textContent,'Weekly loan schedule');assert.equal(node('lease-schedule-number-5').textContent,'156');assert.equal(node('loan-schedule-number-5').textContent,'260');
 change('price','');assert.equal(node('lease-monthly').textContent,'—');assert.equal(node('loan-principal').textContent,'—');assert.equal(node('export-json').disabled,true);
 change('price','28000');change('service','1200');change('service_treatment','split','change');change('service_upfront','300');assert.equal(node('service_upfront').disabled,false);assert.equal(node('loan-principal').textContent,'$29,407.19');
 change('trade','10000');change('payoff','13000');change('prior_balance','500');assert.equal(node('trade-negative').textContent,'$3,000.00');assert.equal(node('trade-rolled').textContent,'$3,500.00');
 change('rate_mode','apr','change');assert.equal(Number(node('lease_rate').value),6);change('rate_mode','mf','change');assert.equal(Number(node('lease_rate').value),.0025);
 change('residual_mode','amount','change');assert.equal(Number(node('residual').value),17600);
 change('make','<img src=x onerror=alert(1)>');assert(node('vehicle-title').textContent.includes('<img'));
 fire('reset','click');assert.equal(node('trade_tax_credit').checked,true);assert.equal(node('include_excise').checked,false);assert.equal(node('service_treatment').value,'financed');assert.equal(node('service_upfront').disabled,true);assert.equal(node('status').textContent,'Updated live');assert.equal(node('select-lease-monthly').getAttribute('aria-pressed'),'true');assert.equal(node('selected-payment').textContent,'$410.99');
 console.log('PASS: packaged browser runtime starts, calculates six payments, selects comparison cells, reveals invalid collapsed inputs, switches scenarios, exports JSON/CSV, clears stale values, splits fees, carries debt, converts rates, resets and escapes vehicle text.');
})().catch(e=>{console.error(e);process.exitCode=1});

