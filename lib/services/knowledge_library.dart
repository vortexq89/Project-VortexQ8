import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'knowledge_search.dart';

const _asset = 'assets/knowledge/library.vxq';
const _android = MethodChannel('com.vortexq8.app/assets');

/// Finds the library that comes with the app, or null in a build without it.
///
/// The app reads it where it was installed, because a copy would take the same
/// space again.
Future<KnowledgeFile?> findLibrary() async {
  if (Platform.isAndroid) {
    // It is a part of the APK, where it is stored without compression.
    final place = await _android.invokeMapMethod<String, Object>(
      'locate',
      'flutter_assets/$_asset',
    );
    if (place == null) return null;
    return KnowledgeFile(
      place['path']! as String,
      offset: place['offset']! as int,
      length: place['length']! as int,
    );
  }
  final program = p.dirname(Platform.resolvedExecutable);
  final path = p.joinAll([
    program,
    if (Platform.isMacOS) ...[
      '..',
      'Frameworks',
      'App.framework',
      'Resources',
      'flutter_assets',
    ] else if (Platform.isIOS) ...[
      'Frameworks',
      'App.framework',
      'flutter_assets',
    ] else ...[
      'data',
      'flutter_assets',
    ],
    ..._asset.split('/'),
  ]);
  return await File(path).exists() ? KnowledgeFile(path) : null;
}
