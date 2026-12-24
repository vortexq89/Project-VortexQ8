import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:llamadart/llamadart.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/local_api_server_service.dart';

/// Answers without a model.
class _FakeLlm extends LlmService {
  List<String> answer = ['Hel', '', 'lo'];
  Object? failure;
  List<LlamaChatMessage> messages = [];
  GenerationParams params = const GenerationParams();

  @override
  Future<int> countTokens(String text) async => text.length;

  @override
  Stream<String> generateChatCompletion({
    required List<LlamaChatMessage> messages,
    GenerationParams params = const GenerationParams(),
  }) async* {
    this.messages = messages;
    this.params = params;
    if (failure case final failure?) throw failure;
    yield* Stream.fromIterable(answer);
  }
}

void main() {
  late Directory tempDir;
  late LocalApiServerService apiServer;
  late _FakeLlm llm;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('portable-ai-api-test-');
    Hive.init(tempDir.path);

    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ChatModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(MessageRoleAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(MessageModelAdapter());
    }

    await Hive.openBox<ChatModel>('chats');
    await Hive.openBox('settings');

    final storage = await ChatStorageService().init();
    llm = _FakeLlm();
    Get.put<LlmService>(llm);
    Get.put<ChatStorageService>(storage);
    apiServer = Get.put<LocalApiServerService>(LocalApiServerService());
  });

  tearDown(() async {
    await apiServer.stop();
    Get.reset();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<int> start() async {
    final port = await _freePort();
    await apiServer.init();
    await apiServer.start(requestedPort: port);
    return port;
  }

  Map<String, String> key() => {
    'Authorization': 'Bearer ${apiServer.apiKey.value}',
  };

  test(
    'stays off until it is turned on, and then starts with the app',
    () async {
      await apiServer.init();
      expect(apiServer.isRunning.value, isFalse);

      await start();
      await apiServer.stop(persist: false);
      await apiServer.init();
      expect(apiServer.isRunning.value, isTrue);
    },
  );

  test('tells callers with the key about the server and its models', () async {
    final port = await start();
    final health = await _send(port, '/healthz', headers: key());
    expect(health.json['status'], 'ok');
    expect(health.json['ready'], isFalse);
    expect(health.json['base_url'], 'http://127.0.0.1:$port/v1');

    final models = await _send(port, '/v1/models', headers: key());
    expect(models.status, HttpStatus.ok);
    expect(models.json['object'], 'list');
    expect(models.json['data'], isA<List>());
  });

  test('explains in the OpenAI format that no model is loaded', () async {
    final port = await start();
    final answer = await _send(
      port,
      '/v1/chat/completions',
      headers: key(),
      body: {
        'model': 'local',
        'messages': [
          {'role': 'user', 'content': 'Hello'},
        ],
      },
    );
    expect(answer.status, HttpStatus.serviceUnavailable);
    expect(answer.errorCode, 'model_not_loaded');
  });

  test('loads the model from last time for the first request', () async {
    apiServer
      ..readyModel = (() => 'My Model.Q4_K_M.gguf')
      ..loadReadyModel = () async {
        llm.loadedModelPath.value = '/models/My Model.Q4_K_M.gguf';
        return llm.isLoaded.value = true;
      };
    final port = await start();
    final models = await _send(port, '/v1/models', headers: key());
    expect((models.json['data'] as List).single['id'], 'My-Model.Q4_K_M');
    expect(llm.isLoaded.value, isFalse);

    final answer = await _send(
      port,
      '/v1/chat/completions',
      headers: key(),
      body: {
        'messages': [
          {'role': 'user', 'content': 'Hello'},
        ],
      },
    );
    expect(answer.status, HttpStatus.ok);
    expect(answer.json['model'], 'My-Model.Q4_K_M');
  });

  group('with a model', () {
    late int port;

    setUp(() async {
      llm.isLoaded.value = true;
      llm.loadedModelPath.value = '/models/My Model.Q4_K_M.gguf';
      port = await start();
    });

    Future<_Answer> ask([Map<String, Object?> options = const {}]) => _send(
      port,
      '/v1/chat/completions',
      headers: key(),
      body: {
        'model': 'local',
        'messages': [
          {'role': 'system', 'content': 'Be kind.'},
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'Hi'},
            ],
          },
        ],
        ...options,
      },
    );

    test('answers in one piece', () async {
      final answer = await ask({'max_tokens': 7, 'temperature': 0.1});
      expect(answer.status, HttpStatus.ok);
      expect(answer.json['object'], 'chat.completion');
      expect(answer.json['model'], 'My-Model.Q4_K_M');
      final choice = (answer.json['choices'] as List).single as Map;
      expect(choice['message'], {'role': 'assistant', 'content': 'Hello'});
      expect(choice['finish_reason'], 'stop');
      expect(answer.json['usage'], containsPair('completion_tokens', 5));

      expect(llm.messages.map((message) => message.content), [
        'Be kind.',
        'Hi',
      ]);
      expect(llm.params.maxTokens, 7);
      expect(llm.params.temp, 0.1);
    });

    test('says when an answer was cut', () async {
      llm.lastAnswerWasCut.value = true;
      final choice = ((await ask()).json['choices'] as List).single as Map;
      expect(choice['finish_reason'], 'length');
    });

    test('streams an answer', () async {
      final answer = await ask({'stream': true});
      expect(answer.text, endsWith('data: [DONE]\n\n'));
      final choices = [
        for (final event in answer.events) (event['choices'] as List).single,
      ];
      expect(
        [for (final choice in choices) (choice['delta'] as Map)['content']],
        [null, 'Hel', 'lo', null],
      );
      expect(
        [for (final choice in choices) choice['finish_reason']],
        [null, null, null, 'stop'],
      );
    });

    test('ends a stream with the usage when it is asked for', () async {
      final answer = await ask({
        'stream': true,
        'stream_options': {'include_usage': true},
      });
      final last = answer.events.last;
      expect(last['object'], 'chat.completion.chunk');
      expect(last['choices'], isEmpty);
      expect(last['usage'], containsPair('completion_tokens', 5));
    });

    test('reports an error in the middle of a stream', () async {
      llm.failure = Exception('no memory');
      final answer = await ask({'stream': true});
      expect(answer.events.last['error'], isA<Map>());
      expect(answer.text, endsWith('data: [DONE]\n\n'));
    });

    test('asks to come back later while it is busy', () async {
      llm.isGenerating.value = true;
      final answer = await ask();
      expect(answer.status, HttpStatus.tooManyRequests);
      expect(answer.errorCode, 'busy');
    });
  });

  group('the key', () {
    test('is needed from the start', () async {
      final port = await start();
      expect(apiServer.apiKey.value, matches(r'^vq8-[0-9a-f]{32}$'));

      final missing = await _send(port, '/v1/models');
      expect(missing.status, HttpStatus.unauthorized);
      expect(missing.errorCode, 'invalid_api_key');
      final wrong = await _send(
        port,
        '/v1/models',
        headers: {'Authorization': 'Bearer ${'x' * 36}'},
      );
      expect(wrong.status, HttpStatus.unauthorized);
      expect((await _send(port, '/healthz')).json, {'status': 'ok'});

      final other = await _send(
        port,
        '/v1/models',
        headers: {'x-api-key': apiServer.apiKey.value},
      );
      expect(other.status, HttpStatus.ok);
    });

    test('stays the same until a new one is made', () async {
      final port = await start();
      final old = key();
      await apiServer.init();
      expect(key(), old);

      apiServer.renewKey();
      expect((await _send(port, '/v1/models', headers: old)).status, 401);
      expect((await _send(port, '/v1/models', headers: key())).status, 200);
    });

    test(
      'is not needed when it is turned off, but websites are refused',
      () async {
        final port = await start();
        apiServer.setRequiresKey(false);

        expect((await _send(port, '/v1/models')).status, HttpStatus.ok);
        final page = await _send(
          port,
          '/v1/models',
          headers: {'Origin': 'http://localhost:3000'},
        );
        expect(page.status, HttpStatus.ok);

        for (final headers in [
          {'Origin': 'https://example.com'},
          {'Origin': 'null'},
          // A website whose name was pointed at this device
          {'Host': 'example.com:$port'},
        ]) {
          final site = await _send(port, '/v1/models', headers: headers);
          expect(site.status, HttpStatus.forbidden, reason: '$headers');
          expect(site.errorCode, 'origin_not_allowed');
        }
      },
    );

    test('is always needed while other devices can connect', () async {
      final port = await start();
      apiServer.setRequiresKey(false);
      await apiServer.setAllInterfaces(true);
      expect(apiServer.isRunning.value, isTrue);
      expect(apiServer.requiresKey.value, isTrue);
      apiServer.setRequiresKey(false);
      expect(apiServer.requiresKey.value, isTrue);
      expect((await _send(port, '/v1/models')).status, 401);
    });
  });

  test('moves to another port while it runs', () async {
    final first = await start();
    final second = await _freePort();
    await apiServer.setPort(second);
    expect((await _send(second, '/healthz')).status, HttpStatus.ok);
    await expectLater(
      _send(first, '/healthz'),
      throwsA(isA<SocketException>()),
    );
  });

  test('explains that a port is in use', () async {
    final other = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    await apiServer.start(requestedPort: other.port);
    await other.close();
    expect(apiServer.isRunning.value, isFalse);
    expect(apiServer.errorMessage.value, contains('used by another app'));
  });
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

class _Answer {
  final int status;
  final String text;

  _Answer(this.status, this.text);

  late final json = jsonDecode(text) as Map<String, dynamic>;

  Object? get errorCode => (json['error'] as Map?)?['code'];

  /// The parts of a streamed answer.
  List<Map<String, dynamic>> get events => [
    for (final line in const LineSplitter().convert(text))
      if (line.startsWith('data: {'))
        jsonDecode(line.substring(6)) as Map<String, dynamic>,
  ];
}

/// Asks the server for [path], with POST when there is a [body].
Future<_Answer> _send(
  int port,
  String path, {
  Map<String, String> headers = const {},
  Object? body,
}) async {
  final client = HttpClient();
  try {
    final address = Uri.parse('http://127.0.0.1:$port$path');
    final request = body == null
        ? await client.getUrl(address)
        : await client.postUrl(address);
    headers.forEach(request.headers.set);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    return _Answer(
      response.statusCode,
      await utf8.decoder.bind(response).join(),
    );
  } finally {
    client.close(force: true);
  }
}
