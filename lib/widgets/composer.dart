import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/model_controller.dart';
import '../controllers/navigation.dart';
import '../services/llm_service.dart';
import '../services/skill_service.dart';
import '../theme/app_theme.dart';
import 'attachment_chip.dart';
import 'vortex_mark.dart';

/// Where messages are written, files are added and the model is chosen.
class Composer extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSent;

  const Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSent,
  });

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _chats = Get.find<ChatController>();
  final _models = Get.find<ModelController>();
  final _llm = Get.find<LlmService>();
  final _skills = Get.find<SkillService>();

  /// The skill that Enter chooses, counted from the top.
  int _marked = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_markFirst);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_markFirst);
    super.dispose();
  }

  void _markFirst() => _marked = 0;

  /// The skills to choose from, once a message starts with a slash.
  List<Skill> get _offered {
    final text = widget.controller.text;
    if (!text.startsWith('/') || text.contains('\n')) return const [];
    return _skills.search(text.substring(1)).take(6).toList();
  }

  void _choose(Skill skill) {
    _chats.useSkill(skill);
    widget.controller.clear();
    widget.focusNode.requestFocus();
  }

  /// Opens or closes the list of skills.
  void _toggleSkills() {
    final text = widget.controller.text;
    if (text.startsWith('/')) {
      widget.controller.clear();
    } else if (text.trim().isEmpty) {
      widget.controller.text = '/';
    } else {
      // The message stays, and the skill can be chosen on its own page.
      currentPage.value = AppPage.skills;
      return;
    }
    widget.focusNode.requestFocus();
  }

  Future<void> _send() async {
    if (!mounted || _chats.isGenerating || _isEmpty) return;
    // The message stays in the field until the model is ready.
    if (!await _models.ensureLoaded() || _isEmpty) return;
    final text = widget.controller.text;
    widget.controller.clear();
    widget.onSent();
    await _chats.sendMessage(text, modelFilename: _llm.loadedModelFilename);
  }

  bool get _isEmpty =>
      widget.controller.text.trim().isEmpty && !_chats.hasPendingFiles;

  /// Enter sends on a keyboard, and Shift with Enter starts a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final offered = _offered;
    if (offered.isNotEmpty && event is! KeyUpEvent) {
      final step = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowDown => 1,
        LogicalKeyboardKey.arrowUp => -1,
        _ => 0,
      };
      if (step != 0) {
        setState(() => _marked = (_marked + step) % offered.length);
        return KeyEventResult.handled;
      }
      if (isEnter || event.logicalKey == LogicalKeyboardKey.tab) {
        _choose(offered[_marked]);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        widget.controller.clear();
        return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent ||
        !isEnter ||
        ModelController.isPhone ||
        HardwareKeyboard.instance.isShiftPressed ||
        // The word that an input method is still composing
        widget.controller.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    // The last letters of a fast typist can still be on their way here.
    Future.delayed(const Duration(milliseconds: 30), _send);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.focusNode,
      builder: (context, child) => Container(
        decoration: BoxDecoration(
          color: context.c.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: widget.focusNode.hasFocus
                ? context.c.accent
                : context.c.line,
          ),
        ),
        child: child,
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => _skillList(),
            ),
            Obx(() {
              if (_chats.pendingAttachments.isEmpty) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final file in _chats.pendingAttachments)
                      AttachmentChip(
                        attachment: file,
                        onRemove: () => _chats.removeAttachment(file),
                      ),
                  ],
                ),
              );
            }),
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _onKey,
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                minLines: 1,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 15.5, height: 1.45),
                decoration: const InputDecoration(
                  hintText: 'Write a message',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(18, 16, 18, 6),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Row(
                children: [
                  Obx(
                    () => IconButton(
                      onPressed: _chats.isReadingAttachments.value
                          ? null
                          : _chats.pickAttachments,
                      icon: const Icon(Icons.attach_file_rounded),
                      tooltip: 'Attach text files or PDFs',
                    ),
                  ),
                  IconButton(
                    onPressed: _toggleSkills,
                    icon: const Icon(Icons.auto_awesome_outlined, size: 21),
                    tooltip: 'Choose a skill',
                  ),
                  const _ThinkingButton(),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _ModelPicker(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _sendButton(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _skillList() {
    final offered = _offered;
    if (offered.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.c.line)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, skill) in offered.indexed)
            InkWell(
              onTap: () => _choose(skill),
              child: Ink(
                color: i == _marked ? context.c.raised : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                child: Text.rich(
                  TextSpan(
                    text: skill.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    children: [
                      TextSpan(
                        text: '   ${skill.purpose}',
                        style: TextStyle(
                          fontWeight: FontWeight.w400,
                          color: context.c.muted,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sendButton() {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Obx(() {
        final style = IconButton.styleFrom(
          backgroundColor: context.c.accent,
          foregroundColor: context.c.onAccent,
          disabledBackgroundColor: context.c.raised,
          disabledForegroundColor: context.c.faint,
        );
        if (_chats.isGenerating) {
          return IconButton(
            onPressed: _chats.stopGeneration,
            style: style,
            icon: const Icon(Icons.stop_rounded),
            tooltip: 'Stop',
          );
        }
        // Read first, so that a file that is removed also changes the button.
        final hasFiles = _chats.hasPendingFiles;
        final canSend =
            !_models.isLoadingModel.value &&
            (hasFiles || widget.controller.text.trim().isNotEmpty);
        return IconButton(
          onPressed: canSend ? _send : null,
          style: style,
          icon: const Icon(Icons.arrow_upward_rounded),
          tooltip: 'Send',
        );
      }),
    );
  }
}

/// Says whether the model thinks before it answers. Only some models can.
class _ThinkingButton extends StatelessWidget {
  const _ThinkingButton();

  static const _choices = {'auto': 'Automatic', 'on': 'Always', 'off': 'Never'};

  @override
  Widget build(BuildContext context) {
    final chats = Get.find<ChatController>();
    final llm = Get.find<LlmService>();
    return Obx(() {
      if (!llm.isLoaded.value || !llm.canThink.value) {
        return const SizedBox.shrink();
      }
      final setting = chats.thinking.value;
      return PopupMenuButton<String>(
        tooltip: 'Think before answering',
        position: PopupMenuPosition.over,
        initialValue: setting,
        onSelected: chats.setThinking,
        icon: Icon(
          setting == 'off'
              ? Icons.lightbulb_outline_rounded
              : Icons.lightbulb_rounded,
          size: 21,
          color: setting == 'on' ? context.c.accent : context.c.muted,
        ),
        itemBuilder: (context) => [
          PopupMenuItem(
            enabled: false,
            height: 34,
            child: Text(
              'Think before answering',
              style: TextStyle(fontSize: 13, color: context.c.muted),
            ),
          ),
          for (final MapEntry(:key, :value) in _choices.entries)
            PopupMenuItem(
              value: key,
              child: Row(
                children: [
                  Expanded(child: Text(value)),
                  if (key == setting)
                    Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: context.c.accent,
                    ),
                ],
              ),
            ),
        ],
      );
    });
  }
}

/// Shows which model answers, and changes it.
class _ModelPicker extends StatelessWidget {
  const _ModelPicker();

  @override
  Widget build(BuildContext context) {
    final models = Get.find<ModelController>();
    final llm = Get.find<LlmService>();
    String nameOf(String filename) =>
        models.getModelInfo(filename)?.name ??
        filename.replaceFirst(RegExp(r'\.gguf$', caseSensitive: false), '');

    return Obx(() {
      // Reading the path makes this follow a change of model.
      final isLoaded =
          llm.isLoaded.value && llm.loadedModelPath.value.isNotEmpty;
      final loading = models.loadingModelFilename.value;
      if (models.isLoadingModel.value && loading != null) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VortexMark(size: 20, progress: models.loadingProgress.value),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Loading ${nameOf(loading)}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: context.c.muted),
              ),
            ),
            TextButton(
              onPressed: models.cancelLoadModel,
              child: const Text('Cancel'),
            ),
          ],
        );
      }

      final downloaded = models.downloadedModels.toList();
      final current = isLoaded ? llm.loadedModelFilename : models.readyFilename;
      return PopupMenuButton<String>(
        tooltip: 'Choose a model',
        position: PopupMenuPosition.over,
        constraints: const BoxConstraints(minWidth: 260, maxWidth: 380),
        onSelected: (filename) {
          if (filename.isEmpty) {
            currentPage.value = AppPage.models;
          } else if (!isLoaded || filename != llm.loadedModelFilename) {
            models.loadModel(filename);
          }
        },
        itemBuilder: (context) => [
          for (final filename in downloaded)
            PopupMenuItem(
              value: filename,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      nameOf(filename),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isLoaded && filename == current)
                    Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: context.c.accent,
                    ),
                ],
              ),
            ),
          if (downloaded.isNotEmpty) const PopupMenuDivider(),
          PopupMenuItem(
            value: '',
            child: Text(
              downloaded.isEmpty ? 'Download a model' : 'Get more models',
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  current == null ? 'No model yet' : nameOf(current),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isLoaded ? context.c.text : context.c.muted,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.unfold_more_rounded, size: 16),
            ],
          ),
        ),
      );
    });
  }
}
