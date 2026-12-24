import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/models/ai_model_info.dart';
import 'package:project_vortexq8/screens/models_screen.dart';
import 'package:project_vortexq8/services/model_manager.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final file = List.generate(200000, (i) => i % 251);

  late Directory dir;
  late ModelManager manager;
  late HttpServer server;
  late void Function(HttpRequest) answer;

  setUp(() async {
    HttpOverrides.global = null; // Tests refuse all connections otherwise
    dir = await Directory.systemTemp.createTemp('download-test-');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => dir.path,
    );
    Hive.init(dir.path);
    await Hive.openBox('models_meta');
    await Hive.openBox('settings');
    manager = await ModelManager().init();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => answer(request));
  });

  tearDown(() async {
    await server.close(force: true);
    manager.onClose();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  AiModelInfo model([String name = 'model.gguf']) => AiModelInfo(
    id: name,
    name: name,
    filename: name,
    url: 'http://127.0.0.1:${server.port}/$name',
    sizeGb: 0.1,
    minRamGb: 4,
    label: 'UNCENSORED',
    badge: '',
    systemPrompt: '',
  );
  File saved([String name = 'model.gguf']) =>
      File('${manager.modelsDir}/$name');
  File part() => File('${saved().path}.part');

  test('saves the file under its own name', () async {
    answer = (request) => request.response
      ..contentLength = file.length
      ..add(file)
      ..close();
    await manager.downloadModel(model());
    expect(await saved().readAsBytes(), file);
    expect(await part().exists(), isFalse);
    expect(manager.downloadedModels, ['model.gguf']);
  });

  test('does not save an error page as a model', () async {
    answer = (request) => request.response
      ..statusCode = HttpStatus.notFound
      ..write('<html>Not found</html>')
      ..close();
    await expectLater(
      manager.downloadModel(model()),
      throwsA(predicate((e) => '$e'.contains('404'))),
    );
    expect(await saved().exists(), isFalse);
    expect(manager.isDownloading('model.gguf'), isFalse);
  });

  test('continues an earlier download', () async {
    await part().writeAsBytes(file.sublist(0, 50000));
    String? range;
    answer = (request) {
      range = request.headers.value('range');
      request.response
        ..statusCode = HttpStatus.partialContent
        ..contentLength = file.length - 50000
        ..add(file.sublist(50000))
        ..close();
    };
    await manager.downloadModel(model());
    expect(range, 'bytes=50000-');
    expect(await saved().readAsBytes(), file);
  });

  test('starts again when the server can not continue', () async {
    await part().writeAsBytes(List.filled(50000, 1));
    answer = (request) => request.response
      ..contentLength = file.length
      ..add(file)
      ..close();
    await manager.downloadModel(model());
    expect(await saved().readAsBytes(), file);
  });

  test('cancelling one download leaves the others alone', () async {
    final waiting = <HttpResponse>[];
    answer = (request) async {
      final response = request.response..contentLength = file.length;
      response.add(file.sublist(0, 1000));
      await response.flush();
      waiting.add(response);
    };
    final one = manager.downloadModel(model('one.gguf'));
    final two = manager.downloadModel(model('two.gguf'));
    while (waiting.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    manager.cancelDownload('one.gguf');
    await one; // Ends without an error
    for (final response in waiting) {
      try {
        response.add(file.sublist(1000));
        await response.close();
      } catch (_) {} // The cancelled one is closed
    }
    await two;
    expect(manager.downloadedModels, ['two.gguf']);
    expect(await saved('two.gguf').readAsBytes(), file);
  });

  test('keeps the models in the folder that the user chose', () async {
    final folder = await Directory('${dir.path}/my models').create();
    await File('${folder.path}/own.gguf').writeAsString('GGUF');
    await manager.changeFolder(folder.path);
    expect(manager.modelsDir, folder.path);
    expect(manager.downloadedModels, ['own.gguf']);
  });

  test('understands links to model files', () {
    expect(
      directModelLink(
        ' https://huggingface.co/someone/model/blob/main/a%20b.gguf ',
      ).toString(),
      'https://huggingface.co/someone/model/resolve/main/a%20b.gguf',
    );
    expect(
      directModelLink('https://example.com/model.GGUF?download=true'),
      isNotNull,
    );
    for (final text in [
      '',
      'model.gguf',
      'ftp://a/b.gguf',
      'https://a/b.zip',
    ]) {
      expect(directModelLink(text), isNull, reason: text);
    }
  });
}
