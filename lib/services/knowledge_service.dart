import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import '../models/attachment_model.dart';
import 'app_directories.dart';
import 'attachment_reader.dart';
import 'chat_storage_service.dart';
import 'knowledge_index.dart';
import 'knowledge_library.dart';
import 'knowledge_search.dart';
import 'log_service.dart';

/// A subject in the library that comes with the app.
class KnowledgeSubject {
  final IndexedDocument _document;

  /// Its place in the library.
  final int position;

  KnowledgeSubject(this.position, this._document);

  String get id => _document.about['id'] as String;
  String get name => _document.name;
  String get description => _document.about['description'] as String;
  String get group => _document.about['group'] as String;
  int get pages => _document.pages;
  int get bytes => _document.about['bytes'] as int;

  List<KnowledgeSource> get sources => [
    for (final source in _document.sources) KnowledgeSource._(source),
  ];
}

/// Who wrote pages of a subject, and what others may do with them.
class KnowledgeSource {
  final String name;
  final String address;
  final String license;
  final String credit;

  KnowledgeSource._(Map<String, dynamic> json)
    : name = json['name'] as String,
      address = json['address'] as String? ?? '',
      license = json['license'] as String? ?? '',
      credit = json['credit'] as String? ?? '';
}

/// A file that the user added to the library.
class KnowledgeDocument {
  final String path;
  final String name;

  /// The size of its text.
  final int bytes;

  const KnowledgeDocument({
    required this.path,
    required this.name,
    required this.bytes,
  });
}

/// Finds the parts of the library that fit a question. The library has the
/// subjects that come with the app, and the user's own files.
class KnowledgeService extends GetxService {
  static const maxFileBytes = 200 * 1024 * 1024;

  final subjects = <KnowledgeSubject>[].obs;

  /// The ids of the subjects that the user switched off.
  final subjectsOff = <String>{}.obs;
  final documents = <KnowledgeDocument>[].obs;
  final isEnabled = true.obs;

  late final Directory _directory;
  KnowledgeFile? _library;

  /// Opens the library. A test may give the [directory] of the user's files and
  /// another [library] than the one that comes with the app.
  Future<KnowledgeService> init({
    Directory? directory,
    KnowledgeFile? library,
  }) async {
    _directory =
        directory ??
        Directory(p.join((await appDataDirectory()).path, 'knowledge'));
    await _directory.create(recursive: true);
    final storage = Get.find<ChatStorageService>();
    isEnabled.value = storage.useKnowledge;
    subjectsOff.addAll(storage.subjectsOff);
    try {
      _library = library ?? await findLibrary();
      if (_library case final library?) {
        final index = library.open()..close();
        subjects.value = [
          for (final (i, document) in index.documents.indexed)
            KnowledgeSubject(i, document),
        ];
      }
    } catch (e) {
      // The app is still of use without it.
      _library = null;
      _log('The library of the app could not be opened: $e');
    }
    await _refresh();
    return this;
  }

  int get pages => subjects.fold(0, (sum, subject) => sum + subject.pages);

  void setEnabled(bool value) {
    isEnabled.value = value;
    Get.find<ChatStorageService>().useKnowledge = value;
  }

  bool isOn(KnowledgeSubject subject) => !subjectsOff.contains(subject.id);

  void setOn(KnowledgeSubject subject, bool value) {
    value ? subjectsOff.remove(subject.id) : subjectsOff.add(subject.id);
    Get.find<ChatStorageService>().subjectsOff = subjectsOff.toList();
  }

  /// Adds a text file or PDF, and replaces a file with the same name.
  ///
  /// Throws an [AttachmentException] when the file has no text to read.
  Future<void> add(String path, {String? name}) async {
    if (await File(path).length() > maxFileBytes) {
      throw const AttachmentException('The file is larger than 200 MB.');
    }
    final title = name ?? p.basename(path);
    await _import(path, title, p.join(_directory.path, '$title.vxq'));
    await _refresh();
  }

