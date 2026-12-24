import 'dart:io';

import 'package:disable_battery_optimization/disable_battery_optimization.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../widgets/common.dart';

/// Android stops apps in the background to save power, which ends downloads
/// and answers. This asks the user to exempt the app, once.
class BackgroundOptimizerService {
  static const _promptedKey = 'battery_opt_prompted';

  static Future<void> checkAndPrompt() async {
    if (!Platform.isAndroid) return;
    final box = Hive.box('settings');
    if (box.get(_promptedKey, defaultValue: false) as bool) return;
    if (await isOptimizationDisabled()) return;
    await box.put(_promptedKey, true);

    final open = await confirm(
      title: 'Keep running in the background?',
      message:
          'Android may stop downloads and answers when the screen is off. '
          'Turn off battery optimization for this app to prevent that.',
      action: 'Open settings',
    );
    if (open) await openBatterySettings();
  }

  static Future<void> openBatterySettings() async {
    if (!Platform.isAndroid) return;
    try {
      await DisableBatteryOptimization.showDisableBatteryOptimizationSettings();
    } catch (e) {
      debugPrint('Battery settings could not be opened: $e');
    }
  }

  static Future<bool> isOptimizationDisabled() async {
    if (!Platform.isAndroid) return true;
    try {
      return await DisableBatteryOptimization.isBatteryOptimizationDisabled ??
          false;
    } catch (_) {
      return false;
    }
  }
}
