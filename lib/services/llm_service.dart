import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;

import '../models/file_size.dart';
import 'chat_storage_service.dart';
import 'device_memory.dart';
import 'function_calls.dart';
import 'function_prompt.dart';
import 'gguf_metadata.dart';
import 'log_service.dart';
import 'question_reader.dart';

/// The question, with everything that comes before it, is longer than the
/// context of the model.
class QuestionTooLong implements Exception {
  /// Lengths in tokens.
  final int length;
  final int room;

  const QuestionTooLong(this.length, this.room);

  @override
  String toString() =>
      'This takes $length tokens, but the maximum context length is $room '
      'tokens. Choose a longer one in the settings.';
}

/// Wraps llamadart's LlamaEngine for model loading, generation, and lifecycle.
class LlmService extends GetxService {
  LlamaEngine? _engine;
  LlamaBackend? _backend;

  final isLoaded = false.obs;
  final isGenerating = false.obs;
  final loadedModelPath = ''.obs;
  final tokensPerSecond = 0.0.obs;
  final lastGenerationTokens = 0.obs;
  final lastGenerationSpeed = 0.0.obs;

  /// Whether the last answer ended because there was no more room for it.
  final lastAnswerWasCut = false.obs;

  /// How long the last question was, with everything that came before it.
  int lastPromptTokens = 0;

  /// How much of a long question the model has read, from 0 to 1.
  final readingProgress = 0.0.obs;
  late QuestionReader _reader;

  /// Context length of the loaded model in tokens, or 0 when none is loaded.
  final contextTokens = 0.obs;

  /// The setting the loaded model was loaded with, where 0 means automatic.
  final loadedContextSetting = 0.obs;

  /// Whether the loaded model should use the graphics chip, but the engine
  /// found none that it can use. The processor does the work then.
  final isGraphicsMissing = false.obs;

  /// Context lengths offered in the settings.
  static const contextLengthOptions = [2048, 4096, 8192, 16384, 32768];

  /// Prompt tokens processed at once. llamadart uses the whole context when
  /// this is not set, which makes memory use grow quickly with long contexts.
  static const _batchSize = 512;

  /// Context length used when the user has not chosen one. A longer one needs
  /// more memory.
  static final int automaticContextLength = Platform.isAndroid || Platform.isIOS
      ? 2048
      : (readDeviceMemoryGb() ?? 0) >= 12
      ? 8192
      : 4096;

  /// Resolves the [requested] context length, where 0 means automatic, without
  /// going past what the model was trained for ([modelLimit]).
  static int resolveContextLength(int requested, {int? modelLimit}) {
    final length = requested > 0 ? requested : automaticContextLength;
    if (modelLimit != null && modelLimit > 0 && modelLimit < length) {
      return modelLimit;
    }
    return length;
  }

  // ── Loading progress tracking ──────────────────────────────
  /// How many threads to use with [cores] logical cores.
  ///
  /// All threads wait for the slowest one. Where there are few cores, one is
  /// left for drawing the answer, which made answers 70% faster on four cores.
  /// Phones have few fast cores and get hot, so they use four. Computers mostly
  /// have two logical cores for each real one, and more threads than real cores
  /// make a model slower.
  static int threadsFor(int cores) {
    if (cores <= 4) return max(cores - 1, 1);
    if (Platform.isAndroid || Platform.isIOS) return 4;
    return (cores ~/ 2).clamp(4, 12);
  }

  final isLoadingModel = false.obs;
  final loadingProgress = 0.0.obs; // 0.0 to 1.0
  final loadingStatusMsg = ''.obs;

  /// The newest load. Starting or cancelling a load makes older ones stop.
  int _loadId = 0;
  Future<void> _engineTask = Future.value();

  bool _stopRequested = false;

  /// Whether the last answer was stopped, for example by another model.
  bool get wasStopped => _stopRequested;

  String get loadedModelFilename {
    final path = loadedModelPath.value;
    if (path.isEmpty) return '';
    return p.basename(path);
  }

  /// What a model is called in the API.
  static String publicId(String filename) {
    if (filename.isEmpty) return 'local';
    final stem = filename.toLowerCase().endsWith('.gguf')
        ? filename.substring(0, filename.length - 5)
        : p.basenameWithoutExtension(filename);
    return stem
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
  }

