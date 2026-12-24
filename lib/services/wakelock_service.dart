import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/file_size.dart';
import 'llm_service.dart';
import 'local_api_server_service.dart';
import 'model_manager.dart';

/// Keeps the device awake while the app works.
///
/// Android also stops apps in the background, unless they show a notification
/// that says what they are doing.
class WakelockService extends GetxService {
  final _manager = Get.find<ModelManager>();
  final _llm = Get.find<LlmService>();
  final _server = Get.find<LocalApiServerService>();

  bool _isAndroid = false;
  bool _mayNotify = false;
  (bool, String?, String?) _state = (false, null, null);
  Future<void> _last = Future.value();

  Future<WakelockService> init({bool? isAndroid}) async {
    _isAndroid = isAndroid ?? Platform.isAndroid;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'vortexq8_background',
        channelName: 'Work in the background',
        channelDescription: 'Shown while the app downloads or answers',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    everAll([
      _manager.tick, // Changes while something is downloading
      _server.isRunning,
      _llm.isGenerating,
      _llm.isLoaded,
    ], (_) => _update());
    _update();
    return this;
  }

  /// One change after the other, because the system takes a moment for each.
  void _update() => _last = _last.then((_) async {
    final (title, text) = _notification;
    final state = (_isScreenNeeded, title, text);
    if (state == _state) return;
    _state = state;
    try {
      await WakelockPlus.toggle(enable: _isScreenNeeded);
    } catch (e) {
      debugPrint('The screen may turn off: $e');
    }
    if (_isAndroid) await _notify(title, text);
  });

  /// A phone needs the screen to keep a server running. A computer would sleep
  /// in the middle of a long download without it.
  bool get _isScreenNeeded =>
      _manager.downloads.isNotEmpty ||
      _llm.isGenerating.value ||
      _server.isRunning.value && (Platform.isIOS || _isAndroid);

  /// What the app is busy with, as a title and a text.
  (String?, String?) get _notification {
    final downloads = _manager.downloads;
    if (downloads.isNotEmpty) {
      final download = downloads.values.first;
      final percent = (download.progress * 100).toInt();
      return (
        downloads.length == 1
            ? 'Downloading ${p.basenameWithoutExtension(downloads.keys.first)}'
            : 'Downloading ${downloads.length} models',
        download.isInterrupted
            ? '$percent%, waiting for the connection'
            : '$percent%, ${formatSize(download.bytesPerSecond)}/s',
      );
    }
    final model = p.basenameWithoutExtension(_llm.loadedModelFilename);
    if (_server.isRunning.value) {
      return ('The API is on', 'Other programs can use the model');
    }
    if (_llm.isGenerating.value) return ('Writing an answer', model);
    if (_llm.isLoaded.value) return ('Ready to answer', model);
    return (null, null);
  }

  Future<void> _notify(String? title, String? text) async {
    if (title == null || text == null) {
      await FlutterForegroundTask.stopService();
      return;
    }
    if (!_mayNotify) {
      _mayNotify = true;
      try {
        await FlutterForegroundTask.requestNotificationPermission();
      } catch (e) {
        debugPrint('The app may not show notifications: $e');
      }
    }
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
      );
    } else {
      await FlutterForegroundTask.startService(
        notificationTitle: title,
        notificationText: text,
      );
    }
  }
}
