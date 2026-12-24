import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:project_vortexq8/controllers/model_controller.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/model_manager.dart';

void main() {
  late Directory dir;
  late ChatStorageService storage;
  late ModelController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('load-crash-test-');
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ChatModelAdapter());
    }
    await Hive.openBox<ChatModel>('chats');
    await Hive.openBox('settings');
    storage = Get.put(await ChatStorageService().init());
    Get.put(LlmService());
    Get.put(ModelManager());
    controller = Get.put(ModelController());
  });

  tearDown(() async {
    Get.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('says nothing after a normal start', () {
    storage.backendType = 'vulkan';
    expect(controller.recoverFromInterruptedLoad(), isNull);
    expect(storage.backendType, 'vulkan');
  });

  test('explains a load that closed the app, once', () async {
    await storage.setModelBeingLoaded('big.gguf');
    expect(
      controller.recoverFromInterruptedLoad(),
      allOf(contains('big.gguf'), contains('memory')),
    );
    expect(controller.recoverFromInterruptedLoad(), isNull);
  });

  test('a program cannot load the model that closed the app', () async {
    controller.selectedModelFilename.value = 'big.gguf';
    controller.downloadedModels.add('big.gguf');
    expect(controller.readyForApi, 'big.gguf');

    await storage.setModelBeingLoaded('big.gguf');
    controller.recoverFromInterruptedLoad();
    expect(controller.readyFilename, 'big.gguf');
    expect(controller.readyForApi, isNull);
    expect(await controller.ensureLoadedForApi(), isFalse);
  });

  test(
    'goes back to the processor when a graphics chip closed the app',
    () async {
      storage.backendType = 'vulkan';
      storage.gpuLayers = 33;
      await storage.setModelBeingLoaded('big.gguf', withGraphics: true);
      expect(controller.recoverFromInterruptedLoad(), contains('processor'));
      expect(storage.backendType, 'cpu');
    },
  );

  test('stays with the graphics chip when it was not used', () async {
    storage.backendType = 'auto';
    await storage.setModelBeingLoaded('big.gguf');
    expect(
      controller.recoverFromInterruptedLoad(),
      isNot(contains('processor')),
    );
    expect(storage.backendType, 'auto');
  });

  test('a load that fails with an error leaves no note', () async {
    final model = File('${dir.path}/damaged.gguf');
    await model.writeAsString('GGUF${'x' * 100}');
    await expectLater(
      Get.find<LlmService>().loadModel(model.path),
      throwsA(anything),
    );
    expect(storage.modelBeingLoaded, isEmpty);
  });
}
