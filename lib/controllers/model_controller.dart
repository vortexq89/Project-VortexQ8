import 'dart:io';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';

import '../models/ai_model_info.dart';
import '../models/download_state.dart';
import '../services/model_manager.dart';
import '../services/llm_service.dart';
import '../services/chat_storage_service.dart';
import '../services/device_memory.dart';
import '../services/log_service.dart';
import '../services/model_suggestions.dart';
import '../widgets/common.dart';
import 'navigation.dart';

class ModelController extends GetxController {
  final ModelManager _manager = Get.find<ModelManager>();
  final LlmService _llm = Get.find<LlmService>();
  final ChatStorageService _storage = Get.find<ChatStorageService>();

  // ── Observable State ──────────────────────────────────────────
  final selectedModelFilename = RxnString();
  final loadingModelFilename =
      RxnString(); // Track which one is currently loading
  final isLoadingModel = false.obs;
  final isImportingModel =
      false.obs; // True when copying file from internal storage
  final loadingStatusMsg = ''.obs;
  final loadingProgress = 0.0.obs; // 0.0 to 1.0
  final loadError = ''.obs;
  int _loadRequest = 0; // The newest load; older ones leave the state alone
  Future<void> _load = Future.value();
  bool _loadClosedApp = false;

  List<AiModelInfo> get catalog => _manager.catalog;
  List<String> get downloadedModels => _manager.downloadedModels;
  bool get isModelLoaded => _llm.isLoaded.value;
  double get tokensPerSecond => _llm.tokensPerSecond.value;

  @override
  void onInit() {
    super.onInit();
    final lastId = _storage.lastModelId;
    if (lastId.isNotEmpty) {
      selectedModelFilename.value = lastId;
    }

    // Listen to LLM service loading state for progress
    ever(_llm.loadingProgress, (double progress) {
      loadingProgress.value = progress;
    });
    ever(_llm.loadingStatusMsg, (String msg) {
      if (msg.isNotEmpty) {
        loadingStatusMsg.value = msg;
      }
    });
  }

  /// Is a specific model currently downloading?
  bool isDownloading(String filename) => _manager.isDownloading(filename);

  /// Get download state for a model.
  DownloadState? getDownloadState(String filename) =>
      _manager.getDownloadState(filename);

  /// Download a model.
  Future<void> downloadModel(AiModelInfo model) async {
    final confirmed = await _confirmLargeModel(model.sizeGb);
    if (!confirmed) return;

    LogService? log;
    try {
      log = Get.find<LogService>();
    } catch (_) {}
    log?.info(
      'Starting download: ${model.name} (${model.sizeGb} GB)',
      source: 'Download',
    );
    try {
      await _manager.downloadModel(model);
      log?.info('Download complete: ${model.name}', source: 'Download');
      if (_manager.isModelDownloaded(model)) {
        notify('${model.name} is downloaded and ready to load.');
      }
    } catch (e) {
      log?.error('Download failed: ${model.name} — $e', source: 'Download');
      notify(
        '${model.name} was not downloaded. ${errorText(e)}',
        isError: true,
      );
    }
  }

  /// Cancel download.
  void cancelDownload(String filename) {
    _manager.cancelDownload(filename);
  }

  /// Deletes a model file, and takes it out of memory first.
  Future<void> deleteModel(String filename) async {
    if (_llm.loadedModelFilename == filename) await _llm.unloadModel();
    if (selectedModelFilename.value == filename) {
      selectedModelFilename.value = null;
    }
    await _manager.deleteModel(filename);
  }

  /// Takes a model that the user added off the list, and deletes its file.
  Future<void> deleteCustomModel(AiModelInfo model) async {
    await deleteModel(model.filename);
    _manager.removeCustomModel(model.id);
  }

  /// Load a model into the LLM engine.
  Future<void> loadModel(String filename) => _load = _loadModel(filename);

