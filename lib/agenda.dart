typedef Row = Map<String, dynamic>;
String pad(int x) => x.toString().padLeft(2, '0');
String iso(DateTime d) => d.toIso8601String().substring(0, 10);
String hhmm(int n) => '${pad(n ~/ 60)}:${pad(n % 60)}';
int minutes(String t) =>
    int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
String money(int cents) {
  final whole = (cents ~/ 100)
      .toString()
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return 'R\$ $whole,${pad(cents % 100)}';
}

List<Row> rows(Row state, String kind) => (state[kind] as List).cast<Row>();
Row lookup(Row state, String kind, int id) =>
    rows(state, kind).firstWhere((r) => r['id'] == id,
        orElse: () =>
            throw FormatException('Registro indisponível. Atualize a página.'));
const kinds = {
  'staff': 'staffId',
  'services': 'serviceId',
  'clients': 'clientId'
};
const statuses = {
  'scheduled': 'Agendado',
  'completed': 'Concluído',
  'cancelled': 'Cancelado'
};

bool conflicts(List<Row> bookings, Row draft) {
  if (draft['status'] == 'cancelled') return false;
  final start = minutes(draft['time']);
  return bookings.any((b) {
    if (b['id'] == draft['id'] ||
        b['status'] == 'cancelled' ||
        b['staffId'] != draft['staffId'] ||
        b['date'] != draft['date']) return false;
    final prior = minutes(b['time']);
    return start < prior + b['minutes'] && prior < start + draft['minutes'];
  });
}

// Apply demo changes to a new list. The connected client always delegates writes
// and final validation to the Spring transaction.
Row localChange(Row state, String kind, int? id, Row? input) {
  final list = rows(state, kind);
  final before = id == null ? null : lookup(state, kind, id);
  final result = {
    ...state,
    kind: [
      for (final row in list)
        if (row['id'] != id) row
    ]
  };
  if (input == null) {
    if (id == null) throw const FormatException('Selecione um registro.');
    if (kind != 'bookings' &&
        rows(state, 'bookings').any((b) => b[kinds[kind]] == id)) {
      throw const FormatException(
          'Há agendamentos vinculados. Mantenha o cadastro para preservar o histórico.');
    }
    return result;
  }
  final next = {
    ...input,
    'id': id ?? list.fold<int>(0, (v, r) => r['id'] > v ? r['id'] : v) + 1
  };
  if (kind == 'bookings') {
    for (final e in kinds.entries) {
      lookup(state, e.key, input[e.value]);
    }
    final source = before != null && before['serviceId'] == input['serviceId']
        ? before
        : lookup(state, 'services', input['serviceId']);
    next['minutes'] = source['minutes'];
    next['priceCents'] = source['priceCents'];
    final date = DateTime.tryParse(next['date']);
    if (date == null ||
        date.year < 1 ||
        date.year > 9999 ||
        iso(date) != next['date'] ||
        !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(next['time'])) {
      throw const FormatException('Data ou horário inválido.');
    }
    final start = minutes(next['time']);
    if (start % 15 != 0 ||
        start < 480 ||
        start + next['minutes'] > 1200 ||
        !statuses.containsKey(next['status'])) {
      throw const FormatException(
          'Reserve entre 08:00 e 20:00, em intervalos de 15 minutos.');
    }
    if (conflicts(rows(state, 'bookings'), next))
      throw const FormatException(
          'Este profissional já tem um agendamento nesse horário.');
  } else {
    if ((next['name'] as String).trim().isEmpty ||
        (kind == 'staff' && (next['role'] as String).trim().isEmpty))
      throw const FormatException('Confira os campos obrigatórios.');
    if (kind == 'services' &&
        (next['minutes'] % 15 != 0 ||
            next['minutes'] < 15 ||
            next['minutes'] > 240 ||
            next['priceCents'] < 0 ||
            next['priceCents'] > 99999999))
      throw const FormatException('Confira preço e duração.');
  }
  (result[kind] as List).add(next);
  return result;
}

Row seed(DateTime now) {
  final people = ['Lia Mendes', 'Vera Rocha', 'Iara Castro'];
  final names = [
    'Júlia Alves',
    'Bia Dias',
    'Camila Reis',
    'Bruna Silva',
    'Laura Melo',
    'Clara Leite',
    'Sofia Prado',
    'Ana Souza',
    'Marina Paz',
    'Lara Freitas',
    'Débora Luz',
    'Paula Lima'
  ];
  final services = [
    ('Corte e escova', 75, 14500),
    ('Coloração', 120, 25000),
    ('Manicure', 45, 5500),
    ('Banho de gel', 90, 13500),
    ('Design de sobrancelha', 45, 7500),
    ('Hidratação', 60, 11000),
    ('Maquiagem', 90, 18500)
  ];
  Row state = {
    'name': 'Lia Mendes',
    'salon': 'Estúdio Amora',
    'email': 'demo@example.org',
    'staff': [
      for (int i = 0; i < people.length; i++)
        {
          'id': i + 1,
          'name': people[i],
          'role': ['Cabeleireira', 'Nail designer', 'Maquiadora'][i]
        }
    ],
    'clients': [
      for (int i = 0; i < names.length; i++)
        {'id': i + 1, 'name': names[i], 'phone': ''}
    ],
    'services': [
      for (int i = 0; i < services.length; i++)
        {
          'id': i + 1,
          'name': services[i].$1,
          'minutes': services[i].$2,
          'priceCents': services[i].$3
        }
    ],
    'bookings': <Row>[]
  };
  final day = [
    (1, 1, '08:30'),
    (2, 3, '09:00'),
    (3, 5, '08:00'),
    (1, 2, '10:15'),
    (3, 7, '10:00'),
    (2, 4, '11:00'),
    (1, 6, '13:00'),
    (2, 3, '13:30'),
    (3, 5, '14:30'),
    (1, 1, '15:30'),
    (2, 4, '16:00'),
    (3, 7, '17:00')
  ];
  for (int offset = -6; offset <= 2; offset++) {
    final d = DateTime(now.year, now.month, now.day + offset);
    for (int i = 0;
        i <
            (offset == 0
                ? day.length
                : offset < 0
                    ? 7
                    : 4);
        i++) {
      final slot = day[i];
      state = localChange(state, 'bookings', null, {
        'staffId': slot.$1,
        'serviceId': slot.$2,
        'time': slot.$3,
        'date': iso(d),
        'clientId': (i + offset) % 12 + 1,
        'status': offset < 0 || offset == 0 && i < 3 ? 'completed' : 'scheduled'
      });
    }
  }
  return state;
}
