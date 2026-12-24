import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/model_controller.dart';
import '../controllers/navigation.dart';
import '../controllers/theme_controller.dart';
import '../main.dart' show appName, appRepository, appVersion;
import '../services/background_optimizer_service.dart';
import '../services/chat_storage_service.dart';
import '../services/llm_service.dart';
import '../services/model_manager.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/vortex_mark.dart';
import 'logs_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = Get.find<ChatStorageService>();
    final chats = Get.find<ChatController>();
    final models = Get.find<ModelController>();
    final manager = Get.find<ModelManager>();
    final theme = Get.find<ThemeController>();
    const gap = SizedBox(height: 36);

    return PageFrame(
      title: 'Settings',
      children: [
        const SectionTitle('Answers'),
        const _Instructions(),
        SettingRow(
          title: 'Creativity',
          description:
              'Low values give careful answers that vary little. High values '
              'give surprising ones. Also called temperature.',
          child: Obx(
            () => Row(
              children: [
                Expanded(
                  child: Slider(
                    value: chats.temperature.value.clamp(0.0, 2.0),
                    max: 2,
                    divisions: 20,
                    label: chats.temperature.value.toStringAsFixed(1),
                    onChanged: chats.setTemperature,
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text(chats.temperature.value.toStringAsFixed(1)),
                ),
              ],
            ),
          ),
        ),
        SettingRow(
          title: 'Think before answering',
          description:
              'Answers get better when a model thinks first, and take longer. '
              'Only some models can. Automatic does it when this device is '
              'fast enough.',
          child: Align(
            alignment: Alignment.centerLeft,
            child: Obx(
              () => SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'auto', label: Text('Automatic')),
                  ButtonSegment(value: 'on', label: Text('Always')),
                  ButtonSegment(value: 'off', label: Text('Never')),
                ],
                selected: {chats.thinking.value},
                onSelectionChanged: (values) => chats.setThinking(values.first),
              ),
            ),
          ),
        ),
        SettingRow(
          title: 'Context length',
          description:
              'How much of a chat and its files the model can keep in mind. '
              'Longer uses more memory.',
          child: ContextLengthSetting(storage: storage),
        ),
        gap,
        const SectionTitle('Performance'),
        ComputeSetting(storage: storage),
        gap,
        const SectionTitle('App'),
        SettingRow(
          title: 'Appearance',
          child: Align(
            alignment: Alignment.centerLeft,
            child: Obx(
              () => SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ],
                selected: {theme.mode.value},
                onSelectionChanged: (modes) => theme.setMode(modes.first),
              ),
            ),
          ),
        ),
        SettingRow(
          title: 'Models folder',
          description: manager.canChooseFolder
              ? 'Files in the old folder stay there when you change it.'
              : null,
          child: Obx(() {
            manager.tick.value; // Changes with the folder
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  manager.modelsDir,
                  style: TextStyle(
                    fontFamily: AppFonts.code,
                    fontFeatures: AppFonts.codeFeatures,
                    fontSize: 13,
                    height: 1.5,
                    color: context.c.muted,
                  ),
                ),
                if (manager.canChooseFolder) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _changeFolder(manager),
                    child: const Text('Change folder'),
                  ),
                ],
              ],
            );
          }),
        ),
        if (!isWide(context))
          SettingRow(
            title: 'API',
            description: 'Lets other apps ask your model.',
            child: _button('Open', () => currentPage.value = AppPage.api),
          ),
        if (Platform.isAndroid)
          SettingRow(
            title: 'Background use',
            description:
                'Android may stop downloads and answers when the screen is '
                'off, unless battery optimization is off for this app.',
            child: _button(
              'Open battery settings',
              BackgroundOptimizerService.openBatterySettings,
            ),
          ),
        if (ModelController.isPhone)
          SettingRow(
            title: 'Temporary files',
            description: 'Copies that were left behind by the file picker.',
            child: _button('Delete temporary files', models.clearCache),
          ),
        SettingRow(
          title: 'Chats',
          description: 'They are only saved on this device.',
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: context.c.danger,
              ),
              onPressed: () => _deleteChats(chats),
              child: const Text('Delete all chats'),
            ),
          ),
        ),
        SettingRow(
          title: 'Logs',
          description: 'Useful when something does not work.',
          child: _button('Open logs', () => Get.to(() => const LogsScreen())),
        ),
        gap,
        const _About(),
      ],
    );
  }

  Widget _button(String label, VoidCallback onPressed) => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton(onPressed: onPressed, child: Text(label)),
  );

  Future<void> _changeFolder(ModelManager manager) async {
    try {
      final folder = await FilePicker.platform.getDirectoryPath();
      if (folder == null) return;
      await manager.changeFolder(folder);
      if (manager.modelsDir != folder) {
        notify(
          'The app is on a portable drive and keeps using its Shared folder.',
        );
      }
    } catch (e) {
      notify('The folder was not changed. ${errorText(e)}', isError: true);
    }
  }

  Future<void> _deleteChats(ChatController chats) async {
    final confirmed = await confirm(
      title: 'Delete all chats?',
      message: 'This cannot be undone. Models and settings stay.',
      action: 'Delete all chats',
      isDangerous: true,
    );
    if (!confirmed) return;
    await chats.deleteAllChats();
    notify('All chats deleted.');
  }
}

