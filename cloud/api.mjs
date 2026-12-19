const fields = {
  clients: ['name', 'phone'],
  staff: ['name', 'role'],
  services: ['name', 'minutes', 'priceCents'],
  bookings: ['staffId', 'serviceId', 'clientId', 'date', 'time', 'status', 'minutes', 'priceCents']
};
const linked = { clients: 'clientId', staff: 'staffId', services: 'serviceId' };
const stale = 'A agenda mudou em outra janela. Feche este formulário, atualize e confira os dados antes de salvar.';
const json = (value, status = 200) => Response.json(value, {status, headers: {
  'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff'
}});
function ensure(ok, message = 'Confira os dados informados.', status = 400) {
  if (!ok) throw json({error: message}, status);
}
function label(value, limit = 100, required = true) {
  ensure(typeof value === 'string' && value.length <= limit && !/[\u0000-\u001f]/.test(value));
  ensure(!required || value.trim().length, 'Preencha os campos obrigatórios.');
  return value.trim();
}
async function body(request) {
  ensure(request.headers.get('content-type')?.split(';')[0].trim() === 'application/json', 'Envie JSON.', 415);
  ensure(Number(request.headers.get('content-length')) <= 8192, 'Conteúdo muito grande.', 413);
  const raw = await request.text();
  ensure(raw.length <= 8192, 'Conteúdo muito grande.', 413);
  let value;
  try { value = JSON.parse(raw); } catch { ensure(false); }
  ensure(value && typeof value === 'object' && !Array.isArray(value));
  return value;
}
async function snapshot(db, owner) {
  const tables = Object.keys(fields);
  const statements = ['SELECT salon,name,revision FROM studios WHERE owner=?',
    'SELECT revision,savedAt,reason FROM checkpoints WHERE owner=? ORDER BY revision DESC LIMIT 10',
    ...tables.map(table => 'SELECT id,' + fields[table].join() + ' FROM ' + table + ' WHERE owner=? ORDER BY id')];
  const [studio, history, ...rest] = await db.batch(statements.map(sql => db.prepare(sql).bind(owner)));
  if (!studio.results.length) return { onboarding: true };
  return Object.assign({history: history.results}, studio.results[0], Object.fromEntries(tables.map((key, i) => [key, rest[i].results])));
}
const minutesOf = time => Number(time.slice(0, 2))*60 + Number(time.slice(3));
function validate(table, input, state, before) {
  if (table !== 'bookings') {
    const name = label(input.name);
    if (table === 'staff') return {name, role: label(input.role, 80)};
    if (table === 'clients') return {name, phone: label(input.phone, 32, false)};
    const {minutes, priceCents} = input;
    ensure(Number.isInteger(minutes) && minutes >= 15 && minutes <= 240 && minutes % 15 === 0,
      'Escolha uma duração de 15 a 240 minutos.');
    ensure(Number.isInteger(priceCents) && priceCents >= 0 && priceCents <= 99999999, 'Confira o preço.');
    return {name, minutes, priceCents};
  }
  const {staffId, serviceId, clientId, date, time, status} = input;
  for (const [key, column] of Object.entries(linked)) {
    ensure(state[key].some(row => row.id === input[column]), 'Selecione os cadastros do seu salão.');
  }
  const {minutes, priceCents} = before?.serviceId === serviceId
    ? before : state.services.find(item => item.id === serviceId);
  ensure(typeof date === 'string' && /^\d{4}-\d\d-\d\d$/.test(date) && !date.startsWith('0000') &&
    Number.isFinite(Date.parse(date)) && new Date(date).toISOString().slice(0, 10) === date, 'Confira a data.');
  ensure(typeof time === 'string' && /^(0[89]|1\d):(00|15|30|45)$/.test(time), 'Escolha um horário válido.');
  ensure(['scheduled','completed','cancelled'].includes(status));
  const start = minutesOf(time);
  ensure(start + minutes <= 1200, 'O atendimento deve terminar até as 20:00.');
  if (status !== 'cancelled') {
    ensure(!state.bookings.some(b => b.id !== before?.id && b.date === date && b.staffId === staffId &&
      b.status !== 'cancelled' && start < minutesOf(b.time) + b.minutes && minutesOf(b.time) < start + minutes),
      'Este profissional já tem um atendimento nesse horário.', 409);
  }
  return {staffId, serviceId, clientId, date, time, status, minutes, priceCents};
}

