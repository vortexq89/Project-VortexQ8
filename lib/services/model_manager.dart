import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

import '../models/ai_model_info.dart';
import '../models/file_size.dart';
import 'app_directories.dart';
import 'file_download.dart';

/// Manages model catalog, downloads, and local file discovery.
class ModelManager extends GetxService {
  final catalog = <AiModelInfo>[].obs;
  final downloadedModels =
      <String>[].obs; // filenames on-disk (list for reactivity)

  /// Downloads that are running, by the name of the file.
  final downloads = <String, FileDownload>{}.obs;
  final tick = 0.obs; // force UI refresh counter

  late String _modelsDir;

  Future<ModelManager> init() async {
    _modelsDir = await _getModelsDir();
    await _loadCatalog();
    await scanDownloaded();
    return this;
  }

  /// The folder next to the app on a portable drive, the one the user chose, or
  /// the app's own, in this order.
  Future<String> _getModelsDir() async {
    if (canChooseFolder) {
      final app = p.dirname(p.dirname(Platform.resolvedExecutable));
      final shared = p.join(app, 'Shared', 'models');
      if (await Directory(shared).exists()) return shared;

      final chosen = Hive.box('settings').get('models_folder') as String?;
      if (chosen != null &&
          chosen.isNotEmpty &&
          await Directory(chosen).exists()) {
        return chosen;
      }
    }
    final own = p.join((await appDataDirectory()).path, 'models');
    await Directory(own).create(recursive: true);
    return own;
  }

  /// Phones only let an app keep files in its own folder.
  bool get canChooseFolder =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  /// Uses [folder] for models from now on. Files in the old folder stay there.
  Future<void> changeFolder(String folder) async {
    await Hive.box('settings').put('models_folder', folder);
    _modelsDir = await _getModelsDir();
    await scanDownloaded();
    _notifyUI();
  }

  String get modelsDir => _modelsDir;

  /// Force all Obx listeners to rebuild.
  void _notifyUI() {
    tick.value++;
  }

  /// Load the embedded model catalog from assets + persisted custom models.
  Future<void> _loadCatalog() async {
    try {
      final jsonStr = await rootBundle.loadString('assets/models_catalog.json');
      final list = jsonDecode(jsonStr) as List;
      catalog.value = list
          .map((j) => AiModelInfo.fromJson(j as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // Catalog couldn't load — will be empty
    }

    // Load persisted custom models
    try {
      final box = Hive.box('models_meta');
      final customList =
          box.get('custom_models', defaultValue: <dynamic>[]) as List;
      for (final raw in customList) {
        final model = AiModelInfo.fromJson(
          Map<String, dynamic>.from(raw as Map),
        );
        // Don't add duplicates
        if (!catalog.any((m) => m.id == model.id)) {
          catalog.add(model);
        }
      }
    } catch (_) {}
  }

  /// Scan the models directory for downloaded .gguf files.
  Future<void> scanDownloaded() async {
    final dir = Directory(_modelsDir);
    if (!await dir.exists()) return;

    downloadedModels.value = await dir
        .list()
        .where((f) => f is File && f.path.endsWith('.gguf'))
        .map((f) => p.basename(f.path))
        .toList();
  }

  /// The sizes of the files that are here.
  Map<String, double> get sizesGb => {
    for (final filename in downloadedModels)
      filename:
          FileStat.statSync(getModelPathByFilename(filename)).size / bytesPerGb,
  };

  String getModelPath(AiModelInfo model) => p.join(_modelsDir, model.filename);
  String getModelPathByFilename(String filename) =>
      p.join(_modelsDir, filename);
  bool isModelDownloaded(AiModelInfo model) =>
      downloadedModels.contains(model.filename);

  bool isDownloading(String filename) => downloads.containsKey(filename);

  /// Downloads [model], or continues an earlier try.
  ///
  /// Throws a [DownloadException], and ends without an error when cancelled.
  Future<void> downloadModel(AiModelInfo model) async {
    final filename = model.filename;
    if (isDownloading(filename)) return;

    final path = getModelPath(model);
    final part = File('$path.part');
    final download = downloads[filename] = FileDownload(
      Uri.parse(model.url),
      part,
      total: (model.sizeGb * bytesPerGb).round(),
      onChange: (_) => _notifyUI(),
    );
    _notifyUI();
    try {
      await download.run();
      if (download.isCancelled) return;
      // Some servers answer with a web page, for example to ask for a login.
      final start = await part.openRead(0, 4).expand((bytes) => bytes).toList();
      if (String.fromCharCodes(start) != 'GGUF') {
        await part.delete();
        throw const DownloadException(
          'The link leads to something that is not a model file.',
        );
      }
      await part.rename(path);
      if (!downloadedModels.contains(filename)) downloadedModels.add(filename);
    } finally {
      downloads.remove(filename);
      _notifyUI();
    }
  }

  void cancelDownload(String filename) => downloads[filename]?.cancel();

  /// Delete a downloaded model.
  Future<void> deleteModel(String filename) async {
    final file = File(p.join(_modelsDir, filename));
    if (await file.exists()) {
      await file.delete();
    }
    downloadedModels.remove(filename);
  }

  /// Move a model file from cache to the models directory (instant on most file systems).
  Future<void> moveModel(String sourcePath, String filename) async {
    final destPath = p.join(_modelsDir, filename);
    if (sourcePath == destPath) return;

    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) return;

    // Try to move the file instantly (rename)
    try {
      await sourceFile.rename(destPath);
    } catch (e) {
      // Fallback to copy if rename fails (e.g. across different partitions)
      await sourceFile.copy(destPath);
      await sourceFile.delete();
    }

    if (!downloadedModels.contains(filename)) {
      downloadedModels.add(filename);
    }
  }

  /// Import a model directly from a stream (useful to bypass FilePicker caching on Android/iOS).
  Future<void> importModelFromStream({
    required String filename,
    required Stream<List<int>> stream,
    required int totalBytes,
    Function(double)? onProgress,
    bool Function()? checkCancelled,
  }) async {
    final destPath = p.join(_modelsDir, filename);
    final destFile = File(destPath);

    final sink = destFile.openWrite();
    int copiedBytes = 0;
    bool wasCancelled = false;

    try {
      final mappedStream = stream.map((chunk) {
        if (checkCancelled?.call() == true) {
          throw const FormatException('CANCELLED');
        }
        copiedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress?.call(copiedBytes / totalBytes);
        }
        return chunk;
      });
      await sink.addStream(mappedStream);
    } on FormatException catch (e) {
      if (e.message == 'CANCELLED') {
        wasCancelled = true;
      } else {
        rethrow;
      }
    } finally {
      await sink.flush();
      await sink.close();
    }

    if (wasCancelled) {
      if (await destFile.exists()) {
        await destFile.delete();
      }
      return;
    }

    if (!downloadedModels.contains(filename)) {
      downloadedModels.add(filename);
    }
  }