/// Instructions that every new chat starts with.
class _Instructions extends StatefulWidget {
  const _Instructions();

  @override
  State<_Instructions> createState() => _InstructionsState();
}

class _InstructionsState extends State<_Instructions> {
  final _chats = Get.find<ChatController>();
  late final _text = TextEditingController(text: _chats.systemPrompt.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SettingRow(
      title: 'Instructions',
      description:
          'What every new chat starts with. Each chat can have its own, in the '
          'menu next to its name.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 10,
            style: const TextStyle(fontSize: 14, height: 1.5),
            decoration: const InputDecoration(hintText: 'No instructions'),
            onChanged: _chats.setSystemPrompt,
          ),
          Obx(() {
            final isDefault =
                _chats.systemPrompt.value ==
                ChatStorageService.defaultSystemPrompt;
            if (isDefault) return const SizedBox.shrink();
            return Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  _text.text = ChatStorageService.defaultSystemPrompt;
                  _chats.setSystemPrompt(_text.text);
                },
                child: const Text('Use the original instructions'),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class ContextLengthSetting extends StatefulWidget {
  final ChatStorageService storage;

  const ContextLengthSetting({super.key, required this.storage});

  @override
  State<ContextLengthSetting> createState() => _ContextLengthSettingState();
}

class _ContextLengthSettingState extends State<ContextLengthSetting> {
  late int _selected = widget.storage.contextLength;

  void _select(int value) {
    setState(() => _selected = value);
    widget.storage.contextLength = value;
  }

  @override
  Widget build(BuildContext context) {
    final llm = Get.find<LlmService>();
    final note = TextStyle(fontSize: 13, height: 1.45, color: context.c.muted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in [0, ...LlmService.contextLengthOptions])
              ChoiceChip(
                label: Text(value == 0 ? 'Automatic' : '$value'),
                selected: _selected == value,
                showCheckmark: false,
                onSelected: (_) => _select(value),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _selected == 0
              ? 'Automatic uses ${LlmService.automaticContextLength} tokens '
                    'on this device, or less if the model supports less.'
              : '$_selected tokens, or less if the model supports less.',
          style: note,
        ),
        Obx(() {
          final tokens = llm.contextTokens.value;
          if (!llm.isLoaded.value || tokens == 0) {
            return const SizedBox.shrink();
          }
          final mayReload = !llm.isGenerating.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Loaded model is using $tokens tokens.', style: note),
              if (_selected != llm.loadedContextSetting.value)
                TextButton(
                  onPressed: mayReload ? reloadModel : null,
                  child: const Text('Reload model'),
                ),
            ],
          );
        }),
      ],
    );
  }
}

/// Loads the current model again, so that a changed setting takes effect.
Future<void> reloadModel() async {
  final filename = Get.find<LlmService>().loadedModelFilename;
  if (filename.isEmpty) return;
  await Get.find<ModelController>().loadModel(filename);
}

/// Chooses what does the computing, and how much of it the graphics chip does.
class ComputeSetting extends StatefulWidget {
  final ChatStorageService storage;

