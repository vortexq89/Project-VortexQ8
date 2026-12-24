import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

import '../models/ai_model_info.dart';
import '../models/file_size.dart';
import 'app_directories.dart';
import 'file_download.dart';
import 'free_space.dart';

/// Manages model catalog, downloads, and local file discovery.
class ModelManager extends GetxService {
  /// Reads the free space on the drive of a folder.
  final Future<int?> Function(String folder) readSpace;

  ModelManager({this.readSpace = readFreeSpace});

  final catalog = <AiModelInfo>[].obs;
  final downloadedModels =
      <String>[].obs; // filenames on-disk (list for reactivity)

  /// Downloads that are running, by the name of the file.
  final downloads = <String, FileDownload>{}.obs;
  final tick = 0.obs; // force UI refresh counter

  /// Free bytes on the drive of the models folder, or null when the system does
  /// not say.
  final freeSpace = Rxn<int>();

  late String _modelsDir;

  /// The paths of models that stay where the user has them, by the name of the
  /// file. A copy of 20 GB would only fill the drive.
  final _linked = <String, String>{};

  Future<ModelManager> init() async {
    _modelsDir = await _getModelsDir();
    final linked = Hive.box('models_meta').get('linked_files') as Map? ?? {};
    _linked.addAll(linked.cast<String, String>());
    await _loadCatalog();
    await scanDownloaded();
    unawaited(measureSpace());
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

  /// Uses [folder] for models from now on.
  ///
  /// The models in the old folder stay there and in the list, or [move] along.
  /// Those that are not moved yet when it [isCancelled] stay as well.
  Future<void> changeFolder(
    String folder, {
    bool move = false,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final old = _modelsDir;
    await Hive.box('settings').put('models_folder', folder);
    _modelsDir = await _getModelsDir();
    if (p.equals(old, _modelsDir)) return;

    final files = await _filesIn(old);
    final all = files.fold(0, (sum, file) => sum + file.lengthSync());
    var done = 0;
    try {
      for (final file in move ? files : const <File>[]) {
        final size = file.lengthSync();
        final target = File(_ownPath(p.basename(file.path)));
        if (await target.exists()) continue;
        final isMoved = await _move(
          file,
          target,
          onProgress: (bytes) => onProgress?.call((done + bytes) / max(all, 1)),
          isCancelled: isCancelled,
        );
        if (!isMoved) break;
        done += size;
      }
    } finally {
      for (final file in files) {
        final name = p.basename(file.path);
        if (name.endsWith('.gguf') &&
            await file.exists() &&
            !await File(_ownPath(name)).exists()) {
          _linked[name] = file.path;
        }
      }
      await _saveLinks();
      await scanDownloaded();
      await measureSpace();
      _notifyUI();
    }
  }

  /// The models in [folder], also those that are not completely downloaded.
  static Future<List<File>> _filesIn(String folder) async => [
    if (await Directory(folder).exists())
      await for (final file in Directory(folder).list())
        if (file is File &&
            (file.path.endsWith('.gguf') || file.path.endsWith('.gguf.part')))
          file,
  ];

  /// The size of the models that [changeFolder] could move.
  Future<int> sizeOfFolder() async => (await _filesIn(
    _modelsDir,
  )).fold<int>(0, (sum, file) => sum + file.lengthSync());

  String get modelsDir => _modelsDir;

  /// A computer with a full drive becomes slow, and other programs stop.
  int get _spaceToKeep => (canChooseFolder ? 5 : 1) * bytesPerGb;

  Future<int?> measureSpace() async =>
      freeSpace.value = await readSpace(_modelsDir);

  /// Whether [model] can be downloaded without filling the drive.
  Future<bool> hasRoomFor(AiModelInfo model) async {
    final free = await measureSpace();
    if (free == null) return true;
    final part = File('${_ownPath(model.filename)}.part');
    final here = part.existsSync() ? part.lengthSync() : 0;
    return free - (model.sizeGb * bytesPerGb - here) >= _spaceToKeep;
  }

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
    downloadedModels.value = [
      for (final file in await _filesIn(_modelsDir))
        if (file.path.endsWith('.gguf')) p.basename(file.path),
      for (final MapEntry(key: name, value: path) in _linked.entries)
        if (await File(path).exists()) name,
    ];
  }

  /// The sizes of the files that are here.
  Map<String, double> get sizesGb => {
    for (final filename in downloadedModels)
      filename:
          FileStat.statSync(getModelPathByFilename(filename)).size / bytesPerGb,
  };

  String _ownPath(String filename) => p.join(_modelsDir, filename);

  String getModelPathByFilename(String filename) =>
      _linked[filename] ?? _ownPath(filename);

  /// The folder of a model that stays where the user has it, or null.
  String? linkedFolder(String filename) => switch (_linked[filename]) {
    final path? => p.dirname(path),
    _ => null,
  };
  bool isModelDownloaded(AiModelInfo model) =>
      downloadedModels.contains(model.filename);

  bool isDownloading(String filename) => downloads.containsKey(filename);

  /// Downloads [model], or continues an earlier try.
  ///
  /// Throws a [DownloadException], and ends without an error when cancelled.
  Future<void> downloadModel(AiModelInfo model) async {
    final filename = model.filename;
    if (isDownloading(filename)) return;

    // The file that it was linked to is gone.
    if (_linked.remove(filename) != null) await _saveLinks();
    final path = _ownPath(filename);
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
      unawaited(measureSpace());
    }
  }

