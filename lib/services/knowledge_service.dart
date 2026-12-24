import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/attachment_model.dart';
import 'app_directories.dart';
import 'attachment_reader.dart';
import 'chat_storage_service.dart';
import 'knowledge_search.dart';
import 'log_service.dart';

/// A document in the knowledge library, stored as the text read from it.
class KnowledgeDocument {
  final String path;
  final int bytes;

  const KnowledgeDocument({required this.path, required this.bytes});

  String get name => documentName(path);
}

/// A ready-made document that can be downloaded into the library.
class KnowledgePack {
  static const _source =
      'https://github.com/vortexq89/Project-VortexQ8/raw/knowledge-packs';

  final String file;
  final String name;
  final int bytes;
  final String description;

  KnowledgePack.fromJson(Map<String, dynamic> json)
    : file = json['file'] as String,
      name = json['name'] as String,
      bytes = json['bytes'] as int,
      description = json['description'] as String;

  Uri get url => Uri.parse('$_source/$file');
}

/// Keeps documents on the device and finds the parts that fit a question.
class KnowledgeService extends GetxService {
  static const maxFileBytes = 200 * 1024 * 1024;

  final documents = <KnowledgeDocument>[].obs;
  final isEnabled = true.obs;

  final packs = <KnowledgePack>[].obs;

  /// Packs that are being downloaded, with their progress from 0 to 1.
  final downloads = <String, double>{}.obs;

  late final Directory _directory;

  Future<KnowledgeService> init({Directory? directory}) async {
    _directory =
        directory ??
        Directory(p.join((await appDataDirectory()).path, 'knowledge'));
    await _directory.create(recursive: true);
    isEnabled.value = Get.find<ChatStorageService>().useKnowledge;
    await _refresh();
    try {
      final list = jsonDecode(
        await rootBundle.loadString('assets/knowledge_packs.json'),
      );
      packs.value = [
        for (final pack in list as List)
          KnowledgePack.fromJson(pack as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('The list of knowledge packs could not be read: $e');
    }
    return this;
  }

  void setEnabled(bool value) {
    isEnabled.value = value;
    Get.find<ChatStorageService>().useKnowledge = value;
  }

  bool hasPack(KnowledgePack pack) =>
      documents.any((document) => document.name == pack.file);

  /// The pack that [document] came from, or null for the user's own files.
  KnowledgePack? packOf(KnowledgeDocument document) =>
      packs.firstWhereOrNull((pack) => pack.file == document.name);

  /// Downloads [pack] and adds it to the library.
  Future<void> downloadPack(KnowledgePack pack, {http.Client? client}) async {
    if (downloads.containsKey(pack.file)) return;
    downloads[pack.file] = 0;
    final connection = client ?? http.Client();
    final part = File(p.join(_directory.path, '${pack.file}.download'));
    try {
      final response = await connection.send(http.Request('GET', pack.url));
      if (response.statusCode != HttpStatus.ok) {
        throw AttachmentException(
          'The server refused the download (error ${response.statusCode}).',
        );
      }
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          downloads[pack.file] = (received / pack.bytes).clamp(0.0, 1.0);
        }
      } finally {
        await sink.close();
      }
      await add(part.path, name: pack.file);
    } finally {
      downloads.remove(pack.file);
      if (client == null) connection.close();
      if (await part.exists()) await part.delete();
    }
  }

  /// Adds a text file or PDF, and replaces a document with the same name.
  ///
  /// Throws an [AttachmentException] when the file has no text to read.
  Future<void> add(String path, {String? name}) async {
    if (await File(path).length() > maxFileBytes) {
      throw const AttachmentException('The file is larger than 200 MB.');
    }
    final target = p.join(_directory.path, '${name ?? p.basename(path)}.txt');
    await _import(path, target);
    await _refresh();
  }

  // Static, so that the isolate is not sent this service.
  static Future<void> _import(String path, String target) => Isolate.run(() {
    final text = extractText(File(path).readAsBytesSync());
    // Written under another name first, so that a full disk can't leave half
    // a document behind.
    File('$target.part')
      ..writeAsStringSync(text)
      ..renameSync(target);
  });

  Future<void> remove(KnowledgeDocument document) async {
    await File(document.path).delete();
    await _refresh();
  }

  /// Finds passages for [question], fewer of them when [contextSize] is small.
  /// The questions [earlier] in the chat help to understand it.
  Future<List<AttachmentModel>> findPassages(
    String question,
    int contextSize, {
    List<String> earlier = const [],
  }) async {
    if (!isEnabled.value || documents.isEmpty) return const [];
    final count = contextSize >= 4096
        ? 3
        : contextSize >= 2048
        ? 2
        : 1;
    try {
      final passages = await _search(
        [for (final document in documents) document.path],
        question,
        earlier,
        count,
      );
      return [
        for (final passage in passages)
          AttachmentModel(
            name: [
              passage.document,
              if (passage.section.isNotEmpty) passage.section,
            ].join(' › '),
            text: passage.text,
            isPassage: true,
          ),
      ];
    } catch (e) {
      // The question can still be answered without the library.
      Get.find<LogService>().error(
        'Knowledge search failed: $e',
        source: 'Knowledge',
      );
      return const [];
    }
  }

  static Future<List<KnowledgePassage>> _search(
    List<String> paths,
    String question,
    List<String> earlier,
    int count,
  ) => Isolate.run(
    () => searchKnowledge(paths, question, earlier: earlier, count: count),
  );

  Future<void> _refresh() async {
    final found = <KnowledgeDocument>[];
    await for (final file in _directory.list()) {
      if (file is File && file.path.endsWith('.txt')) {
        found.add(
          KnowledgeDocument(path: file.path, bytes: await file.length()),
        );
      }
    }
    found.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    documents.value = found;
  }
}
