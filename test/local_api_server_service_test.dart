import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:llamadart/llamadart.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/models/message_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/function_calls.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/local_api_server_service.dart';

/// Answers without a model.
class _FakeLlm extends LlmService {
  List<String> answer = ['Hel', '', 'lo'];

  /// How long it takes to write each piece.
  Duration pause = Duration.zero;
  Object? failure;
  List<LlamaChatMessage> messages = [];
  GenerationParams params = const GenerationParams();
  List<FunctionTool> tools = [];
  bool mustCall = false;
  int answers = 0;
  int stops = 0;

  /// Holds back the answer until it is stopped.
  Completer<void>? isReading;

  @override
  Future<void> stopGeneration() async {
    stops++;
    isReading?.complete();
  }

  @override
  Future<int> countTokens(String text) async => text.length;

  @override
  Stream<String> generateChatCompletion({
    required List<LlamaChatMessage> messages,
    GenerationParams params = const GenerationParams(),
    List<FunctionTool> tools = const [],
    bool mustCall = false,
    int roomToThink = 0,
    void Function(String text)? onThought,
  }) async* {
    if (isGenerating.value) throw StateError('One at a time');
    isGenerating.value = true;
    this.messages = messages;
    this.params = params;
    this.tools = tools;
    this.mustCall = mustCall;
    lastPromptTokens = 12;
    try {
      if (failure case final QuestionTooLong failure) throw failure;
      if (isReading case final isReading?) {
        yield '';
        await isReading.future;
        return;
      }
      for (final piece in answer) {
        yield piece;
        await Future<void>.delayed(pause);
      }
      if (failure case final failure?) throw failure;
      answers++;
    } finally {
      isGenerating.value = false;
    }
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
      expect(answer.type, 'application/json');
      expect(answer.json['object'], 'chat.completion');
      expect(answer.json['model'], 'My-Model.Q4_K_M');
      final choice = (answer.json['choices'] as List).single as Map;
      expect(choice['message'], {'role': 'assistant', 'content': 'Hello'});
      expect(choice['finish_reason'], 'stop');
      expect(answer.json['usage'], {
        'prompt_tokens': 12,
        'completion_tokens': 5,
        'total_tokens': 17,
      });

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
      expect(answer.type, 'text/event-stream');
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

    test('streams each piece at once', () async {
      llm
        ..answer = ['One', ' two', ' three']
        ..pause = const Duration(milliseconds: 150);
      final watch = Stopwatch()..start();
      final arrived = <String, int>{};
      await _send(
        port,
        '/v1/chat/completions',
        headers: key(),
        body: {
          'stream': true,
          'messages': [
            {'role': 'user', 'content': 'Count'},
          ],
        },
        onPiece: (piece) {
          for (final word in ['One', 'two', 'three']) {
            if (piece.contains(word)) arrived[word] = watch.elapsedMilliseconds;
          }
        },
      );
      expect(arrived.keys, ['One', 'two', 'three']);
      expect(arrived['two']! - arrived['One']!, greaterThan(100));
      expect(arrived['three']! - arrived['two']!, greaterThan(100));
    });

    test('reports an error in the middle of a stream', () async {
      llm.failure = Exception('no memory');
      final answer = await ask({'stream': true});
      expect(answer.events.last['error'], isA<Map>());
      expect(answer.text, endsWith('data: [DONE]\n\n'));
    });

    test('explains that a question is too long', () async {
      llm.failure = const QuestionTooLong(9000, 8192);
      for (final stream in [true, false]) {
        final answer = await ask({'stream': stream});
        expect(answer.status, HttpStatus.badRequest);
        expect(answer.errorCode, 'context_length_exceeded');
        expect(answer.text, contains('9000'));
      }
    });

    test('answers several questions one after the other', () async {
      llm.pause = const Duration(milliseconds: 20);
      final answers = await Future.wait([
        for (var i = 0; i < 4; i++) ask({'stream': i.isEven}),
      ]);
      expect([for (final answer in answers) answer.status], everyElement(200));
      expect(llm.answers, 4);
    });

    test('waits for the chat in the app', () async {
      final chat = Completer<void>();
      unawaited(llm.inLine(() => chat.future));
      var isAnswered = false;
      final answer = ask().whenComplete(() => isAnswered = true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(isAnswered, isFalse);
      chat.complete();
      expect((await answer).status, HttpStatus.ok);
    });

    group('gives signs of life', () {
      setUp(() => apiServer.signOfLife = const Duration(milliseconds: 20));

      /// Asks like a program that can hang up at any time.
      Future<Socket> call({bool stream = true}) async {
        final body = jsonEncode({
          'stream': stream,
          'messages': [
            {'role': 'user', 'content': 'Hello'},
          ],
        });
        return await Socket.connect('127.0.0.1', port)
          ..write(
            'POST /v1/chat/completions HTTP/1.1\r\n'
            'Host: 127.0.0.1\r\n'
            'Authorization: Bearer ${apiServer.apiKey.value}\r\n'
            'Content-Length: ${body.length}\r\n\r\n'
            '$body',
          );
      }

      Future<void> until(bool Function() isDone) async {
        for (var i = 0; i < 200 && !isDone(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(isDone(), isTrue);
      }

      test('while a question waits', () async {
        final chat = Completer<void>();
        unawaited(llm.inLine(() => chat.future));
        final answer = ask({'stream': true});
        await Future<void>.delayed(const Duration(milliseconds: 100));
        chat.complete();
        final _Answer(:status, :text) = await answer;
        expect(status, HttpStatus.ok);
        expect(text, startsWith(': still working\n\n: still working'));
        expect(text, endsWith('data: [DONE]\n\n'));

        // It is too late for an error status then.
        final next = Completer<void>();
        unawaited(llm.inLine(() => next.future));
        llm.failure = const QuestionTooLong(9000, 8192);
        final late = ask({'stream': true});
        await Future<void>.delayed(const Duration(milliseconds: 100));
        next.complete();
        expect(
          (await late).events.single['error'],
          containsPair('code', 'context_length_exceeded'),
        );
      });

      test('before a whole answer', () async {
        llm.pause = const Duration(milliseconds: 50);
        final answer = await ask();
        expect(answer.status, HttpStatus.ok);
        expect(answer.type, 'application/json');
        expect(answer.text, startsWith('\n\n'));
        expect(answer.json['choices'][0]['message']['content'], 'Hello');

        // It stays silent while an error status is possible.
        final chat = Completer<void>();
        unawaited(llm.inLine(() => chat.future));
        llm.failure = const QuestionTooLong(9000, 8192);
        final late = ask();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        chat.complete();
        expect((await late).status, HttpStatus.badRequest);
        expect((await late).errorCode, 'context_length_exceeded');
      });

      for (final stream in [true, false]) {
        test('and stops the model when nobody listens, '
            '${stream ? 'with' : 'without'} a stream', () async {
          llm.isReading = Completer();
          final caller = await call(stream: stream);
          await until(() => llm.isGenerating.value);
          caller.destroy();
          await until(() => llm.stops == 1);
          await until(() => !llm.isBusy);

          llm.isReading = null;
          expect((await ask()).status, HttpStatus.ok);
          expect(llm.answers, 1);
        });
      }

      test('and forgets a question when nobody waits for it', () async {
        final chat = Completer<void>();
        unawaited(llm.inLine(() => chat.future));
        final caller = await call();
        await caller.first;
        caller.destroy();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        chat.complete();
        await until(() => !llm.isBusy);
        // The chat in the app was not stopped by it.
        expect(llm.stops, 0);
        expect(llm.answers, 0);
      });
    });

    group('with functions', () {
      const tools = [
        {
          'type': 'function',
          'function': {
            'name': 'read',
            'description': 'Reads a file',
            'parameters': {
              'type': 'object',
              'properties': {
                'path': {'type': 'string'},
              },
            },
          },
        },
        {
          'type': 'function',
          'function': {'name': 'list'},
        },
      ];
      const call =
          '<tool_call>{"name": "read", "arguments": {"path": "a"}}</tool_call>';

      test('gives the calls of the model to the caller', () async {
        llm.answer = ['I will', ' look.\n<tool', call.substring(5), '\n'];
        final answer = await ask({'tools': tools});
        final choice = (answer.json['choices'] as List).single as Map;
        expect(choice['finish_reason'], 'tool_calls');
        final message = choice['message'] as Map;
        expect(message['content'], 'I will look.');
        expect((message['tool_calls'] as List).single, {
          'id': matches(r'^\w{9}$'),
          'type': 'function',
          'function': {'name': 'read', 'arguments': '{"path":"a"}'},
        });

        expect(llm.mustCall, isFalse);
        expect([for (final tool in llm.tools) tool.name], ['read', 'list']);
        expect(llm.tools.first.description, 'Reads a file');
        expect(llm.tools.first.parameters['properties'], contains('path'));
        expect(llm.tools.last.parameters, containsPair('type', 'object'));
      });

      test('streams text and calls', () async {
        llm.answer = [
          'I will',
          ' look.\n<tool',
          call.substring(5),
          '\nMade up',
        ];
        final answer = await ask({'tools': tools, 'stream': true});
        final choices = [
          for (final event in answer.events)
            (event['choices'] as List).single as Map,
        ];
        final deltas = [for (final choice in choices) choice['delta'] as Map];
        expect(
          [for (final delta in deltas) ?delta['content']].join(),
          ['I will look.'].single,
        );
        final calls = [for (final delta in deltas) ...?delta['tool_calls']];
        expect(calls.single, containsPair('index', 0));
        expect(calls.single['function'], {
          'name': 'read',
          'arguments': '{"path":"a"}',
        });
        expect(choices.last['finish_reason'], 'tool_calls');
      });

      test('answers without a call as usual', () async {
        final answer = await ask({'tools': tools});
        final choice = (answer.json['choices'] as List).single as Map;
        expect(choice['message'], {'role': 'assistant', 'content': 'Hello'});
        expect(choice['finish_reason'], 'stop');
      });

      test('leaves marks alone when there are no functions', () async {
        llm.answer = [call];
        for (final options in [
          <String, Object?>{},
          {'tools': <Object>[]},
          {'tools': tools, 'tool_choice': 'none'},
        ]) {
          final choice = ((await ask(options)).json['choices'] as List).single;
          expect(choice['message'], {'role': 'assistant', 'content': call});
          expect(llm.tools, isEmpty);
        }
      });

      test('can ask for a call', () async {
        await ask({'tools': tools, 'tool_choice': 'required'});
        expect(llm.mustCall, isTrue);
        expect(llm.tools, hasLength(2));

        llm.answer = [call, '\n', call.replaceFirst('"a"', '"b"')];
        final answer = await ask({
          'tools': tools,
          'tool_choice': {
            'type': 'function',
            'function': {'name': 'read'},
          },
        });
        expect(llm.mustCall, isTrue);
        expect(llm.tools.single.name, 'read');
        final choice = (answer.json['choices'] as List).single as Map;
        expect((choice['message'] as Map)['tool_calls'], hasLength(1));

        final wrong = await ask({
          'tools': tools,
          'tool_choice': {
            'type': 'function',
            'function': {'name': 'write'},
          },
        });
        expect(wrong.status, HttpStatus.badRequest);
        expect((wrong.json['error'] as Map)['param'], 'tool_choice');
      });

      test('passes on earlier calls and their results', () async {
        await ask({
          'tools': tools,
          'messages': [
            {'role': 'user', 'content': 'What is in a?'},
            {
              'role': 'assistant',
              'content': null,
              'tool_calls': [
                {
                  'id': 'x1',
                  'type': 'function',
                  'function': {'name': 'read', 'arguments': '{"path":"a"}'},
                },
              ],
            },
            {'role': 'tool', 'tool_call_id': 'x1', 'content': 'Hello'},
          ],
        });
        final sent = llm.messages[1].parts.single as LlamaToolCallContent;
        expect((sent.id, sent.name), ('x1', 'read'));
        expect(sent.arguments, {'path': 'a'});
        final result = llm.messages[2].parts.single as LlamaToolResultContent;
        expect((result.id, result.name), ('x1', 'read'));
        expect(result.result, 'Hello');
      });

      test('explains what is wrong with a function', () async {
        for (final tools in [
          'read',
          [
            {'type': 'function'},
          ],
          [
            {
              'type': 'function',
              'function': {'name': ''},
            },
          ],
        ]) {
          final answer = await ask({'tools': tools});
          expect(answer.status, HttpStatus.badRequest);
          expect((answer.json['error'] as Map)['param'], 'tools');
        }
      });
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
  final String? type;
  final String text;

  _Answer(this.status, this.type, this.text);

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
  void Function(String piece)? onPiece,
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
    final text = StringBuffer();
    await for (final piece in utf8.decoder.bind(response)) {
      text.write(piece);
      onPiece?.call(piece);
    }
    final type = response.headers.contentType?.mimeType;
    return _Answer(response.statusCode, type, '$text');
  } finally {
    client.close(force: true);
  }
}
