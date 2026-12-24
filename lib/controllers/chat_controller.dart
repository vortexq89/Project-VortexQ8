import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../models/attachment_model.dart';
import '../models/chat_model.dart';
import '../models/message_model.dart';
import '../services/attachment_fitter.dart';
import '../services/attachment_reader.dart';
import '../services/chat_storage_service.dart';
import '../services/knowledge_question.dart';
import '../services/knowledge_service.dart';
import '../services/llm_service.dart';
import '../services/skill_service.dart';
import '../widgets/common.dart';

class ChatController extends GetxController {
  final LlmService _llm = Get.find<LlmService>();
  final ChatStorageService _storage = Get.find<ChatStorageService>();
  final KnowledgeService _knowledge = Get.find<KnowledgeService>();
  final SkillService _skills = Get.find<SkillService>();

  final chats = <ChatModel>[].obs;

  /// The open chat, or null for a new one that has no messages yet.
  final activeChatId = RxnString();

  /// The chat that an answer is being written in.
  final generatingChatId = RxnString();

  /// Whether that answer has to wait, because the model is still busy with a
  /// question from the API.
  final isWaiting = false.obs;
  final temperature = 0.7.obs;

  /// Whether models think before they answer: `auto`, `on` or `off`.
  final thinking = 'auto'.obs;

  /// Instructions for new chats.
  final systemPrompt = ''.obs;

  /// Files that will be sent with the next message, and the skill to use.
  final pendingAttachments = <AttachmentModel>[].obs;
  final isReadingAttachments = false.obs;

  /// A question from another page, which goes into the message field.
  final draft = ''.obs;

  /// Ends the answer that is being written.
  Completer<void> _stopped = Completer();

  bool get isGenerating => generatingChatId.value != null;

  @override
  void onInit() {
    super.onInit();
    chats.value = _storage.getAllChats();
    temperature.value = _storage.defaultTemperature;
    thinking.value = _storage.thinking;
    systemPrompt.value = _storage.globalSystemPrompt;
  }

  ChatModel? get activeChat =>
      chats.firstWhereOrNull((chat) => chat.id == activeChatId.value);

  /// Opens an empty chat. It is saved with its first message.
  void newChat() => activeChatId.value = null;

  void openChat(String id) => activeChatId.value = id;

  void renameChat(ChatModel chat, String title) {
    if (title.trim().isEmpty) return;
    chat.title = title.trim();
    _storage.saveChat(chat);
    chats.refresh();
  }

  /// Changes the instructions of one chat.
  void setInstructions(ChatModel chat, String instructions) {
    chat.systemPrompt = instructions.trim();
    _storage.saveChat(chat);
  }

  Future<void> deleteChat(String id) async {
    if (generatingChatId.value == id) stopGeneration();
    chats.removeWhere((chat) => chat.id == id);
    if (activeChatId.value == id) newChat();
    await _storage.deleteChat(id);
  }

  Future<void> deleteAllChats() async {
    stopGeneration();
    chats.clear();
    newChat();
    await _storage.deleteAllChats();
  }