  /// Import a file the user chose in the file picker.
  ///
  /// On Android and iOS the picker returns a temporary copy, so it can be
  /// moved. On desktop it returns the path of the user's own file, which has
  /// to stay where it is, so that file is copied instead.
  Future<void> importPickedFile(
    String sourcePath,
    String filename, {
    bool? isTemporaryCopy,
    Function(double)? onProgress,
    bool Function()? checkCancelled,
  }) {
    if (isTemporaryCopy ?? (Platform.isAndroid || Platform.isIOS)) {
      return moveModel(sourcePath, filename);
    }
    return importModel(
      sourcePath,
      onProgress: onProgress,
      checkCancelled: checkCancelled,
    );
  }

  /// Import a model file from external path with progress tracking.
  ///
  /// The source file is never changed. Data goes to a `.part` file first, so a
  /// cancelled or failed copy cannot leave a broken model behind or damage a
  /// model that is already in the library.
  Future<void> importModel(
    String sourcePath, {
    Function(double)? onProgress,
    bool Function()? checkCancelled,
  }) async {
    final filename = p.basename(sourcePath);
    final destPath = p.join(_modelsDir, filename);

    if (!p.equals(sourcePath, destPath)) {
      final sourceFile = File(sourcePath);
      final partFile = File('$destPath.import.part');

      final totalBytes = await sourceFile.length();
      if (totalBytes == 0) return;

      final sink = partFile.openWrite();
      int copiedBytes = 0;
      bool completed = false;

      try {
        await for (final chunk in sourceFile.openRead()) {
          if (checkCancelled?.call() == true) break;
          sink.add(chunk);
          // Wait for the disk so a large model is not buffered in memory.
          await sink.flush();
          copiedBytes += chunk.length;
          onProgress?.call(copiedBytes / totalBytes);
        }
        await sink.close();
        if (checkCancelled?.call() == true) return;
        await partFile.rename(destPath);
        completed = true;
      } finally {
        if (!completed) {
          try {
            await sink.close();
          } catch (_) {}
          if (await partFile.exists()) await partFile.delete();
        }
      }
    }

    if (!downloadedModels.contains(filename)) {
      downloadedModels.add(filename);
    }
  }

  /// Add custom model to catalog and persist it.
  void addCustomModel(AiModelInfo model) {
    catalog.add(model);
    _persistCustomModels();
  }

  /// Remove a custom model from catalog and persistence.
  void removeCustomModel(String id) {
    catalog.removeWhere((m) => m.id == id);
    _persistCustomModels();
  }

  /// Save all custom models to Hive.
  void _persistCustomModels() {
    final box = Hive.box('models_meta');
    final customList = catalog
        .where((m) => m.isCustom)
        .map((m) => m.toJson())
        .toList();
    box.put('custom_models', customList);
  }

  @override
  void onClose() {
    for (final download in downloads.values) {
      download.cancel();
    }
    super.onClose();
  }
}
