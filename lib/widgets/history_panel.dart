import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/chat_controller.dart';
import '../models/chat_model.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Lists the saved chats by day, with a search over everything in them.
class HistoryPanel extends StatefulWidget {
  const HistoryPanel({super.key});

  @override
  State<HistoryPanel> createState() => _HistoryPanelState();
}

class _HistoryPanelState extends State<HistoryPanel> {
  final _chats = Get.find<ChatController>();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeDrawer() {
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold?.isDrawerOpen ?? false) scaffold!.closeDrawer();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 20, 14, 10),
          child: FilledButton.icon(
            onPressed: () {
              _chats.newChat();
              _closeDrawer();
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New chat'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search chats',
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      tooltip: 'Clear search',
                    ),
            ),
          ),
        ),
        Expanded(
          child: Obx(() {
            final query = _search.text.trim().toLowerCase();
            final found = [
              for (final chat in _chats.chats)
                if (_matches(chat, query)) chat,
            ];
            final open = _chats.activeChatId.value;
            if (found.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  query.isEmpty
                      ? 'Your chats will be listed here.'
                      : 'No chat contains “${_search.text.trim()}”.',
                  style: TextStyle(color: context.c.muted, height: 1.5),
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: found.length,
              itemBuilder: (context, index) {
                final chat = found[index];
                final day = _day(chat.updatedAt);
                final isFirst =
                    index == 0 || _day(found[index - 1].updatedAt) != day;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isFirst)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                        child: Text(
                          day,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.c.faint,
                          ),
                        ),
                      ),
                    _ChatTile(
                      chat: chat,
                      isOpen: chat.id == open,
                      onTap: () {
                        _chats.openChat(chat.id);
                        _closeDrawer();
                      },
                    ),
                  ],
                );
              },
            );
          }),
        ),
      ],
    );
  }

  bool _matches(ChatModel chat, String query) =>
      query.isEmpty ||
      chat.title.toLowerCase().contains(query) ||
      chat.messages.any((m) => m.content.toLowerCase().contains(query));

  String _day(DateTime time) {
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(time.year, time.month, time.day)).inDays;
    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return 'This week';
    if (days < 31) return 'This month';
    return 'Earlier';
  }
}

class _ChatTile extends StatelessWidget {
  final ChatModel chat;
  final bool isOpen;
  final VoidCallback onTap;

  const _ChatTile({
    required this.chat,
    required this.isOpen,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isOpen ? context.c.raised : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 18, right: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  chat.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isOpen ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              ChatMenu(chat: chat),
            ],
          ),
        ),
      ),
    );
  }
}

/// What can be done with a saved chat.
class ChatMenu extends StatelessWidget {
  final ChatModel chat;

  const ChatMenu({super.key, required this.chat});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      icon: Icon(Icons.more_horiz_rounded, size: 18, color: context.c.muted),
      tooltip: 'Chat options',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _rename(context),
          child: const Text('Rename'),
        ),
        PopupMenuItem(
          value: () => _editInstructions(context),
          child: const Text('Instructions'),
        ),
        PopupMenuItem(
          value: () => copyText(chatAsMarkdown(chat), 'Chat copied.'),
          child: const Text('Copy whole chat'),
        ),
        PopupMenuItem(
          value: _delete,
          child: Text('Delete', style: TextStyle(color: context.c.danger)),
        ),
      ],
    );
  }

  Future<void> _rename(BuildContext context) async {
    final title = await _askText(
      context,
      title: 'Rename chat',
      initial: chat.title,
    );
    if (title != null) Get.find<ChatController>().renameChat(chat, title);
  }

  Future<void> _editInstructions(BuildContext context) async {
    final text = await _askText(
      context,
      title: 'Instructions for this chat',
      initial: chat.systemPrompt,
      lines: 8,
    );
    if (text != null) Get.find<ChatController>().setInstructions(chat, text);
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      title: 'Delete this chat?',
      message: '“${chat.title}” will be gone for good.',
      action: 'Delete',
      isDangerous: true,
    );
    if (confirmed) await Get.find<ChatController>().deleteChat(chat.id);
  }

  Future<String?> _askText(
    BuildContext context, {
    required String title,
    required String initial,
    int lines = 1,
  }) {
    var text = initial;
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: TextFormField(
            initialValue: initial,
            autofocus: true,
            minLines: lines,
            maxLines: lines,
            onChanged: (value) => text = value,
            onFieldSubmitted: (value) => Navigator.pop(context, value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: context.c.muted),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

String chatAsMarkdown(ChatModel chat) => [
  '# ${chat.title}',
  for (final message in chat.messages)
    if (message.content.isNotEmpty)
      '## ${message.isUser ? 'You' : 'AI'}\n\n${message.content}',
].join('\n\n');
