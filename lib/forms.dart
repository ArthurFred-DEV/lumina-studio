part of 'main.dart';

String editing = '';
int? editingId;

String field(String id, String label,
        {dynamic initial = '',
        String type = 'text',
        String attrs = '',
        bool required = true}) =>
    '<label>$label<input type="$type" id="$id" value="${esc(initial)}" $attrs ${required ? "required" : ""}></label>';
String option(dynamic id, dynamic label, dynamic value) =>
    '<option value="${esc(id)}" ${id == value ? "selected" : ""}>${esc(label)}</option>';
String select(String id, String label, Map<dynamic, dynamic> values,
        dynamic current) =>
    '<label>$label<select id="$id" required>${values.entries.map((e) => option(e.key, e.value, current)).join()}</select></label>';

void authView() {
  final extras = registering
      ? field('salon', 'Nome do salão', attrs: 'maxlength="100"') +
          field('name', 'Responsável', attrs: 'maxlength="100"')
      : '';
  put('#app',
      '''<div class="auth"><section>${brand()}<h1>${registering ? 'Criar salão' : 'Boas-vindas'}</h1>
 <p>${registering ? 'Organize a agenda da sua equipe.' : 'Entre para administrar seu salão.'}</p>
 <form>$extras${field('email', 'E-mail', type: 'email', attrs: 'autocomplete="email" maxlength="254"')}
 ${field('password', 'Senha', type: 'password', attrs: 'minlength="8" autocomplete="${registering ? "new" : "current"}-password"')}
 <div id="auth-error" role="alert"></div>
 <button class="primary">${registering ? 'Criar conta' : 'Entrar'}</button>
 ${button('register', registering ? 'Já tenho uma conta' : 'Cadastrar meu salão')}</form></section></div>''');
}

String clientHistory(int id) {
  final history = rows(data, 'bookings')
      .where((b) => b['clientId'] == id)
      .toList()
    ..sort((a, b) =>
        ('${b['date']}${b['time']}').compareTo('${a['date']}${a['time']}'));
  if (history.isEmpty) return '';
  return '<details><summary>Histórico de atendimentos (${history.length})</summary>${history.map((b) => button("edit", "${b['date'].split('-').reversed.join('/')} · ${b['time']} · ${esc(lookup(data, 'services', b['serviceId'])['name'])} · ${statuses[b['status']]}", arg: "bookings/${b['id']}")).join()}</details>';
}

