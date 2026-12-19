import 'dart:io';

// Both builds use identical screens. Only the Pages build includes the demo store.
Future<void> main(List<String> args) async {
  final demo = args.contains('--demo');
  final output = Directory(demo ? 'build-demo' : 'build')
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
        '-o',
        '${output.path}/app.js',
        'lib/main.dart'
      ],
      mode: ProcessStartMode.inheritStdio);
  exitCode = await result.exitCode;
}
