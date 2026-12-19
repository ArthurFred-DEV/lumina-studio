/// Monthly financial indicators from /api/state. Money stays in integer cents.
/// Dates belong to the salon's local calendar. No timezone conversion is needed.
Map<String, dynamic> monthly(Map<String, dynamic> state, String month) {
  final period = _Period(month);
  final staff = _catalog(state, 'staff');
  final services = _catalog(state, 'services');
  final daily = <Map<String, dynamic>>[
    for (var day = 1; day <= period.length; day++)
      {
        'date': '$month-' + day.toString().padLeft(2, '0'),
        'revenue': 0,
        'forecast': 0
      },
  ];

  var completed = 0;
  var scheduled = 0;
  var cancelled = 0;
  var revenue = 0;
  var forecast = 0;

  for (final booking in period.rows(state)) {
    final status = booking['status'] as String;
    if (status == 'cancelled') {
      cancelled++;
      continue;
    }
    final earned = status == 'completed';
    final sum = earned ? 'revenue' : 'forecast';
    final cents = booking['priceCents'] as int;
    final day = int.parse((booking['date'] as String).substring(8));
    final member = staff[booking['staffId']];
    final service = services[booking['serviceId']];
    if (member == null || service == null) {
      throw const FormatException(
          'Reserva sem profissional ou serviço válido.');
    }
    if (earned) {
      completed++;
      revenue += cents;
    } else {
      scheduled++;
      forecast += cents;
    }
    daily[day - 1][sum] += cents;
    for (final group in [member, service]) {
      group[status] += 1;
      group[sum] += cents;
    }
  }

  return {
    'completed': completed,
    'scheduled': scheduled,
    'cancelled': cancelled,
    'revenue': revenue,
    'forecast': forecast,
    'ticket': completed == 0 ? 0 : (revenue + completed ~/ 2) ~/ completed,
    'byStaff': _rank(staff),
    'byService': _rank(services),
    'daily': daily,
  };
}

typedef _Row = Map<String, dynamic>;
typedef _Catalog = Map<int, _Row>;

_Catalog _catalog(_Row state, String key) => {
      for (final row in (state[key] as List).cast<_Row>())
        row['id'] as int: {
          'id': row['id'],
          'name': row['name'],
          'completed': 0,
          'scheduled': 0,
          'revenue': 0,
          'forecast': 0,
        },
    };

List<_Row> _rank(_Catalog groups) {
  return groups.values.toList()
    ..sort((a, b) {
      for (final key in ['revenue', 'forecast']) {
        final order = (b[key] as int).compareTo(a[key] as int);
        if (order != 0) return order;
      }
      final byName = (a['name'] as String).compareTo(b['name'] as String);
      if (byName != 0) return byName;
      return (a['id'] as int).compareTo(b['id'] as int);
    });
}

class _Period {
  final String month;
  final int length;

  factory _Period(String month) {
    if (!RegExp(r'^[0-9]{4}-(0[1-9]|1[0-2])$').hasMatch(month) ||
        month.startsWith('0000-')) {
      throw const FormatException('Informe o mês no formato AAAA-MM.');
    }
    final year = int.parse(month.substring(0, 4));
    final number = int.parse(month.substring(5));
    return _Period._(month, DateTime.utc(year, number + 1, 0).day);
  }

  _Period._(this.month, this.length);

  Iterable<_Row> rows(_Row state) sync* {
    for (final booking in (state['bookings'] as List).cast<_Row>()) {
      final date = booking['date'] as String;
      if (!date.startsWith('$month-')) continue;
      final day = int.tryParse(date.substring(8));
      if (date.length != 10 || day == null || day < 1 || day > length) {
        throw const FormatException('Dia inválido na reserva.');
      }
      if (!const {'completed', 'scheduled', 'cancelled'}
          .contains(booking['status'])) {
        throw const FormatException('Situação de reserva desconhecida.');
      }
      yield booking;
    }
  }
}

/// Excel-friendly UTF-8 CSV. Client fields are deliberately excluded.
/// The returned string includes a BOM and CRLF line endings.
String monthlyCsv(Map<String, dynamic> state, String month) {
  const labels = {
    'completed': 'Concluído',
    'scheduled': 'Agendado',
    'cancelled': 'Cancelado',
  };
  final staff = _catalog(state, 'staff');
  final services = _catalog(state, 'services');
  final rows = _Period(month).rows(state).toList()
    ..sort((a, b) {
      for (final key in ['date', 'time']) {
        final order = (a[key] as String).compareTo(b[key] as String);
        if (order != 0) return order;
      }
      return (a['id'] as int).compareTo(b['id'] as int);
    });
  final out = StringBuffer('\uFEFFData;Início;Profissional;Serviço;Situação;'
      'Duração (min);Preço reservado (R\$);Receita (R\$);Previsão (R\$)\r\n');
  for (final row in rows) {
    final cents = row['priceCents'] as int;
    final status = row['status'] as String;
    final fields = [
      (row['date'] as String).split('-').reversed.join('/'),
      row['time'] as String,
      staff[row['staffId']]?['name'] as String? ?? 'Profissional indisponível',
      services[row['serviceId']]?['name'] as String? ?? 'Serviço indisponível',
      labels[status]!,
      (row['minutes'] as int).toString(),
      _money(cents),
      _money(status == 'completed' ? cents : 0),
      _money(status == 'scheduled' ? cents : 0),
    ];
    out
      ..write(fields.map(_csvCell).join(';'))
      ..write('\r\n');
  }
  return out.toString();
}

String _money(int cents) =>
    (cents ~/ 100).toString() + ',' + (cents % 100).toString().padLeft(2, '0');

// Quoting protects field boundaries. An apostrophe additionally prevents
// spreadsheet programs from treating user-entered names as formulas.
final _formula = RegExp(
  r'^[\s\x00-\x1f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]*[=+\-@＝＋－＠]',
);
final _quoted = RegExp(r'[";\r\n]');

String _csvCell(String value) {
  final safe = _formula.hasMatch(value) ? "'$value" : value;
  if (!_quoted.hasMatch(safe)) return safe;
  return '"' + safe.replaceAll('"', '""') + '"';
}
