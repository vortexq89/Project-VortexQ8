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
  Object? _error;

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
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) return StartProblem(error: error, onRetry: _start);
    return const Scaffold(
      body: Center(
        child: VortexMark(size: 96, isTurning: true, tokensPerSecond: 15),
      ),
    );
  }
}

/// Says why the app could not open its files.
class StartProblem extends StatelessWidget {
  const StartProblem({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final problem = '$error'.contains('lock failed')
        ? 'The app is already open. Close its other window, then try again.'
        : 'The app could not open its files.\n${errorText(error)}';
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VortexMark(size: 64),
                const SizedBox(height: 24),
                Text(problem, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
