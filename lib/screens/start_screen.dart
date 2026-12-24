import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/background_optimizer_service.dart';
import '../services/chat_storage_service.dart';
import '../services/knowledge_service.dart';
import '../services/llm_service.dart';
import '../services/local_api_server_service.dart';
import '../services/log_service.dart';
import '../services/model_manager.dart';
import '../services/wakelock_service.dart';
import '../widgets/common.dart';
import '../widgets/vortex_mark.dart';
import 'shell.dart';

/// Shown for the moment that the app needs to open its files.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final log = Get.find<LogService>()..init();
    try {
      await Get.find<ChatStorageService>().init();
      await Get.find<ModelManager>().init();
      await Get.find<LlmService>().init();
      await Get.find<KnowledgeService>().init();
      await Get.find<LocalApiServerService>().init();
      await Get.find<WakelockService>().init();
      log.info('Ready', source: 'System');
      Get.offAll(() => const Shell(), transition: Transition.fadeIn);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => BackgroundOptimizerService.checkAndPrompt(),
      );
    } catch (e) {
      log.error('The app could not start: $e', source: 'System');
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      body: Center(
        child: error == null
            ? const VortexMark(size: 96, isTurning: true, tokensPerSecond: 15)
            : Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'The app could not open its files.\n$error',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _start,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
