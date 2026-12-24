import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path/path.dart' as p;

import 'wakelock_service.dart';
import 'chat_storage_service.dart';
import 'gguf_metadata.dart';
import 'log_service.dart';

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

  /// Context length of the loaded model in tokens, or 0 when none is loaded.
  final contextTokens = 0.obs;

  /// The setting the loaded model was loaded with, where 0 means automatic.
  final loadedContextSetting = 0.obs;

  /// Context lengths offered in the settings.
  static const contextLengthOptions = [2048, 4096, 8192, 16384, 32768];

  /// Prompt tokens processed at once. llamadart uses the whole context when
  /// this is not set, which makes memory use grow quickly with long contexts.
  static const _batchSize = 512;

  /// Context length used when the user has not chosen one.
  static int get automaticContextLength =>
      Platform.isAndroid || Platform.isIOS ? 2048 : 4096;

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
  final isLoadingModel = false.obs;
  final loadingProgress = 0.0.obs; // 0.0 to 1.0
  final loadingStatusMsg = ''.obs;

  /// The newest load. Starting or cancelling a load makes older ones stop.
  int _loadId = 0;
  Future<void> _engineTask = Future.value();

  bool _stopRequested = false;

  String get loadedModelFilename {
    final path = loadedModelPath.value;
    if (path.isEmpty) return '';
    return p.basename(path);
  }

  String get publicModelId {
    final filename = loadedModelFilename;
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
    try { log = Get.find<LogService>(); } catch (_) {}

    // Verify file exists first
    final file = File(path);
    if (!await file.exists()) {
      log?.error('Model file not found: $path', source: 'LLM');
      throw Exception('Model file not found: $path');
    }

    final filename = p.basename(path);
    log?.info('Loading model: $filename', source: 'LLM');

    isLoadingModel.value = true;
    loadingProgress.value = 0.0;
    loadingStatusMsg.value = 'Preparing...';

    // Enable wake lock during model loading (heavy memory operation)
    WakelockService? wakelockService;
    try {
      wakelockService = Get.find<WakelockService>();
    } catch (_) {}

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
      final sizeGb = (fileSize / (1024 * 1024 * 1024)).toStringAsFixed(1);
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
      GpuBackend parsedBackend;
      switch (storage.backendType) {
        case 'vulkan':
          parsedBackend = GpuBackend.vulkan;
          break;
        case 'opencl':
          parsedBackend = GpuBackend.opencl;
          break;
        default:
          parsedBackend = GpuBackend.cpu;
      }

      // Read gpu layers
      final userGpuLayers = storage.gpuLayers;

      // Optimize threads: 4 for both generation and batch processing to keep memory stable.
      final params = ModelParams(
        contextSize: contextSize,
        batchSize: _batchSize,
        microBatchSize: _batchSize,
        gpuLayers: userGpuLayers, 
        preferredBackend: parsedBackend,
        numberOfThreads: Platform.numberOfProcessors > 4 ? 4 : 0, 
        numberOfThreadsBatch: Platform.numberOfProcessors > 4 ? 4 : 0,
      );

      log?.info('Backend=$parsedBackend, GPU layers=$userGpuLayers, ctx=$contextSize, threads=${Platform.numberOfProcessors > 4 ? 4 : 0}', source: 'LLM');

      // Running out of memory or a GPU driver fault closes the app without an
      // error, so leave a note that explains it at the next start.
      await storage.setModelBeingLoaded(filename);
      try {
        await _engine!.loadModel(path, modelParams: params);
      } finally {
        await storage.setModelBeingLoaded('');
      }
      progressTimer.cancel();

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

      // Enable wake lock for inference on mobile (keeps app from being killed)
      final modelName = p.basenameWithoutExtension(path);
      await wakelockService?.enableForInference(modelName: modelName);

      // Brief delay to show 100%
      await Future.delayed(const Duration(milliseconds: 300));
    } catch (e) {
      isLoaded.value = false;
      loadedModelPath.value = '';
      await _fullTeardown();
      log?.error('Model load failed: $e', source: 'LLM');

      if (e.toString().contains('Failed to create context')) {
        throw Exception(
          'Not enough memory for this context length. '
          'Choose a shorter one in Settings.',
        );
      }

      // Provide a clearer error message for common Android failures
      if (Platform.isAndroid) {
        final errStr = e.toString().toLowerCase();
        if (errStr.contains('memory') || errStr.contains('alloc')) {
          throw Exception(
            'Not enough RAM to load this model. '
            'Choose a shorter context length in Settings, or try a smaller '
            'model (e.g. Gemma 2 2B at 1.6 GB).',
          );
        }
      }
      rethrow;
    } finally {
      progressTimer?.cancel();
      if (!isCancelled()) _resetLoadingState();
    }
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

  /// Tokens/patterns the model may emit that should be stripped from output.
  /// Covers ChatML, Llama, Gemma, Phi, Mistral, and other common formats.
  static final _stopPatterns = RegExp(
    r'<\|end\|>'
    r'|<\|eot_id\|>'
    r'|<\|endoftext\|>'
    r'|<\|im_end\|>'
    r'|<\|im_start\|>'
    r'|<end_of_turn>'
    r'|<start_of_turn>'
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
  static Stream<T> stopBeforeCancel<T>(
    Stream<T> source,
    void Function() stop,
  ) {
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

  /// Waits for an answer that was stopped, and refuses to interrupt others.
  Future<void> _waitForTurn() async {
    if (isGenerating.value && _stopRequested) {
      await isGenerating.stream.firstWhere((generating) => !generating);
    }
    if (_engine == null || !isLoaded.value) {
      throw StateError('No model loaded. Call loadModel() first.');
    }
    if (isGenerating.value) {
      throw StateError('Another generation is already in progress.');
    }
    _stopRequested = false;
  }

  /// Generate a streaming response.
  /// [messages] is a list of {role, content} maps.
  /// [systemPrompt] is prepended as a system message.
  /// Returns a Stream of String tokens.
  Stream<String> generate({
    required List<Map<String, String>> messages,
    String? systemPrompt,
    double temperature = 0.7,
  }) async* {
    await _waitForTurn();

    isGenerating.value = true;
    tokensPerSecond.value = 0.0;
    final stopwatch = Stopwatch()..start();
    int tokenCount = 0;

    try {
      final engine = _engine!;
      final prompt = _buildPrompt(messages, systemPrompt);
      final tokens = stopBeforeCancel(
        engine.generate(prompt),
        engine.cancelGeneration,
      ).map((token) {
        tokenCount++;
        if (stopwatch.elapsedMilliseconds > 0) {
          tokensPerSecond.value =
              tokenCount / (stopwatch.elapsedMilliseconds / 1000);
        }
        return token;
      });

      yield* untilStopPattern(tokens);
    } finally {
      stopwatch.stop();
      lastGenerationTokens.value = tokenCount;
      lastGenerationSpeed.value = tokensPerSecond.value;
      isGenerating.value = false;
    }
  }

  /// Generate a chat completion using llamadart's chat-template API.
  Stream<String> generateChatCompletion({
    required List<LlamaChatMessage> messages,
    GenerationParams params = const GenerationParams(),
  }) async* {
    await _waitForTurn();

    isGenerating.value = true;
    tokensPerSecond.value = 0.0;
    final stopwatch = Stopwatch()..start();
    int tokenCount = 0;

    try {
      final engine = _engine!;
      final chunks = stopBeforeCancel(
        engine.create(messages, params: params, toolChoice: ToolChoice.none),
        engine.cancelGeneration,
      );
      await for (final chunk in chunks) {
        final choice = chunk.choices.isNotEmpty ? chunk.choices.first : null;
        final content = choice?.delta.content;
        if (content == null || content.isEmpty) continue;

        tokenCount++;
        if (stopwatch.elapsedMilliseconds > 0) {
          tokensPerSecond.value =
              tokenCount / (stopwatch.elapsedMilliseconds / 1000);
        }
        yield content;
      }
    } finally {
      stopwatch.stop();
      lastGenerationTokens.value = tokenCount;
      lastGenerationSpeed.value = tokensPerSecond.value;
      isGenerating.value = false;
    }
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
      _engine!.cancelGeneration();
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

    // Disable wake lock when model is unloaded
    try {
      final wakelockService = Get.find<WakelockService>();
      await wakelockService.disable();
    } catch (_) {}
  }

  /// Build a single prompt string from chat messages.
  String _buildPrompt(
    List<Map<String, String>> messages,
    String? systemPrompt,
  ) {
    final buffer = StringBuffer();

    if (systemPrompt != null && systemPrompt.isNotEmpty) {
      buffer.writeln('<|system|>');
      buffer.writeln(systemPrompt);
      buffer.writeln('<|end|>');
    }

    for (final msg in messages) {
      final role = msg['role'] ?? 'user';
      final content = msg['content'] ?? '';
      buffer.writeln('<|$role|>');
      buffer.writeln(content);
      buffer.writeln('<|end|>');
    }

    buffer.writeln('<|assistant|>');
    return buffer.toString();
  }

  @override
  void onClose() {
    unloadModel();
    super.onClose();
  }
}
