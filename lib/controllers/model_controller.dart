import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../models/ai_model_info.dart';
import '../models/file_size.dart';
import '../services/background_optimizer_service.dart';
import '../services/file_download.dart';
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
  late final _notWanted = _storage.modelNotWanted.obs;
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

    unawaited(_lookAtDevice());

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

  /// Download a model.
  Future<void> downloadModel(AiModelInfo model) async {
    if (!await _confirmLargeModel(model.loadedGb)) return;
    if (!await _hasRoomFor(model)) return;

    final log = _log;
    log?.info(
      'Starting download: ${model.name} (${model.sizeGb} GB)',
      source: 'Download',
    );
    try {
      final download = _manager.downloadModel(model);
      unawaited(BackgroundOptimizerService.checkAndPrompt());
      await download;
      if (_manager.isModelDownloaded(model)) {
        log?.info('Download complete: ${model.name}', source: 'Download');
        final isFirst = !_llm.isLoaded.value && !isLoadingModel.value;
        notify(
          isFirst
              ? '${model.name} is downloaded. It is loading now.'
              : '${model.name} is downloaded and ready to load.',
        );
        if (isFirst) unawaited(loadModel(model.filename));
      } else {
        log?.info('Download cancelled: ${model.name}', source: 'Download');
      }
    } catch (e) {
      final cause = e is DownloadException && e.cause != null
          ? ' (${e.cause})'
          : '';
      log?.error(
        'Download failed: ${model.name}. $e$cause',
        source: 'Download',
      );
      notify(
        '${model.name} was not downloaded. ${errorText(e)}',
        isError: true,
      );
    }
  }

  void cancelDownload(String filename) => _manager.cancelDownload(filename);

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

    try {
      final path = _manager.getModelPathByFilename(filename);
      await _llm.loadModel(path);

      if (request != _loadRequest) return; // Was cancelled or replaced

      _loadClosedApp = false;
      selectedModelFilename.value = filename;
      _storage.lastModelId = filename;
    } catch (e) {
      if (request != _loadRequest) return;
      _log?.error('Load failed: $filename: $e', source: 'Model');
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

  /// The model from last time when its file is still here, or else the one that
  /// gives the best answers on this device.
  String? get readyFilename {
    final filename = selectedModelFilename.value;
    if (filename != null && downloadedModels.contains(filename)) {
      return filename;
    }
    final device = this.device.value;
    AiModelInfo? best;
    for (final model in catalog) {
      if (device == null || !device.canRun(model)) continue;
      if (!downloadedModels.contains(model.filename)) continue;
      if (best == null || device.valueOf(model) > device.valueOf(best)) {
        best = model;
      }
    }
    return best?.filename ?? downloadedModels.firstOrNull;
  }

  /// Loads the model for the next question, when none is loaded. Returns
  /// whether the question can be answered now.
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
  /// the user and goes back from the graphics chip to the processor.
  String? recoverFromInterruptedLoad() {
    final filename = _storage.modelBeingLoaded;
    if (filename.isEmpty) return null;
    final usedGpu = _storage.wasLoadedWithGraphics;
    _storage.setModelBeingLoaded('');
    _loadClosedApp = true;

    final name = getModelInfo(filename)?.name ?? filename;
    if (usedGpu) _storage.backendType = 'cpu';
    _log?.warn('The app closed while loading $filename', source: 'Model');

    final advice = usedGpu
        ? 'The graphics chip may not support this model, so the app now uses '
              'the processor. '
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

  /// What this device can run models with, or null when it does not say.
  final device = Rxn<Device>();
  static final isPhone = Platform.isAndroid || Platform.isIOS;

  Future<void> _lookAtDevice() async {
    final memory = readDeviceMemoryGb();
    if (memory == null) return;
    Device withCard(double graphicsGb) => Device(
      memory,
      graphicsGb: graphicsGb,
      isPhone: isPhone,
      isApple: Abi.current() == Abi.macosArm64,
    );
    device.value = withCard(0);
    if (_storage.backendType == 'cpu') return;
    final graphics = await readGraphicsMemoryGb();
    if (graphics > 0) device.value = withCard(graphics);
    _log?.info(
      'This device has ${memory.toStringAsFixed(1)} GB of memory, and '
      '${graphics.toStringAsFixed(1)} GB on a graphics card',
      source: 'Model',
    );
  }

  /// The catalog model with the best answers on this device.
  AiModelInfo? get bestChatModel {
    final device = this.device.value;
    if (device == null) return catalog.firstOrNull;
    return suggestModels(catalog, device)[ModelPurpose.chat] ??
        catalog.firstOrNull;
  }

  /// The best model for this device, when all that are here are much smaller
  /// and the user has not turned it down.
  AiModelInfo? get strongerModel {
    final best = device.value == null ? null : bestChatModel;
    if (best == null || best.id == _notWanted.value) return null;
    if (_manager.downloads.containsKey(best.filename)) return null;
    final largest = _manager.sizesGb.values.fold(0.0, max);
    return largest < best.loadedGb * 0.4 ? best : null;
  }

  void hideStrongerModel() {
    _notWanted.value = strongerModel?.id ?? _notWanted.value;
    _storage.modelNotWanted = _notWanted.value;
  }

  LogService? get _log =>
      Get.isRegistered<LogService>() ? Get.find<LogService>() : null;

  Future<bool> _confirmLargeModel(double loadedGb) async {
    if (!mayNotFit(loadedGb, device.value)) return true;
    final memory = device.value?.memoryGb;
    return confirm(
      title: 'This model may be too large',
      message: [
        'It needs about ${loadedGb.toStringAsFixed(1)} GB of memory',
        memory == null ? '.' : ', and this device has ${memory.round()} GB.',
        ' The app may close or become very slow.',
      ].join(),
      action: 'Use it anyway',
    );
  }

  /// Adds a model file that the user has. A computer uses it where it is, and a
  /// phone takes over the copy that its file picker makes.
  Future<void> importModelFromFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        onFileLoading: (FilePickerStatus status) {
          if (status == FilePickerStatus.picking && isPhone) {
            // The copy of a large file takes a while.
            loadingModelFilename.value = 'Your model';
            isImportingModel.value = true;
            loadingProgress.value = 0.0; // Spinner mode
            loadingStatusMsg.value = 'Reading the file...';
          }
        },
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (!file.name.toLowerCase().endsWith('.gguf')) {
        notify('Choose a file that ends in .gguf.', isError: true);
        return;
      }
      if (!await _confirmLargeModel(file.size / bytesPerGb)) return;

      if (!isPhone) {
        if (!await _manager.linkModel(file.path!)) {
          notify('There already is a model with this name.', isError: true);
          return;
        }
      } else {
        loadingModelFilename.value = file.name;
        isImportingModel.value = true;
        loadingStatusMsg.value = 'Copying to the models folder...';
        loadingProgress.value = 0.0;
        if (file.path != null) {
          await _manager.moveModel(
            file.path!,
            file.name,
            onProgress: (progress) => loadingProgress.value = progress,
            isCancelled: () => !isImportingModel.value,
          );
        } else if (file.readStream != null) {
          await _manager.importModelFromStream(
            filename: file.name,
            stream: file.readStream!,
            totalBytes: file.size,
            onProgress: (progress) => loadingProgress.value = progress,
            checkCancelled: () => !isImportingModel.value,
          );
        }
        if (!isImportingModel.value) return; // Cancelled
      }
      _addToList(file.name, file.size);
      notify('${file.name} is in your library.');
    } catch (e) {
      notify('The model was not added. ${errorText(e)}', isError: true);
    } finally {
      if (isPhone) {
        cancelImport();
        try {
          await FilePicker.platform.clearTemporaryFiles();
        } catch (_) {
          // The system deletes them later.
        }
      }
    }
  }

  /// Adds every model in a folder of a computer. The files stay where they are.
  Future<void> importFromDirectory() async {
    try {
      final folder = await FilePicker.platform.getDirectoryPath();
      if (folder == null) return;
      final files = [
        await for (final file in Directory(folder).list(recursive: true))
          if (file is File && file.path.toLowerCase().endsWith('.gguf')) file,
      ];
      if (files.isEmpty) {
        notify('There are no .gguf files in that folder.', isError: true);
        return;
      }
      var added = 0;
      for (final file in files) {
        if (!await _manager.linkModel(file.path)) continue;
        _addToList(p.basename(file.path), await file.length());
        added++;
      }
      notify(switch (added) {
        0 => 'You already have models with these names.',
        1 => '1 model added.',
        _ => '$added models added.',
      });
    } catch (e) {
      notify('The models were not added. ${errorText(e)}', isError: true);
    }
  }

  void _addToList(String filename, int bytes) {
    if (_manager.catalog.any((model) => model.filename == filename)) return;
    _manager.addCustomModel(
      AiModelInfo(
        id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
        name: filename.replaceFirst(
          RegExp(r'\.gguf$', caseSensitive: false),
          '',
        ),
        filename: filename,
        url: 'local',
        sizeGb: bytes / bytesPerGb,
        isCustom: true,
      ),
    );
  }

  /// Lets the user choose the folder for models, and moves the ones that are
  /// here if they want. Returns whether there is a new folder.
  Future<bool> chooseModelsFolder() async {
    if (_manager.downloads.isNotEmpty) {
      notify(
        'Wait until the download is finished, or cancel it.',
        isError: true,
      );
      return false;
    }
    final old = _manager.modelsDir;
    try {
      final folder = await FilePicker.platform.getDirectoryPath();
      if (folder == null || p.equals(folder, old)) return false;
      final size = await _manager.sizeOfFolder();
      final move =
          size > 0 &&
          await confirm(
            title: 'Move your models as well?',
            message:
                'There are ${formatSize(size)} of models in $old. They can '
                'move to the new folder, or stay there. You can use them in '
                'both cases.',
            action: 'Move them',
            cancel: 'Leave them there',
          );
      if (move) {
        // Windows does not let go of a file that is in use.
        await _llm.unloadModel();
        loadingModelFilename.value = 'Your models';
        loadingStatusMsg.value = 'Moving to the new folder...';
        loadingProgress.value = 0.0;
        isImportingModel.value = true;
      }
      await _manager.changeFolder(
        folder,
        move: move,
        onProgress: (progress) => loadingProgress.value = progress,
        isCancelled: () => !isImportingModel.value,
      );
      if (p.equals(_manager.modelsDir, old)) {
        notify(
          'The app is on a portable drive and keeps using its Shared folder.',
        );
        return false;
      }
      return true;
    } catch (e) {
      notify(
        'Not everything was moved to the new folder. ${errorText(e)}',
        isError: true,
      );
      return false;
    } finally {
      if (isImportingModel.value) cancelImport();
    }
  }

  /// Whether there is room for [model]. A computer can have another drive for
  /// it.
  Future<bool> _hasRoomFor(AiModelInfo model) async {
    while (!await _manager.hasRoomFor(model)) {
      final problem =
          '${model.name} has ${model.sizeGb.toStringAsFixed(1)} GB, and only '
          '${formatSize(_manager.freeSpace.value ?? 0)} are free';
      if (!_manager.canChooseFolder) {
        notify('$problem on this device.', isError: true);
        return false;
      }
      final chooses = await confirm(
        title: 'There is not enough space',
        message:
            '$problem in ${_manager.modelsDir}. Choose a folder on another '
            'drive for your models, or make some room first.',
        action: 'Choose a folder',
      );
      if (!chooses || !await chooseModelsFolder()) return false;
    }
    return true;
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
        sizeGb = double.parse((contentLength / bytesPerGb).toStringAsFixed(2));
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
      isCustom: true,
    );

    _manager.addCustomModel(model);

    notify('$name is in your library, ready to download.');
  }
}
