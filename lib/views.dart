part of 'main.dart';

const sections = {
  'bookings': 'Agenda',
  'clients': 'Clientes',
  'staff': 'Equipe',
  'services': 'Serviços',
  'finance': 'Financeiro'
};
const actions = {
  'bookings': 'Novo agendamento',
  'clients': 'Novo cliente',
  'staff': 'Novo profissional',
  'services': 'Novo serviço'
};
const months = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro'
];
const weekdays = [
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo'
];
const icons = {
  'bookings':
      'M4 5H20V21H4Z M8 3V7 M16 3V7 M4 10H20 M8 14H10 M14 14H16 M8 17H10',
  'clients': 'M15 8A4 4 0 1 1 7 8A4 4 0 1 1 15 8 M3 21V19Q3 15 11 15T19 19V21',
  'staff':
      'M13 8A4 4 0 1 1 5 8A4 4 0 1 1 13 8 M2 20V19Q2 15 9 15T16 19V20 M16 5Q22 8 16 11 M18 15Q22 16 22 20',
  'services':
      'M8 14L20 3 M8 10L20 21 M5 4A3 3 0 1 0 5 10A3 3 0 1 0 5 4M5 14A3 3 0 1 0 5 20A3 3 0 1 0 5 14',
  'finance': 'M3 3V21H22 M7 16V12 M12 16V6 M17 16V10',
  'refresh': 'M4 5V11H10 M4 11A8 8 0 1 1 6 18',
  'logout': 'M10 4H4V20H10 M8 12H21 M16 7L21 12L16 17',
  'left': 'M15 5L8 12L15 19',
  'right': 'M9 5L16 12L9 19',
  'plus': 'M4 12H20 M12 4V20',
  'close': 'M5 5L19 19 M19 5L5 19',
  'csv': 'M12 3V16 M7 11L12 16L17 11 M3 16V21H21V16',
  'search': 'M17 10A7 7 0 1 1 3 10A7 7 0 1 1 17 10 M15 15L21 21',
  'list': 'M4 6H5 M9 6H21 M4 12H5 M9 12H21 M4 18H5 M9 18H21',
  'grid': 'M3 4H21V20H3Z M9 4V20 M15 4V20 M3 10H21',
  'check': 'M4 12L10 18L20 6'
};

String icon(String name) =>
    '<svg class="icon" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="${icons[name]}"/></svg>';
String button(String action, String label,
        {String arg = '', String css = '', String hint = ''}) =>
    '<button type="button" class="$css" data-action="$action" data-value="${esc(arg)}" ${hint.isEmpty ? "" : 'aria-label="${esc(hint)}" title="${esc(hint)}"'}>$label</button>';
String initials(String name) => esc(name
    .trim()
    .split(RegExp(r'\s+'))
    .where((v) => v.isNotEmpty)
    .take(2)
    .map((v) => String.fromCharCode(v.runes.first))
    .join()
    .toUpperCase());
String brand() =>
    '<div class="brand"><img src="mark.svg" width="39" alt=""><div>Lúmina<span>STUDIO</span></div></div>';
String person(Row row, String description, {int tone = 0}) =>
    '<div class="person"><b class="avatar c$tone">${initials(row["name"])}</b><div><strong>${esc(row["name"])}</strong><small>${esc(description)}</small></div></div>';
String tone(int id) => 'c${(id - 1) % 4}';

String signout() =>
    '<a href="/signout-with-chatgpt?return_to=/" target="_top">Sair</a>';

String week() {
  final dates = List.generate(
      7,
      (i) => DateTime(selected.year, selected.month,
          selected.day - selected.weekday + 1 + i));
  final visible = rows(data, 'bookings').where((b) =>
      b['status'] != 'cancelled' && (worker == null || b['staffId'] == worker));
  return '<div class="week">' +
      dates.map((d) {
        final value = iso(d);
        final count = visible.where((b) => b["date"] == value).length;
        final day = weekdays[d.weekday - 1].substring(0, 3);
        return button('pick',
            '<span>$day</span><strong>${pad(d.day)}</strong><i>${count == 0 ? "" : count}</i>',
            css:
                '${value == date ? "chosen" : ""} ${value == iso(DateTime.now()) ? "today" : ""}',
            arg: value,
            hint: '${weekdays[d.weekday - 1]}, ${d.day} · $count atendimentos');
      }).join() +
      '</div>';
}

String appointments(List<Row> slots) {
  if (slots.isEmpty)
    return '<section class="empty"><h2>Dia livre</h2><p>Não há agendamentos para esta seleção.</p></section>';
  return '<section class="appointments">' +
      slots.map((b) {
        final t = b['time'];
        final staff = lookup(data, "staff", b["staffId"]);
        final client = lookup(data, "clients", b["clientId"]);
        final service = lookup(data, "services", b["serviceId"]);
        final end = hhmm(minutes(t) + b['minutes'] as int);
        return button(
            "edit",
            '''<time>$t<small>$end</small></time><div><strong>${esc(client['name'])}</strong>
      <small>${esc(service['name'])} · ${esc(staff['name'])}</small></div>
      ${b['status'] == 'completed' ? '<i aria-label="Concluído">${icon("check")}</i>' : icon("right")}''',
            arg: 'bookings/${b["id"]}',
            css: 'appointment ${tone(b["staffId"])}');
      }).join() +
      '</section>';
}