void edit(String kind, {int? id, int? staff, String? time}) {
  if (kind == 'bookings' && kinds.keys.any((k) => rows(data, k).isEmpty)) {
    toast('Complete os cadastros abaixo antes de agendar.');
    return;
  }
  editing = kind;
  editingId = id;
  final row = id == null ? <String, dynamic>{} : lookup(data, kind, id);
  final label = id == null
      ? actions[kind]!
      : switch (kind) {
          'clients' => 'Editar cliente',
          'services' => 'Editar serviço',
          'staff' => 'Editar profissional',
          _ => 'Editar agendamento'
        };
  String content = '';
  if (kind == 'bookings') {
    String entities(String type, String desc, dynamic initial) {
      final list = rows(data, type).toList()
        ..sort((a, b) => a['name'].compareTo(b['name']));
      return select(kinds[type]!, desc,
          {for (final r in list) r['id']: r['name']}, initial);
    }

    content = entities('clients', 'Cliente', row['clientId']) +
        entities('services', 'Serviço', row['serviceId']) +
        entities('staff', 'Profissional', row['staffId'] ?? staff ?? worker) +
        '<div class="pair">' +
        field('date', 'Data',
            type: 'date',
            initial: row['date'] ?? date,
            attrs: 'min="0001-01-01" max="9999-12-31"') +
        select(
            'time',
            'Início',
            {for (int m = 480; m < 1200; m += 15) hhmm(m): hhmm(m)},
            row['time'] ?? time ?? '09:00') +
        '</div>' +
        select('status', 'Situação', statuses, row['status'] ?? 'scheduled') +
        '<div id="preview"></div>';
  } else {
    content = field(
        'name', kind == 'services' ? 'Nome do serviço' : 'Nome completo',
        initial: row['name'] ?? '', attrs: 'maxlength="100"');
    if (kind == 'clients') {
      content += field('phone', 'Telefone (opcional)',
          type: 'tel',
          initial: row['phone'] ?? '',
          attrs: 'maxlength="32"',
          required: false);
      if (id != null) content += clientHistory(id);
    } else if (kind == 'staff') {
      content += field('role', 'Função',
          initial: row['role'] ?? '', attrs: 'maxlength="80"');
    } else {
      content += select(
          'minutes',
          'Duração',
          {for (var i = 15; i <= 240; i += 15) i: '$i min'},
          row['minutes'] ?? 60);
      content += field('price', 'Preço (R\$)',
          attrs: 'inputmode="decimal" maxlength="9" placeholder="120,00"',
          initial: id == null
              ? ''
              : (row['priceCents'] / 100)
                  .toStringAsFixed(2)
                  .replaceAll('.', ','));
    }
  }
  put('dialog',
      '''<div class="line"><h2 id="dialog-title">$label</h2>${button('close', icon('close'), hint: 'Fechar')}</div>
 <form>$content<div id="issue" role="alert"></div><div class="controls">
 ${id == null ? '' : button("delete", "Excluir", css: 'danger')}
 ${button('close', 'Voltar', css: 'outline')}<button class="primary" id="save">Salvar</button></div></form>''');
  if (kind == 'bookings') preview();
  if (!modal.open) modal.showModal();
  modal.scrollTop = 0;
}

Row booking() => {
      'staffId': getId('staffId'),
      'serviceId': getId('serviceId'),
      'clientId': getId('clientId'),
      'date': getValue('date'),
      'time': getValue('time'),
      'status': getValue('status')
    };

void preview() {
  final input = booking();
  final original =
      editingId == null ? null : lookup(data, 'bookings', editingId!);
  final source = original != null && original['serviceId'] == input['serviceId']
      ? original
      : lookup(data, 'services', input['serviceId']);
  final end = minutes(input['time']) + source['minutes'];
  final overlap = conflicts(rows(data, 'bookings'),
      {...input, 'minutes': source['minutes'], 'id': editingId});
  final problem = end > 1200
      ? 'O atendimento deve terminar até as 20:00.'
      : overlap
          ? 'Horário ocupado. Escolha outro horário ou profissional.'
          : '';
  q('#issue').textContent = problem;
  (q('#save') as HTMLButtonElement).disabled = problem.isNotEmpty;
  q('#preview').textContent =
      '${source['minutes']} min · Término às ${hhmm(end.toInt())} · ${money(source['priceCents'])}';
}

int readPrice(String raw) {
  if (!RegExp(r'^\d{1,6}([,.]\d{1,2})?$').hasMatch(raw))
    throw const FormatException('Informe o preço como 120,00.');
  final parts = raw.split(RegExp('[,.]'));
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

Future<void> submit() async {
  if (!modal.open) {
    await store.request('POST', registering ? 'register' : 'login', {
      'email': getValue('email').trim(),
      'password': getValue('password'),
      if (registering) 'salon': getValue('salon').trim(),
      if (registering) 'name': getValue('name').trim()
    });
    await load();
    return;
  }
  final Row changes = editing == 'bookings'
      ? booking()
      : {
          'name': getValue('name').trim(),
          if (editing == 'clients') 'phone': getValue('phone').trim(),
          if (editing == 'staff') 'role': getValue('role').trim(),
          if (editing == 'services') ...{
            'minutes': getId('minutes'),
            'priceCents': readPrice(getValue('price').trim())
          }
        };
  await store.save(editing, editingId, changes);
  if (editing == 'bookings') {
    selected = DateTime.parse(changes['date']);
    if (worker != null) worker = changes['staffId'];
  }
  query = '';
  modal.close();
  render();
  toast('Alterações salvas.');
}
