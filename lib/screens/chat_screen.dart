import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../controllers/model_controller.dart';
import '../controllers/navigation.dart';
import '../models/chat_model.dart';
import '../services/knowledge_service.dart';
import '../services/model_manager.dart';
import '../services/model_suggestions.dart';
import '../services/skill_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/composer.dart';
import '../widgets/history_panel.dart';
import '../widgets/message_view.dart';
import '../widgets/model_tile.dart';

const _readingWidth = 800.0;

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const conversation = _Conversation();
    if (!isWide(context)) {
      return SafeArea(
        bottom: false,
        child: Column(
          children: const [
            _PhoneBar(),
            Expanded(child: conversation),
          ],
        ),
      );
    }
    return Row(
      children: [
        // The same tone as the page, so only the open chat stands out.
        SizedBox(
          width: 268,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: context.c.line)),
            ),
            child: const SafeArea(
              left: false,
              right: false,
              child: Material(color: Colors.transparent, child: HistoryPanel()),
            ),
          ),
        ),
        const Expanded(child: conversation),
      ],
    );
  }
}

class _PhoneBar extends StatelessWidget {
  const _PhoneBar();

  @override
  Widget build(BuildContext context) {
    final chats = Get.find<ChatController>();
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 6),
          IconButton(
            onPressed: () => Scaffold.of(context).openDrawer(),
            icon: const Icon(Icons.menu_rounded),
            tooltip: 'Chats',
          ),
          Expanded(
            child: Obx(() {
              chats.chats.length;
              return Text(
                chats.activeChat?.title ?? 'New chat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              );
            }),
          ),
          IconButton(
            onPressed: chats.newChat,
            icon: const Icon(Icons.add_rounded),
            tooltip: 'New chat',
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _Conversation extends StatefulWidget {
  const _Conversation();

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  final _chats = Get.find<ChatController>();
  final _scroll = ScrollController();
  final _message = TextEditingController();
  final _focus = FocusNode();
  late final Worker _opened;
  late final Worker _drafted;

  /// Follows the answer until the user scrolls up to read.
  bool _follow = true;
  String? _shownChat;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final position = _scroll.position;
      _follow = position.maxScrollExtent - position.pixels < 80;
    });
    _opened = everAll([
      currentPage,
      _chats.activeChatId,
    ], (_) => _readyToType());
    _drafted = ever(_chats.draft, (text) {
      if (text.isEmpty) return;
      _message.text = text;
      _chats.draft.value = '';
    });
    _readyToType();
  }

