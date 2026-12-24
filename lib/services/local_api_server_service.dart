import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:llamadart/llamadart.dart';

import 'chat_storage_service.dart';
import 'function_calls.dart';
import 'llm_service.dart';

class LocalApiServerService extends GetxService {
  static const defaultHost = '127.0.0.1';
  static const defaultPort = 4891;
  static const _maxRequestBytes = 16 * 1024 * 1024;
  static const _maxWaiting = 16;

  final LlmService _llm = Get.find<LlmService>();
  final ChatStorageService _storage = Get.find<ChatStorageService>();

  HttpServer? _server;

  /// The questions that wait for their answer.
  int _waiting = 0;

  /// How often a caller hears that the answer is still coming.
  @visibleForTesting
  Duration signOfLife = const Duration(seconds: 5);

  final isRunning = false.obs;
  final isStarting = false.obs;
  final errorMessage = ''.obs;
  final port = defaultPort.obs;
  final allInterfaces = false.obs;

  /// The key that callers send, and whether they have to.
  final apiKey = ''.obs;
  final requiresKey = true.obs;

  String get host => allInterfaces.value ? '0.0.0.0' : defaultHost;
  String get baseUrl {
    if (allInterfaces.value) {
      return 'http://<device-ip>:${port.value}/v1';
    }
    return 'http://$defaultHost:${port.value}/v1';
  }

  /// The file name of the model from last time, and how to load it. The server
  /// starts before the app knows its models, so the app sets these later.
  String? Function()? readyModel;
  Future<bool> Function()? loadReadyModel;

  bool get hasLoadedModel => _llm.isLoaded.value;

  /// The file name of the model that answers the next request, if there is one.
  String? get _nextModel =>
      hasLoadedModel ? _llm.loadedModelFilename : readyModel?.call();
  bool get canAnswer => _nextModel != null;
  String get modelId => LlmService.publicId(_nextModel ?? '');

  Future<LocalApiServerService> init() async {
    port.value = _normalizePort(_storage.localApiServerPort);
    allInterfaces.value = _storage.localApiAllInterfaces;
    apiKey.value = _storage.localApiKey;
    // Other devices can never connect without a key.
    requiresKey.value = allInterfaces.value || _storage.localApiRequiresKey;
    if (_storage.localApiServerEnabled) {
      await start();
    }
    return this;
  }

  Future<void> start({int? requestedPort}) async {
    final nextPort = _normalizePort(requestedPort ?? port.value);
    if (isRunning.value && nextPort == port.value) return;
    if (isRunning.value) {
      await stop(persist: false);
    }

    isStarting.value = true;
    errorMessage.value = '';

    try {
      final bindAddress = allInterfaces.value
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4;

      _server = await HttpServer.bind(bindAddress, nextPort, shared: false);
      port.value = nextPort;
      _storage.localApiServerPort = nextPort;
      _storage.localApiServerEnabled = true;
      isRunning.value = true;

      unawaited(
        _server!
            .listen(
              _handleRequest,
              onError: (Object error) {
                errorMessage.value = error.toString();
              },
            )
            .asFuture<void>(),
      );
    } catch (e) {
      _server = null;
      isRunning.value = false;
      errorMessage.value = e is SocketException
          ? 'Port $nextPort is used by another app. Choose another port.'
          : e.toString();
      // Do not rethrow here, so that app initialization can continue
      // even if the local API server fails to bind.
    } finally {
      isStarting.value = false;
    }
  }

  Future<void> stop({bool persist = true}) async {
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
    isRunning.value = false;
    if (persist) {
      _storage.localApiServerEnabled = false;
    }
  }

  Future<void> setPort(int nextPort) async {
    final normalized = _normalizePort(nextPort);
    port.value = normalized;
    _storage.localApiServerPort = normalized;
    if (isRunning.value) {
      await stop(persist: false);
      await start();
    }
  }

  /// Lets other devices on the network connect. They always need the key.
  Future<void> setAllInterfaces(bool value) async {
    allInterfaces.value = value;
    _storage.localApiAllInterfaces = value;
    if (value) setRequiresKey(true);
    if (isRunning.value) {
      // The address can only be changed by starting again.
      await stop(persist: false);
      await start();
    }
  }

  void setRequiresKey(bool value) {
    requiresKey.value = value || allInterfaces.value;
    _storage.localApiRequiresKey = requiresKey.value;
  }