void render() {
  final primary = page == 'finance'
      ? button('csv', '${icon("csv")}Exportar CSV', css: 'primary')
      : button('new', '${icon("plus")}${actions[page]}',
          arg: page, css: 'primary');
  final nav = sections.entries
      .map((e) => button('page', '${icon(e.key)}${e.value}',
          arg: e.key, css: page == e.key ? 'active' : ''))
      .join();
  final owner = person({'name': data['name']}, 'Administração');
  final note = demo
      ? '<div class="demo"><strong>Demonstração</strong><small>Use dados fictícios. As alterações ficam neste navegador.</small>${button("reset", "Restaurar exemplo")}</div>'
      : '';
  final art = '<div class="art"><img src="atelier.svg" alt=""></div>';
  final end = demo
      ? ''
      : hosted
          ? signout()
          : button('logout', icon('logout'), hint: 'Sair');
  final body = switch (page) {
    'bookings' => agenda(),
    'finance' => finance(),
    _ => directory(),
  };
  put('#app', '''
 <aside>${brand()}<nav>$nav</nav>$art$note<div class="user">$owner$end</div></aside>
 <main>
 <header><div class="head-title"><div class="salon">${esc(data["salon"])} ${demo ? '<span>Demo local</span>' : hosted ? button("settings", "Meu salão", css: "settings") : ''}</div>
 <h1>${sections[page]}</h1></div><div class="controls">${button('refresh', icon('refresh'), hint: 'Atualizar', css: 'outline')}$primary</div></header>
 $body
 <footer>${demo ? 'Demonstração local · use somente dados fictícios. ${button("reset", "Restaurar")}' : hosted ? signout() : button('logout', 'Sair da conta')}${hosted ? '<div class="footer-tools">${button("settings", "Meu salão e histórico")}${button("backup", "Exportar dados")}</div>' : '<a href="https://github.com/ArthurFred-DEV/lumina-studio" target="_blank" rel="noopener">GitHub</a>'}</footer>
 </main>''');
}

String dateBar({bool monthlyView = false}) {
  final monthName = months[selected.month - 1];
  final caption = monthlyView
      ? '$monthName de ${selected.year}'
      : '${weekdays[selected.weekday - 1]}, ${selected.day} de ${monthName.toLowerCase()}';
  return '''<div class="dates">${button('date', icon('left'), arg: '-1', hint: 'Anterior')}${button('date', icon('right'), arg: '1', hint: 'Próximo')}
 <label class="date-label">$caption ${icon('bookings')}<input aria-label="Ir para data" type="date" id="selected" value="$date" min="0001-01-01" max="9999-12-31"></label>
 ${button('date', monthlyView ? 'Mês atual' : 'Hoje', arg: 'today', css: 'outline')}</div>''';
}

String agenda() {
  final team = rows(data, 'staff')..sort((a, b) => a['id'].compareTo(b['id']));
  if (!team.any((e) => e['id'] == worker)) worker = null;
  final list = team.where((s) => worker == null || s['id'] == worker).toList();
  final today = rows(data, 'bookings')
      .where((b) =>
          b['date'] == date && (worker == null || b['staffId'] == worker))
      .toList()
    ..sort((a, b) => a['time'].compareTo(b['time']));
  final cancelled = today.where((b) => b['status'] == 'cancelled');
  final slots = today.where((b) => b['status'] != 'cancelled').toList();
  final done = slots.where((b) => b['status'] == 'completed').length;
  final summary =
      '<div class="summary"><span>${slots.length} no dia</span><span>$done ${done == 1 ? "concluído" : "concluídos"}</span><span>${slots.length - done} ${slots.length - done == 1 ? "agendado" : "agendados"}</span></div>';
  final filter =
      '<select id="worker" aria-label="Filtrar profissional"><option value="">Toda a equipe</option>${team.map((r) => option(r["id"], r["name"], worker)).join()}</select>';
  final missing = kinds.keys.where((k) => rows(data, k).isEmpty);
  if (missing.isNotEmpty) {
    return '''<section class="empty welcome"><img src="atelier.svg" alt=""><h2>Prepare o primeiro atendimento</h2>
   <p>Inclua os cadastros que faltam. Depois, escolha um horário na agenda.</p>
   <div class="controls">${missing.map((k) => button('new', actions[k]!, arg: k, css: 'outline')).join()}</div></section>''';
  }
  final hours = List.generate(12, (i) => '<div>${pad(i + 8)}:00</div>').join();
  String lane(Row s) {
    final id = s['id'] as int;
    final ticks = List.generate(
        12,
        (i) => button('slot', '<span>+ ${pad(i + 8)}:00</span>',
            arg: '$id/${pad(i + 8)}:00',
            css: 'slot',
            hint: 'Reservar às ${i + 8}h')).join();
    final items = slots.where((b) => b['staffId'] == id).map((b) {
      final time = b['time'] as String;
      final start = minutes(time);
      final duration = b['minutes'] as int;
      final name = esc(lookup(data, 'clients', b['clientId'])['name']);
      final service = esc(lookup(data, 'services', b['serviceId'])['name']);
      final end = hhmm(start + duration);
      final complete = b['status'] == 'completed';
      return '''<button class="event ${tone(id)} ${duration <= 15 ? 'tiny' : duration < 60 ? 'short' : ''}" data-action="edit" data-value="bookings/${b['id']}" style="top:calc(${(start - 480) / 60} * var(--hour) + 1px);height:calc(${duration / 60} * var(--hour) - 2px)" title="$name · $service · $time–$end · ${statuses[b['status']]}">
   <strong>$name</strong><small>$service</small><span>$time – $end</span>${complete ? '<i aria-label="Concluído">${icon("check")}</i>' : ''}</button>''';
    }).join();
    return '<div class="lane"><div class="lane-title">${person(s, s["role"], tone: (id - 1) % 4)}</div><div class="hours">$ticks$items</div></div>';
  }

  final cancelledRows = cancelled
      .map((b) => button('edit',
          '${b["time"]} · ${esc(lookup(data, "clients", b["clientId"])["name"])} · ${esc(lookup(data, "staff", b["staffId"])["name"])}',
          arg: 'bookings/${b["id"]}'))
      .join();
  final toggle =
      '<div class="switch">${button("layout", icon("grid"), hint: "Grade de horários", arg: "grid", css: useList ? "" : "active")}${button("layout", icon("list"), hint: "Lista do dia", arg: "list", css: useList ? "active" : "")}</div>';
  final grid =
      '''<section class="calendar"><div class="tracks" style="--cols:${list.length}"><div class="labels"><div class="lane-title">Hora</div>$hours</div>${list.map(lane).join()}</div></section>''';
  return '''<div class="toolbar">${dateBar()}<div class="filters">$filter$toggle</div></div>
 ${week()}$summary
 ${useList ? appointments(slots) : grid}
 ${cancelled.isNotEmpty ? '<details><summary>Cancelados (${cancelled.length})</summary>$cancelledRows</details>' : ''}''';
}