  Future<void> _loadModel(String filename) async {
    // If already loading something, cancel it first
    if (isLoadingModel.value) cancelLoadModel();

    final request = ++_loadRequest;
    loadingModelFilename.value = filename;
    isLoadingModel.value = true;
    loadingStatusMsg.value = 'Preparing...';
    loadingProgress.value = 0.0;
    loadError.value = '';

    try {
      final path = _manager.getModelPathByFilename(filename);
      await _llm.loadModel(path);

      if (request != _loadRequest) return; // Was cancelled or replaced

      _loadClosedApp = false;
      selectedModelFilename.value = filename;
      _storage.lastModelId = filename;
    } catch (e) {
      if (request != _loadRequest) return;
      loadError.value = e.toString();
      LogService? log;
      try {
        log = Get.find<LogService>();
      } catch (_) {}
      log?.error('Load failed: $filename — $e', source: 'Model');
      notify('The model was not loaded. ${errorText(e)}', isError: true);
    } finally {
      if (request == _loadRequest) {
        isLoadingModel.value = false;
        loadingStatusMsg.value = '';
        loadingProgress.value = 0.0;
        loadingModelFilename.value = null;
      }
    }
  }

  /// The model from last time, when its file is still here.
  String? get readyFilename {
    final filename = selectedModelFilename.value;
    return filename != null && downloadedModels.contains(filename)
        ? filename
        : downloadedModels.firstOrNull;
  }

  /// Loads the model from last time, when none is loaded. Returns whether a
  /// question can be answered now.
  Future<bool> ensureLoaded() async {
    if (_llm.isLoaded.value) return true;
    if (isLoadingModel.value) {
      while (isLoadingModel.value) {
        await _load;
      }
      return _llm.isLoaded.value;
    }
    final filename = readyFilename;
    if (filename == null) {
      currentPage.value = AppPage.models;
      return false;
    }
    await loadModel(filename);
    return _llm.isLoaded.value;
  }

  /// The model that a program can load through the API. There is none after a
  /// load that closed the app, because the program could close it again and
  /// again.
  String? get readyForApi => _loadClosedApp ? null : readyFilename;

  /// Does the same as [ensureLoaded] for a program that uses the API.
  Future<bool> ensureLoadedForApi() async =>
      (_llm.isLoaded.value || readyForApi != null) && await ensureLoaded();

  /// If the app closed while loading a model last time, returns what to tell
  /// the user and switches a GPU setting back to CPU.
  String? recoverFromInterruptedLoad() {
    final filename = _storage.modelBeingLoaded;
    if (filename.isEmpty) return null;
    _storage.setModelBeingLoaded('');
    _loadClosedApp = true;

    final name = getModelInfo(filename)?.name ?? filename;
    final usedGpu = _storage.backendType != 'cpu';
    if (usedGpu) {
      _storage.backendType = 'cpu';
      _storage.gpuLayers = 0;
    }
    try {
      Get.find<LogService>().warn(
        'The app closed while loading $filename',
        source: 'Model',
      );
    } catch (_) {}

    final advice = usedGpu
        ? 'The GPU may not support this model, so the app now uses the CPU. '
              'You can change this in Settings.\n\n'
              'If it happens again, try a smaller model.'
        : 'This usually means the device ran out of memory. '
              'Close other apps or try a smaller model.';
    return 'The app closed while it was loading $name. $advice';
  }

  /// Cancel an in-progress model load.
  void cancelLoadModel() {
    _loadRequest++;
    _llm.cancelLoading();
    isLoadingModel.value = false;
    loadingStatusMsg.value = '';
    loadingProgress.value = 0.0;
    loadingModelFilename.value = null;
  }

  void cancelImport() {
    isImportingModel.value = false;
    loadingStatusMsg.value = '';
    loadingProgress.value = 0.0;
    loadingModelFilename.value = null;
  }