  /// Makes a new key, which locks out every app that has the old one.
  void renewKey() => apiKey.value = _storage.renewLocalApiKey();

  /// Get the device's local network IP address.
  Future<String?> getDeviceIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  int _normalizePort(int value) {
    if (value < 1024 || value > 65535) return defaultPort;
    return value;
  }

  /// Whether the caller sent the key, or does not need one.
  bool _isAuthorized(HttpRequest request) {
    if (!requiresKey.value) return true;
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final sent = header.toLowerCase().startsWith('bearer ')
        ? header.substring(7).trim()
        : request.headers.value('x-api-key') ?? '';
    return apiKey.value.isNotEmpty && _isSame(sent, apiKey.value);
  }

  /// Compares all characters, so that the time it takes tells nothing about
  /// how much of a guess was right.
  static bool _isSame(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  static bool _isThisDevice(String host) =>
      const ['127.0.0.1', 'localhost', '::1'].contains(host.toLowerCase());

  /// Whether the request comes from this device and not from a website that is
  /// open in a browser on it. Only matters while no key is needed.
  bool _isLocalCaller(HttpRequest request) {
    final host = request.headers.host;
    if (host != null && !_isThisDevice(host)) return false;
    final origin = request.headers.value('origin');
    return origin == null || _isThisDevice(Uri.tryParse(origin)?.host ?? '');
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (!requiresKey.value && !_isLocalCaller(request)) {
      await _writeError(
        request.response,
        const _ApiError(
          'Websites and other devices need the API key. Turn on "Require the '
          'key" in Project VortexQ8 and send the key with the request.',
          status: HttpStatus.forbidden,
          code: 'origin_not_allowed',
        ),
      );
      return;
    }
    _applyCorsHeaders(request.response);

    if (request.method == 'OPTIONS') {
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
      return;
    }

    try {
      final path = request.uri.path;
      if (request.method == 'GET' && path == '/healthz') {
        await _writeJson(
          request.response,
          _healthJson(isAuthorized: _isAuthorized(request)),
        );
        return;
      }

      if (!_isAuthorized(request)) {
        request.response.headers.set(
          HttpHeaders.wwwAuthenticateHeader,
          'Bearer',
        );
        throw const _ApiError(
          'The API key is missing or wrong. Copy it from the API page in '
          'Project VortexQ8.',
          status: HttpStatus.unauthorized,
          code: 'invalid_api_key',
        );
      }

      if (request.method == 'GET' && path == '/v1/models') {
        await _writeJson(request.response, _modelsJson());
        return;
      }

      if (request.method == 'POST' && path == '/v1/chat/completions') {
        await _handleChatCompletions(
          request.response,
          _parseChatCompletionRequest(await _readJsonObject(request)),
        );
        return;
      }

      throw _ApiError(
        'No route for `${request.method} $path`.',
        status: HttpStatus.notFound,
        code: 'not_found',
      );
    } catch (e) {
      await _writeError(request.response, _ApiError.from(e));
    }
  }

  /// Tells anyone that the server runs, and only callers with the key more.
  Map<String, dynamic> _healthJson({required bool isAuthorized}) {
    if (!isAuthorized) return {'status': 'ok'};
    return {
      'status': 'ok',
      'ready': hasLoadedModel,
      'model': hasLoadedModel ? modelId : null,
      'busy': _llm.isBusy,
      'host': host,
      'port': port.value,
      'base_url': baseUrl,
    };
  }

  Map<String, dynamic> _modelsJson() {
    final data = canAnswer
        ? [
            {
              'id': modelId,
              'object': 'model',
              'created': 0,
              'owned_by': 'project-vortexq8',
            },
          ]
        : <Map<String, dynamic>>[];

    return {'object': 'list', 'data': data};
  }

  Future<void> _handleChatCompletions(
    HttpResponse response,
    _ChatCompletionRequest request,
  ) async {
    if (_waiting >= _maxWaiting) {
      throw const _ApiError(
        'Too many questions wait for an answer already. Try again later.',
        status: HttpStatus.tooManyRequests,
        code: 'busy',
      );
    }
    _waiting++;
    final reply = _Reply(
      response,
      isStream: request.stream,
      signOfLife: signOfLife,
    );
    try {
      await _llm.inLine(() async {
        if (!reply.isConnected) return;
        if (!hasLoadedModel && !(await loadReadyModel?.call() ?? false)) {
          throw const _ApiError(
            'No model loaded. Load a model in Project VortexQ8 first.',
            status: HttpStatus.serviceUnavailable,
            code: 'model_not_loaded',
          );
        }
        reply.onHangUp = _llm.stopGeneration;
        await (request.stream
            ? _streamChatCompletion(reply, request)
            : _sendChatCompletion(reply, request));
      });
    } catch (e) {
      // Once an answer has started, it is too late for an error status.
      if (!reply.isOpen) rethrow;
      reply.send(_ApiError.from(e).toJson());
    } finally {
      _waiting--;
      await reply.close();
    }
  }

  /// Streams the text of an answer. What the model writes goes to [written],
  /// and its function calls to [calls].
  Stream<String> _answer(
    _ChatCompletionRequest request,
    StringBuffer written,
    FunctionCallReader calls,
  ) async* {
    // Without functions, nothing in an answer is a call.
    final hasFunctions = request.tools.isNotEmpty;
    await for (final piece in _llm.generateChatCompletion(
      messages: request.messages,
      params: request.params,
      tools: request.tools,
      mustCall: request.mustCall,
    )) {
      written.write(piece);
      yield hasFunctions ? calls.add(piece) : piece;
      if (calls.isDone) break;
    }
    if (hasFunctions) yield calls.close(wasCut: _llm.lastAnswerWasCut.value);
  }

  String _finishReason(FunctionCallReader calls) => calls.calls.isNotEmpty
      ? 'tool_calls'
      : _llm.lastAnswerWasCut.value
      ? 'length'
      : 'stop';

  Future<void> _sendChatCompletion(
    _Reply reply,
    _ChatCompletionRequest request,
  ) async {
    final created = _unixSeconds();
    final id = _completionId();
    final written = StringBuffer();
    final calls = request.newCallReader();
    final answer = StringBuffer();
    await for (final piece in _answer(request, written, calls)) {
      reply.questionFits = true;
      answer.write(piece);
    }
    if (!reply.isConnected) return;

    final content = '$answer'.trim();
    reply.send({
      'id': id,
      'object': 'chat.completion',
      'created': created,
      'model': modelId,
      'choices': [
        {
          'index': 0,
          'message': {
            'role': 'assistant',
            'content': content.isEmpty && calls.calls.isNotEmpty
                ? null
                : content,
            if (calls.calls.isNotEmpty)
              'tool_calls': [
                for (final call in calls.calls) _functionCallJson(call),
              ],
          },
          'finish_reason': _finishReason(calls),
        },
      ],
      'usage': await _usageJson('$written'),
    });
  }

  Future<void> _streamChatCompletion(
    _Reply reply,
    _ChatCompletionRequest request,
  ) async {
    final created = _unixSeconds();
    final id = _completionId();
    void sendDelta(Map<String, dynamic> delta, {String? finishReason}) {
      reply.send(
        _streamChunk(
          id: id,
          created: created,
          delta: delta,
          finishReason: finishReason,
        ),
      );
    }

    final written = StringBuffer();
    final calls = request.newCallReader();
    var isFirst = true;
    var sent = 0;
    // The first piece says that the question fits. Before, the caller can still
    // get an error status.
    await for (final piece in _answer(request, written, calls)) {
      if (!reply.isConnected) return;
      if (isFirst) sendDelta({'role': 'assistant'});
      isFirst = false;
      if (piece.isNotEmpty) sendDelta({'content': piece});
      for (; sent < calls.calls.length; sent++) {
        sendDelta({
          'tool_calls': [
            {'index': sent, ..._functionCallJson(calls.calls[sent])},
          ],
        });
      }
    }
    if (!reply.isConnected) return;

    sendDelta(const {}, finishReason: _finishReason(calls));
    if (request.includeUsage) {
      reply.send({
        ..._streamChunk(id: id, created: created, delta: const {}),
        'choices': const [],
        'usage': await _usageJson('$written'),
      });
    }
  }

  static Map<String, dynamic> _functionCallJson(FunctionCall call) => {
    'id': call.id,
    'type': 'function',
    'function': {'name': call.name, 'arguments': call.arguments},
  };

  Map<String, dynamic> _streamChunk({
    required String id,
    required int created,
    required Map<String, dynamic> delta,
    String? finishReason,
  }) {
    return {
      'id': id,
      'object': 'chat.completion.chunk',
      'created': created,
      'model': modelId,
      'choices': [
        {'index': 0, 'delta': delta, 'finish_reason': finishReason},
      ],
    };
  }

  _ChatCompletionRequest _parseChatCompletionRequest(
    Map<String, dynamic> body,
  ) {
    final rawMessages = body['messages'];
    if (rawMessages is! List || rawMessages.isEmpty) {
      throw _ApiError(
        '`messages` must be a non-empty array.',
        param: 'messages',
      );
    }

    final callNames = <String, String>{};
    final messages = [
      for (final raw in rawMessages) _parseMessage(raw, callNames),
    ];

    final maxTokens =
        _readInt(body['max_completion_tokens'], 'max_completion_tokens') ??
        _readInt(body['max_tokens'], 'max_tokens');

    var params = GenerationParams(
      // Without a limit, the answer ends where the context is full.
      maxTokens: maxTokens ?? 1 << 30,
      penalty: 1.0,
      topP: 0.95,
      minP: 0.05,
    );

    final temperature = _readDouble(body['temperature'], 'temperature');
    if (temperature != null) {
      params = params.copyWith(temp: temperature);
    }

    final topP = _readDouble(body['top_p'], 'top_p');
    if (topP != null) {
      params = params.copyWith(topP: topP);
    }

    final seed = _readInt(body['seed'], 'seed');
    if (seed != null) {
      params = params.copyWith(seed: seed);
    }

    final stops = _parseStop(body['stop']);
    if (stops.isNotEmpty) {
      params = params.copyWith(stopSequences: stops);
    }

    final options = body['stream_options'];
    final choice = body['tool_choice'];
    final chosen = choice is Map ? _functionName(choice) : null;
    final tools = choice == 'none' ? const <FunctionTool>[] : _parseTools(body);
    return _ChatCompletionRequest(
      messages: messages,
      params: params,
      tools: chosen == null ? tools : [_chosenTool(tools, chosen)],
      mustCall: chosen != null || choice == 'required' && tools.isNotEmpty,
      onlyOneCall: chosen != null || body['parallel_tool_calls'] == false,
      stream: _readBool(body['stream'], 'stream') ?? false,
      includeUsage: options is Map && options['include_usage'] == true,
    );
  }

  static String? _functionName(Map<Object?, Object?> raw) {
    final function = raw['function'];
    final name = function is Map ? function['name'] : raw['name'];
    return name is String && name.trim().isNotEmpty ? name.trim() : null;
  }

  FunctionTool _chosenTool(List<FunctionTool> tools, String name) =>
      tools.where((tool) => tool.name == name).firstOrNull ??
      (throw _ApiError(
        '`tool_choice` names `$name`, which is not one of the `tools`.',
        param: 'tool_choice',
      ));

  List<FunctionTool> _parseTools(Map<String, dynamic> body) {
    final raw = body['tools'];
    if (raw == null) return const [];
    if (raw is! List) {
      throw const _ApiError('`tools` must be an array.', param: 'tools');
    }
    return [for (final tool in raw) _parseTool(tool)];
  }

  FunctionTool _parseTool(Object? raw) {
    final function = raw is Map ? raw['function'] : null;
    final name = raw is Map ? _functionName(raw) : null;
    if (function is! Map || name == null) {
      throw const _ApiError(
        'Each of the `tools` must have the type `function` and a name.',
        param: 'tools',
      );
    }
    final description = function['description'];
    final parameters = function['parameters'];
    return parameters is Map<String, dynamic> && parameters.isNotEmpty
        ? FunctionTool(
            name,
            description: description is String ? description : '',
            parameters: parameters,
          )
        : FunctionTool(
            name,
            description: description is String ? description : '',
          );
  }

  /// Reads a message. [callNames] collects which function every call was for,
  /// since results only name the call.
  LlamaChatMessage _parseMessage(Object? raw, Map<String, String> callNames) {
    if (raw is! Map) {
      throw _ApiError('Each message must be an object.');
    }

    final roleRaw = raw['role'];
    final contentRaw = raw['content'];
    if (roleRaw is! String || roleRaw.trim().isEmpty) {
      throw _ApiError(
        'Message role must be a non-empty string.',
        param: 'messages.role',
      );
    }

    final role = switch (roleRaw) {
      'developer' || 'system' => LlamaChatRole.system,
      'user' => LlamaChatRole.user,
      'assistant' => LlamaChatRole.assistant,
      'tool' => LlamaChatRole.tool,
      _ => throw _ApiError(
        'Unsupported message role `$roleRaw`.',
        param: 'messages.role',
      ),
    };

    final content = _parseMessageContent(contentRaw);
    if (role == LlamaChatRole.tool) {
      final id = raw['tool_call_id'];
      final name = raw['name'];
      return LlamaChatMessage.withContent(
        role: role,
        content: [
          LlamaToolResultContent(
            id: id is String ? id : null,
            name: callNames[id] ?? (name is String ? name : 'function'),
            result: content,
          ),
        ],
      );
    }
    final calls = role == LlamaChatRole.assistant ? raw['tool_calls'] : null;
    if (calls is! List || calls.isEmpty) {
      return LlamaChatMessage.fromText(role: role, text: content);
    }
    return LlamaChatMessage.withContent(
      role: role,
      content: [
        if (content.isNotEmpty) LlamaTextContent(content),
        for (final call in calls) _parseCall(call, callNames),
      ],
    );
  }

  LlamaToolCallContent _parseCall(Object? raw, Map<String, String> callNames) {
    final name = raw is Map ? _functionName(raw) : null;
    if (name == null) {
      throw const _ApiError(
        'Each of the `tool_calls` must have a function with a name.',
        param: 'messages.tool_calls',
      );
    }
    final id = (raw as Map)['id'];
    final function = raw['function'];
    final arguments = function is Map ? function['arguments'] : null;
    Object? decoded = arguments;
    if (arguments is String) {
      try {
        decoded = jsonDecode(arguments);
      } on FormatException {
        // What a model wrote and nobody could read
        decoded = {'arguments': arguments};
      }
    }
    if (id is String) callNames[id] = name;
    return LlamaToolCallContent(
      id: id is String ? id : null,
      name: name,
      arguments: decoded is Map<String, dynamic> ? decoded : const {},
      rawJson: arguments is String ? arguments : jsonEncode(arguments),
    );
  }

  String _parseMessageContent(Object? raw) {
    if (raw == null) return '';
    if (raw is String) return raw;
    if (raw is List) {
      final buffer = StringBuffer();
      for (final part in raw) {
        if (part is! Map) {
          throw _ApiError('Message content parts must be objects.');
        }
        final type = part['type'];
        if (type == 'text' && part['text'] is String) {
          buffer.write(part['text'] as String);
        } else {
          throw _ApiError(
            'Only text message content is supported by this local API server.',
            param: 'messages.content',
          );
        }
      }
      return buffer.toString();
    }
    throw _ApiError(
      'Message content must be a string or text content parts.',
      param: 'messages.content',
    );
  }

  List<String> _parseStop(Object? raw) {
    if (raw == null) return const [];
    if (raw is String) return [raw];
    if (raw is List && raw.every((item) => item is String)) {
      return raw.cast<String>();
    }
    throw _ApiError(
      '`stop` must be a string or an array of strings.',
      param: 'stop',
    );
  }

  int? _readInt(Object? raw, String param) {
    if (raw == null) return null;
    if (raw is int) return raw;
    throw _ApiError('`$param` must be an integer.', param: param);
  }

  double? _readDouble(Object? raw, String param) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    throw _ApiError('`$param` must be a number.', param: param);
  }

