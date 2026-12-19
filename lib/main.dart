import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart';
import 'agenda.dart';
import 'metrics.dart';
import 'store.dart';

part 'views.dart';
part 'forms.dart';

final store = SalonStore();
Row get data => store.data;
Element q(String selector) => document.querySelector(selector)!;
HTMLDialogElement get modal => q('dialog') as HTMLDialogElement;
String esc(dynamic s) => const HtmlEscape().convert(s.toString());
void put(String selector, String html) {
  q(selector).innerHTML = html.toJS;
}

String getValue(String id) {
  final item = q('#$id');
  return item.isA<HTMLSelectElement>()
      ? (item as HTMLSelectElement).value
      : (item as HTMLInputElement).value;
}

int getId(String id) => int.parse(getValue(id));
DateTime selected = DateTime.now();
String page = 'bookings', query = '';
bool useList = window.matchMedia('(max-width: 720px)').matches;
bool registering = false, busy = false;
int? worker;
Timer? message;
String get date => iso(selected);
String get month => date.substring(0, 7);
void toast(String text) {
  message?.cancel();
  q('#notice').textContent = text;
  message =
      Timer(const Duration(seconds: 4), () => q('#notice').textContent = '');
}

void main() {
  document.addEventListener(
      'click',
      ((Event event) {
        final target = (event.target as Element).closest('[data-action]');
        if (target == null || busy) return;
        final what = target.getAttribute('data-action')!;
        final arg = target.getAttribute('data-value') ?? '';
        handle(what, arg);
      }).toJS);
  document.addEventListener(
      'submit',
      ((Event e) {
        e.preventDefault();
        if (!busy) execute(submit);
      }).toJS);
  document.addEventListener(
      'change',
      ((Event event) {
        final id = (event.target as Element).id;
        if (id == 'selected' && getValue(id).isNotEmpty) {
          selected = DateTime.parse(getValue(id));
          render();
        } else if (id == 'worker') {
          worker = int.tryParse(getValue(id));
          render();
        } else if (id == 'serviceId' ||
            id == 'time' ||
            id == 'staffId' ||
            id == 'date' ||
            id == 'status') {
          preview();
        }
      }).toJS);
  document.addEventListener(
      'input',
      ((Event e) {
        if ((e.target as Element).id == 'find') {
          query = getValue('find');
          put('#directory', directoryRows());
        }
      }).toJS);
  modal.addEventListener(
      'cancel',
      ((Event e) {
        if (busy) e.preventDefault();
      }).toJS);
  execute(load);
}

Future<void> load() async {
  await store.load();
  if (hosted && data["onboarding"] == true) {
    registering = true;
    authView();
    return;
  }
  render();
}

Future<void> execute(Future<void> Function() task) async {
  if (busy) return;
  busy = true;
  document.body!.setAttribute('aria-busy', 'true');
  try {
    await task();
  } on SignedOut {
    modal.close();
    store.data = {};
    worker = null;
    page = 'bookings';
    query = '';
    selected = DateTime.now();
    registering = false;
    authView();
  } catch (e) {
    final msg = e is FormatException
        ? e.message
        : 'Não foi possível carregar os dados. Verifique a conexão e tente novamente.';
    if (modal.open) {
      q('#issue').textContent = msg;
    } else if (document.querySelector('#auth-error') != null) {
      q('#auth-error').textContent = msg;
    } else if (store.data.isEmpty) {
      put('#app',
          '<div class="loading"><p>${esc(msg)}</p>${button("retry", "Tentar de novo")}</div>');
    } else {
      toast(msg);
    }
  } finally {
    busy = false;
    document.body!.removeAttribute('aria-busy');
  }
}

void handle(String what, String arg) {
  switch (what) {
    case 'page':
      page = arg;
      query = '';
      render();
    case 'layout':
      useList = arg == 'list';
      render();
    case 'pick':
      selected = DateTime.parse(arg);
      render();
    case 'probe':
      execute(() async {
        q('#report').textContent = 'Testando o banco…';
        try {
          final result = await store.request('POST', 'check', {});
          q('#report').textContent = result['ok'] == true
              ? 'Conexão confirmada. Leitura e gravação funcionando.'
              : 'Não foi possível confirmar a conexão.';
        } catch (_) {
          q('#report').textContent =
              'Não foi possível confirmar a conexão. Tente novamente.';
        }
      });
    case 'settings':
      showSettings();
    case 'restore':
      if (!hosted ||
          !window.confirm(
              'Restaurar a versão $arg? Os dados atuais serão substituídos e ficarão disponíveis no histórico para desfazer.'))
        return;
      execute(() async {
        store.data = await store
            .request('POST', 'restore', {'revision': int.parse(arg)});
        modal.close();
        worker = null;
        query = '';
        page = 'bookings';
        render();
        toast('Versão $arg restaurada.');
      });
    case 'backup':
      if (!hosted ||
          !window.confirm(
              'Este arquivo contém os contatos dos clientes. Salve-o em local privado.'))
        return;
      final link = document.createElement('a') as HTMLAnchorElement;
      link.href =
          'data:application/json;charset=utf-8,${Uri.encodeComponent(jsonEncode(data))}';
      link.download = 'lumina-dados-${iso(DateTime.now())}.json';
      link.click();
    case 'date':
      selected = arg == 'today'
          ? DateTime.now()
          : page == 'finance'
              ? DateTime(selected.year, selected.month + int.parse(arg), 1)
              : DateTime(
                  selected.year, selected.month, selected.day + int.parse(arg));
      render();
    case 'retry':
    case 'refresh':
      execute(load);
    case 'register':
      registering = !registering;
      authView();
    case 'new':
      edit(arg);
    case 'slot':
      final parts = arg.split('/');
      edit('bookings', staff: int.parse(parts.first), time: parts.last);
    case 'edit':
      final parts = arg.split('/');
      edit(parts.first, id: int.parse(parts.last));
    case 'close':
      modal.close();
    case 'delete':
      if (window
          .confirm('Excluir este registro? Essa ação não pode ser desfeita.')) {
        execute(() async {
          await store.save(editing, editingId, null);
          if (editing == 'staff' && worker == editingId) worker = null;
          modal.close();
          render();
          toast('Registro excluído.');
        });
      }
    case 'reset':
      if (window.confirm(
          'Restaurar os dados fictícios? As alterações da demonstração serão descartadas.')) {
        execute(() async {
          store.persist(seed(DateTime.now()));
          selected = DateTime.now();
          worker = null;
          page = 'bookings';
          query = '';
          render();
          toast('Demonstração restaurada.');
        });
      }
    case 'logout':
      execute(() async {
        await store.request('POST', 'logout');
        throw SignedOut();
      });
    case 'csv':
      final anchor = document.createElement('a') as HTMLAnchorElement;
      anchor.href =
          'data:text/csv;charset=utf-8,${Uri.encodeComponent(monthlyCsv(data, month))}';
      anchor.download = 'lumina-$month.csv';
      anchor.click();
  }
}
