import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/model_controller.dart';
import '../controllers/navigation.dart';
import '../services/llm_service.dart';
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
      widget.controller.text.trim().isEmpty &&
      _chats.pendingAttachments.isEmpty;

  /// Enter sends on a keyboard, and Shift with Enter starts a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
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
        final hasFiles = _chats.pendingAttachments.isNotEmpty;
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