  /// Unload current model and free memory.
  Future<void> unloadCurrentModel() async {
    await _llm.unloadModel();
    // Don't clear selectedModelFilename so the user can easily re-load
  }

  /// Clear the temporary file cache used by FilePicker.
  Future<void> clearCache() async {
    try {
      await FilePicker.platform.clearTemporaryFiles();
      notify('Temporary files deleted.');
    } catch (e) {
      notify(errorText(e), isError: true);
    }
  }

  final double? memoryGb = readDeviceMemoryGb();
  static final isPhone = Platform.isAndroid || Platform.isIOS;

  Future<bool> _confirmLargeModel(double sizeGb) async {
    if (!mayNotFit(sizeGb, memoryGb, isPhone: isPhone)) return true;
    final memory = memoryGb;
    return confirm(
      title: 'This model may be too large',
      message: [
        'It needs about ${sizeGb.toStringAsFixed(1)} GB of memory',
        memory == null ? '.' : ', and this device has ${memory.round()} GB.',
        ' The app may close or become very slow.',
      ].join(),
      action: 'Use it anyway',
    );
  }

  /// Import a .gguf file via file picker.
  Future<void> importModelFromFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        onFileLoading: (FilePickerStatus status) {
          if (status == FilePickerStatus.picking) {
            // The file picker is caching the file to local storage.
            // This blocks the result for large files, so we show the UI early!
            loadingModelFilename.value = 'Your model';
            isImportingModel.value = true;
            loadingProgress.value = 0.0; // Spinner mode
            loadingStatusMsg.value = 'Reading the file...';
          }
        },
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        final name = file.name;

        if (!name.endsWith('.gguf')) {
          notify('Choose a file that ends in .gguf.', isError: true);
          return;
        }

        final sizeGb = file.size / (1024 * 1024 * 1024);
        final confirmed = await _confirmLargeModel(sizeGb);
        if (!confirmed) return;

        loadingModelFilename.value = name;
        isImportingModel.value = true;
        loadingStatusMsg.value = 'Copying to the models folder...';
        loadingProgress.value = 0.0;

        if (file.path != null) {
          // Moves the picker's temporary copy on mobile, copies on desktop
          await _manager.importPickedFile(
            file.path!,
            name,
            onProgress: (p) => loadingProgress.value = p,
            checkCancelled: () => !isImportingModel.value,
          );
        } else if (file.readStream != null) {
          // Stream if path is somehow null
          await _manager.importModelFromStream(
            filename: name,
            stream: file.readStream!,
            totalBytes: file.size,
            onProgress: (p) => loadingProgress.value = p,
            checkCancelled: () => !isImportingModel.value,
          );
        }

        if (!isImportingModel.value) return; // Cancelled

        // Check if a model with this filename already exists in the catalog
        final exists = _manager.catalog.any((m) => m.filename == name);

        if (!exists) {
          // Add to catalog so it shows up in the UI
          final customModel = AiModelInfo(
            id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
            name: name.replaceAll('.gguf', ''),
            filename: name,
            url: 'local',
            sizeGb: sizeGb,
            minRamGb: 0,
            label: 'CUSTOM',
            badge: '',
            systemPrompt: '',
          );
          _manager.addCustomModel(customModel);
        }