  void cancelDownload(String filename) => downloads[filename]?.cancel();

  /// Deletes a model. One that stays where the user has it only leaves the
  /// list.
  Future<void> deleteModel(String filename) async {
    if (_linked.remove(filename) != null) {
      await _saveLinks();
    } else {
      final file = File(_ownPath(filename));
      if (await file.exists()) await file.delete();
      unawaited(measureSpace());
    }
    downloadedModels.remove(filename);
  }

  /// Uses the model at [path] without a copy. Returns false when there already
  /// is one with its name.
  Future<bool> linkModel(String path) async {
    final filename = p.basename(path);
    if (p.equals(path, getModelPathByFilename(filename))) return true;
    if (downloadedModels.contains(filename)) return false;
    _linked[filename] = path;
    await _saveLinks();
    downloadedModels.add(filename);
    return true;
  }

  Future<void> _saveLinks() =>
      Hive.box('models_meta').put('linked_files', {..._linked});

  /// Takes over the copy at [path], which the file picker of a phone makes.
  Future<void> moveModel(
    String path,
    String filename, {
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final file = File(path);
    final size = max(await file.length(), 1);
    final isMoved = await _move(
      file,
      File(_ownPath(filename)),
      onProgress: (bytes) => onProgress?.call(bytes / size),
      isCancelled: isCancelled,
    );
    if (isMoved && !downloadedModels.contains(filename)) {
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

  /// Moves [source] to [target], also to another drive, and returns false when
  /// it [isCancelled]. The source is only deleted when everything has arrived.
  static Future<bool> _move(
    File source,
    File target, {
    void Function(int bytes)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() ?? false) return false;
    try {
      await source.rename(target.path);
      return true;
    } on FileSystemException {
      // It is on another drive.
    }
    final part = File('${target.path}.moving');
    var bytes = 0;
    try {
      final output = await part.open(mode: FileMode.write);
      try {
        await for (final chunk in source.openRead()) {
          if (isCancelled?.call() ?? false) return false;
          await output.writeFrom(chunk);
          onProgress?.call(bytes += chunk.length);
        }
      } finally {
        await output.close();
      }
      await part.rename(target.path);
    } finally {
      if (await part.exists()) await part.delete();
    }
    await source.delete();
    return true;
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
