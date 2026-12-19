import 'dart:convert';

import 'package:lumina_studio/metrics.dart';
import 'package:test/test.dart';

typedef Row = Map<String, dynamic>;

Row reservation(int id, String status, int cents,
        {String date = '2028-02-01',
        int service = 7,
        int staff = 1,
        String time = '09:00'}) =>
    {
      'id': id,
      'serviceId': service,
      'staffId': staff,
      'clientId': 501,
      'priceCents': cents,
      'minutes': 45,
      'status': status,
      'date': date,
      'time': time,
    };

Row fixture() => {
      'staff': <Row>[
        {'id': 1, 'name': 'Lia'},
        {'id': 2, 'name': 'Ana'},
        {'id': 3, 'name': 'Bia'},
      ],
      'services': <Row>[
        {'id': 7, 'name': 'Corte', 'priceCents': 8900, 'minutes': 90},
        {'id': 8, 'name': 'Escova', 'priceCents': 4500, 'minutes': 60},
      ],
      'clients': <Row>[
        {'id': 501, 'name': 'Nome confidencial', 'phone': '01010101'}
      ],
      'bookings': [
        reservation(5, 'completed', 8601, date: '2028-02-29', staff: 2),
        reservation(1, 'completed', 100, date: '2028-01-31'),
        reservation(3, 'scheduled', 3400, service: 8, time: '10:00'),
        reservation(4, 'cancelled', 10000, time: '11:15'),
        reservation(2, 'completed', 8000),
        reservation(6, 'scheduled', 70, date: '2028-03-01'),
      ],
    };

void main() {
  test('uses historical cents and counts only requested month', () {
    final data = fixture();
    final before = jsonEncode(data);
    final summary = monthly(data, '2028-02');
    expect(summary['completed'], 2);
    expect(summary['scheduled'], 1);
    expect(summary['cancelled'], 1);
    expect(summary['revenue'], 16601);
    expect(summary['forecast'], 3400);
    expect(summary['ticket'], 8301);
    expect(jsonEncode(data), before);
    data['services'][0]['priceCents'] = 1;
    expect(monthly(data, '2028-02'), summary);
  });

  test('includes every day even when no bookings exist', () {
    final data = fixture();
    final days = monthly(data, '2028-02')['daily'] as List<Row>;
    expect(days, hasLength(29));
    expect(
        days.first, {'date': '2028-02-01', 'revenue': 8000, 'forecast': 3400});
    expect(days[1], {'date': '2028-02-02', 'revenue': 0, 'forecast': 0});
    expect(days.last, {'date': '2028-02-29', 'revenue': 8601, 'forecast': 0});
    expect(monthly(data, '2027-02')['daily'], hasLength(28));
    expect(monthly(data, '2028-04')['daily'], hasLength(30));
    expect(monthly(data, '2028-12')['daily'], hasLength(31));
    expect(monthly(data, '2028-03')['ticket'], 0);
  });

  test('staff and service subtotals agree and retain inactive members', () {
    final summary = monthly(fixture(), '2028-02');
    final staff = summary['byStaff'] as List<Row>;
    final services = summary['byService'] as List<Row>;
    expect(staff.map((s) => s['name']), ['Ana', 'Lia', 'Bia']);
    expect(staff[1], {
      'id': 1,
      'name': 'Lia',
      'completed': 1,
      'scheduled': 1,
      'revenue': 8000,
      'forecast': 3400
    });
    expect(staff.last['revenue'], 0);
    expect(services.first['completed'], 2);
    expect(services.last['forecast'], 3400);
    for (final group in [staff, services]) {
      for (final key in ['completed', 'scheduled', 'revenue', 'forecast']) {
        expect(group.fold<int>(0, (s, x) => s + (x[key] as int)), summary[key]);
      }
    }
  });

  test('an empty salon has no revenue or groups and CSV only contains headers',
      () {
    final empty = <String, dynamic>{
      'staff': [],
      'services': [],
      'bookings': []
    };
    final result = monthly(empty, '2028-02');
    for (var key in [
      'completed',
      'scheduled',
      'cancelled',
      'ticket',
      'revenue',
      'forecast'
    ]) {
      expect(result[key], 0);
    }
    expect(result['byStaff'], isEmpty);
    expect(result['byService'], isEmpty);
    expect(monthlyCsv(empty, '2028-02').trim().split('\r\n'), hasLength(1));
  });

  test('CSV is sorted by day and time, private fields are not exported', () {
    final state = fixture();
    final before = jsonEncode(state);
    final csv = monthlyCsv(state, '2028-02');
    expect(csv, startsWith('\uFEFFData;Início;Profissional;Serviço;'));
    expect(csv, endsWith('\r\n'));
    expect(csv.split('\r\n').sublist(1), [
      '01/02/2028;09:00;Lia;Corte;Concluído;45;80,00;80,00;0,00',
      '01/02/2028;10:00;Lia;Escova;Agendado;45;34,00;0,00;34,00',
      '01/02/2028;11:15;Lia;Corte;Cancelado;45;100,00;0,00;0,00',
      '29/02/2028;09:00;Ana;Corte;Concluído;45;86,01;86,01;0,00',
      ''
    ]);
    expect(csv, isNot(contains('Nome confidencial')));
    expect(csv, isNot(contains('01010101')));
    expect(jsonEncode(state), before);
  });

  test('CSV quotes separators, quotes and line breaks and neutralizes formulas',
      () {
    final state = fixture();
    state['staff'][0]['name'] = 'Ana; "Lima"\nB';
    state['services'][0]['name'] = '=SOMA(2;3)';
    final csv = monthlyCsv(state, '2028-02');
    expect(csv, contains(';"Ana; ""Lima""\nB";'));
    expect(csv, contains(';"\'=SOMA(2;3)";'));
    for (var value in ['+3', '-2', '@X', '  =A1', '\t=5', '\uFEFF+2']) {
      state['staff'][0]['name'] = value;
      expect(monthlyCsv(state, '2028-02'), contains(";'$value;"));
    }
  });

  test('rejects impossible and abbreviated month selectors', () {
    for (var month in [
      '2027-2',
      '2027-13',
      '2027-00',
      '0000-03',
      '2027-02-15'
    ]) {
      expect(() => monthly(fixture(), month), throwsFormatException);
      expect(() => monthlyCsv(fixture(), month), throwsFormatException);
    }
  });
}
