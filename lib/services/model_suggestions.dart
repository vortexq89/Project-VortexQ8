import 'dart:math';

import '../models/ai_model_info.dart';

/// Devices report a little less memory than they are sold with, because the
/// system keeps some for itself.
const _reportedMemoryAllowance = 1.12;

/// Phones may close apps that use much more than this share of the memory.
const _largestShareOnPhones = 0.6;

/// What a device can run models with.
class Device {
  final double memoryGb;

  /// Memory of a graphics card of its own. A part of the model goes there.
  final double graphicsGb;
  final bool isPhone;

  /// Whether the graphics chip is a fast one that uses the main memory, as in
  /// a Mac with an Apple chip.
  final bool isApple;

  const Device(
    this.memoryGb, {
    this.graphicsGb = 0,
    this.isPhone = false,
    this.isApple = false,
  });

  /// Memory for the model on the card, without what each card needs itself.
  double get _roomOnCard => graphicsGb < 3.5 ? 0 : graphicsGb - 1.5;

  /// Whether [model] can be expected to run.
  bool canRun(AiModelInfo model) {
    final memory = memoryGb * _reportedMemoryAllowance;
    if (model.minRamGb > memory + _roomOnCard) return false;
    return !isPhone || model.loadedGb <= memory * _largestShareOnPhones;
  }

  /// About how many tokens [model] writes in a second. The model reads its
  /// whole active part from the memory for each token, so that is what it
  /// waits for.
  double speedOf(AiModelInfo model) {
    // GB that are read in a second, as devices of each kind do at least
    final memory = isPhone
        ? (memoryGb >= 11 ? 26 : 16)
        : isApple
        ? 80
        : 35;
    const card = 300;
    final onCard = min(_roomOnCard / model.loadedGb, 1);
    final active = model.loadedGb * model.activeShare;
    return 1 / (active * (onCard / card + (1 - onCard) / memory));
  }

  /// Tokens in a second that are as fast as most people read.
  double get _readable => isPhone ? 5 : 7;

  bool isSlowWith(AiModelInfo model) => speedOf(model) < _readable * 0.6;

  /// How good the answers of [model] are on this device. A slow device leaves
  /// no time to think first, and nobody waits for a very slow answer.
  double valueOf(AiModelInfo model) {
    final speed = speedOf(model);
    final quality = speed >= 20 ? model.quality : model.quickQuality;
    return quality * min(speed / _readable, 1);
  }
}

/// Picks the model in [catalog] with the best answers on [device] for each
/// purpose.
Map<ModelPurpose, AiModelInfo> suggestModels(
  Iterable<AiModelInfo> catalog,
  Device device,
) {
  // A larger model has to be clearly better to be worth the longer download.
  const clearly = 1.08;
  final bySize = catalog.where(device.canRun).toList()
    ..sort((a, b) => a.sizeGb.compareTo(b.sizeGb));
  final suggestions = <ModelPurpose, AiModelInfo>{};
  for (final purpose in ModelPurpose.values) {
    for (final model in bySize) {
      if (!model.purposes.contains(purpose)) continue;
      final best = suggestions[purpose];
      if (best == null ||
          device.valueOf(model) > device.valueOf(best) * clearly) {
        suggestions[purpose] = model;
      }
    }
  }

  // A far stronger model is better at everything.
  final all = suggestions[ModelPurpose.chat];
  if (all == null) return suggestions;
  return suggestions.map(
    (purpose, best) => MapEntry(
      purpose,
      device.valueOf(all) > device.valueOf(best) * 1.4 ? all : best,
    ),
  );
}

/// A much smaller chat model than [best], for those who do not want to wait for
/// a long download, or null when [best] is small itself.
AiModelInfo? smallerChatModel(
  Iterable<AiModelInfo> catalog,
  Device device,
  AiModelInfo best,
) => best.sizeGb < 6
    ? null
    : suggestModels(
        catalog.where((model) => model.sizeGb <= best.sizeGb * 0.5),
        device,
      )[ModelPurpose.chat];

/// Whether a model that takes [loadedGb] may be too much for the [device]. When
/// its memory is not known, this is a careful guess.
bool mayNotFit(double loadedGb, Device? device) {
  if (device == null) return loadedGb >= 3.5;
  final share = device.isPhone ? _largestShareOnPhones : 0.8;
  return loadedGb > device.memoryGb * share + device._roomOnCard;
}