  bool? _readBool(Object? raw, String param) {
    if (raw == null) return null;
    if (raw is bool) return raw;
    throw _ApiError('`$param` must be a boolean.', param: param);
  }

  Future<Map<String, dynamic>> _readJsonObject(HttpRequest request) async {
    try {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in request) {
        bytes.add(chunk);
        if (bytes.length > _maxRequestBytes) {
          throw const _ApiError('The request is larger than 16 MB.');
        }
      }
      final raw = utf8.decode(bytes.takeBytes());
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } on _ApiError {
      rethrow;
    } catch (_) {
      throw _ApiError('Request body must be valid JSON.');
    }
    throw _ApiError('Request body must be a JSON object.');
  }

  Future<Map<String, int>> _usageJson(String written) async {
    final promptTokens = _llm.lastPromptTokens;
    final completionTokens = await _llm.countTokens(written);
    return {
      'prompt_tokens': promptTokens,
      'completion_tokens': completionTokens,
      'total_tokens': promptTokens + completionTokens,
    };
  }

  Future<void> _writeJson(
    HttpResponse response,
    Map<String, dynamic> body, {
    int statusCode = HttpStatus.ok,
  }) async {
    response.headers.contentType = ContentType.json;
    response.statusCode = statusCode;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> _writeError(HttpResponse response, _ApiError error) =>
      _writeJson(response, error.toJson(), statusCode: error.status);

  void _applyCorsHeaders(HttpResponse response) {
    response.headers
      ..set(HttpHeaders.accessControlAllowOriginHeader, '*')
      ..set(HttpHeaders.accessControlAllowMethodsHeader, 'GET, POST, OPTIONS')
      ..set(
        HttpHeaders.accessControlAllowHeadersHeader,
        'authorization, content-type, x-api-key',
      );
  }

  int _unixSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  String _completionId() => 'chatcmpl-${DateTime.now().microsecondsSinceEpoch}';

  @override
  Future<void> onClose() async {
    await stop();
    super.onClose();
  }
}

