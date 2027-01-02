/// Is GitHub for a rehearsal, on this computer. See main.dart next to it.
///
///     dart tool/rehearsal/github.dart FOLDER
///
/// The newest release is the `update.json` in that folder, with the APK that it
/// is about. An empty file named `offline` in there is as good as no connection,
/// and one named `cut` loses it once, halfway through the next APK. What the app
/// asks for is written down in `requests.txt`, with all that it says.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;

/// Where a rehearsal gets to this. An emulator calls its computer 10.0.2.2.
const standInPort = 8090;

const _releases = '/cnhy-nero-diskard/PrivatiumReworked/releases';
const _files = 'release-assets.githubusercontent.com';

/// So that there is time to do something in the middle of a download.
const _part = 256 << 10;
const _pause = Duration(milliseconds: 50);

Future<void> main(List<String> arguments) async {
  final folder = Directory(arguments.single);
  final server = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    standInPort,
  );
  await for (final request in server) {
    // The app may be gone before it has all of an answer.
    _answer(
      request,
      folder,
    ).catchError((Object error) => stdout.writeln(error));
  }
}

/// The app was sent here with the address that it wanted after the slash, such as
/// `/github.com/...`.
Future<void> _answer(HttpRequest request, Directory folder) async {
  final [host, ...rest] = request.uri.pathSegments;
  final path = '/${rest.join('/')}';
  File at(String name) => File('${folder.path}/$name');
  final response = request.response;
  final headers = <String>[];
  request.headers.forEach((name, values) => headers.add('$name: $values'));
  void note(Object came) => at('requests.txt').writeAsStringSync(
    '${DateTime.now().toIso8601String()} ${request.method} https://$host$path '
    '$headers -> $came\n',
    mode: FileMode.append,
  );

  if (at('offline').existsSync()) {
    note('no connection');
    return (await response.detachSocket(writeHeaders: false)).destroy();
  }
  Future<void> end(int status, {String? sendTo}) {
    note(sendTo == null ? status : '$status $sendTo');
    response.statusCode = status;
    if (sendTo != null) response.headers.set('location', sendTo);
    return response.close();
  }

  if (host == 'github.com') {
    if (path == '$_releases/latest/download/update.json') {
      if (!at('update.json').existsSync()) return end(HttpStatus.notFound);
      final json = jsonDecode(at('update.json').readAsStringSync()) as Map;
      return end(
        HttpStatus.found,
        sendTo:
            'https://github.com$_releases/download/v${json['version']}/'
            'update.json',
      );
    }
    final isThere =
        path.startsWith('$_releases/download/') && at(rest.last).existsSync();
    if (!isThere) return end(HttpStatus.notFound);
    return end(HttpStatus.found, sendTo: 'https://$_files/${rest.last}');
  }
  if (host != _files || !at(rest.last).existsSync()) {
    return end(HttpStatus.notFound);
  }

  final bytes = at(rest.last).readAsBytesSync();
  final range = request.headers.value('range');
  final from = int.parse(RegExp(r'\d+').stringMatch(range ?? '') ?? '0');
  var to = bytes.length;
  if (rest.last.endsWith('.apk') && at('cut').existsSync()) {
    at('cut').deleteSync();
    to = from + (to - from) ~/ 2;
  }
  note('${range == null ? 200 : 206}, bytes $from to $to of ${bytes.length}');
  if (range != null) {
    response
      ..statusCode = HttpStatus.partialContent
      ..headers.set(
        'content-range',
        'bytes $from-${bytes.length - 1}/${bytes.length}',
      );
  }
  response.contentLength = bytes.length - from;
  final socket = await response.detachSocket();
  for (var at = from; at < to; at += _part) {
    socket.add(bytes.sublist(at, min(at + _part, to)));
    await socket.flush();
    await Future<void>.delayed(_pause);
  }
  // Without the rest, that is a lost connection.
  socket.destroy();
}
