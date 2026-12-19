import 'dart:convert';

import 'package:lumina_studio/agenda.dart';
import 'package:test/test.dart';

Row emptyAgenda() => {
      ...seed(DateTime(2028, 2, 29)),
      'bookings': <Row>[],
    };

Row slot(
  String time, {
  int staff = 1,
  int service = 1,
  int client = 1,
  String date = '2028-02-29',
  String status = 'scheduled',
}) =>
    {
      'staffId': staff,
      'serviceId': service,
      'clientId': client,
      'date': date,
      'time': time,
      'status': status,
    };

Row book(Row state, Row entry, {int? id}) =>
    localChange(state, 'bookings', id, entry);

void main() {
  group('Formatting', () {
    test('BRL groups the whole part and keeps two cents digits', () {
      expect(money(0), r'R$ 0,00');
      expect(money(1), r'R$ 0,01');
      expect(money(105), r'R$ 1,05');
      expect(money(99999), r'R$ 999,99');
      expect(money(100000), r'R$ 1.000,00');
      expect(money(99999999), r'R$ 999.999,99');
      expect(money(123456789), r'R$ 1.234.567,89');
    });

    test('the entire booking grid round-trips from time to minute count', () {
      expect(hhmm(480), '08:00');
      expect(hhmm(1200), '20:00');
      for (var start = 480; start <= 1200; start += 15) {
        expect(minutes(hhmm(start)), start);
      }
      expect(iso(DateTime(2028, 1, 7, 23, 59)), '2028-01-07');
    });
  });

  group('Generated schedule', () {
    for (final now in [
      DateTime(2027, 1, 1),
      DateTime(2028, 2, 29),
      DateTime(2028, 12, 31, 23, 59)
    ]) {
      test(
          'all dates, references and occupied slots are valid around ' +
              iso(now), () {
        final state = seed(now);
        final appointments = rows(state, 'bookings');
        final byDate = <String, int>{};
        final active = <String, Set<int>>{};
        final ids = <int>{};
        for (final b in appointments) {
          expect(ids.add(b['id']), isTrue);
          for (final entry in kinds.entries) {
            expect(lookup(state, entry.key, b[entry.value]), isNotEmpty);
          }
          final service = lookup(state, 'services', b['serviceId']);
          expect(b['minutes'], service['minutes']);
          expect(b['priceCents'], service['priceCents']);
          final date = b['date'] as String;
          expect(iso(DateTime.parse(date)), date);
          byDate.update(date, (value) => value + 1, ifAbsent: () => 1);
          if (date.compareTo(iso(now)) < 0) expect(b['status'], 'completed');
          if (date.compareTo(iso(now)) > 0) expect(b['status'], 'scheduled');
          expect(statuses.containsKey(b['status']), isTrue);
          final start = minutes(b['time']);
          final end = start + (b['minutes'] as int);
          expect(start, greaterThanOrEqualTo(480));
          expect(start % 15, 0);
          expect(end, lessThanOrEqualTo(1200));
          if (b['status'] != 'cancelled') {
            final key = date + ':' + b['staffId'].toString();
            final occupied = active.putIfAbsent(key, () => <int>{});
            for (var t = start; t < end; t += 15) {
              expect(occupied.add(t), isTrue,
                  reason: 'Duplicate slot for $key at $t');
            }
          }
        }

        // UTC dates give an independent calendar oracle for month/year rollover.
        final today = DateTime.utc(now.year, now.month, now.day);
        expect(byDate, {
          for (int offset = -6; offset <= 2; offset++)
            iso(today.add(Duration(days: offset))): offset < 0
                ? 7
                : offset == 0
                    ? 12
                    : 4,
        });
      });
    }
  });

  group('Appointments', () {
    test('snapshots ignore submitted totals and preserve values after edits',
        () {
      final state = emptyAgenda();
      final first = book(state, {
        ...slot('09:00'),
        'minutes': 15,
        'priceCents': 1,
        'id': 909,
      });
      final booked = rows(first, 'bookings').single;
      final id = booked['id'] as int;
      expect(id, isNot(909));
      expect(booked['priceCents'], 14500);
      expect(booked['minutes'], 75);
      final edited = localChange(first, 'services', 1,
          {'name': 'Corte', 'minutes': 15, 'priceCents': 999});
      final done = book(edited, slot('13:00', status: 'completed'), id: id);
      expect(rows(done, 'bookings').single['priceCents'], 14500);
      expect(rows(done, 'bookings').single['minutes'], 75);
      expect(() => book(done, slot('14:00')), throwsFormatException);
      final newer = book(done, slot('14:15'));
      expect(rows(newer, 'bookings').last['minutes'], 15);
      expect(rows(newer, 'bookings').last['priceCents'], 999);
      final switched = book(done, slot('13:00', service: 2), id: id);
      final replacement = rows(switched, 'bookings').single;
      expect(replacement['minutes'], 120);
      expect(replacement['priceCents'], 25000);
      expect(replacement['id'], id);
      expect(rows(state, 'bookings'), isEmpty);
      expect(lookup(first, 'services', 1)['minutes'], 75);
    });

    test('half-open intervals reject intersections in either direction', () {
      final s = book(emptyAgenda(), slot('10:00')); // 10:00 to 11:15.
      expect(() => book(s, slot('08:45')), returnsNormally);
      expect(() => book(s, slot('11:15')), returnsNormally);
      for (final start in ['09:00', '10:00', '11:00']) {
        expect(() => book(s, slot(start)), throwsFormatException);
      }
      expect(() => book(s, slot('10:15', service: 3)), throwsFormatException);
      expect(() => book(s, slot('09:30', service: 2)), throwsFormatException);
      expect(rows(s, 'bookings'), hasLength(1));
    });

    test('same time on a different day or professional is independent', () {
      final s = book(emptyAgenda(), slot('10:00'));
      final other = book(s, slot('10:00', staff: 2, client: 2));
      final next = book(other, slot('10:00', date: '2028-03-01'));
      expect(rows(next, 'bookings'), hasLength(3));
      expect(() => book(next, slot('10:00', client: 3)), throwsFormatException);
    });

    test('updates exclude self but reject another slot and keep the old state',
        () {
      final first = book(emptyAgenda(), slot('10:00'));
      final s = book(first, slot('11:15'));
      final old = jsonEncode(s);
      final id = rows(s, 'bookings').first['id'] as int;
      expect(() => book(s, slot('09:45'), id: id), returnsNormally);
      expect(() => book(s, slot('10:15'), id: id), throwsFormatException);
      expect(jsonEncode(s), old);
    });

    test('cancellation releases a slot while completed reservations occupy it',
        () {
      final first = book(emptyAgenda(), slot('10:00'));
      final id = rows(first, 'bookings').single['id'] as int;
      final cancelled = book(first, slot('10:00', status: 'cancelled'), id: id);
      final occupied = book(cancelled, slot('10:00', status: 'completed'));
      expect(
          () => book(occupied, slot('10:00'), id: id), throwsFormatException);
      expect(() => book(occupied, slot('10:00', status: 'cancelled')),
          returnsNormally);
    });

    test('appointments may start at 08:00 or end exactly at 20:00', () {
      final s = book(emptyAgenda(), slot('08:00'));
      expect(() => book(s, slot('18:45')), returnsNormally);
      expect(() => book(s, slot('19:15', service: 3)), returnsNormally);
      for (final time in ['07:45', '12:04', '19:00', '20:00']) {
        expect(() => book(s, slot(time)), throwsFormatException);
      }
      expect(() => book(s, slot('14:00', status: 'unknown')),
          throwsFormatException);
    });

    test('calendar input must round-trip without automatic rollover', () {
      final state = emptyAgenda();
      for (final date in [
        '2027-02-29',
        '2028-02-30',
        '2028-13-01',
        '2028-00-20',
        '0000-01-01',
        '20280229',
        '2028-02-29T10:00:00Z',
        '29/02/2028',
        ''
      ]) {
        expect(
            () => book(state, slot('09:00', date: date)), throwsFormatException,
            reason: date);
      }
      expect(() => book(state, slot('09:00', date: '2028-02-29')),
          returnsNormally);
    });

    test('malformed clock values cannot create aliases for valid hours', () {
      final state = emptyAgenda();
      for (final time in ['8:00', '08:60', '08x15', '09:00:00', '24:00', '']) {
        expect(() => book(state, slot(time)), throwsFormatException,
            reason: time);
      }
    });

    test('all three references are required when storing a booking', () {
      final s = emptyAgenda();
      for (final key in kinds.values) {
        expect(
            () => book(s, {...slot('09:00'), key: 999}), throwsFormatException);
      }
    });
  });

  group('Catalog constraints', () {
    test('cancelled appointments still protect catalog references', () {
      final s = book(emptyAgenda(), slot('09:00', status: 'cancelled'));
      final booking = rows(s, 'bookings').single;
      final free = localChange(s, 'bookings', booking['id'], null);
      for (final pair in kinds.entries) {
        final id = booking[pair.value] as int;
        expect(() => localChange(s, pair.key, id, null), throwsFormatException);
        final deleted = localChange(free, pair.key, id, null);
        expect(() => lookup(deleted, pair.key, id), throwsFormatException);
        expect(() => localChange(deleted, pair.key, id, null),
            throwsFormatException);
      }
      expect(
          () => localChange(s, 'clients', null, null), throwsFormatException);
    });

    test('duration and price boundaries match valid salon services', () {
      final s = emptyAgenda();
      Row add(int minutes, int price) => localChange(s, 'services', null,
          {'name': 'Novo', 'minutes': minutes, 'priceCents': price});
      expect(() => add(15, 0), returnsNormally);
      expect(() => add(240, 99999999), returnsNormally);
      for (final duration in [0, 14, 16, 241, 255]) {
        expect(() => add(duration, 500), throwsFormatException);
      }
      expect(() => add(15, -1), throwsFormatException);
      expect(() => add(15, 100000000), throwsFormatException);
      expect(() => localChange(s, 'staff', null, {'name': 'A', 'role': '  '}),
          throwsFormatException);
      expect(() => localChange(s, 'clients', null, {'name': '  ', 'phone': ''}),
          throwsFormatException);
    });
  });
}
