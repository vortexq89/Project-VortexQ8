import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Free bytes on the drive that holds [folder], or null when the system does
/// not say.
Future<int?> readFreeSpace(String folder) async {
  try {
    switch (Platform.operatingSystem) {
      case 'windows':
        return _windowsFreeSpace(folder);
      case 'android' || 'linux' || 'macos':
        final result = await Process.run('df', ['-Pk', folder]);
        return parseFreeSpace(result.stdout as String);
    }
  } catch (_) {
    // Nothing depends on it. A download then finds out by itself.
  }
  return null;
}

/// Returns the free bytes from the answer of `df -Pk`.
int? parseFreeSpace(String text) {
  final match = RegExp(r'\s\d+\s+\d+\s+(\d+)\s+(?:\d+%|-)\s').firstMatch(text);
  return match == null ? null : int.parse(match[1]!) * 1024;
}

int? _windowsFreeSpace(String folder) {
  final getDiskFreeSpaceEx = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Uint64>,
          Pointer<Uint64>,
        ),
        int Function(
          Pointer<Utf16>,
          Pointer<Uint64>,
          Pointer<Uint64>,
          Pointer<Uint64>,
        )
      >('GetDiskFreeSpaceExW');
  final name = folder.toNativeUtf16();
  final free = calloc<Uint64>();
  try {
    return getDiskFreeSpaceEx(name, free, nullptr, nullptr) == 0
        ? null
        : free.value;
  } finally {
    calloc.free(name);
    calloc.free(free);
  }
}