class _ChatCompletionRequest {
  final List<LlamaChatMessage> messages;
  final GenerationParams params;

  /// The functions that the model may call.
  final List<FunctionTool> tools;
  final bool mustCall;
  final bool onlyOneCall;
  final bool stream;

  /// Whether a streamed answer ends with the number of its tokens.
  final bool includeUsage;

  const _ChatCompletionRequest({
    required this.messages,
    required this.params,
    required this.tools,
    required this.mustCall,
    required this.onlyOneCall,
    required this.stream,
    required this.includeUsage,
  });

  FunctionCallReader newCallReader() =>
      FunctionCallReader(tools, onlyOne: onlyOneCall);
}

/// The way back to a caller, for a whole answer or for a stream of events.
///
/// While the caller waits, it says again and again that the answer is coming.
/// Some programs hang up when they hear nothing for minutes. This also shows
/// when the caller has gone.
class _Reply {
  final HttpResponse _response;
  final bool isStream;
  late final Timer _signOfLife;

  /// Whether the model takes the question. Until then, a whole answer stays
  /// silent, because an error needs its status.
  bool questionFits = false;

  /// Whether it has started. An error status cannot be sent after that.
  bool isOpen = false;

  /// Whether the caller still listens.
  bool isConnected = true;

  /// Is called when the caller goes away. Set it while the model answers.
  void Function()? onHangUp;

