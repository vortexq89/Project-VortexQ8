import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:llamadart/llamadart.dart';
import 'package:project_vortexq8/models/chat_model.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/llm_service.dart';

/// An engine whose background isolate died while starting.
class _DeadBackend implements LlamaBackend {
  @override
  Future<String> getBackendName() => Completer<String>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('leaves room for drawing on small computers', () {
    expect([1, 2, 4].map(LlmService.threadsFor), [1, 1, 3]);
    expect([8, 16, 32].map(LlmService.threadsFor), [4, 8, 12]);
  });

  test('reports an engine that does not start', () async {
    await expectLater(
      LlmService.waitForEngine(
        _DeadBackend(),
        timeout: const Duration(milliseconds: 10),
      ),
      throwsA(predicate((e) => e.toString().contains('engine did not start'))),
    );
  });

  test('says how to help a computer without a library for the engine', () {
    const error =
        'Exception: Failed to load model (size=9 bytes, diagnostics={'
        'loadedModules=[], registeredBackends=[], devices=[]})';
    expect(LlmService.loadProblem(error), contains('nstall'));
    expect(LlmService.loadProblem(error), isNot(contains('damaged')));
  });

  test('a model that is too large for the graphics chip is explained', () {
    const error =
        'LlamaException: Failed to load model from /models/big.gguf '
        '(Exception: Failed to load model (size=9 bytes, diagnostics={'
        'registeredBackends=[CPU, Vulkan]}))';
    expect(
      LlmService.loadProblem(error, usesGpu: true),
      contains('graphics chip'),
    );
    expect(LlmService.loadProblem(error), contains('damaged'));
  });

  test('a damaged model is explained on Windows as well', () {
    const error =
        'LlamaException: Failed to load model from C:/models/damaged.gguf '
        '(Exception: Failed to load model (size=104 bytes, diagnostics={'
        'loadedModules=[cpu], registeredBackends=[], devices=[CPU], '
        'registryApisUnavailable=true}))';
    expect(LlmService.loadProblem(error), contains('damaged'));
  });

  test('only a real graphics card with enough memory is taken by itself', () {
    GpuDeviceInfo card(String name, double memoryGb, {bool isReal = true}) =>
        GpuDeviceInfo(
          backend: GpuBackend.vulkan,
          mainGpu: 0,
          name: name,
          description: name,
          deviceId: '',
          type: isReal
              ? GpuDeviceType.discreteGpu
              : GpuDeviceType.integratedGpu,
          memoryFreeBytes: 0,
          memoryTotalBytes: (memoryGb * 1e9).round(),
        );
    final cards = [
      card('in the processor', 16, isReal: false),
      card('old', 2),
      card('good', 8),
      card('best', 12),
    ];
    String? choose(List<GpuDeviceInfo> cards, {bool isAutomatic = true}) =>
        LlmService.bestGraphicsCard(cards, isAutomatic: isAutomatic)?.name;
    expect(choose(cards), 'best');
    expect(choose(cards.sublist(0, 2)), isNull);
    expect(choose([]), isNull);
    // The user may choose any of them.
    expect(choose(cards.sublist(0, 2), isAutomatic: false), 'in the processor');
  });

  group('with a damaged model file', () {
    late Directory dir;
    late LlmService llm;
    late String model;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('model-loading-test-');
      model = '${dir.path}/damaged.gguf';
      await File(model).writeAsString('GGUF${'x' * 100}');
      Hive.init(dir.path);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(ChatModelAdapter());
      }
      await Hive.openBox<ChatModel>('chats');
      await Hive.openBox('settings');
      Get.put<ChatStorageService>(await ChatStorageService().init());
      llm = LlmService();
    });

    tearDown(() async {
      Get.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('the message helps and leaves out the words of the engine', () async {
      await expectLater(
        llm.loadModel(model),
        throwsA(
          predicate(
            (e) => '$e'.contains('damaged') && !'$e'.contains('diagnostics'),
          ),
        ),
      );
    });

    test('progress stops when loading fails', () async {
      await expectLater(llm.loadModel(model), throwsA(anything));
      await Future.delayed(const Duration(milliseconds: 700));
      expect(llm.loadingProgress.value, 0);
      expect(llm.isLoadingModel.value, isFalse);
    });

    test('a load that is replaced still ends', () async {
      final first = llm.loadModel(model).then((_) {}, onError: (_) {});
      await Future.delayed(const Duration(milliseconds: 20));
      final second = llm.loadModel(model);
      await expectLater(second, throwsA(anything));
      await first;
      expect(llm.isLoadingModel.value, isFalse);
    });

    test('unloading cancels a load', () async {
      final load = llm.loadModel(model).then((_) {}, onError: (_) {});
      await llm.unloadModel();
      await load;
      expect(llm.isLoadingModel.value, isFalse);
      expect(llm.isLoaded.value, isFalse);
    });
  });
}
