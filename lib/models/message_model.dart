import 'package:hive/hive.dart';

import 'attachment_model.dart';

part 'message_model.g.dart';

@HiveType(typeId: 1)
enum MessageRole {
  @HiveField(0)
  user,
  @HiveField(1)
  assistant,
  @HiveField(2)
  system,
}

@HiveType(typeId: 2)
class MessageModel extends HiveObject {
  @HiveField(0)
  final MessageRole role;

  @HiveField(1)
  String content;

  @HiveField(2)
  final DateTime timestamp;

  @HiveField(3)
  String? imageBase64;

  @HiveField(4)
  String? imageMimeType;

  @HiveField(5, defaultValue: <AttachmentModel>[])
  final List<AttachmentModel> attachments;

  /// Why no answer came, for an answer that failed.
  @HiveField(6)
  String? error;

  /// How fast the answer was written.
  @HiveField(7)
  double? tokensPerSecond;

  /// Whether the answer ended because there was no more room for it.
  @HiveField(8, defaultValue: false)
  bool isCut;

  /// What the model thought before it answered.
  @HiveField(9, defaultValue: '')
  String thoughts;

  /// How long it thought.
  @HiveField(10, defaultValue: 0)
  int secondsOfThought;

  MessageModel({
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.imageBase64,
    this.imageMimeType,
    this.attachments = const [],
    this.error,
    this.tokensPerSecond,
    this.isCut = false,
    this.thoughts = '',
    this.secondsOfThought = 0,
  }) : timestamp = timestamp ?? DateTime.now();

  bool get isUser => role == MessageRole.user;
  bool get isAssistant => role == MessageRole.assistant;
  bool get isSystem => role == MessageRole.system;

  /// The message as the model sees it. What the app added stands right before
  /// the question.
  Map<String, String> toLlamaMessage() {
    final passages = attachments.where((file) => file.isPassage);
    return {
      'role': role.name,
      'content': [
        for (final file in attachments)
          if (file.isFile) file.toPrompt(),
        if (passages.any((passage) => passage.usedLength > 0))
          'These references may help with the question. Use what fits, fill the '
              'gaps with what you know, and ignore the rest. Write the answer as '
              'your own knowledge, without a word about references.',
        for (final passage in passages) passage.toPrompt(),
        for (final file in attachments)
          if (file.isSkill) file.toPrompt(),
        content,
      ].where((part) => part.isNotEmpty).join('\n\n'),
    };
  }
}
