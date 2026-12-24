import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_foreground_task/flutter_foreground_task_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:project_vortexq8/services/chat_storage_service.dart';
import 'package:project_vortexq8/services/file_download.dart';
import 'package:project_vortexq8/services/llm_service.dart';
import 'package:project_vortexq8/services/local_api_server_service.dart';
import 'package:project_vortexq8/services/model_manager.dart';
import 'package:project_vortexq8/services/wakelock_service.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

/// The notification of a phone, or null when there is none.
class _Notifications extends FlutterForegroundTaskPlatform {
  String? shown;
  int questions = 0;

  @override
  Future<bool> get isRunningService async => shown != null;

  @override
  Future<void> startService({
    required AndroidNotificationOptions androidNotificationOptions,
    required IOSNotificationOptions iosNotificationOptions,
    required ForegroundTaskOptions foregroundTaskOptions,
    int? serviceId,
    List<ForegroundServiceTypes>? serviceTypes,
    required String notificationTitle,
    required String notificationText,
    NotificationIcon? notificationIcon,
    List<NotificationButton>? notificationButtons,
    String? notificationInitialRoute,
    Function? callback,
  }) async => shown = '$notificationTitle / $notificationText';

  @override
  Future<void> updateService({
    ForegroundTaskOptions? foregroundTaskOptions,
    String? notificationTitle,
    String? notificationText,
    NotificationIcon? notificationIcon,
    List<NotificationButton>? notificationButtons,
    String? notificationInitialRoute,
    Function? callback,
  }) async => shown = '$notificationTitle / $notificationText';

  @override
  Future<void> stopService() async => shown = null;

  @override
  Future<NotificationPermission> requestNotificationPermission() async {
    questions++;
    return NotificationPermission.granted;
  }
}

class _Screen extends WakelockPlusPlatformInterface {
  bool staysOn = false;

  @override
  Future<void> toggle({required bool enable}) async => staysOn = enable;
}

void main() {
  late _Notifications notifications;
  late _Screen screen;
  late ModelManager manager;
  late LlmService llm;
  late LocalApiServerService server;

  setUp(() {
    FlutterForegroundTaskPlatform.instance = notifications = _Notifications();
    wakelockPlusPlatformInstance = screen = _Screen();
    Get.put(ChatStorageService());
    llm = Get.put(LlmService());
    manager = Get.put(ModelManager());
    server = Get.put(LocalApiServerService());
  });

  tearDown(Get.reset);

  /// Starts or ends a download, like the model manager does.
  void setDownload(FileDownload? download) {
    download == null
        ? manager.downloads.clear()
        : manager.downloads['Qwen3-4B.gguf'] = download;
    manager.tick.value++;
  }

  void load(String? path) {
    llm.loadedModelPath.value = path ?? '';
    llm.isLoaded.value = path != null;
  }

  test('an Android phone keeps the app running until all work ends', () async {
    Future<void> expectState(
      String? notification, {
      required bool screenOn,
    }) async {
      await pumpEventQueue();
      expect(notifications.shown, notification);
      expect(screen.staysOn, screenOn);
    }

    await WakelockService().init(isAndroid: true);
    await expectState(null, screenOn: false);
    expect(notifications.questions, 0, reason: 'nothing to show yet');

    final download =
        FileDownload(Uri.parse('https://example.com/a'), File('a'), total: 100)
          ..received = 42
          ..bytesPerSecond = 12e6;
    setDownload(download);
    await expectState('Downloading Qwen3-4B / 42%, 12.0 MB/s', screenOn: true);
    expect(notifications.questions, 1);

    download.isInterrupted = true;
    setDownload(download);
    await expectState(
      'Downloading Qwen3-4B / 42%, waiting for the connection',
      screenOn: true,
    );

    // Loading and unloading a model does not end the download
    load('/models/Gemma.gguf');
    load(null);
    await expectState(
      'Downloading Qwen3-4B / 42%, waiting for the connection',
      screenOn: true,
    );

    // The end of the download does not end the rest
    load('/models/Gemma.gguf');
    server.isRunning.value = true;
    setDownload(null);
    await expectState(
      'The API is on / Other programs can use the model',
      screenOn: true,
    );
    server.isRunning.value = false;
    await expectState('Ready to answer / Gemma', screenOn: false);
    llm.isGenerating.value = true;
    await expectState('Writing an answer / Gemma', screenOn: true);
    llm.isGenerating.value = false;
    load(null);
    await expectState(null, screenOn: false);
    expect(notifications.questions, 1);
  });

  test(
    'a computer stays awake for a download, without a notification',
    () async {
      await WakelockService().init(isAndroid: false);
      server.isRunning.value = true;
      load('/models/Gemma.gguf');
      await pumpEventQueue();
      expect(screen.staysOn, isFalse);

      setDownload(FileDownload(Uri.parse('https://example.com/a'), File('a')));
      await pumpEventQueue();
      expect(screen.staysOn, isTrue);
      expect(notifications.shown, isNull);

      setDownload(null);
      await pumpEventQueue();
      expect(screen.staysOn, isFalse);
    },
  );
}