  // Static, so that the isolate is not sent this service.
  static Future<void> _import(String path, String name, String target) =>
      Isolate.run(() {
        final text = utf8.encode(extractText(File(path).readAsBytesSync()));
        // Written under another name first, so that a full disk can't leave
        // half a document behind.
        KnowledgeIndexWriter('$target.part')
          ..add(text, {'name': name, 'bytes': text.length})
          ..close();
        File('$target.part').renameSync(target);
      });

  Future<void> remove(KnowledgeDocument document) async {
    await File(document.path).delete();
    await _refresh();
  }

  /// What is searched. The subjects with the [preferred] ids likely have the
  /// best answer.
  List<KnowledgeFile> _files([Set<String> preferred = const {}]) => [
    if (_library case final library?)
      KnowledgeFile(
        library.path,
        offset: library.offset,
        length: library.length,
        leftOut: {
          for (final subject in subjects)
            if (!isOn(subject)) subject.position,
        },
        preferred: {
          for (final subject in subjects)
            if (preferred.contains(subject.id)) subject.position,
        },
      ),
    for (final document in documents) KnowledgeFile(document.path),
  ];

  /// Finds passages for [question], with up to [bytes] of text. The questions
  /// [earlier] in the chat and the last [answer] help to understand it, and
  /// whether the chat [hasFiles] of the user.
  Future<List<AttachmentModel>> findPassages(
    String question, {
    required int bytes,
    List<String> earlier = const [],
    String answer = '',
    bool hasFiles = false,
    Set<String> preferred = const {},
  }) async {
    if (!isEnabled.value) return const [];
    try {
      final passages = await _search(
        _files(preferred),
        question,
        earlier,
        answer,
        hasFiles,
        bytes,
      );
      return [
        for (final passage in passages)
          AttachmentModel(
            name: [
              passage.source.isEmpty ? passage.document : passage.source,
              if (passage.section.isNotEmpty) passage.section,
            ].join(' › '),
            text: passage.text,
            isPassage: true,
          ),
      ];
    } catch (e) {
      // The question can still be answered without the library.
      _log('Knowledge search failed: $e');
      return const [];
    }
  }

  static Future<List<KnowledgePassage>> _search(
    List<KnowledgeFile> files,
    String question,
    List<String> earlier,
    String answer,
    bool hasFiles,
    int bytes,
  ) => Isolate.run(
    () => searchKnowledge(
      files,
      question,
      earlier: earlier,
      answer: answer,
      hasFiles: hasFiles,
      bytes: bytes,
    ),
  );

  /// Finds pages for someone who looks for [words] in the library.
  Future<List<KnowledgePassage>> browse(String words) =>
      _browse(_files(), words);

  static Future<List<KnowledgePassage>> _browse(
    List<KnowledgeFile> files,
    String words,
  ) => Isolate.run(() => browseKnowledge(files, words));

  /// The whole page that has [passage].
  static Future<String> readPage(KnowledgePassage passage) =>
      Isolate.run(() => readKnowledgePage(passage));

  Future<void> _refresh() async {
    final found = <KnowledgeDocument>[];
    await for (final file in _directory.list()) {
      if (file is! File || !file.path.endsWith('.vxq')) continue;
      try {
        final index = KnowledgeIndex.open(file.path)..close();
        final about = index.documents.single.about;
        found.add(
          KnowledgeDocument(
            path: file.path,
            name: about['name'] as String,
            bytes: about['bytes'] as int,
          ),
        );
      } catch (e) {
        _log('${p.basename(file.path)} could not be opened: $e');
      }
    }
    found.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    documents.value = found;
  }

  void _log(String message) =>
      Get.isRegistered<LogService>() || Get.isPrepared<LogService>()
      ? Get.find<LogService>().error(message, source: 'Knowledge')
      : debugPrint(message);
}
