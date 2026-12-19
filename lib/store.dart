import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import 'agenda.dart';

const hosted = bool.fromEnvironment('HOSTED');
const demo = bool.fromEnvironment('DEMO');
const _key = 'lumina:demo:1';

class SignedOut implements Exception {}

class SalonStore {
  Row data = {};

  Future<Row> request(String method, String path, [Row? payload]) async {
    final req = http.Request(method, Uri.base.resolve('/api/$path'));
    if (hosted && method != 'GET' && data['revision'] != null) {
      req.headers['If-Match'] = '"${data['revision']}"';
    }
    if (payload != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(payload));
    }
    final response = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 15)));
    final raw = utf8.decode(response.bodyBytes);
    if (response.statusCode == 401 && path != 'login') throw SignedOut();
    if (response.statusCode >= 400) {
      final err = raw.startsWith('{') ? jsonDecode(raw)['error'] : null;
      throw FormatException(
          err is String ? err : 'Não foi possível concluir a operação.');
    }
    return raw.isEmpty ? {} : jsonDecode(raw) as Row;
  }

  Future<void> load() async {
    if (demo) {
      final saved = web.window.localStorage.getItem(_key);
      data = saved == null ? seed(DateTime.now()) : jsonDecode(saved) as Row;
      if (saved == null) persist(data);
    } else {
      data = await request('GET', 'state');
    }
  }

  Future<void> save(String kind, int? id, Row? values) async {
    if (demo) {
      persist(localChange(data, kind, id, values));
    } else {
      final next = await request(
          values == null
              ? 'DELETE'
              : id == null
                  ? 'POST'
                  : 'PUT',
          id == null ? kind : '$kind/$id',
          values);
      if (hosted) {
        data = next;
      } else {
        await load();
      }
    }
  }

  void persist(Row next) {
    web.window.localStorage.setItem(_key, jsonEncode(next));
    data = next;
  }
}