  /// On a computer one can type right away, without a click into the field. On
  /// a phone the keyboard would cover half of the chat.
  void _readyToType() {
    if (ModelController.isPhone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && currentPage.value == AppPage.chat) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _opened.dispose();
    _drafted.dispose();
    _scroll.dispose();
    _message.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _withModel(Future<void> Function() action) async {
    if (!await Get.find<ModelController>().ensureLoaded()) return;
    _follow = true;
    await action();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_follow || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final side = isWide(context) ? 32.0 : 16.0;
    return Column(
      children: [
        Expanded(
          child: Obx(() {
            final chat = _chats.activeChat;
            final isAnswering = _chats.generatingChatId.value == chat?.id;
            if (chat?.id != _shownChat) {
              _shownChat = chat?.id;
              _follow = true;
            }
            if (chat == null || chat.messages.isEmpty) {
              return _NewChat(
                onExample: (text) {
                  _message.text = text;
                  _focus.requestFocus();
                },
              );
            }
            _scrollToEnd();
            return _messages(chat, isAnswering, side);
          }),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            side,
            0,
            side,
            isWide(context) ? 20 : 10,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _readingWidth),
            child: Composer(
              controller: _message,
              focusNode: _focus,
              onSent: () {
                _follow = true;
                _scrollToEnd();
                _readyToType();
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _messages(ChatModel chat, bool isAnswering, double side) {
    return SelectionArea(
      child: Scrollbar(
        controller: _scroll,
        child: ListView.builder(
          key: ValueKey(chat.id),
          controller: _scroll,
          padding: const EdgeInsets.only(top: 28, bottom: 28),
          itemCount: chat.messages.length,
          itemBuilder: (context, index) {
            final isLast = index == chat.messages.length - 1;
            return Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _readingWidth),
                  child: MessageView(
                    message: chat.messages[index],
                    isBeingWritten: isLast && isAnswering,
                    onRetry: isLast && !isAnswering
                        ? () => _withModel(_chats.regenerate)
                        : null,
                    onContinue: isLast && !isAnswering
                        ? () => _withModel(_chats.continueAnswer)
                        : null,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// An empty chat. It leads to a model first when there is none.
class _NewChat extends StatelessWidget {
  final ValueChanged<String> onExample;

  const _NewChat({required this.onExample});

  static const _examples = [
    'Write a Python script that finds duplicate files in a folder',
    'Explain how a stack buffer overflow works, with a small C example',
    'Give me your honest opinion: is it better to rent or to buy a home?',
  ];

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final manager = Get.find<ModelManager>();
    return LayoutBuilder(
      builder: (context, size) => SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: _readingWidth,
              minHeight: (size.maxHeight - 48).clamp(0, double.infinity),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ask anything.\nIt stays on this device.',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w800,
                    fontSize: wide ? 52 : 34,
                    height: 1.06,
                    letterSpacing: wide ? -1.6 : -0.8,
                  ),
                ),
                SizedBox(height: wide ? 32 : 24),
                Obx(
                  () => manager.downloadedModels.isEmpty
                      ? const _FirstModel()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _StrongerModel(),
                            _examplesList(context),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _examplesList(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final example in _examples)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.c.line)),
            ),
            child: InkWell(
              onTap: () => onExample(example),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Text(
                  example,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: context.c.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Offers the best chat model for this device, right where it is needed.
class _FirstModel extends StatelessWidget {
  const _FirstModel();

  @override
  Widget build(BuildContext context) {
    final models = Get.find<ModelController>();
    final knowledge = Get.find<KnowledgeService>();
    final skills = Get.find<SkillService>().skills;
    return Obx(() {
      final pages = knowledge.pages;
      final device = models.device.value;
      final best = models.bestChatModel;
      final smaller = device == null || best == null
          ? null
          : smallerChatModel(models.catalog, device, best);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (device == null)
                'First, download a model. This one runs on most devices.'
              else if (smaller == null)
                'First, download a model. This one gives the best answers on '
                    'your device.'
              else
                'First, download a model. The first one gives the best answers '
                    'on your device. The second one is a smaller download, and '
                    'knows less.',
              if (pages > 0)
                '${groupedDigits(pages)} pages of knowledge and '
                    '${skills.length} skills are built in already.',
            ].join(' '),
            style: TextStyle(fontSize: 15, height: 1.5, color: context.c.muted),
          ),
          const SizedBox(height: 16),
          if (best != null) ModelTile(model: best, isSuggested: true),
          if (smaller != null) ModelTile(model: smaller),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => currentPage.value = AppPage.models,
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: const Text('Choose another model, or use one you have'),
          ),
        ],
      );
    });
  }
}

/// Says so when this device can run a much stronger model than those that are
/// here. Small models make many mistakes, which can look like a fault of the
/// app.
class _StrongerModel extends StatelessWidget {
  const _StrongerModel();

  @override
  Widget build(BuildContext context) {
    final models = Get.find<ModelController>();
    return Obx(() {
      final stronger = models.strongerModel;
      if (stronger == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your device can run ${stronger.name}. It knows much more than '
              'the model you have, and makes fewer mistakes.',
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: context.c.muted,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(
                  onPressed: () => currentPage.value = AppPage.models,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: const Text('Have a look'),
                ),
                const SizedBox(width: 20),
                TextButton(
                  onPressed: models.hideStrongerModel,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: const Text('No, thanks'),
                ),
              ],
            ),
          ],
        ),
      );
    });
  }
}
