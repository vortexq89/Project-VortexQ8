import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

/// Why a download ended, in words for the user.
class DownloadException implements Exception {
  final String message;

  /// The technical reason, for the logs.
  final Object? cause;

  const DownloadException(this.message, {this.cause});

  @override
  String toString() => message;
}

/// A download that goes on by itself when the connection breaks.
class FileDownload {
  final Uri url;

  /// Gets the data. What an earlier download left in it is continued.
  final File file;

  /// Called about twice a second, and when the connection is lost or back.
  final void Function(FileDownload download)? onChange;

  /// How long the server may stay silent.
  final Duration timeLimit;

  /// How long to wait after the given number of failures in a row.
  final Duration Function(int failures) pause;

  int received = 0;

  /// The size of the whole file, an estimate until the server has answered.
  int total;
  double bytesPerSecond = 0;

  /// The connection was lost, and the next try follows.
  bool isInterrupted = false;

  final _cancelled = Completer<void>();
  http.Client? _client;

  FileDownload(
    this.url,
    this.file, {
    this.total = 0,
    this.onChange,
    this.timeLimit = const Duration(seconds: 30),
    this.pause = _growingPause,
  });

  static Duration _growingPause(int failures) =>
      Duration(seconds: min(30, 1 << (failures - 1)));

  double get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : 0;

  bool get isCancelled => _cancelled.isCompleted;

  void cancel() {
    if (isCancelled) return;
    _cancelled.complete();
    _client?.close();
  }

  /// Ends when [file] is complete, or without an error after [cancel].
  ///
  /// Throws a [DownloadException] when the server refuses, when it can't be
  /// reached, or when a lost connection does not come back for ten minutes.
  Future<void> run() async {
    var failures = 0;
    var hasStarted = false;
    while (true) {
      final before = received;
      Object error;
      try {
        await _receive();
        return;
      } on DownloadException {
        rethrow;
      } on FileSystemException catch (e) {
        // For example a full disk, in the words of the system.
        final reason = (e.osError?.message ?? e.message).trim();
        throw DownloadException(
          'The file could not be saved. $reason',
          cause: e,
        );
      } catch (e) {
        error = e;
      } finally {
        _client?.close();
      }
      if (isCancelled) return;

      final gotFurther = received > before;
      hasStarted = hasStarted || gotFurther;
      failures = gotFurther ? 1 : failures + 1;
      if (failures >= (hasStarted ? 24 : 3)) {
        throw DownloadException(_explain(error, hasStarted), cause: error);
      }
      isInterrupted = true;
      bytesPerSecond = 0;
      onChange?.call(this);
      await Future.any([
        Future<void>.delayed(pause(failures)),
        _cancelled.future,
      ]);
      if (isCancelled) return;
    }
  }

  String _explain(Object error, bool hasStarted) {
    if (error is _ServerIsBusy) {
      return 'The server is busy (error ${error.status}). Try again later.';
    }
    return hasStarted
        ? 'The connection was lost. Download again to continue where it '
              'stopped.'
        : 'There is no connection to ${url.host}. Check your internet '
              'connection and try again.';
  }

  /// Gets everything that is still missing, over one connection.
  Future<void> _receive() async {
    final client = _client = http.Client();
    final request = http.Request('GET', url);
    // A packed answer could not be continued in the middle.
    request.headers['Accept-Encoding'] = 'identity';
    // Asks for the last byte again, because a server refuses to send nothing
    // when the file is already complete.
    var start = await file.exists() ? max(0, await file.length() - 1) : 0;
    if (start > 0) request.headers['Range'] = 'bytes=$start-';

    final response = await client.send(request).timeout(timeLimit);
    if (isCancelled) return;
    final status = response.statusCode;
    if (status == HttpStatus.requestedRangeNotSatisfiable && start > 0) {
      client.close();
      await file.delete(); // It is not the beginning of this file
      return _receive();
    }
    if (status == HttpStatus.requestTimeout ||
        status == HttpStatus.tooManyRequests ||
        status >= HttpStatus.internalServerError) {
      throw _ServerIsBusy(status);
    }
    if (status != HttpStatus.ok && status != HttpStatus.partialContent) {
      throw DownloadException(
        'The server refused the download (error $status).',
      );
    }
    // A server that can't continue sends the whole file again.
    if (status == HttpStatus.ok) start = 0;
    final length = response.contentLength;
    if (length != null) total = start + length;
    received = start;
    isInterrupted = false;
    onChange?.call(this);

    final output = await file.open(
      mode: start > 0 ? FileMode.append : FileMode.write,
    );
    try {
      await output.setPosition(start);
      final clock = Stopwatch()..start();
      var measured = received;
      await for (final chunk in response.stream.timeout(timeLimit)) {
        if (isCancelled) return;
        await output.writeFrom(chunk);
        received += chunk.length;
        if (clock.elapsedMilliseconds >= 500) {
          bytesPerSecond =
              (received - measured) * 1000 / clock.elapsedMilliseconds;
          measured = received;
          clock.reset();
          onChange?.call(this);
        }
      }
    } finally {
      await output.close();
    }
    if (length != null && received < total) {
      throw const HttpException('The connection was closed too early');
    }
  }
}

class _ServerIsBusy implements Exception {
  final int status;

  const _ServerIsBusy(this.status);

  @override
  String toString() => 'The server answered with error $status';
}
