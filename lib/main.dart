import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'bindings/app_bindings.dart';
import 'controllers/theme_controller.dart';
import 'models/attachment_model.dart';
import 'models/chat_model.dart';
import 'models/message_model.dart';
import 'screens/start_screen.dart';
import 'services/app_directories.dart';
import 'services/llm_service.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

const appName = 'Project VortexQ8';
const appVersion = '1.0.0';
const appRepository = 'https://github.com/vortexq89/Project-VortexQ8';

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    _addLicenses();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      debugPrint('FlutterError: ${details.exception}');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('PlatformError: $error\n$stack');
      return true;
    };

    registerAdapters();
    await _start();
  }, (error, stack) => debugPrint('Unhandled error: $error\n$stack'));
}

/// Opens the saved chats and settings, which the app needs from the start.
Future<void> _start() async {
  try {
    Hive.init((await appDataDirectory()).path);
    await Hive.openBox<ChatModel>('chats');
    await Hive.openBox('settings');
    await Hive.openBox('models_meta');
  } catch (e, stack) {
    debugPrint('The app could not start: $e\n$stack');
    runApp(
      MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: StartProblem(error: e, onRetry: _start),
      ),
    );
    return;
  }
  Get.put(ThemeController());
  AppLifecycleListener(onExitRequested: _close);
  runApp(const VortexApp());
}

/// Takes the model out of memory before the app ends. The engine may still be
/// writing, and its threads would crash without the rest of the app.
Future<AppExitResponse> _close() async {
  if (Get.isRegistered<LlmService>()) {
    await Get.find<LlmService>().unloadModel().timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  }
  return AppExitResponse.exit;
}

void registerAdapters() {
  Hive.registerAdapter(ChatModelAdapter());
  Hive.registerAdapter(MessageModelAdapter());
  Hive.registerAdapter(MessageRoleAdapter());
  Hive.registerAdapter(AttachmentModelAdapter());
}

/// Lists the fonts and the original project next to the packages in use.
void _addLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final font in [
      'BricolageGrotesque',
      'InstrumentSans',
      'JetBrainsMono',
    ]) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
    yield LicenseEntryWithLineBreaks([
      appName,
    ], await rootBundle.loadString('LICENSE'));
  });
}

class VortexApp extends StatelessWidget {
  const VortexApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Get.find<ThemeController>();
    return Obx(
      () => GetMaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: theme.mode.value,
        initialBinding: AppBindings(),
        home: const StartScreen(),
      ),
    );
  }
}
