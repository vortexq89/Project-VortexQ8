import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/models/ai_model_info.dart';
import 'package:project_vortexq8/services/device_memory.dart';
import 'package:project_vortexq8/services/model_suggestions.dart';

AiModelInfo _model(
  String id,
  double sizeGb,
  int minRamGb, {
  int quality = 20,
  int? quickQuality,
  double activeShare = 1,
  List<ModelPurpose> purposes = const [ModelPurpose.chat],
}) => AiModelInfo(
  id: id,
  name: id,
  filename: '$id.gguf',
  url: '',
  sizeGb: sizeGb,
  minRamGb: minRamGb,
  quality: quality,
  quickQuality: quickQuality ?? quality,
  activeShare: activeShare,
  purposes: purposes,
);

void main() {
  final catalog = [
    for (final json
        in jsonDecode(File('assets/models_catalog.json').readAsStringSync())
            as List)
      AiModelInfo.fromJson(json as Map<String, dynamic>),
  ];

  /// What the catalog has for a chat on [device].
  AiModelInfo best(Device device) =>
      suggestModels(catalog, device)[ModelPurpose.chat]!;

  group('catalog', () {
    test('has no duplicate models', () {
      expect(catalog.map((m) => m.id).toSet(), hasLength(catalog.length));
      expect(catalog.map((m) => m.filename).toSet(), hasLength(catalog.length));
    });

    test('has everything that the app shows', () {
      for (final model in catalog) {
        expect(model.url, startsWith('https://huggingface.co/'));
        expect(model.url, endsWith('/${model.filename}'));
        expect(model.license, isNotEmpty, reason: model.id);
        expect(model.summary, endsWith('.'), reason: model.id);
        expect(model.purposes, isNotEmpty, reason: model.id);
        expect(model.minRamGb, greaterThan(model.loadedGb), reason: model.id);
        expect(model.quality, inInclusiveRange(1, 100), reason: model.id);
        expect(
          model.quickQuality,
          inInclusiveRange(1, model.quality),
          reason: model.id,
        );
      }
    });

    test('has only uncensored models', () {
      final uncensored = RegExp('uncensored|abliterated|heretic|heresy');
      for (final model in catalog) {
        expect(model.url.toLowerCase(), contains(uncensored));
        expect(model.name.toLowerCase(), contains(uncensored));
      }
    });

    test('keeps everything when saved', () {
      for (final model in catalog) {
        final copy = AiModelInfo.fromJson(
          jsonDecode(jsonEncode(model.toJson())) as Map<String, dynamic>,
        );
        expect(copy.toJson(), model.toJson());
      }
    });

    test('reads models that an earlier version saved', () {
      final model = AiModelInfo.fromJson({
        'id': 'custom_1',
        'name': 'Mine',
        'filename': 'mine.gguf',
        'url': 'local',
        'sizeGb': 2,
        'minRamGb': 0,
        'label': 'CUSTOM',
        'badge': 'LOCAL',
        'systemPrompt': '',
        'isCustom': true,
      });
      expect(model.isCustom, isTrue);
      expect(model.purposes, isEmpty);
    });
  });

  group('the best model', () {
    test('is stronger on a stronger device', () {
      expect(best(const Device(3.7, isPhone: true)).sizeGb, lessThan(2));
      expect(best(const Device(7.4, isPhone: true)).sizeGb, lessThan(4.5));
      expect(best(const Device(7.8)).quality, greaterThan(15));
      expect(best(const Device(15.7, graphicsGb: 8)).quality, greaterThan(20));
      expect(best(const Device(31.7)).quality, greaterThan(30));
      expect(best(const Device(31.7, graphicsGb: 16)).quality, greaterThan(40));
    });

    test('writes about as fast as people read, or faster', () {
      for (final device in const [
        Device(3.7, isPhone: true),
        Device(5.5, isPhone: true),
        Device(7.4, isPhone: true),
        Device(11.3, isPhone: true),
        Device(7.8),
        Device(15.7),
        Device(31.7),
        Device(63.7),
        Device(15.7, graphicsGb: 8),
        Device(31.7, graphicsGb: 24),
        Device(16, isApple: true),
        Device(64, isApple: true),
      ]) {
        final model = best(device);
        expect(device.speedOf(model), greaterThan(5), reason: model.id);
        expect(device.isSlowWith(model), isFalse, reason: model.id);
        expect(mayNotFit(model.sizeGb, device), isFalse, reason: model.id);
      }
    });

    test('is there for every purpose from 6 GB of memory', () {
      for (final memory in [5.5, 7.4, 11.3, 15.4, 31.2]) {
        for (final device in [Device(memory), Device(memory, isPhone: true)]) {
          expect(
            suggestModels(catalog, device).keys,
            ModelPurpose.values,
            reason: '$memory GB',
          );
        }
      }
    });
  });

  group('suggestModels', () {
    String? idOf(List<AiModelInfo> models, Device device) =>
        suggestModels(models, device)[ModelPurpose.chat]?.id;

    test('picks a model that fits into the memory', () {
      final models = [
        _model('small', 2, 4, quality: 10),
        _model('middle', 4.5, 8, quality: 20),
        _model('large', 9, 16, quality: 30, activeShare: 0.3),
      ];
      expect(idOf(models, const Device(2)), isNull);
      expect(idOf(models, const Device(3.7)), 'small');
      expect(idOf(models, const Device(7.8)), 'middle');
      expect(idOf(models, const Device(15.4)), 'large');
      // A part of it goes to the graphics card.
      expect(idOf(models, const Device(7.8, graphicsGb: 12)), 'large');
      // That much memory is not of its own.
      expect(idOf(models, const Device(7.8, graphicsGb: 2)), 'middle');
    });

    test('leaves room for the system on phones', () {
      final models = [
        _model('small', 2, 4, quality: 10),
        _model('middle', 5.4, 8, activeShare: 0.5),
      ];
      expect(idOf(models, const Device(7.4, isPhone: true)), 'small');
      expect(idOf(models, const Device(7.4)), 'middle');
    });

    test('prefers a quick model to one that is too slow', () {
      final models = [
        _model('quick', 5, 8, quality: 20),
        _model('slow', 20, 26, quality: 30),
        _model('experts', 20, 26, quality: 28, activeShare: 0.1),
      ];
      expect(idOf(models.sublist(0, 2), const Device(31.7)), 'quick');
      expect(idOf(models, const Device(31.7)), 'experts');
      expect(idOf(models, const Device(31.7, graphicsGb: 24)), 'slow');
    });

    test('knows that a slow device has no time to think', () {
      final models = [
        _model('thinker', 2.5, 6, quality: 25, quickQuality: 12),
        _model('talker', 3, 6, quality: 18, quickQuality: 18),
      ];
      expect(idOf(models, const Device(7.4, isPhone: true)), 'talker');
      expect(idOf(models, const Device(15.7, graphicsGb: 8)), 'thinker');
    });

    test('does not suggest a long download for a little more', () {
      final models = [
        _model('large', 16, 20, quality: 31, activeShare: 0.1),
        _model('small', 4, 8, quality: 30),
      ];
      expect(idOf(models, const Device(31.7, graphicsGb: 24)), 'small');
    });

    test('suggests a far stronger model for everything', () {
      final models = [
        _model('strong', 4, 8, quality: 30),
        _model('coder', 2, 4, quality: 12, purposes: [ModelPurpose.coding]),
      ];
      const device = Device(15.7, graphicsGb: 8);
      expect(suggestModels(models, device)[ModelPurpose.coding]!.id, 'strong');
      expect(
        suggestModels(models.sublist(1), device)[ModelPurpose.coding]!.id,
        'coder',
      );
    });

    test('skips models without a purpose', () {
      expect(
        suggestModels([_model('x', 2, 4, purposes: [])], const Device(16)),
        isEmpty,
      );
    });
  });

  test('offers a smaller download next to a large one', () {
    const strong = Device(31.7, graphicsGb: 16);
    final small = smallerChatModel(catalog, strong, best(strong))!;
    expect(small.sizeGb, lessThanOrEqualTo(best(strong).sizeGb / 2));
    expect(small.quality, greaterThan(20));

    const phone = Device(7.4, isPhone: true);
    expect(smallerChatModel(catalog, phone, best(phone)), isNull);
  });

  test('warns about a file that is too large for the memory', () {
    expect(mayNotFit(5.3, const Device(8)), isFalse);
    expect(mayNotFit(7, const Device(8)), isTrue);
    expect(mayNotFit(7, const Device(8, graphicsGb: 8)), isFalse);
    expect(mayNotFit(5.3, const Device(8, isPhone: true)), isTrue);
    expect(mayNotFit(5.3, null), isTrue);
    expect(mayNotFit(1.6, null), isFalse);
  });

  test('reads the total memory from meminfo', () {
    expect(
      parseMemInfo('MemTotal:       16316412 kB\nMemFree: 1 kB\n'),
      16316412 * 1024,
    );
    expect(parseMemInfo('unexpected'), isNull);
  });

  test('reads the memory of this device', () async {
    expect(readDeviceMemoryGb(), greaterThan(0.5));
    expect(await readGraphicsMemoryGb(), greaterThanOrEqualTo(0));
  });
}