  /// Initialize the service.
  Future<LlmService> init() async {
    // Backend is created fresh per loadModel() call — no init needed here
    return this;
  }

  /// Cancel an in-progress model load.
  void cancelLoading() {
    _loadId++;
    _resetLoadingState();
  }

  /// Runs [task] after earlier loads and unloads have finished. The engine
  /// never answers if it is shut down while it is still loading.
  Future<void> _afterEngineTasks(Future<void> Function() task) {
    final result = _engineTask.then((_) => task());
    _engineTask = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Load a GGUF model from [path] with progress tracking.
  ///
  /// Returns without loading when the load is cancelled or replaced.
  Future<void> loadModel(String path) {
    final id = ++_loadId;
    return _afterEngineTasks(() async {
      if (id == _loadId) await _loadModel(path, () => id != _loadId);
    });
  }

  Future<void> _loadModel(String path, bool Function() isCancelled) async {
    // llamadart has no engine for 32-bit Android
    if (const [Abi.androidArm, Abi.androidIA32].contains(Abi.current())) {
      throw Exception(
        'This is the 32-bit version of the app, and AI models need the 64-bit '
        'one. Install the 64-bit version if your device supports it.',
      );
    }

    LogService? log;
    try {
      log = Get.find<LogService>();
    } catch (_) {}

    // Verify file exists first
    final file = File(path);
    if (!await file.exists()) {
      log?.error('Model file not found: $path', source: 'LLM');
      throw Exception('Its file was not found: $path');
    }

    final filename = p.basename(path);
    log?.info('Loading model: $filename', source: 'LLM');

    isLoadingModel.value = true;
    loadingProgress.value = 0.0;
    loadingStatusMsg.value = 'Preparing...';

    // Unload previous if any — MUST fully tear down engine + backend
    if (_engine != null || isLoaded.value) {
      loadingStatusMsg.value = 'Unloading previous model...';
      loadingProgress.value = 0.05;
      await _fullTeardown();
      // Give native side time to release resources
      await Future.delayed(const Duration(milliseconds: 500));
      if (isCancelled()) return;
    }

    // Fresh backend + engine for every load — prevents stale native state
    // Wrapped in try-catch to handle SELinux crashes on Android where
    // ggml_backend_load_all() attempts to scan '/' which is denied.
    try {
      _backend = LlamaBackend();
      _engine = LlamaEngine(_backend!);
      await waitForEngine(_backend!);
    } catch (e) {
      // Not disposed: an engine that did not start never confirms it.
      _backend = null;
      _engine = null;
      if (!isCancelled()) _resetLoadingState();
      log?.error('Engine init failed: $e', source: 'LLM');
      throw Exception(
        'Failed to initialize AI engine. '
        'This may be a device compatibility issue. '
        'Error: $e',
      );
    }

    Timer? progressTimer;
    try {
      if (isCancelled()) {
        await _fullTeardown();
        return;
      }
      loadingStatusMsg.value = 'Loading into memory...';
      loadingProgress.value = 0.1;

      // Get file size for display
      final fileSize = await file.length();
      final sizeGb = (fileSize / bytesPerGb).toStringAsFixed(1);
      if (!isCancelled()) {
        loadingStatusMsg.value = 'Loading $sizeGb GB into memory...';
      }

      // The engine does not report progress, so animate it while loading
      final loadTime = Stopwatch()..start();
      progressTimer = Timer.periodic(const Duration(milliseconds: 300), (
        timer,
      ) {
        if (isCancelled()) {
          timer.cancel();
          return;
        }
        if (loadTime.elapsed > const Duration(seconds: 30)) {
          loadingStatusMsg.value =
              'Still loading $sizeGb GB. This can take a few minutes...';
        }
        // Gradually increase progress (asymptotic approach to 0.95)
        final current = loadingProgress.value;
        if (current < 0.95) {
          loadingProgress.value = current + (0.95 - current) * 0.04;
        }
      });

      if (isCancelled()) {
        progressTimer.cancel();
        await _fullTeardown();
        return;
      }

      // Map the string backend to GpuBackend enum
      final storage = Get.find<ChatStorageService>();
      final contextSetting = storage.contextLength;
      final contextSize = resolveContextLength(
        contextSetting,
        modelLimit: await readGgufContextLength(path),
      );
      final parsedBackend = switch (storage.backendType) {
        'vulkan' => GpuBackend.vulkan,
        'opencl' => GpuBackend.opencl,
        'metal' => GpuBackend.metal,
        _ => GpuBackend.cpu,
      };

      // Read gpu layers
      final userGpuLayers = storage.gpuLayers;

      final threads = threadsFor(Platform.numberOfProcessors);
      final params = ModelParams(
        contextSize: contextSize,
        batchSize: _batchSize,
        microBatchSize: _batchSize,
        gpuLayers: userGpuLayers,
        preferredBackend: parsedBackend,
        numberOfThreads: threads,
        numberOfThreadsBatch: threads,
      );

      log?.info(
        'Backend=$parsedBackend, GPU layers=$userGpuLayers, ctx=$contextSize, threads=$threads',
        source: 'LLM',
      );

      // Running out of memory or a GPU driver fault closes the app without an
      // error, so leave a note that explains it at the next start.
      await storage.setModelBeingLoaded(filename);
      try {
        await _engine!.loadModel(path, modelParams: params);
      } finally {
        await storage.setModelBeingLoaded('');
      }
      progressTimer.cancel();
      isGraphicsMissing.value =
          parsedBackend != GpuBackend.cpu &&
          userGpuLayers > 0 &&
          await _engine!.getBackendName() == 'CPU';
      if (isGraphicsMissing.value) {
        log?.warn('No graphics chip found for $parsedBackend', source: 'LLM');
      }
      _reader = await _readerFor(_engine!);

      if (isCancelled()) {
        // User cancelled while loading — full cleanup
        await _fullTeardown();
        return;
      }

      loadingProgress.value = 1.0;
      loadingStatusMsg.value = 'Ready!';
      isLoaded.value = true;
      loadedModelPath.value = path;
      contextTokens.value = contextSize;
      loadedContextSetting.value = contextSetting;
      log?.info('Model loaded successfully: $filename', source: 'LLM');

      // Brief delay to show 100%
      await Future.delayed(const Duration(milliseconds: 300));
    } catch (e) {
      isLoaded.value = false;
      loadedModelPath.value = '';
      await _fullTeardown();
      log?.error('Model load failed: $e', source: 'LLM');
      throw Exception(
        loadProblem(
          '$e',
          usesGpu: Get.find<ChatStorageService>().backendType != 'cpu',
        ),
      );
    } finally {
      progressTimer?.cancel();
      if (!isCancelled()) _resetLoadingState();
    }
  }

  /// Says what a failed load means. Only the log has the words of the engine.
  @visibleForTesting
  static String loadProblem(String error, {bool usesGpu = false}) {
    if (error.contains('Failed to create context')) {
      return 'Not enough memory for this context length. '
          'Choose a shorter one in Settings.';
    }
    // The part that uses the processor did not start either.
    if (error.contains('registeredBackends=[]')) {
      return Platform.isLinux
          ? 'Your system is missing a library that it needs. Install '
                '"libgomp1" (on Fedora "libgomp") with your package manager, '
                'and start the app again.'
          : 'A part of the app is missing. Install the app again.';
    }
    if (Platform.isAndroid &&
        RegExp('memory|alloc', caseSensitive: false).hasMatch(error)) {
      return 'Not enough memory for this model. Choose a shorter context '
          'length in Settings, or try a smaller model.';
    }
    if (error.contains('Failed to load model')) {
      return usesGpu
          ? 'The graphics chip may have too little memory for it. Choose fewer '
                'layers or the processor in Settings. If that does not help, '
                'download the model again.'
          : 'Its file may be damaged, or too new for this version of the app. '
                'Download it again, or try another model.';
    }
    return error.replaceFirst('Exception: ', '');
  }

  /// Waits until the engine has started.
  ///
  /// llamadart starts it in a background isolate. When that fails, for example
  /// because its library is missing, no error is reported
  /// and every later call waits forever.
  @visibleForTesting
  static Future<void> waitForEngine(
    LlamaBackend backend, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    await backend.getBackendName().timeout(
      timeout,
      onTimeout: () => throw Exception('The AI engine did not start.'),
    );
  }

  void _resetLoadingState() {
    isLoadingModel.value = false;
    loadingProgress.value = 0.0;
    loadingStatusMsg.value = '';
  }

  /// Markers that end an answer. A model writes them as text when its chat
  /// template is missing or wrong.
  static final _stopPatterns = RegExp(
    r'<\|end\|>'
    r'|<\|eot_id\|>'
    r'|<\|endoftext\|>'
    r'|<\|im_end\|>'
    r'|<\|im_start\|>'
    r'|<end_of_turn>'
    r'|<start_of_turn>'
    r'|<turn\|>'
    r'|<\|turn>'
    r'|<\|assistant\|>'
    r'|<\|user\|>'
    r'|<\|system\|>'
    r'|<\|pad\|>'
    r'|</s>'
    r'|<s>'
    r'|\[INST\]'
    r'|\[/INST\]'
    r'|\[end\]',
  );

  /// Passes [tokens] on until the first stop pattern, then ends the stream.
  ///
  /// The last characters are held back, because a stop pattern can arrive
  /// split over several tokens.
  @visibleForTesting
  static Stream<String> untilStopPattern(Stream<String> tokens) async* {
    const heldBack = 30;
    var buffer = '';

    await for (final token in tokens) {
      buffer += token;

      final stop = _stopPatterns.firstMatch(buffer);
      if (stop != null) {
        buffer = buffer.substring(0, stop.start);
        break;
      }

      if (buffer.length > heldBack + 10) {
        final end = buffer.length - heldBack;
        yield buffer.substring(0, end);
        buffer = buffer.substring(end);
      }
    }

    final rest = buffer.trimRight();
    if (rest.isNotEmpty) yield rest;
  }

  /// Makes ending [source] early safe.
  ///
  /// llamadart frees its stop flag as soon as its stream is cancelled, so the
  /// engine can miss the request and keep writing, which blocks everything
  /// that is asked next. This calls [stop] and waits for the engine instead.
  @visibleForTesting
  static Stream<T> stopBeforeCancel<T>(Stream<T> source, void Function() stop) {
    final finished = Completer<void>();
    var cancelled = false;
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () => source.listen(
        (event) {
          if (!cancelled) controller.add(event);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!cancelled) controller.addError(error, stackTrace);
        },
        onDone: () {
          finished.complete();
          controller.close();
        },
      ),
      onCancel: () {
        cancelled = true;
        if (!finished.isCompleted) stop();
        return finished.future;
      },
    );
    return controller.stream;
  }

  /// How many answers were asked for and are not done yet.
  int _inLine = 0;
  Future<void> _last = Future.value();
  bool get isBusy => _inLine > 0;

  /// Does [work] when everything that was asked for before is done. The chat
  /// and the API share the model, and it answers one question at a time.
  Future<T> inLine<T>(Future<T> Function() work) async {
    final before = _last;
    final done = Completer<void>();
    _last = done.future;
    _inLine++;
    await before;
    try {
      return await work();
    } finally {
      _inLine--;
      done.complete();
    }
  }

  static Future<QuestionReader> _readerFor(LlamaEngine engine) async {
    final metadata = await engine.getMetadata();
    return QuestionReader(
      (text) => engine
          .generate(text, params: const GenerationParams(maxTokens: 0))
          .drain(),
      // Mamba, RWKV and the models that are partly like them
      canForget: !metadata.keys.any(
        RegExp(r'\.(ssm|wkv|shortconv)\.').hasMatch,
      ),
    );
  }

  /// Streams the answer to a chat, without the model's private reasoning.
  ///
  /// [messages] is a list of {role, content} maps.
  Stream<String> generate({
    required List<Map<String, String>> messages,
    String? systemPrompt,
    double temperature = 0.7,
  }) {
    final answer = generateChatCompletion(
      messages: [
        if (systemPrompt != null && systemPrompt.isNotEmpty)
          LlamaChatMessage.fromText(
            role: LlamaChatRole.system,
            text: systemPrompt,
          ),
        for (final message in messages)
          LlamaChatMessage.fromText(
            role: message['role'] == 'assistant'
                ? LlamaChatRole.assistant
                : LlamaChatRole.user,
            text: message['content'] ?? '',
          ),
      ],
      params: GenerationParams(
        // An answer may take all the room that is left in the context.
        maxTokens: contextTokens.value > 0
            ? contextTokens.value
            : GenerationParams().maxTokens,
        temp: temperature,
        topP: 0.95,
        minP: 0.05,
      ),
    );
    return untilStopPattern(withoutThoughts(answer));
  }

  static const _thoughtMarkers = {
    '<think>': '</think>',
    '<|channel>': '<channel|>',
  };

  /// Leaves out reasoning that a model writes before its answer.
  @visibleForTesting
  static Stream<String> withoutThoughts(Stream<String> tokens) async* {
    var buffer = '';
    String? end;
    var isAnswer = false;

    await for (final token in tokens) {
      if (isAnswer) {
        yield token;
        continue;
      }
      buffer = (buffer + token).trimLeft();
      while (buffer.isNotEmpty) {
        if (end != null) {
          final index = buffer.indexOf(end);
          if (index < 0) break;
          // Another thought can follow, so what comes next is checked again.
          buffer = buffer.substring(index + end.length).trimLeft();
          end = null;
          continue;
        }
        final marker = _thoughtMarkers.keys
            .where(buffer.startsWith)
            .firstOrNull;
        if (marker != null) {
          end = _thoughtMarkers[marker];
          continue;
        }
        // Too short to tell
        if (_thoughtMarkers.keys.any((m) => m.startsWith(buffer))) break;
        isAnswer = true;
        yield buffer;
        break;
      }
    }
    if (!isAnswer && end == null && buffer.isNotEmpty) yield buffer;
  }

  /// Streams an answer, using the chat template that comes with the model.
  ///
  /// The first piece is empty. It comes when the question fits, before the
  /// model reads it, which can take a while. Only one answer can be written at
  /// a time, see [inLine].
  ///
  /// The model may call the functions in [tools], and has to when [mustCall] is
  /// set. The answer then has the calls in the way that this model writes them,
  /// see [FunctionCallReader].
  Stream<String> generateChatCompletion({
    required List<LlamaChatMessage> messages,
    GenerationParams params = const GenerationParams(),
    List<FunctionTool> tools = const [],
    bool mustCall = false,
  }) async* {
    if (_engine == null || !isLoaded.value) {
      throw StateError('No model loaded. Call loadModel() first.');
    }
    if (isGenerating.value) {
      throw StateError('Another generation is already in progress.');
    }
    _stopRequested = false;
    isGenerating.value = true;
    tokensPerSecond.value = 0.0;
    lastAnswerWasCut.value = false;
    // Starts with the first token, since reading the question is not writing.
    final writing = Stopwatch();
    var tokenCount = 0;

    try {
      final (question, answer) = await _prepare(
        messages,
        params,
        tools,
        mustCall,
      );
      yield '';
      await _reader.read(
        question,
        isStopped: () => _stopRequested,
        onProgress: (progress) => readingProgress.value = progress,
      );
      if (_stopRequested) return;
      await for (final content in answer) {
        if (content.isEmpty) continue;

        tokenCount++;
        writing.start();
        if (tokenCount > 1 && writing.elapsedMilliseconds > 0) {
          tokensPerSecond.value =
              (tokenCount - 1) / (writing.elapsedMilliseconds / 1000);
        }
        yield content;
      }
      writing.stop();
      if (!_stopRequested) {
        // Some tokens arrive together, so the count can be a little too low.
        final used = lastPromptTokens + tokenCount * 1.02;
        lastAnswerWasCut.value =
            tokenCount >= params.maxTokens || used >= contextTokens.value - 8;
      }
    } finally {
      lastGenerationTokens.value = tokenCount;
      lastGenerationSpeed.value = tokensPerSecond.value;
      readingProgress.value = 0;
      isGenerating.value = false;
    }
  }

  /// The text that the engine gets for [messages], and the answer to it. The
  /// engine starts when something listens to the answer.
  Future<(String question, Stream<String> answer)> _prepare(
    List<LlamaChatMessage> messages,
    GenerationParams params,
    List<FunctionTool> tools,
    bool mustCall,
  ) async {
    final engine = _engine!;
    // One token at a time, so that the answer appears evenly.
    params = params.copyWith(streamBatchTokenThreshold: 1);

    String? prompt;
    var start = '';
    if (tools.isNotEmpty || messages.any(_isAboutCalls)) {
      final metadata = await engine.getMetadata();
      final template =
          metadata['tokenizer.chat_template.tool_use'] ??
          metadata['tokenizer.chat_template'] ??
          '';
      Future<String> token(String name) async {
        final id = int.tryParse(metadata['tokenizer.ggml.${name}_id'] ?? '');
        return id == null ? '' : engine.detokenize([id], special: true);
      }

      prompt = functionPrompt(
        template,
        messages: messages,
        tools: tools,
        bosToken: await token('bos_token'),
        eosToken: await token('eos_token'),
      );
      if (prompt == null) {
        messages = explainFunctions(messages, tools, mustCall: mustCall);
      } else if (mustCall) {
        start = startOfCall(template, tools.length == 1 ? tools[0].name : null);
        prompt += start;
      }
    }

    final hasOwnPrompt = prompt != null;
    prompt ??= (await engine.chatTemplate(
      messages,
      toolChoice: ToolChoice.none,
      enableThinking: false,
    )).prompt;
    lastPromptTokens = await engine.getTokenCount(prompt);
    if (lastPromptTokens >= contextTokens.value && contextTokens.value > 0) {
      throw QuestionTooLong(lastPromptTokens, contextTokens.value);
    }

    if (!hasOwnPrompt) {
      final answer = stopBeforeCancel(
        engine.create(
          messages,
          params: params,
          toolChoice: ToolChoice.none,
          enableThinking: false,
        ),
        engine.cancelGeneration,
      );
      return (
        prompt,
        answer.map((chunk) => chunk.choices.firstOrNull?.delta.content ?? ''),
      );
    }
    final answer = stopBeforeCancel(
      engine.generate(
        prompt,
        params: params.copyWith(
          stopSequences: [...params.stopSequences, ...endsOfAnswers],
          preservedTokens: marksOfCalls,
        ),
      ),
      engine.cancelGeneration,
    );
    return (
      prompt,
      withoutThoughts(start.isEmpty ? answer : _after(start, answer)),
    );
  }

  static bool _isAboutCalls(LlamaChatMessage message) => message.parts.any(
    (part) => part is LlamaToolCallContent || part is LlamaToolResultContent,
  );

  static Stream<String> _after(String start, Stream<String> answer) async* {
    yield start;
    yield* answer;
  }

  /// Context length of the loaded model in tokens, or 0 when it is not known.
  Future<int> getContextSize() async {
    if (_engine == null || !isLoaded.value) return 0;
    try {
      return await _engine!.getContextSize();
    } catch (_) {
      return 0;
    }
  }

  Future<int> countTokens(String text) async {
    if (_engine == null || !isLoaded.value) return 0;
    try {
      return await _engine!.getTokenCount(text);
    } catch (_) {
      return 0;
    }
  }

  /// Stop ongoing generation.
  Future<void> stopGeneration() async {
    if (!isGenerating.value) return;
    // The answer clears isGenerating when the engine has really stopped.
    _stopRequested = true;
    _engine?.cancelGeneration();
  }

  /// Full native teardown — dispose engine AND backend to prevent stale state.
  Future<void> _fullTeardown() async {
    if (_engine != null) {
      // The engine finishes the current answer before it handles anything else
      await stopGeneration();
      try {
        await _engine!.dispose();
      } catch (_) {
        // Engine may already be in broken state — ignore
      }
      _engine = null;
    }
    // Also destroy the backend — it can't be reused after engine disposal
    _backend = null;
    isLoaded.value = false;
    loadedModelPath.value = '';
    contextTokens.value = 0;
    tokensPerSecond.value = 0.0;
  }

  /// Unload the current model and free memory.
  Future<void> unloadModel() async {
    cancelLoading();
    await _afterEngineTasks(_fullTeardown);
  }

  @override
  void onClose() {
    unloadModel();
    super.onClose();
  }
}
