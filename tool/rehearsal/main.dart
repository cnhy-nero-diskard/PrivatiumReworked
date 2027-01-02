/// Starts the app with a folder on this device in place of Google Drive, and with
/// github.dart on this computer in place of GitHub. So an update can be rehearsed
/// from beginning to end, with made-up journals and without an account.
///
/// Build it in a clone of the repository, and never where real releases are made.
/// In that clone, `android/key.properties` has to be about another signing key,
/// the app for Android needs another `applicationId` in
/// `android/app/build.gradle.kts`, and the one for the Mac another id in
/// `macos/Runner/Configs/AppInfo.xcconfig`. Then nothing of it can take the place
/// of a real app, or open its journal.
///
///     flutter build apk --release --target-platform android-arm64 \
///       -t tool/rehearsal/main.dart
///     flutter build macos --release -t tool/rehearsal/main.dart
///
/// Install the APK in an emulator, as this refuses to start on a phone. Set up a
/// journal, and turn on sync in the settings, which won't ask for an account.
/// Then the folder is here in the emulator, and there on the Mac, with the id
/// that the app has in that clone:
///
///     /sdcard/Android/data/ID/files/drive
///     ~/Library/Containers/ID/Data/Library/Application Support/ID/drive
///
/// Every device has one of its own. Lock the app on both, so that neither of them
/// syncs, and copy the whole folder from the one that has synced last to the
/// other, with `adb pull` or `adb push`. An empty file named `offline` in the
/// folder is as good as no connection.
///
/// For a release on GitHub, start github.dart with a folder of its own, and put an
/// APK and its note there. The app in the emulator looks for it after an unlock.
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:privatium/main.dart' as app;
import 'package:privatium/private_binding.dart';
import 'package:privatium/sync/this_device.dart';
import 'package:privatium/updates/github_releases.dart';

import 'folder_storage.dart';
import 'github.dart' show standInPort;

Future<void> main() async {
  PrivateBinding();
  final Directory? place;
  final bool isMadeUp;
  if (Platform.isAndroid) {
    // Where adb gets to as well.
    place = await getExternalStorageDirectory();
    isMadeUp = (await thisDevice()).name.startsWith('sdk_');
  } else {
    place = await getApplicationSupportDirectory();
    isMadeUp = !place.path.endsWith('/io.github.cnhynerodiskard.privatium');
  }
  if (place == null || !isMadeUp) {
    return runApp(
      const Center(
        child: Text(
          'This is only for rehearsals. See tool/rehearsal/main.dart.',
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
  await app.start(
    FolderAccount(Directory('${place.path}/drive')),
    releases: () => GithubReleases(_ToStandIn()),
  );
}

/// Takes every request to github.dart, which gets to know where it was meant to
/// go.
final class _ToStandIn extends http.BaseClient {
  final _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner.send(
    http.Request(
        request.method,
        Uri(
          scheme: 'http',
          host: '10.0.2.2',
          port: standInPort,
          pathSegments: [request.url.host, ...request.url.pathSegments],
        ),
      )
      ..followRedirects = request.followRedirects
      ..headers.addAll(request.headers),
  );

  @override
  void close() => _inner.close();
}
