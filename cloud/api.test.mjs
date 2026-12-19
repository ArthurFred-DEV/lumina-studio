import {test} from 'node:test';
import assert from 'node:assert/strict';
import {api} from './api.mjs';
import {localDb} from './sqlite.mjs';

const origin = 'https://example.test';
const profile = {name:'Lia', salon:'Studio de teste'};
const product = {name:'Escova',minutes:60,priceCents:10500};
const slot = {clientId:1,staffId:1,serviceId:1,date:'2028-02-29',time:'09:00',status:'scheduled'};
function session(db = localDb(), owner='a') {
  let revision;
  return async function call(route='state', payload, status=200, method=payload?'POST':'GET', from=origin) {
    const headers = {origin:from, 'content-type':'application/json', 'if-match':'"'+revision+'"'};
    if (owner) headers['oai-authenticated-user-id']=owner;
    const response = await api(new Request(origin+'/api/'+route, {method, headers,
      body:payload && JSON.stringify(payload)}),db);
    const result = await response.json();
    assert.equal(response.status, status, route + ' ' + JSON.stringify(result));
    if (result.revision) revision=result.revision;
    return result;
  };
}
async function setup(db=localDb()) {
  const a = session(db);
  await a('register',profile);
  await a('clients',{name:'Joana',phone:''});
  await a('services',product);
  return a;
}
test('private identity, same origin and no duplicate onboarding',async()=>{
  const db=localDb(),a=session(db);
  await session(db,'')('state',null,401);
  await a('register',profile,403,'POST','https://wrong.test');
  assert.equal((await a()).onboarding,true);
  await a('register',profile);
  await a('register',profile,409);
  assert.equal((await a()).staff.length,1);
});
test('a different owner cannot read, reference, edit or delete these records',async()=>{
  const db=localDb(),a=await setup(db),b=session(db,'b');
  await b('register',profile);
  assert.deepEqual((await b()).clients,[]);
  await b('clients/1',{name:'B',phone:'1'},404,'PUT');
  await b('clients/1',null,404,'DELETE');
  await b('bookings',slot,400);
  assert.equal((await a()).clients[0].name,'Joana');
});
test('business hours, time steps, calendar and money checked on the server',async()=>{
  const a=await setup();
  for (const change of [{date:'2027-02-29'},{time:'08:77'},{time:'19:15'},{time:'07:45'},{status:'other'},{time:'10:05'}]) {
    await a('bookings',{...slot,...change},400);
  }
  for(const change of [{priceCents:-1},{priceCents:2.3},{minutes:31},{minutes:300}]) {
    await a('services',{...product,...change},400);
  }
  assert.equal((await a()).bookings.length,0);
});
test('appointment snapshot, overlap, adjacent slots, linked deletions and cancellation',async()=>{
  const a=await setup();
  await a('bookings',{...slot,minutes:1,priceCents:1});
  await a('bookings',{...slot,time:'09:45'},409);
  await a('bookings',{...slot,time:'10:00'});
  await a('services/1',{...product,priceCents:4000, minutes:30},200,'PUT');
  const state=await a('bookings/1',{...slot,status:'completed'},200,'PUT');
  assert.equal(state.bookings[0].priceCents,10500);
  assert.equal(state.bookings[0].minutes,60);
  await a('clients/1',null,409,'DELETE');
  await a('bookings/1',{...slot,status:'cancelled'},200,'PUT');
  await a('bookings',slot);
  await a('bookings/3',null,200,'DELETE');
  assert.equal((await a()).bookings.length,2);
});
test('two concurrent writers and a stale tab cannot both book',async()=>{
  const db=localDb(),a=await setup(db),b=session(db),c=session(db);
  await b(); await c();
  const writes=await Promise.allSettled([a('bookings',slot),b('bookings',slot)]);
  assert.equal(writes.filter(x=>x.status==='fulfilled').length,1);
  assert.match(writes.find(x=>x.status==='rejected').reason.message,/outra janela/);
  await c('bookings',{...slot,time:'11:00'},409);
  assert.equal((await a()).bookings.length,1);
});
test('CRUD for staff, clients and services',async()=>{
  const call=await setup();
  await call('staff',{name:'Ari',role:'Manicure'});
  await call('staff/2',{name:'Ari',role:'Colorista'},200,'PUT');
  await call('clients/1',{name:'Joana',phone:'123'},200,'PUT');
  assert.equal((await call()).staff[1].role,'Colorista');
  for (const path of ['staff/2','clients/1','services/1']) await call(path,null,200,'DELETE');
  assert.deepEqual((await call()).clients,[]);
});


test('database probe is reversible before and after setup', async () => {
  const db=localDb(), a=session(db);
  assert.equal((await a('check',{})).ok,true);
  assert.equal((await a()).onboarding,true);
  await a('register',profile);
  await a('check',{});
  assert.equal((await a()).revision,1);
  const [count]=await db.batch([db.prepare('SELECT count(*) AS n FROM studios').bind()]);
  assert.equal(count.results[0].n,1);
});
test('restoring a complete snapshot preserves links and allows undoing the restore',async()=>{
  const db=localDb(),a=await setup(db),b=session(db,'b');
  await b('register',{...profile,name:'Bia'});
  const before=await a('bookings',slot);
  await a('profile',{name:'Lia P.',salon:'Studio 2'},200,'PUT');
  await a('bookings/1',null,200,'DELETE');
  await a('clients/1',null,200,'DELETE');
  const recent=await a();
  await b('restore',{revision:before.revision},409);
  const restored=await a('restore',{revision:before.revision});
  assert.equal(restored.name,profile.name);
  for(const key of ['clients','staff','services','bookings']) assert.deepEqual(restored[key],before[key]);
  assert.equal((await b()).name,'Bia');
  const reversed=await a('restore',{revision:recent.revision});
  assert.equal(reversed.name,'Lia P.');
  assert.equal(reversed.clients.length,0);
  assert.equal(reversed.bookings.length,0);
});
test('ten checkpoints per account; owner and payload never returned and invalid input does not consume a slot',async()=>{
  const a=await setup();
  for(let i=0;i<12;i++) await a('clients/1',{name:'Joana',phone:String(i)},200,'PUT');
  await a('profile',{name:'',salon:'X'},400,'PUT');
  const state=await a();
  assert.equal(state.history.length,10);
  assert.deepEqual(Object.keys(state.history[0]).sort(),['reason','revision','savedAt']);
  assert.equal(state.history[0].revision,state.revision-1);
  await a('restore',{revision:1},409);
});