// Every statement is conditional on a unique token acquired by this transaction.
// A stale tab can neither create a backup nor overwrite a newer booking.
const guard = 'EXISTS (SELECT 1 FROM studios WHERE owner=? AND operation=?)';
async function commit(db, owner, state, token, reason, writes) {
  const {history, ...data} = state;
  const payload = JSON.stringify(data);
  ensure(new TextEncoder().encode(payload).length <= 1750000,
    'Limite de histórico atingido. Exporte os dados e solicite a migração do acervo.', 413);
  const claim = db.prepare('UPDATE studios SET revision=revision+1, operation=?, updated=CURRENT_TIMESTAMP WHERE owner=? AND revision=?')
    .bind(token, owner, state.revision);
  const save = db.prepare('INSERT INTO checkpoints(owner,revision,reason,payload) SELECT ?,?,?,? WHERE '+guard)
    .bind(owner, state.revision, reason, payload, owner, token);
  const trim = db.prepare('DELETE FROM checkpoints WHERE owner=? AND revision<=? AND '+guard)
    .bind(owner, state.revision-10, owner, token);
  const [claimed] = await db.batch([claim, save, ...writes, trim]);
  ensure(claimed.meta.changes === 1, stale, 409);
}

function profileWrite(db, owner, token, data) {
  return db.prepare('UPDATE studios SET salon=?, name=? WHERE owner=? AND operation=?')
    .bind(label(data.salon), label(data.name), owner, token);
}

async function restore(db, owner, state, revision) {
  ensure(Number.isSafeInteger(revision) && state.history.some(item => item.revision === revision),
    'Esta versão não está mais disponível. Atualize o salão.', 409);
  const token = crypto.randomUUID();
  // Only server-created snapshots owned by this account are accepted.
  const [result] = await db.batch([db.prepare('SELECT payload FROM checkpoints WHERE owner=? AND revision=?').bind(owner,revision)]);
  ensure(result.results.length === 1, stale, 409);
  const checkpoint = JSON.parse(result.results[0].payload);
  const writes = [profileWrite(db,owner,token,checkpoint)];
  const tables = Object.keys(fields);
  for (const table of [...tables].reverse()) {
    writes.push(db.prepare('DELETE FROM '+table+' WHERE owner=? AND '+guard).bind(owner,owner,token));
  }
  for (const table of tables) {
    const columns = ['id',...fields[table]];
    const values = columns.map(c => "json_extract(value,'$."+c+"')").join();
    const sql = 'INSERT INTO '+table+'(owner,'+columns.join()+') SELECT ?,'+values+' FROM json_each(?) WHERE '+guard;
    writes.push(db.prepare(sql).bind(owner,JSON.stringify(checkpoint[table]),owner,token));
  }
  await commit(db,owner,state,token,'restaurar a versão '+revision,writes);
}

// Probe a synthetic key inside one atomic batch. No business data is changed.
async function checkConnection(db) {
  const probe = 'diagnostic-' + crypto.randomUUID();
  const [,read,removed] = await db.batch([
    db.prepare('INSERT INTO studios(owner,salon,name,operation) VALUES(?,?,?,?)').bind(probe,'Teste','Teste',probe),
    db.prepare('SELECT revision FROM studios WHERE owner=? AND operation=?').bind(probe,probe),
    db.prepare('DELETE FROM studios WHERE owner=? AND operation=?').bind(probe,probe)
  ]);
  ensure(read.results[0]?.revision === 1 && removed.meta.changes === 1, 'Teste inconclusivo.', 503);
  return json({ok:true});
}

