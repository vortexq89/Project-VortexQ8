import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/model_controller.dart';
import '../controllers/navigation.dart';
import '../services/llm_service.dart';
import '../services/local_api_server_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/history_panel.dart';
import '../widgets/vortex_mark.dart';
import 'api_screen.dart';
import 'chat_screen.dart';
import 'knowledge_screen.dart';
import 'models_screen.dart';
import 'settings_screen.dart';
import 'skills_screen.dart';

/// Holds the main pages and the navigation between them.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _models = Get.find<ModelController>();

  static const _pages = {
    AppPage.chat: ChatScreen(),
    AppPage.models: ModelsScreen(),
    AppPage.knowledge: KnowledgeScreen(),
    AppPage.skills: SkillsScreen(),
    AppPage.api: ApiScreen(),
    AppPage.settings: SettingsScreen(),
  };

  @override
  void initState() {
    super.initState();
    final crash = _models.recoverFromInterruptedLoad();
    Get.find<LocalApiServerService>()
      ..readyModel = (() => _models.readyForApi)
      ..loadReadyModel = _models.ensureLoadedForApi;
    if (crash != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _explain(crash));
    }
  }

  void _explain(String message) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('The model did not load'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(message),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Stack(
      children: [
        Obx(() {
          final page = currentPage.value;
          final body = IndexedStack(
            index: page.index,
            children: [
              for (final entry in AppPage.values)
                ExcludeFocus(excluding: entry != page, child: _pages[entry]!),
            ],
          );
          return Scaffold(
            drawer: wide
                ? null
                : const Drawer(child: SafeArea(child: HistoryPanel())),
            drawerEnableOpenDragGesture: page == AppPage.chat,
            body: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Rail(),
                      Expanded(child: body),
                    ],
                  )
                : body,
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: AppPage.onPhones.indexOf(
                      AppPage.onPhones.contains(page) ? page : AppPage.settings,
                    ),
                    onDestinationSelected: (index) =>
                        currentPage.value = AppPage.onPhones[index],
                    destinations: [
                      for (final page in AppPage.onPhones)
                        NavigationDestination(
                          icon: Icon(page.icon),
                          selectedIcon: Icon(page.selectedIcon),
                          label: page.title,
                        ),
                    ],
                  ),
          );
        }),
        const _ImportProgress(),
      ],
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail();

  @override
  Widget build(BuildContext context) {
    final chats = Get.find<ChatController>();
    final llm = Get.find<LlmService>();
    return Container(
      width: 92,
      color: context.c.depth,
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            children: [
              // Turns on every page while an answer is being written.
              Obx(
                () => VortexMark(
                  size: 44,
                  isTurning: llm.isGenerating.value || llm.isLoadingModel.value,
                  tokensPerSecond: llm.tokensPerSecond.value,
                  progress: llm.isLoadingModel.value
                      ? llm.loadingProgress.value
                      : 1,
                ),
              ),
              const SizedBox(height: 28),
              for (final page in AppPage.values)
                Obx(
                  () => _RailItem(
                    page: page,
                    isSelected: currentPage.value == page,
                    onTap: () {
                      if (page == AppPage.chat &&
                          currentPage.value == AppPage.chat) {
                        chats.newChat();
                      }
                      currentPage.value = page;
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  final AppPage page;
  final bool isSelected;
  final VoidCallback onTap;

  const _RailItem({
    required this.page,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? context.c.water : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 66,
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSelected ? page.selectedIcon : page.icon,
                  size: 22,
                  color: isSelected ? context.c.accent : context.c.muted,
                ),
                const SizedBox(height: 6),
                Text(
                  page.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? context.c.text : context.c.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Covers the app while a model file is being copied into it.
class _ImportProgress extends StatelessWidget {
  const _ImportProgress();

  @override
  Widget build(BuildContext context) {
    final models = Get.find<ModelController>();
    return Obx(() {
      if (!models.isImportingModel.value) return const SizedBox.shrink();
      final progress = models.loadingProgress.value;
      return Material(
        color: context.c.depth.withValues(alpha: 0.92),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                VortexMark(
                  size: 96,
                  progress: progress <= 0 ? 1 : progress,
                  isTurning: true,
                ),
                const SizedBox(height: 28),
                Text(
                  models.loadingModelFilename.value ?? 'Your model',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  progress <= 0
                      ? models.loadingStatusMsg.value
                      : '${models.loadingStatusMsg.value} '
                            '${(progress * 100).toInt()}%',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.c.muted),
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: models.cancelImport,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
