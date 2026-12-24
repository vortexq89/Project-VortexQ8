import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Used instead of the folder for this system, so that a test of the whole app
/// leaves the real chats and models alone.
@visibleForTesting
Directory? testDataDirectory;

/// The folder that holds chats, settings, documents and models.
///
/// It is not the Documents folder, because OneDrive and iCloud often copy that
/// one to the cloud, and chats have to stay on the device.
Future<Directory> appDataDirectory() async {
  if (testDataDirectory case final directory?) return directory;
  final path = appDataPath(Platform.operatingSystem, Platform.environment);
  final directory = path == null
      ? await getApplicationSupportDirectory()
      : Directory(path);
  return directory.create(recursive: true);
}

/// The folder on Windows and Linux. On Linux, path_provider would choose
/// another one when the development files of GLib are installed or removed, and
/// the chats would seem to be lost.
@visibleForTesting
String? appDataPath(String system, Map<String, String> environment) {
  final path = p.Context(
    style: system == 'windows' ? p.Style.windows : p.Style.posix,
  );
  String? folder(String variable) => switch (environment[variable]) {
    final value? when path.isAbsolute(value) => value,
    _ => null,
  };
  switch (system) {
    case 'windows':
      final data = folder('LOCALAPPDATA');
      return data == null ? null : path.join(data, 'Project VortexQ8');
    case 'linux':
      final home = folder('HOME');
      final data =
          folder('XDG_DATA_HOME') ??
          (home == null ? null : path.join(home, '.local', 'share'));
      return data == null ? null : path.join(data, 'com.vortexq8.app');
    default:
      return null;
  }
}
