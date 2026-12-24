import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:project_vortexq8/models/ai_model_info.dart';
import 'package:project_vortexq8/models/file_size.dart';
import 'package:project_vortexq8/services/app_directories.dart';
import 'package:project_vortexq8/services/free_space.dart';
import 'package:project_vortexq8/services/model_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ModelManager manager;
  late File original;
  int? free;

  Future<ModelManager> start() =>
      ModelManager(readSpace: (_) async => free).init();

  File inFolder(String name) => File(p.join(manager.modelsDir, name));

  List<String> filesIn(String folder) =>
      [for (final file in Directory(folder).listSync()) p.basename(file.path)]
        ..sort();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('model-import-');
    testDataDirectory = dir;
    Hive.init(dir.path);
    await Hive.openBox('models_meta');
    await Hive.openBox('settings');
    free = null;
    manager = await start();

    original = File(p.join(dir.path, 'my files', 'model.gguf'));
    await original.create(recursive: true);
    await original.writeAsBytes(List.generate(300000, (i) => i % 251));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('a model of the user on a computer', () {
    test('is used where it is, and never deleted', () async {
      expect(await manager.linkModel(original.path), isTrue);
      expect(filesIn(manager.modelsDir), isEmpty);

      manager = await start();
      expect(manager.downloadedModels, ['model.gguf']);
      expect(manager.getModelPathByFilename('model.gguf'), original.path);
      expect(manager.linkedFolder('model.gguf'), original.parent.path);

      await manager.deleteModel('model.gguf');
      expect(manager.downloadedModels, isEmpty);
      expect(await original.exists(), isTrue);
    });

    test('leaves the list when its file is gone', () async {
      await manager.linkModel(original.path);
      await original.delete();
      await manager.scanDownloaded();
      expect(manager.downloadedModels, isEmpty);
    });

    test('does not replace another one with the same name', () async {
      await inFolder('model.gguf').writeAsString('another');
      await manager.scanDownloaded();
      expect(await manager.linkModel(original.path), isFalse);
      expect(
        manager.getModelPathByFilename('model.gguf'),
        inFolder('model.gguf').path,
      );
    });
  });

  test('a phone takes over the copy of its file picker', () async {
    final bytes = await original.readAsBytes();
    await manager.moveModel(original.path, 'model.gguf');
    expect(await original.exists(), isFalse);
    expect(await inFolder('model.gguf').readAsBytes(), bytes);
    expect(manager.downloadedModels, ['model.gguf']);
  });

  group('a new folder', () {
    late String old;
    late String other;

    setUp(() async {
      old = manager.modelsDir;
      other = p.join(dir.path, 'another drive');
      await Directory(other).create();
      for (final name in ['a.gguf', 'b.gguf', 'c.gguf.part']) {
        await inFolder(name).writeAsString(name);
      }
      await manager.scanDownloaded();
    });

    test('takes the models along', () async {
      expect(await manager.sizeOfFolder(), 'a.ggufb.ggufc.gguf.part'.length);
      await manager.changeFolder(other, move: true);
      expect(manager.modelsDir, other);
      expect(filesIn(old), isEmpty);
      expect(filesIn(other), ['a.gguf', 'b.gguf', 'c.gguf.part']);
      expect(manager.downloadedModels, unorderedEquals(['a.gguf', 'b.gguf']));
      expect(manager.linkedFolder('a.gguf'), isNull);
    });

    test('works while the models stay in the old one', () async {
      await manager.changeFolder(other);
      expect(filesIn(other), isEmpty);
      expect(manager.downloadedModels, unorderedEquals(['a.gguf', 'b.gguf']));
      expect(manager.linkedFolder('a.gguf'), old);
    });

    test('loses nothing when moving is cancelled', () async {
      var moved = 0;
      await manager.changeFolder(
        other,
        move: true,
        isCancelled: () => moved++ > 0,
      );
      expect(filesIn(other), hasLength(1));
      expect(filesIn(old), hasLength(2));
      expect(manager.downloadedModels, unorderedEquals(['a.gguf', 'b.gguf']));
      for (final name in manager.downloadedModels) {
        final file = File(manager.getModelPathByFilename(name));
        expect(await file.readAsString(), name);
      }
    });
  });

  test('a download has to leave some space on the drive', () async {
    const model = AiModelInfo(
      id: 'model',
      name: 'Model',
      filename: 'model.gguf',
      url: 'https://example.com/model.gguf',
      sizeGb: 10,
    );
    expect(await manager.hasRoomFor(model), isTrue, reason: 'nobody knows');
    free = 15 * bytesPerGb;
    expect(await manager.hasRoomFor(model), isTrue);
    free = 15 * bytesPerGb - 1000;
    expect(await manager.hasRoomFor(model), isFalse);
    expect(manager.freeSpace.value, free);

    // What an earlier download left does not need space again.
    await inFolder('model.gguf.part').writeAsBytes(List.filled(1000, 0));
    expect(await manager.hasRoomFor(model), isTrue);
  });

  test('reads the free space of a drive', () async {
    expect(
      parseFreeSpace(
        'Filesystem     1024-blocks     Used Available Capacity Mounted on\n'
        '/dev/disk3s1     971350180 81250356 601298044      12% /System/Data 1',
      ),
      601298044 * 1024,
    );
    expect(
      parseFreeSpace(
        'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
        '/dev/fuse 114988280 40122956 74734252 35% /storage/emulated',
      ),
      74734252 * 1024,
    );
    expect(parseFreeSpace('df: /nowhere: No such file or directory'), isNull);
    expect(await readFreeSpace(dir.path), greaterThan(0));
  });
}