async function mutate(db, owner, state, table, id, input) {
  const before = state[table].find(row => row.id === id);
  ensure(!id || before, 'Registro indisponível.', 404);
  const token = crypto.randomUUID();
  let write;
  // SQL identifiers are restricted to the literal route and column allowlists.
  if (!input) {
    ensure(table === 'bookings' || !state.bookings.some(b => b[linked[table]] === id),
      'Há atendimentos vinculados. Mantenha este cadastro para preservar o histórico.', 409);
    write = db.prepare('DELETE FROM ' + table + ' WHERE owner=? AND id=? AND ' + guard)
      .bind(owner, id, owner, token);
  } else {
    const row = validate(table, input, state, before);
    const cols = fields[table];
    const values = cols.map(k => row[k]);
    write = id
      ? db.prepare('UPDATE ' + table + ' SET ' + cols.map(c => c+'=?').join() + ' WHERE owner=? AND id=? AND ' + guard)
        .bind(...values, owner, id, owner, token)
      : db.prepare('INSERT INTO ' + table + '(owner,' + cols.join() + ') SELECT ?,' + cols.map(() => '?').join() + ' WHERE ' + guard)
        .bind(owner, ...values, owner, token);
  }
  const entity = {staff:'profissional',services:'serviço',clients:'cliente',bookings:'agendamento'}[table];
  await commit(db,owner,state,token,(!input?'excluir':id?'editar':'criar')+' '+entity,[write]);
}
export async function api(request, db) {
  try {
    const owner = request.headers.get('oai-authenticated-user-id')?.trim();
    ensure(owner, 'Entre com a sua conta para continuar.', 401);
    const url = new URL(request.url);
    const route = url.pathname.slice(5);
    const method = request.method;
    if (method === 'GET' && route === 'state') return json(await snapshot(db, owner));
    ensure(['POST','PUT','DELETE'].includes(method), 'Método indisponível.', 405);
    ensure(request.headers.get('origin') === url.origin, 'Origem inválida.', 403);
    if (route === 'check' && method === 'POST') return await checkConnection(db);
    if (route === 'register' && method === 'POST') {
      const {salon, name} = await body(request);
      const token = crypto.randomUUID();
      const [inserted] = await db.batch([
        db.prepare('INSERT OR IGNORE INTO studios(owner,salon,name,operation) VALUES (?,?,?,?)')
          .bind(owner, label(salon), label(name), token),
        db.prepare("INSERT INTO staff(owner,name,role) SELECT owner,name,'Profissional' FROM studios WHERE owner=? AND operation=?")
          .bind(owner, token)
      ]);
      ensure(inserted.meta.changes === 1, 'Salão já cadastrado. Atualize a página.', 409);
    } else {
      const match = /^(clients|staff|services|bookings)(?:\/([1-9]\d{0,14}))?$/.exec(route);
      const state = await snapshot(db, owner);
      ensure(!state.onboarding, 'Crie seu salão primeiro.', 409);
      ensure(request.headers.get('if-match') === '"' + state.revision + '"', stale, 409);
      if (route === 'restore' && method === 'POST') {
        await restore(db,owner,state,(await body(request)).revision);
      } else if (route === 'profile' && method === 'PUT') {
        const token=crypto.randomUUID();
        await commit(db,owner,state,token,'editar o salão',[profileWrite(db,owner,token,await body(request))]);
      } else {
        ensure(match && (method === 'POST') === !match[2], 'Endereço inválido.', 404);
        await mutate(db, owner, state, match[1], Number(match[2] || 0), method === 'DELETE' ? null : await body(request));
      }
    }
    return json(await snapshot(db, owner));
  } catch (err) {
    if (err instanceof Response) return err;
    console.error('Falha de persistência no Lúmina', err?.name);
    return json({error:'Não foi possível confirmar a operação. Atualize a agenda antes de tentar novamente.'}, 500);
  }
}