  _Reply(
    this._response, {
    required this.isStream,
    required Duration signOfLife,
  }) {
    _signOfLife = Timer.periodic(signOfLife, (_) {
      // Programs skip such lines, and empty lines before JSON.
      if (isStream) {
        _write(': still working\n\n');
      } else if (questionFits) {
        _write('\n');
      }
    });
    void hangUp(Object? _) {
      isConnected = false;
      onHangUp?.call();
    }

    unawaited(_response.done.then(hangUp, onError: hangUp));
  }

  /// Sends an event, or the whole answer.
  void send(Map<String, dynamic> json) =>
      _write(isStream ? 'data: ${jsonEncode(json)}\n\n' : jsonEncode(json));

  void _write(String text) {
    if (!isConnected) return;
    if (!isOpen) {
      isOpen = true;
      _response.bufferOutput = false; // Every word leaves at once.
      final headers = _response.headers;
      if (isStream) {
        headers
          ..contentType = ContentType('text', 'event-stream', charset: 'utf-8')
          ..set(HttpHeaders.cacheControlHeader, 'no-cache')
          ..set(HttpHeaders.connectionHeader, 'keep-alive');
      } else {
        headers.contentType = ContentType.json;
      }
    }
    _response.write(text);
  }

  Future<void> close() async {
    _signOfLife.cancel();
    onHangUp = null;
    if (!isOpen) return;
    if (isStream) _write('data: [DONE]\n\n');
    try {
      await _response.close();
    } catch (_) {
      // The caller has closed the connection.
    }
  }
}

/// An error in the format of the OpenAI API.
class _ApiError implements Exception {
  final String message;
  final int status;
  final String? code;

  /// The part of the request that is wrong.
  final String? param;

  const _ApiError(
    this.message, {
    this.status = HttpStatus.badRequest,
    this.code,
    this.param,
  });

  factory _ApiError.from(Object error) => switch (error) {
    _ApiError() => error,
    QuestionTooLong() => _ApiError(
      '$error',
      code: 'context_length_exceeded',
      param: 'messages',
    ),
    _ => _ApiError(
      'The model could not answer: $error',
      status: HttpStatus.internalServerError,
      code: 'generation_failed',
    ),
  };

  Map<String, dynamic> toJson() => {
    'error': {
      'message': message,
      'type': status == HttpStatus.tooManyRequests || status >= 500
          ? 'server_error'
          : 'invalid_request_error',
      'param': param,
      'code': code,
    },
  };
}