  const ComputeSetting({super.key, required this.storage});

  @override
  State<ComputeSetting> createState() => _ComputeSettingState();
}

class _ComputeSettingState extends State<ComputeSetting> {
  static const _allLayers = ChatStorageService.allLayers;

  static final Map<String, String> _choices = {
    'auto': 'Automatic',
    'cpu': 'Processor',
    if (Platform.isMacOS || Platform.isIOS) 'metal': 'Graphics',
    if (Platform.isWindows || Platform.isLinux) 'vulkan': 'Graphics card',
    if (Platform.isAndroid) ...{'vulkan': 'Vulkan', 'opencl': 'OpenCL'},
  };

  late String _backend = _choices.containsKey(widget.storage.backendType)
      ? widget.storage.backendType
      : 'auto';
  late int _layers = widget.storage.gpuLayers;
  bool _isChanged = false;

  void _selectBackend(String backend) {
    setState(() {
      _backend = backend;
      _layers = _allLayers;
      _isChanged = true;
    });
    widget.storage.backendType = _backend;
    widget.storage.gpuLayers = _layers;
  }

  void _selectLayers(double value) {
    setState(() {
      _layers = value.round();
      _isChanged = true;
    });
    widget.storage.gpuLayers = _layers;
  }

  Future<void> _reload() async {
    setState(() => _isChanged = false);
    await reloadModel();
  }

  @override
  Widget build(BuildContext context) {
    final llm = Get.find<LlmService>();
    final warning = TextStyle(
      fontSize: 13,
      height: 1.45,
      color: context.c.warning,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingRow(
          title: 'Compute with',
          description: Platform.isAndroid
              ? 'Automatic uses the processor, which works on every phone.'
              : 'Automatic uses a good graphics card when there is one. It is '
                    'much faster than the processor.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final MapEntry(:key, :value) in _choices.entries)
                    ButtonSegment(value: key, label: Text(value)),
                ],
                selected: {_backend},
                onSelectionChanged: (names) => _selectBackend(names.first),
              ),
              if (Platform.isAndroid && _backend != 'cpu' && _backend != 'auto')
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Some phones close the app when their graphics chip does '
                    'not support a model. The app then goes back to the '
                    'processor.',
                    style: warning,
                  ),
                ),
              Obx(() {
                if (!llm.isLoaded.value) return const SizedBox.shrink();
                if (_isChanged) {
                  return TextButton(
                    onPressed: llm.isGenerating.value ? null : _reload,
                    child: const Text('Reload the model to use this'),
                  );
                }
                final card = llm.graphicsName.value;
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: llm.isGraphicsMissing.value
                      ? Text(
                          'The app found no graphics card that it can use, so '
                          'the processor does the work. A newer graphics '
                          'driver may help.',
                          style: warning,
                        )
                      : Text(
                          'The loaded model runs on '
                          '${card.isEmpty ? 'the processor' : card}.',
                          style: warning.copyWith(color: context.c.muted),
                        ),
                );
              }),
            ],
          ),
        ),
        if (_backend != 'cpu' && _backend != 'auto')
          SettingRow(
            title: 'Layers on the graphics card',
            description:
                'Lower this when a model does not load because the graphics '
                'card is out of memory.',
            child: Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _layers.clamp(1, _allLayers).toDouble(),
                    min: 1,
                    max: _allLayers.toDouble(),
                    onChanged: _selectLayers,
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text(_layers >= _allLayers ? 'All' : '$_layers'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    // Without padding, so that the first one stands under the text.
    Widget link(String label, VoidCallback onPressed) => TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 40),
      ),
      child: Text(label),
    );
    final muted = TextStyle(fontSize: 14, height: 1.55, color: context.c.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const VortexMark(size: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    appName,
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text('Version $appVersion, by VortexQ8', style: muted),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Free and open source under the MIT license. Based on Uncensored '
          'Local AI Multiplatform by Tech Jarves and its contributors.',
          style: muted,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 24,
          children: [
            link('Source code', () => openLink(appRepository)),
            link('Report a problem', () => openLink('$appRepository/issues')),
            link(
              'Licenses',
              () => showLicensePage(
                context: context,
                applicationName: appName,
                applicationVersion: appVersion,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
