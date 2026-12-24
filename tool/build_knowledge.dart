import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:project_vortexq8/services/knowledge_index.dart';

/// Builds the library that comes with the app from the knowledge packs.
///
/// The packs are in the branch `knowledge-packs` of the repository:
///
///     git clone --depth 1 --branch knowledge-packs <repository> packs
///     dart run tool/build_knowledge.dart packs
void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/build_knowledge.dart <folder of the packs> '
      '[file to write]',
    );
    exit(64);
  }
  final folder = arguments.first;
  final output = File(
    arguments.length > 1 ? arguments[1] : 'assets/knowledge/library.vxq',
  );
  final list =
      jsonDecode(File('$folder/packs.json').readAsStringSync())
          as Map<String, dynamic>;
  final watch = Stopwatch()..start();
  output.parent.createSync(recursive: true);
  final part = File('${output.path}.part');
  final writer = KnowledgeIndexWriter(part.path);
  for (final subject in _subjects(list['packs'] as List)) {
    final text = BytesBuilder(copy: false);
    for (final pack in subject) {
      final bytes = File('$folder/${pack['file']}').readAsBytesSync();
      if (bytes.length != pack['bytes']) {
        throw StateError('${pack['file']} does not fit to packs.json');
      }
      text.add(bytes);
    }
    final pack = subject.first;
    final name = pack['title'] as String;
    final description = pack['description'] as String;
    writer.add(text.takeBytes(), {
      'id': _part.firstMatch(pack['id'] as String)?[1] ?? pack['id'],
      'name': subject.length > 1 ? name.split(',').first : name,
      // Without the first and the last article of the first part
      'description': subject.length > 1
          ? description.split(':').first
          : description,
      'group': pack['group'],
      'bytes': subject.fold(0, (sum, pack) => sum + (pack['bytes'] as int)),
      'sources': {
        for (final pack in subject)
          for (final source
              in (pack['sources'] as List).cast<Map<String, dynamic>>())
            source['name']: {
              ...source,
              if (_narrow.contains(source['name'])) 'isNarrow': true,
            },
      }.values.toList(),
    });
    final document = writer.documents.last;
    stdout.writeln(
      '${watch.elapsed} ${document.name}: ${document.pages} pages',
    );
  }
  writer.close({'generated': list['generated']});
  part.renameSync(output.path);

  final size = output.lengthSync() / 1e6;
  stdout.writeln(
    '${watch.elapsed} ${output.path}: ${size.toStringAsFixed(1)} MB',
  );
}

/// Sources that see general words from one side only. A question about a mutex
/// is seldom about malware that uses one.
const _narrow = {
  'capa rule (program capabilities)',
  'MITRE ATT&CK',
  'MITRE MBC (malware behavior)',
  'Sigma detection rule',
};

/// Large subjects have several packs, such as `encyclopedia-1` and
/// `encyclopedia-2`.
final _part = RegExp(r'^(.+)-\d+$');

Iterable<List<Map<String, dynamic>>> _subjects(List<dynamic> packs) {
  final result = <String, List<Map<String, dynamic>>>{};
  for (final pack in packs.cast<Map<String, dynamic>>()) {
    final id = pack['id'] as String;
    result.putIfAbsent(_part.firstMatch(id)?[1] ?? id, () => []).add(pack);
  }
  return result.values;
}
