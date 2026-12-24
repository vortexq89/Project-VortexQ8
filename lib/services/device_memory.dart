import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';

const _bytesPerGb = 1024 * 1024 * 1024;

/// Total memory of this device in GB, or null when it cannot be read.
double? readDeviceMemoryGb() {
  try {
    final bytes = switch (Platform.operatingSystem) {
      'android' ||
      'linux' => parseMemInfo(File('/proc/meminfo').readAsStringSync()),
      'windows' => _windowsMemory(),
      'macos' || 'ios' => _appleMemory(),
      _ => null,
    };
    return bytes == null || bytes <= 0 ? null : bytes / _bytesPerGb;
  } catch (_) {
    return null;
  }
}

/// Memory of the largest graphics card in GB, or 0 when there is none that has
/// memory of its own.
///
/// It asks the system and not the driver, because a driver with faults could
/// close the app.
Future<double> readGraphicsMemoryGb() async {
  try {
    final sizes = switch (Platform.operatingSystem) {
      'windows' => _windowsCards(),
      'linux' => await _linuxCards(),
      _ => const <int>[],
    };
    return sizes.fold(0, max) / _bytesPerGb;
  } catch (_) {
    return 0;
  }
}

/// Returns the total memory in bytes from the text of `/proc/meminfo`.
int? parseMemInfo(String text) {
  final match = RegExp(
    r'^MemTotal:\s+(\d+) kB',
    multiLine: true,
  ).firstMatch(text);
  return match == null ? null : int.parse(match.group(1)!) * 1024;
}

final class _MemoryStatusEx extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int memoryLoad;
  @Uint64()
  external int totalPhys;
  @Uint64()
  external int availPhys;
  @Uint64()
  external int totalPageFile;
  @Uint64()
  external int availPageFile;
  @Uint64()
  external int totalVirtual;
  @Uint64()
  external int availVirtual;
  @Uint64()
  external int availExtendedVirtual;
}

int? _windowsMemory() {
  final globalMemoryStatusEx = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(Pointer<_MemoryStatusEx>),
        int Function(Pointer<_MemoryStatusEx>)
      >('GlobalMemoryStatusEx');
  final status = calloc<_MemoryStatusEx>();
  try {
    status.ref.length = sizeOf<_MemoryStatusEx>();
    return globalMemoryStatusEx(status) == 0 ? null : status.ref.totalPhys;
  } finally {
    calloc.free(status);
  }
}

int? _appleMemory() {
  final sysctlbyname = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(
          Pointer<Utf8>,
          Pointer<Void>,
          Pointer<Size>,
          Pointer<Void>,
          Size,
        ),
        int Function(
          Pointer<Utf8>,
          Pointer<Void>,
          Pointer<Size>,
          Pointer<Void>,
          int,
        )
      >('sysctlbyname');
  final name = 'hw.memsize'.toNativeUtf8();
  final value = calloc<Uint64>();
  final size = calloc<Size>()..value = sizeOf<Uint64>();
  try {
    final result = sysctlbyname(name, value.cast(), size, nullptr, 0);
    return result == 0 ? value.value : null;
  } finally {
    calloc.free(name);
    calloc.free(value);
    calloc.free(size);
  }
}

/// Windows keeps the memory of each graphics card in the registry, next to the
/// settings of its driver.
List<int> _windowsCards() {
  final getValue = DynamicLibrary.open('advapi32.dll')
      .lookupFunction<
        Uint32 Function(
          IntPtr,
          Pointer<Utf16>,
          Pointer<Utf16>,
          Uint32,
          Pointer<Void>,
          Pointer<Void>,
          Pointer<Uint32>,
        ),
        int Function(
          int,
          Pointer<Utf16>,
          Pointer<Utf16>,
          int,
          Pointer<Void>,
          Pointer<Void>,
          Pointer<Uint32>,
        )
      >('RegGetValueW');
  const localMachine = 0x80000002;
  const anyType = 0x0000FFFF;
  return using((memory) {
    final name = 'HardwareInformation.qwMemorySize'.toNativeUtf16(
      allocator: memory,
    );
    final value = memory<Uint64>();
    final size = memory<Uint32>();
    return [
      for (var i = 0; i < 16; i++)
        if (getValue(
              localMachine,
              r'SYSTEM\CurrentControlSet\Control\Class'
                      r'\{4d36e968-e325-11ce-bfc1-08002be10318}\'
                      '${'$i'.padLeft(4, '0')}'
                  .toNativeUtf16(allocator: memory),
              name,
              anyType,
              nullptr,
              value.cast(),
              size..value = sizeOf<Uint64>(),
            ) ==
            0)
          value.value,
    ];
  });
}

Future<List<int>> _linuxCards() async {
  final sizes = <int>[];
  await for (final card in Directory('/sys/class/drm').list()) {
    final file = File('${card.path}/device/mem_info_vram_total');
    if (await file.exists()) {
      sizes.add(int.tryParse((await file.readAsString()).trim()) ?? 0);
    }
  }
  if (await File('/proc/driver/nvidia/version').exists()) {
    final result = await Process.run('nvidia-smi', const [
      '--query-gpu=memory.total',
      '--format=csv,noheader,nounits',
    ]).timeout(const Duration(seconds: 5));
    for (final line in '${result.stdout}'.split('\n')) {
      sizes.add((int.tryParse(line.trim()) ?? 0) * 1024 * 1024);
    }
  }
  return sizes;
}
