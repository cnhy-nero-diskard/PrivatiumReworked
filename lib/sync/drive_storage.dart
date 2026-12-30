import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../data/file_bytes.dart';
import 'google_client.dart';
import 'storage.dart';

/// Gets the tokens that Google Drive wants to see with everything it is asked.
/// Both throw a [StorageException] if they can't.
abstract interface class GoogleAccess {
  /// The one to use now.
  Future<String> token();

  /// Makes sure that the next one is another than [refused], which Google has
  /// just turned down.
  Future<void> renew(String refused);
}

/// The hidden folder of this app in someone's Google Drive. The app can't see
/// anything else that is in there.
final class DriveStorage implements SyncStorage {
  DriveStorage(
    this._access, {
    http.Client? client,
    this._wait = Future<void>.delayed,
  }) : _client = client ?? GoogleClient();

  /// All that the app ever asks for.
  static const scope = drive.DriveApi.driveAppdataScope;

  static const _folder = 'appDataFolder';
  static const _fields = 'id,name,size,md5Checksum,createdTime';

  /// How long to wait before trying again what may work the next time.
  static const _pauses = [Duration(seconds: 1), Duration(seconds: 4)];

  /// A file that is longer than this is sent in parts.
  static const _mostAtOnce = 512 << 10;
  static const _part = 4 << 20;

  final GoogleAccess _access;
  final http.Client _client;
  final Future<void> Function(Duration) _wait;
  late final _files = _filesOf(_WithToken(_client, _access));

  /// What Google calls the files, and how long they are, by their names. As of
  /// the last [list].
  final _known = <String, ({String id, int size})>{};
  bool _isClosed = false;

  @override
  Future<List<StoredFile>> list() async {
    final found = <drive.File>[];
    String? page;
    do {
      final part = await _try(
        () => _files.list(
          spaces: _folder,
          pageSize: 1000,
          pageToken: page,
          $fields: 'nextPageToken,files($_fields)',
        ),
      );
      found.addAll(part.files ?? const []);
      page = part.nextPageToken;
    } while (page != null);

    // The oldest first. If two are as old, every device still has to choose the
    // same one.
    found.sort((a, b) {
      final byAge = a.createdTime!.compareTo(b.createdTime!);
      return byAge != 0 ? byAge : a.id!.compareTo(b.id!);
    });
    _known.clear();
    return [
      for (final file in found)
        if (!_known.containsKey(file.name)) _remember(file),
    ];
  }

  StoredFile _remember(drive.File file) {
    final size = int.parse(file.size!);
    _known[file.name!] = (id: file.id!, size: size);
    return StoredFile(
      name: file.name!,
      size: size,
      md5: file.md5Checksum!,
      addedAt: file.createdTime!,
    );
  }

  @override
  Future<Uint8List> read(String name) => _try(() async {
    final file = await _get(_find(name).id, drive.DownloadOptions.fullMedia);
    final bytes = BytesBuilder(copy: false);
    await file.stream.forEach(bytes.add);
    return bytes.takeBytes();
  });

  Future<drive.Media> _get(String id, drive.DownloadOptions options) async =>
      await _files.get(id, downloadOptions: options) as drive.Media;

  ({String id, int size}) _find(String name) =>
      _known[name] ?? (throw const StorageException(StorageProblem.missing));

  @override
  Future<Download> download(String name, {int from = 0}) => _try(() async {
    final (:id, :size) = _find(name);
    if (from == size) {
      return (from: from, bytes: const Stream<List<int>>.empty());
    }
    if (from < size) {
      final rest = drive.PartialDownloadOptions(
        drive.ByteRange(from, size - 1),
      );
      try {
        final file = await _get(id, rest);
        return (from: from, bytes: _asItArrives(file));
      } on drive.DetailedApiRequestError {
        rethrow;
      } on drive.ApiRequestError {
        // The answer isn't the part that this has asked for.
      }
    }
    final file = await _get(id, drive.DownloadOptions.fullMedia);
    return (from: 0, bytes: _asItArrives(file));
  });

  Stream<List<int>> _asItArrives(drive.Media file) => file.stream
      .map((part) => _isClosed ? throw _offline.error : part)
      .handleError((Object _) => throw _offline.error);

  static drive.FilesResource _filesOf(http.Client client) =>
      drive.DriveApi(client).files;

  @override
  Future<StoredFile> write(String name, Uint8List bytes) =>
      _send(name, bytes.length, _files, (start, end) async {
        return Uint8List.sublistView(bytes, start, end);
      });

  @override
  Future<StoredFile> upload(
    String name,
    FileBytes file, {
    void Function(int sent)? onProgress,
  }) async {
    final files = _filesOf(
      _WithToken(_client, _access, onPartSent: onProgress),
    );
    final stored = await _send(
      name,
      file.length,
      files,
      (start, end) => file.read(start, end - start),
    );
    onProgress?.call(file.length);
    return stored;
  }

