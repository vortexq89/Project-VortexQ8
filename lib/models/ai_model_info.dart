/// What a catalog model is best at.
enum ModelPurpose {
  chat('Chat'),
  coding('Coding'),
  languages('Languages'),
  security('Security');

  final String title;
  const ModelPurpose(this.title);
}

/// A model from the catalog, or one that the user added.
class AiModelInfo {
  final String id;
  final String name;
  final String filename;

  /// Where to download it, or `local` for a file that the user imported.
  final String url;
  final double sizeGb;

  /// The part of the file that has to be in the memory. Some models have a
  /// large table that stays on the disk.
  final double loadedGb;

  /// Memory that the device needs, or 0 when nobody knows.
  final int minRamGb;

  /// What makes it special, in a few words.
  final String summary;
  final List<ModelPurpose> purposes;
  final String license;

  /// How good its answers are in public tests, from 0 to 100, when it thinks
  /// first and when it does not.
  final int quality;
  final int quickQuality;

  /// The part of the model that works on each token. A model made of many
  /// experts only asks a few of them, which makes it fast for its size.
  final double activeShare;
  final bool isCustom;

  const AiModelInfo({
    required this.id,
    required this.name,
    required this.filename,
    required this.url,
    required this.sizeGb,
    double? loadedGb,
    this.minRamGb = 0,
    this.summary = '',
    this.purposes = const [],
    this.license = '',
    this.quality = 0,
    this.quickQuality = 0,
    this.activeShare = 1,
    this.isCustom = false,
  }) : loadedGb = loadedGb ?? sizeGb;

  factory AiModelInfo.fromJson(Map<String, dynamic> json) {
    return AiModelInfo(
      id: json['id'] as String,
      name: json['name'] as String,
      filename: json['filename'] as String,
      url: json['url'] as String,
      sizeGb: (json['sizeGb'] as num).toDouble(),
      loadedGb: (json['loadedGb'] as num?)?.toDouble(),
      minRamGb: (json['minRamGb'] as num? ?? 0).toInt(),
      summary: json['summary'] as String? ?? '',
      purposes: [
        for (final name in json['purposes'] as List? ?? const [])
          ...ModelPurpose.values.where((purpose) => purpose.name == name),
      ],
      license: json['license'] as String? ?? '',
      quality: (json['quality'] as num? ?? 0).toInt(),
      quickQuality: (json['quickQuality'] as num? ?? 0).toInt(),
      activeShare: (json['activeShare'] as num? ?? 1).toDouble(),
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'filename': filename,
    'url': url,
    'sizeGb': sizeGb,
    'loadedGb': loadedGb,
    'minRamGb': minRamGb,
    'summary': summary,
    'purposes': [for (final purpose in purposes) purpose.name],
    'license': license,
    'quality': quality,
    'quickQuality': quickQuality,
    'activeShare': activeShare,
    'isCustom': isCustom,
  };
}
