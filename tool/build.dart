import 'dart:io';

// The three clients share all screens. Only Pages includes the demo store.
Future<void> main(List<String> args) async {
  final demo = args.contains('--demo');
  final hosted = args.contains('--hosted');
  if (hosted && demo) throw ArgumentError('Escolha apenas um tipo de build.');
  final output = Directory(hosted
      ? 'build-hosted'
      : demo
          ? 'build-demo'
          : 'build')
    ..createSync(recursive: true);
  for (final item in Directory('web').listSync(recursive: true)) {
    if (item is File) {
      final destination = File('${output.path}/${item.path.substring(4)}');
      destination.parent.createSync(recursive: true);
      await item.copy(destination.path);
    }
  }
  final result = await Process.start(
      Platform.resolvedExecutable,
      [
        'compile',
        'js',
        '-O2',
        '--no-source-maps',
        '-DDEMO=$demo',
        '-DHOSTED=$hosted',
        '-o',
        '${output.path}/app.js',
        'lib/main.dart'
      ],
      mode: ProcessStartMode.inheritStdio);
  exitCode = await result.exitCode;
}
