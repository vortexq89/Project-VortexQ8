import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/models/ai_model_info.dart';
import 'package:project_vortexq8/services/device_memory.dart';
import 'package:project_vortexq8/services/model_suggestions.dart';

AiModelInfo _model(
  String id,
  double sizeGb,
  int minRamGb, [
  List<ModelPurpose> purposes = const [ModelPurpose.chat],
]) => AiModelInfo(
  id: id,
  name: id,
  filename: '$id.gguf',
  url: '',
  sizeGb: sizeGb,
  minRamGb: minRamGb,
  label: 'UNCENSORED',
  badge: '',
  systemPrompt: '',
  purposes: purposes,
);

void main() {
  final catalog = [
    for (final json
        in jsonDecode(File('assets/models_catalog.json').readAsStringSync())
            as List)
      AiModelInfo.fromJson(json as Map<String, dynamic>),
  ];

  group('catalog', () {
    test('has no duplicate models', () {
      expect(catalog.map((m) => m.id).toSet(), hasLength(catalog.length));
      expect(catalog.map((m) => m.filename).toSet(), hasLength(catalog.length));
    });

    test('links to the listed file and names a license', () {
      for (final model in catalog) {
        expect(model.url, startsWith('https://huggingface.co/'));
        expect(model.url, endsWith('/${model.filename}'));
        expect(model.license, isNotEmpty, reason: model.id);
        expect(model.minRamGb, greaterThan(model.sizeGb), reason: model.id);
      }
    });

    test('only suggests uncensored models', () {
      for (final model in catalog.where((m) => m.purposes.isNotEmpty)) {
        expect(model.isUncensored, isTrue, reason: model.id);
      }
    });

    test('keeps purposes and license when saved', () {
      final model = catalog.first;
      final copy = AiModelInfo.fromJson(model.toJson());
      expect(copy.purposes, model.purposes);
      expect(copy.license, model.license);
    });
  });

  group('suggestModels', () {
    test('picks the most capable model that fits', () {
      final models = [_model('s', 2, 4), _model('m', 5, 8), _model('l', 9, 16)];
      expect(suggestModels(models, 3.7)[ModelPurpose.chat]!.id, 's');
      expect(suggestModels(models, 7.8)[ModelPurpose.chat]!.id, 'm');
      expect(suggestModels(models, 15.4)[ModelPurpose.chat]!.id, 'l');
      expect(suggestModels(models, 2), isEmpty);
    });

    test('leaves room for the system on phones', () {
      final models = [_model('s', 2, 4), _model('m', 5.4, 8)];
      final phone = suggestModels(models, 7.4, isPhone: true);
      expect(phone[ModelPurpose.chat]!.id, 's');
      expect(suggestModels(models, 7.4)[ModelPurpose.chat]!.id, 'm');
    });

    test('skips models without a purpose', () {
      expect(suggestModels([_model('x', 2, 4, const [])], 16), isEmpty);
    });

    test('covers every purpose from 6 GB of memory', () {
      for (final memory in [5.5, 7.4, 11.3, 15.4, 31.2]) {
        final phone = suggestModels(catalog, memory, isPhone: true);
        expect(phone.keys, ModelPurpose.values, reason: '$memory GB');
        final desktop = suggestModels(catalog, memory);
        expect(desktop.keys, ModelPurpose.values, reason: '$memory GB');
      }
    });
  });

  test('reads the total memory from meminfo', () {
    expect(
      parseMemInfo('MemTotal:       16316412 kB\nMemFree: 1 kB\n'),
      16316412 * 1024,
    );
    expect(parseMemInfo('unexpected'), isNull);
  });

  test('warns about a file that is too large for the memory', () {
    expect(mayNotFit(5.3, 8), isFalse);
    expect(mayNotFit(7, 8), isTrue);
    expect(mayNotFit(5.3, 8, isPhone: true), isTrue);
    expect(mayNotFit(5.3, null), isTrue);
    expect(mayNotFit(1.6, null), isFalse);
  });

  test('reads the memory of this device', () {
    expect(readDeviceMemoryGb(), greaterThan(0.5));
  });
}
