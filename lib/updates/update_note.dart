import 'dart:typed_data';

import '../sync/sealed_file.dart';
import '../sync/sync_files.dart';

/// What update.enc says about the newest version of the app that was sent to the
/// other devices.
///
/// Any version with the updater can be the one that reads this, however old it
/// is by then. So the first five fields never change and never go, and neither
/// does the version of the format. There can be more of them, like [android]. But
/// the Mac that sends an update has the version before it, so they always stay
/// optional.
final class UpdateNote {
  const UpdateNote({
    required this.version,
    required this.build,
    required this.size,
    required this.sha256,
    required this.news,
    this.android,
  });

  /// Throws a [SealedFileException] if [file] isn't that.
  factory UpdateNote.open(FileSealer sealer, Uint8List file) => readSealed(
    () => UpdateNote.fromJson(
      sealer.open(SyncFileName.update, SealedType.update, file),
    ),
  );

  /// Throws a [FormatException] or a [TypeError] if anything is missing or can't
  /// be true.
  factory UpdateNote.fromJson(Map<String, Object?> json) {
    final note = UpdateNote(
      version: json['version']! as String,
      build: json['build']! as int,
      size: json['size']! as int,
      sha256: json['sha256']! as String,
      news: json['news']! as String,
      android: json['android'] as int?,
    );
    // The hash gets into the name of a file, so it can't be just anything.
    if (note.build < 1 || note.size < 1 || !_hash.hasMatch(note.sha256)) {
      throw const FormatException('Not an update');
    }
    return note;
  }

  static final _hash = RegExp(r'^[0-9a-f]{64}$');

  Uint8List seal(FileSealer sealer) =>
      sealer.seal(SyncFileName.update, SealedType.update, toJson());

  Map<String, Object?> toJson() => {
    'version': version,
    'build': build,
    'size': size,
    'sha256': sha256,
    'news': news,
    'android': ?android,
  };

  /// What people see, such as 1.2.0.
  final String version;

  /// The build number, which decides what is newer.
  final int build;

  /// The size of the APK in bytes.
  final int size;

  /// The SHA-256 hash of the APK, in hex.
  final String sha256;

  /// What's new, as plain text.
  final String news;

  /// The oldest Android that it runs on, by its API level. Null if that isn't
  /// known, as version 1.1.0 didn't say.
  final int? android;

  @override
  bool operator ==(Object other) =>
      other is UpdateNote &&
      other.version == version &&
      other.build == build &&
      other.size == size &&
      other.sha256 == sha256 &&
      other.news == news &&
      other.android == android;

  @override
  int get hashCode => Object.hash(version, build, size, sha256, news, android);
}
