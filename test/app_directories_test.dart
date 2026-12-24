import 'package:flutter_test/flutter_test.dart';
import 'package:project_vortexq8/services/app_directories.dart';

void main() {
  test('chats have their own folder on Windows', () {
    expect(
      appDataPath('windows', {'LOCALAPPDATA': r'C:\Users\Sam\AppData\Local'}),
      r'C:\Users\Sam\AppData\Local\Project VortexQ8',
    );
    expect(appDataPath('windows', {}), isNull);
  });

  test('chats are where Linux keeps the data of programs', () {
    expect(
      appDataPath('linux', {'HOME': '/home/sam'}),
      '/home/sam/.local/share/com.vortexq8.app',
    );
    expect(
      appDataPath('linux', {'HOME': '/home/sam', 'XDG_DATA_HOME': '/data'}),
      '/data/com.vortexq8.app',
    );
    // The specification says to ignore a path that is not absolute.
    expect(
      appDataPath('linux', {'HOME': '/home/sam', 'XDG_DATA_HOME': 'data'}),
      '/home/sam/.local/share/com.vortexq8.app',
    );
    expect(appDataPath('linux', {}), isNull);
  });

  test('the other systems choose the folder themselves', () {
    for (final system in ['android', 'ios', 'macos']) {
      expect(appDataPath(system, {'HOME': '/home/sam'}), isNull);
    }
  });
}