  /// Let the user pick files to send with the next message.
  Future<void> pickAttachments() async {
    if (isReadingAttachments.value) return;
    isReadingAttachments.value = true;
    final errors = <String>[];
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      for (final file in result?.files ?? const <PlatformFile>[]) {
        try {
          pendingAttachments.add(
            await readAttachment(file.path!, name: file.name),
          );
        } on AttachmentException catch (e) {
          errors.add('${file.name}: ${e.message}');
        } catch (_) {
          errors.add('${file.name}: The file could not be read.');
        } finally {
          await deletePickerCopy(file.path);
        }
      }
    } catch (e) {
      errors.add(errorText(e));
    } finally {
      isReadingAttachments.value = false;
    }
    if (errors.isNotEmpty) notify(errors.join('\n'), isError: true);
  }

  void removeAttachment(AttachmentModel attachment) =>
      pendingAttachments.remove(attachment);

  /// Uses [skill] for the next message, in place of the one that the app would
  /// choose.
  void useSkill(Skill skill) => pendingAttachments
    ..removeWhere((attachment) => attachment.isSkill)
    ..add(skill.toAttachment());

  /// Whether the next message has something to answer without any text.
  bool get hasPendingFiles => pendingAttachments.any((file) => file.isFile);

  /// Sends a message in the open chat and streams the answer.
  Future<void> sendMessage(String text, {String? modelFilename}) async {
    if (isGenerating) return;
    if (text.trim().isEmpty && !hasPendingFiles) return;

    var chat = activeChat;
    if (chat == null) {
      chat = ChatModel(id: _newId(), systemPrompt: systemPrompt.value);
      chats.insert(0, chat);
      activeChatId.value = chat.id;
    }
    chat.messages.add(
      MessageModel(
        role: MessageRole.user,
        content: text.trim(),
        attachments: pendingAttachments.toList(),
      ),
    );
    pendingAttachments.clear();
    chat.autoTitle();
    if (modelFilename != null) chat.modelId = modelFilename;
    await _answer(chat);
  }

  /// Writes the last answer of the open chat again.
  Future<void> regenerate() async {
    final chat = activeChat;
    if (chat == null || isGenerating) return;
    if (chat.messages.lastOrNull?.isAssistant ?? false) {
      chat.messages.removeLast();
    }
    if (chat.messages.lastOrNull?.isUser ?? false) await _answer(chat);
  }

  /// Asks for the rest of an answer that ran out of room.
  Future<void> continueAnswer() =>
      sendMessage('Continue exactly where you stopped.');

  /// Answers the last message of [chat].
  Future<void> _answer(ChatModel chat) async {
    final question = chat.messages.last;
    final reply = MessageModel(role: MessageRole.assistant, content: '');
    chat.messages.add(reply);
    _save(chat);

    final stopped = _stopped = Completer();
    generatingChatId.value = chat.id;
    isWaiting.value = _llm.isBusy;
    var wasStopped = false;
    try {
      // The model may need a moment to stop, which nobody has to wait for.
      await Future.any([
        stopped.future,
        _llm.inLine(() async {
          if (stopped.isCompleted) return;
          isWaiting.value = false;
          await _write(reply, question, chat, stopped);
          wasStopped = _llm.wasStopped;
        }),
      ]);
      if (reply.content.trim().isEmpty) {
        reply.error = stopped.isCompleted || wasStopped
            ? 'Stopped before the answer started.'
            : 'The model ended without an answer.';
      } else if (stopped.isCompleted) {
        reply.tokensPerSecond = _llm.tokensPerSecond.value;
      }
    } catch (e) {
      reply.error = errorText(e);
    }
    reply.content = reply.content.trim();
    if (!stopped.isCompleted) generatingChatId.value = null;
    // It may have been deleted while it was being written.
    if (chats.contains(chat)) _save(chat);
  }

  /// Writes the answer to [question] into [reply], until it is [stopped].
  Future<void> _write(
    MessageModel reply,
    MessageModel question,
    ChatModel chat,
    Completer<void> stopped,
  ) async {
    final earlier = [
      for (final message in chat.messages)
        if (message != question &&
            message != reply &&
            !message.isSystem &&
            message.error == null)
          _withoutHelp(message),
    ];
    final asked = [
      for (final message in earlier)
        if (message.isUser) message.content,
    ];
    final instructions = LlmService.instructionsFor(chat.systemPrompt);
    final contextSize = await _llm.getContextSize();
    await _addHelp(question, earlier, asked, contextSize);
    final messages = [...earlier, question];
    await fitAttachments(
      messages,
      systemPrompt: instructions,
      contextSize: contextSize,
      countTokens: _llm.countTokens,
    );
    await _dropOldest(messages, instructions, contextSize);
    chats.refresh();
    if (stopped.isCompleted) return;

    final sinceShown = Stopwatch()..start();
    // Drawing a long answer takes a while, so it is drawn less often. A phone
    // could not keep up otherwise.
    void show() {
      if (sinceShown.elapsedMilliseconds < reply.content.length ~/ 40) return;
      chats.refresh();
      sinceShown.reset();
    }

    final thinkingTime = Stopwatch();
    final stream = _llm.generate(
      messages: [for (final message in messages) message.toLlamaMessage()],
      systemPrompt: instructions,
      temperature: temperature.value,
      roomToThink: _isEasy(question.content, asked)
          ? 0
          : _llm.roomToThink(thinking.value),
      onThought: (text) {
        if (stopped.isCompleted) return;
        thinkingTime.start();
        reply
          ..thoughts += text
          ..secondsOfThought = thinkingTime.elapsed.inSeconds;
        show();
      },
    );
    await for (final token in stream) {
      if (stopped.isCompleted) return;
      reply.content += token;
      show();
    }
    if (_llm.lastGenerationSpeed.value > 0) {
      reply.tokensPerSecond = _llm.lastGenerationSpeed.value;
    }
    reply.isCut = _llm.lastAnswerWasCut.value;
  }

  /// Whether a greeting, or a poem, needs no thinking first. Someone who has
  /// switched thinking on always gets it.
  bool _isEasy(String question, List<String> asked) =>
      thinking.value != 'on' &&
      (KnowledgeQuestion.needsNoFacts(question) ||
          asked.isEmpty && KnowledgeQuestion.goesOn(question));

  /// Adds to [question] what helps to answer it well: the advice of a skill,
  /// and passages from the library.
  Future<void> _addHelp(
    MessageModel question,
    List<MessageModel> earlier,
    List<String> asked,
    int contextSize,
  ) async {
    final help = question.attachments
      ..removeWhere(
        (file) => file.isPassage || file.isSkill && !_skills.has(file.name),
      );
    if (!help.any((file) => file.isSkill)) {
      final chosen = _skills.choose(
        question.content,
        earlier: asked,
        // Two pieces of advice take a slow model too long to read.
        most: _llm.readingSpeed > 300 && contextSize >= 8192 ? 2 : 1,
      );
      help.addAll([for (final skill in chosen) skill.toAttachment()]);
    }
    final skills = [
      for (final file in help)
        if (file.isSkill) ?_skills.named(file.name),
    ];
    if (skills.isNotEmpty && !skills.any((skill) => skill.needsFacts)) return;
    help.addAll(
      await _knowledge.findPassages(
        question.content,
        bytes: bytesToLookUp(contextSize, _llm.readingSpeed),
        earlier: asked,
        answer: earlier.lastOrNull?.content ?? '',
        hasFiles: [
          ...earlier,
          question,
        ].any((message) => message.attachments.any((file) => file.isFile)),
        preferred: {for (final skill in skills) ...skill.subjects},
      ),
    );
  }

  /// How much text from the library goes with a question. It takes a quarter of
  /// the context at most, and only as much as the model reads in ten seconds.
  @visibleForTesting
  static int bytesToLookUp(int contextSize, double readingSpeed) {
    const bytesPerToken = 4;
    final inTime = readingSpeed > 0
        ? (readingSpeed * 10 * bytesPerToken).round()
        : 3000;
    return min(contextSize ~/ 4 * bytesPerToken, inTime).clamp(1600, 9000);
  }

  /// Leaves out the oldest messages when a long chat no longer fits.
  Future<void> _dropOldest(
    List<MessageModel> messages,
    String instructions,
    int contextSize,
  ) async {
    if (contextSize <= 0) return;
    Future<int> size(String text) async => await _llm.countTokens(text) + 16;

    final room = contextSize - contextSize ~/ 4 - await size(instructions);
    var used = 0;
    var first = messages.length;
    while (first > 0) {
      used += await size(messages[first - 1].toLlamaMessage()['content']!);
      if (used > room) break;
      first--;
    }
    // The question itself always stays, and the chat has to start with one.
    final question = messages.length - 1;
    first = first.clamp(0, question);
    while (first < question && !messages[first].isUser) {
      first++;
    }
    final asked = question - 2;
    if (first < question || asked < 0 || !messages[asked].isUser) {
      messages.removeRange(0, first);
      return;
    }

    // Not even the last answer fits. Its end is what a question is most often
    // about, above all when it has to be continued.
    final left = room - await size(messages.last.toLlamaMessage()['content']!);
    if (left < 200) {
      messages.removeRange(0, question);
      return;
    }
    messages.replaceRange(0, question, [
      await _shortened(messages[asked], left ~/ 4, keepsEnd: false),
      await _shortened(messages[asked + 1], left * 3 ~/ 4, keepsEnd: true),
    ]);
  }

  /// The start or the end of [message], in about [tokens] tokens.
  Future<MessageModel> _shortened(
    MessageModel message,
    int tokens, {
    required bool keepsEnd,
  }) async {
    var text = message.content;
    final share = tokens / (await _llm.countTokens(text) + 16);
    if (share < 1) {
      final length = (text.length * share).floor();
      text = keepsEnd
          ? '…${text.substring(text.length - length)}'
          : '${text.substring(0, length)}…';
    }
    return MessageModel(role: message.role, content: text);
  }

  /// An id that no other chat has.
  String _newId() {
    var id = DateTime.now().microsecondsSinceEpoch;
    while (chats.any((chat) => chat.id == '$id')) {
      id++;
    }
    return '$id';
  }

  void _save(ChatModel chat) {
    chat.updatedAt = DateTime.now();
    _storage.saveChat(chat);
    chats.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    chats.refresh();
  }

  /// Leaves out what the app added to an earlier question, to save room.
  MessageModel _withoutHelp(MessageModel message) => MessageModel(
    role: message.role,
    content: message.content,
    attachments: [
      for (final attachment in message.attachments)
        if (attachment.isFile) attachment,
    ],
  );

  void stopGeneration() {
    if (!isGenerating) return;
    // While it waits, the model answers someone else.
    if (!isWaiting.value) _llm.stopGeneration();
    generatingChatId.value = null;
    _stopped.complete();
  }

  /// Sets the instructions for new chats.
  void setSystemPrompt(String prompt) {
    systemPrompt.value = prompt;
    _storage.globalSystemPrompt = prompt;
  }

  void setThinking(String value) {
    thinking.value = value;
    _storage.thinking = value;
  }

  void setTemperature(double value) {
    temperature.value = value;
    _storage.defaultTemperature = value;
  }
}
