import 'package:hive/hive.dart';

part 'attachment_model.g.dart';

/// A file attached to a chat message, stored as the text read from it. The app
/// also adds what helps with an answer: passages from its library, and a skill.
@HiveType(typeId: 3)
class AttachmentModel extends HiveObject {
  @HiveField(0)
  final String name;

  @HiveField(1)
  final String text;

  /// Characters in the whole file, which can be more than [text] keeps.
  @HiveField(2)
  final int fullLength;

  /// Characters of [text] the model was given for its latest reply.
  @HiveField(3)
  int usedLength;

  /// Whether the app added this from the knowledge library.
  @HiveField(4, defaultValue: false)
  final bool isPassage;

  /// Whether the app added this as advice on how to answer.
  @HiveField(5, defaultValue: false)
  final bool isSkill;

  AttachmentModel({
    required this.name,
    required this.text,
    int? fullLength,
    int? usedLength,
    this.isPassage = false,
    this.isSkill = false,
  }) : fullLength = fullLength ?? text.length,
       usedLength = usedLength ?? text.length;

  /// Whether this is a file of the user, and nothing that the app added.
  bool get isFile => !isPassage && !isSkill;

  /// What to call this where there is little room: for a passage the heading
  /// that it stands under, without the document.
  String get shortName {
    final document = isPassage ? name.indexOf(' › ') : -1;
    return document < 0 ? name : name.substring(document + 3);
  }

  bool get isComplete => usedLength >= fullLength;

  /// How much of the file the model was given, from 0 to 100.
  int get usedPercent {
    if (isComplete) return 100;
    if (usedLength <= 0) return 0;
    return (usedLength * 100 ~/ fullLength).clamp(1, 99);
  }

  /// The file as the model sees it.
  String toPrompt() {
    if (!isFile && usedLength <= 0) return '';
    if (isSkill) {
      return '--- How to answer this well ---\n'
          '${text.substring(0, usedLength)}\n'
          '--- End of the advice ---';
    }
    if (isPassage) {
      return '--- Reference: $name ---\n'
          '${text.substring(0, usedLength)}\n'
          '--- End of reference ---';
    }
    if (usedLength <= 0 && !isComplete) {
      return '[The file "$name" is attached, but there was no room for its '
          'text.]';
    }
    return [
      '--- Start of file: $name ---',
      text.substring(0, usedLength),
      '--- End of file: $name ---',
      if (!isComplete)
        '[Only the first $usedPercent% of this file fits. The rest is '
            'missing.]',
    ].join('\n');
  }
}