String directory() =>
    '''<div class="toolbar"><label class="search">${icon('search')}<input type="search" id="find" value="${esc(query)}" placeholder="Buscar por nome" aria-label="Buscar por nome"></label>${rows(data, page).length} registros</div><section id="directory">${directoryRows()}</section>''';

String directoryRows() {
  final result = rows(data, page)
      .where((r) => r['name']
          .toString()
          .toLowerCase()
          .contains(query.trim().toLowerCase()))
      .toList()
    ..sort((a, b) => a['name'].compareTo(b['name']));
  if (result.isEmpty)
    return '<div class="empty">Nenhum registro encontrado.</div>';
  return result.map((r) {
    final linked = rows(data, 'bookings')
        .where((b) => b[kinds[page]] == r['id'] && b['status'] != 'cancelled')
        .length;
    final sub = switch (page) {
      'staff' => r['role'],
      'clients' => r['phone'] == '' ? 'Sem telefone' : r['phone'],
      _ => '${r['minutes']} minutos',
    };
    final extra =
        page == 'services' ? money(r['priceCents']) : '$linked atendimentos';
    return button('edit',
        '${person(r, sub, tone: ((r["id"] as int) - 1) % 4)}<span>$extra</span>${icon("right")}',
        css: 'record', arg: '$page/${r["id"]}');
  }).join();
}

String finance() {
  final m = monthly(data, month);
  String stat(String name, int value, String caption) =>
      '<section class="stat"><small>$name</small><h2>${money(value)}</h2><p>$caption</p></section>';
  String ranking(String title, String key) {
    final list = rows(m, key);
    return '<section class="ranking"><h2>$title</h2>${list.map((r) => '<div class="line"><span>${esc(r["name"])}<small>${r["completed"]} concluídos</small></span><strong>${money(r["revenue"])}</strong></div>').join()}</section>';
  }

  final days = rows(m, 'daily');
  final total = days.fold<int>(1, (peak, d) {
    final v = d['revenue'] + d['forecast'];
    return v > peak ? v : peak;
  });
  final bars = days
      .map((d) =>
          '''<div class="bar" title="${d['date']} · ${money(d['revenue'])} realizado · ${money(d['forecast'])} agendado"><div style="height:${100 * d['forecast'] / total}%"></div><b style="height:${100 * d['revenue'] / total}%"></b><small>${d['date'].substring(8)}</small></div>''')
      .join();
  return '''<div class="toolbar">${dateBar(monthlyView: true)}</div>
 <div class="stats">${stat('Receita realizada', m['revenue'], '${m['completed']} concluídos')}${stat('Receita agendada', m['forecast'], '${m['scheduled']} agendados')}${stat('Ticket médio', m['ticket'], 'Somente concluídos')}</div>
 <section class="chart"><h2>Receita por dia</h2><p>Realizada <span>Agendada</span></p><div class="bars">$bars</div></section>
 <div class="rankings">${ranking('Por profissional', 'byStaff')}${ranking('Por serviço', 'byService')}</div>''';
}
