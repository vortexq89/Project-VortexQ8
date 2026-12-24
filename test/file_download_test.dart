import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/services/file_download.dart';

void main() {
  final content = List.generate(200000, (i) => i % 251);

  late Directory dir;
  late File file;
  late HttpServer server;

  /// What the server does with each request, one after the other.
  late List<FutureOr<void> Function(HttpRequest)> answers;
  late List<String?> ranges;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('file-download-test-');
    file = File('${dir.path}/file.part');
    ranges = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      ranges.add(request.headers.value('range'));
      answers[ranges.length - 1](request);
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  /// Sets up an answer with the part of the file that was asked for.
  List<int> begin(HttpRequest request) {
    final range = request.headers.value('range');
    final start = range == null ? 0 : int.parse(range.split(RegExp('[=-]'))[1]);
    request.response
      ..statusCode = start == 0 ? HttpStatus.ok : HttpStatus.partialContent
      ..contentLength = content.length - start;
    return content.sublist(start);
  }

  void send(HttpRequest request) => request.response
    ..add(begin(request))
    ..close();

  Future<void> breakAfter50000(HttpRequest request) async {
    final data = begin(request);
    final socket = await request.response.detachSocket();
    socket.add(data.sublist(0, 50000));
    await socket.flush();
    socket.destroy();
  }

  void refuse(HttpRequest request, int status) => request.response
    ..statusCode = status
    ..close();

  void stayQuiet(HttpRequest request) {}

  FileDownload download({
    Uri? url,
    void Function(FileDownload)? onChange,
    Duration pause = Duration.zero,
  }) => FileDownload(
    url ?? Uri.parse('http://127.0.0.1:${server.port}/file'),
    file,
    onChange: onChange,
    timeLimit: const Duration(milliseconds: 300),
    pause: (_) => pause,
  );

  Matcher failsWith(String text) =>
      throwsA(isA<DownloadException>().having((e) => '$e', 'message', text));

  test('goes on by itself when the connection breaks', () async {
    answers = [breakAfter50000, breakAfter50000, send];
    final interruptions = <bool>[];
    final running = download(
      onChange: (download) => interruptions.add(download.isInterrupted),
    );
    await running.run();
    expect(await file.readAsBytes(), content);
    expect(ranges, [null, 'bytes=49999-', 'bytes=99998-']);
    expect(interruptions, containsAllInOrder([false, true, false]));
    expect(interruptions.last, isFalse);
    expect(running.received, content.length);
    expect(running.progress, 1);
  });

  test('does not wait forever for a server that stays quiet', () async {
    answers = [
      stayQuiet,
      (request) async {
        request.response.add(begin(request).sublist(0, 50000));
        await request.response.flush();
      },
      send,
    ];
    await download().run();
    expect(await file.readAsBytes(), content);
    expect(ranges, [null, null, 'bytes=49999-']);
  });

  test('tries again when the server is busy', () async {
    answers = [(request) => refuse(request, 503), send];
    await download().run();
    expect(await file.readAsBytes(), content);

    ranges.clear();
    await file.delete();
    answers = List.filled(3, (request) => refuse(request, 429));
    await expectLater(
      download().run(),
      failsWith('The server is busy (error 429). Try again later.'),
    );
  });

  test('does not ask twice for a file that is not there', () async {
    answers = [(request) => refuse(request, 404)];
    await expectLater(
      download().run(),
      failsWith('The server refused the download (error 404).'),
    );
    expect(ranges, hasLength(1));
    expect(await file.exists(), isFalse);
  });

  test('says when there is no connection', () async {
    final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final url = Uri.parse('http://127.0.0.1:${unused.port}/file');
    await unused.close();
    await expectLater(
      download(url: url).run(),
      failsWith(
        'There is no connection to 127.0.0.1. Check your internet connection '
        'and try again.',
      ),
    );
  });

  test('continues an earlier download', () async {
    await file.writeAsBytes(content.sublist(0, 50000));
    answers = [send];
    await download().run();
    expect(ranges, ['bytes=49999-']);
    expect(await file.readAsBytes(), content);
  });

  test('keeps a file that was complete already', () async {
    await file.writeAsBytes(content);
    answers = [send];
    await download().run();
    expect(ranges, ['bytes=199999-']);
    expect(await file.readAsBytes(), content);
  });

  test('starts again when the server can not continue', () async {
    await file.writeAsBytes(List.filled(50000, 1));
    answers = [
      (request) => request.response
        ..contentLength = content.length
        ..add(content)
        ..close(),
    ];
    await download().run();
    expect(await file.readAsBytes(), content);

    // Longer than the real file, so it has to be something else.
    ranges.clear();
    await file.writeAsBytes(List.filled(300000, 1));
    answers = [(request) => refuse(request, 416), send];
    await download().run();
    expect(ranges, ['bytes=299999-', null]);
    expect(await file.readAsBytes(), content);
  });

  test('can be cancelled while it waits for the connection', () async {
    answers = [breakAfter50000];
    late final FileDownload running;
    running = download(
      pause: const Duration(minutes: 1),
      onChange: (download) {
        if (download.isInterrupted) Timer.run(running.cancel);
      },
    );
    await running.run(); // Ends without an error
    expect(running.isCancelled, isTrue);
    expect(await file.length(), 50000);
  });

  test('can be cancelled while the server is quiet', () async {
    final asked = Completer<void>();
    answers = [(_) => asked.complete()];
    final running = FileDownload(
      Uri.parse('http://127.0.0.1:${server.port}/file'),
      file,
    );
    final end = running.run();
    await asked.future;
    running.cancel();
    await end.timeout(const Duration(seconds: 5));
    expect(await file.exists(), isFalse);
  });

  test('says why a file can not be saved', () async {
    answers = [send];
    await expectLater(
      FileDownload(
        Uri.parse('http://127.0.0.1:${server.port}/file'),
        File('${dir.path}/missing/file.part'),
      ).run(),
      throwsA(
        isA<DownloadException>().having(
          (e) => '$e',
          'message',
          startsWith('The file could not be saved. '),
        ),
      ),
    );
    expect(ranges, hasLength(1));
  });
}