        notify('$name is in your library.');
      }
    } catch (e) {
      notify('The model was not imported. ${errorText(e)}', isError: true);
    } finally {
      isImportingModel.value = false;
      loadingStatusMsg.value = '';
      loadingProgress.value = 0.0;
      loadingModelFilename.value = null;

      // Clean up the massive file_picker cache
      try {
        await FilePicker.platform.clearTemporaryFiles();
      } catch (_) {}
    }
  }

  /// Import from a directory — scan for all .gguf files.
  Future<void> importFromDirectory() async {
    try {
      final dirPath = await FilePicker.platform.getDirectoryPath();
      if (dirPath == null) return;

      final dir = Directory(dirPath);
      final ggufFiles = await dir
          .list(recursive: true)
          .where((f) => f is File && f.path.endsWith('.gguf'))
          .toList();

      if (ggufFiles.isEmpty) {
        notify('There are no .gguf files in that folder.', isError: true);
        return;
      }

      int imported = 0;
      for (int i = 0; i < ggufFiles.length; i++) {
        final file = ggufFiles[i] as File;

        final sizeGb = (await file.length()) / (1024 * 1024 * 1024);
        final confirmed = await _confirmLargeModel(sizeGb);
        if (!confirmed) continue;

        loadingModelFilename.value = file.uri.pathSegments.last;
        isImportingModel.value = true;
        loadingStatusMsg.value = 'Importing ${i + 1} of ${ggufFiles.length}...';
        loadingProgress.value = 0.0;

        await _manager.importModel(
          file.path,
          onProgress: (p) => loadingProgress.value = p,
          checkCancelled: () => !isImportingModel.value,
        );

        if (!isImportingModel.value) return; // Cancelled

        final fileName = file.uri.pathSegments.last;
        final exists = _manager.catalog.any((m) => m.filename == fileName);

        if (!exists) {
          // Add to catalog so it shows up in the UI
          final customModel = AiModelInfo(
            id: 'custom_${DateTime.now().millisecondsSinceEpoch}_$i',
            name: fileName.replaceAll('.gguf', ''),
            filename: fileName,
            url: 'local',
            sizeGb: sizeGb,
            minRamGb: 0,
            label: 'CUSTOM',
            badge: '',
            systemPrompt: '',
          );
          _manager.addCustomModel(customModel);
        }

        imported++;
      }

      notify(
        imported == 1 ? '1 model imported.' : '$imported models imported.',
      );
    } catch (e) {
      notify('The model was not imported. ${errorText(e)}', isError: true);
    } finally {
      isImportingModel.value = false;
      loadingStatusMsg.value = '';
      loadingProgress.value = 0.0;
      loadingModelFilename.value = null;
    }
  }

  /// Check if a model is downloaded.
  bool isModelDownloaded(AiModelInfo model) {
    return _manager.isModelDownloaded(model);
  }

  /// Get info for a specific filename.
  AiModelInfo? getModelInfo(String filename) {
    try {
      return catalog.firstWhere((m) => m.filename == filename);
    } catch (_) {
      return null;
    }
  }

  /// Add a custom model from a URL.
  /// Does a HEAD request first to fetch file size.
  Future<void> addCustomUrlModel({
    required String name,
    required String url,
  }) async {
    // Extract filename from URL
    final uri = Uri.parse(url);
    String filename = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
    if (!filename.endsWith('.gguf')) {
      filename =
          '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}.gguf';
    }

    // Fetch file size via HEAD request
    double sizeGb = 0;
    try {
      final client = HttpClient();
      final request = await client.headUrl(uri);
      final response = await request.close();
      final contentLength = response.contentLength;
      client.close();
      if (contentLength > 0) {
        sizeGb = double.parse(
          (contentLength / (1024 * 1024 * 1024)).toStringAsFixed(2),
        );
      }
    } catch (_) {
      // HEAD failed — size stays 0 (unknown)
    }

    // Estimate min RAM (rough: model size * 1.2, rounded up to nearest 2 GB)
    int minRam = 4;
    if (sizeGb > 0) {
      minRam = ((sizeGb * 1.2) / 2).ceil() * 2;
      if (minRam < 4) minRam = 4;
    }

    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';

    final model = AiModelInfo(
      id: id,
      name: name,
      filename: filename,
      url: url,
      sizeGb: sizeGb,
      minRamGb: minRam,
      label: 'CUSTOM',
      badge: '',
      systemPrompt: '',
    );

    _manager.addCustomModel(model);

    notify('$name is in your library, ready to download.');
  }
}
