import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The folder that holds chats, settings, documents and models.
///
/// It is not the Documents folder, because OneDrive and iCloud often copy that
/// one to the cloud, and chats have to stay on the device.
Future<Directory> appDataDirectory() async {
  final local = Platform.isWindows
      ? Platform.environment['LOCALAPPDATA']
      : null;
  final directory = local == null || local.isEmpty
      ? await getApplicationSupportDirectory()
      : Directory(p.join(local, 'Project VortexQ8'));
  return directory.create(recursive: true);
}