  /// If the answer to this gets lost, the file can end up there twice, with the
  /// same in it. That does no harm.
  Future<StoredFile> _send(
    String name,
    int length,
    drive.FilesResource files,
    Future<Uint8List> Function(int start, int end) read,
  ) async {
    final id = _known[name]?.id;
    final options = length > _mostAtOnce
        ? drive.ResumableUploadOptions(chunkSize: _part)
        : drive.UploadOptions.defaultOptions;
    try {
      final file = await _try(() {
        // A new one each time, as it can only be read once.
        final content = drive.Media(_inParts(length, read), length);
        return id == null
            ? files.create(
                drive.File(name: name, parents: [_folder]),
                uploadMedia: content,
                uploadOptions: options,
                $fields: _fields,
              )
            : files.update(
                drive.File(),
                id,
                uploadMedia: content,
                uploadOptions: options,
                $fields: _fields,
              );
      });
      return _remember(file);
    } on StorageException catch (error) {
      if (id == null || error.problem != StorageProblem.missing) rethrow;
      // Someone has deleted it since it was listed.
      _known.remove(name);
      return _send(name, length, files, read);
    }
  }

  static Stream<List<int>> _inParts(
    int length,
    Future<Uint8List> Function(int start, int end) read,
  ) async* {
    const size = 64 << 10;
    for (var start = 0; start < length; start += size) {
      yield await read(start, min(start + size, length));
    }
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _try(() => _files.delete(_find(name).id));
    } on StorageException catch (error) {
      if (error.problem != StorageProblem.missing) rethrow;
    }
    _known.remove(name);
  }

  @override
  void close() {
    _isClosed = true;
    _client.close();
  }

  /// Does [work], and again a few times if it may work then.
  Future<T> _try<T>(Future<T> Function() work) async {
    var pauses = _pauses.iterator;
    var hasNewToken = false;
    while (true) {
      final ({StorageException error, bool mayPass}) failed;
      try {
        return await work();
      } on _Refused catch (error) {
        if (hasNewToken) {
          throw const StorageException(StorageProblem.signedOut);
        }
        hasNewToken = true;
        await _access.renew(error.token);
        continue;
      } on StorageException catch (error) {
        failed = (
          error: error,
          mayPass: error.problem == StorageProblem.offline,
        );
      } on drive.DetailedApiRequestError catch (error) {
        failed = _explain(error);
      } on drive.ApiRequestError {
        failed = _offline;
      } on http.ClientException {
        failed = _offline;
      } on FileSystemException {
        // That is about the file on this device.
        rethrow;
      } on IOException {
        failed = _offline;
      } on TimeoutException {
        failed = _offline;
      } on FormatException {
        // It isn't Google who has answered, or not all of it has arrived.
        failed = _offline;
      }
      if (_isClosed || !failed.mayPass || !pauses.moveNext()) {
        throw failed.error;
      }
      await _wait(pauses.current);
      if (_isClosed) throw failed.error;
    }
  }

  static const _offline = (
    error: StorageException(StorageProblem.offline),
    mayPass: true,
  );

  /// What Google means by an error. See "Resolve errors" in the documentation of
  /// the Drive API.
  static ({StorageException error, bool mayPass}) _explain(
    drive.DetailedApiRequestError error,
  ) {
    final status = error.status ?? 0;
    final reason = error.errors.firstOrNull?.reason;
    final (problem, :mayPass) = switch ((status, reason)) {
      (_, 'storageQuotaExceeded') => (StorageProblem.full, mayPass: false),
      (_, 'rateLimitExceeded' || 'userRateLimitExceeded') ||
      (429, _) ||
      (408, _) ||
      (>= 500, _) => (StorageProblem.offline, mayPass: true),
      // Such as when the box for it was not ticked.
      (_, 'insufficientPermissions') ||
      (401, _) => (StorageProblem.signedOut, mayPass: false),
      (404, _) => (StorageProblem.missing, mayPass: false),
      _ => (StorageProblem.refused, mayPass: false),
    };
    return (
      error: StorageException(problem, [status, ?reason].join(' ')),
      mayPass: mayPass,
    );
  }
}

/// Google has turned down a token.
final class _Refused implements Exception {
  const _Refused(this.token);

  final String token;
}

/// Puts a token on everything that is sent.
final class _WithToken extends http.BaseClient {
  _WithToken(this._inner, this._access, {this._onPartSent});

  final http.Client _inner;
  final GoogleAccess _access;

  /// Gets how much of a file has arrived, whenever another part of it has.
  final void Function(int sent)? _onPartSent;

  static final _partEnd = RegExp(r'^bytes \d+-(\d+)/');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final token = await _access.token();
    request.headers['authorization'] = 'Bearer $token';
    // Half of something that is compressed is of no use, and its length says
    // nothing about the file.
    if (request.headers.containsKey('range')) {
      request.headers['accept-encoding'] = 'identity';
    }
    final response = await _inner.send(request);
    if (response.statusCode == HttpStatus.unauthorized) {
      unawaited(response.stream.drain<void>().catchError((_) {}));
      throw _Refused(token);
    }
    final part = _partEnd.firstMatch(request.headers['content-range'] ?? '');
    if (part != null && response.statusCode < 400) {
      _onPartSent?.call(int.parse(part[1]!) + 1);
    }
    return response;
  }
}
