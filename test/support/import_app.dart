import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'import_files.dart';

/// Stands in for the native side of ImportFile. Whoever chooses a file gets
/// [chosen], or cancels if that is null.
final class FakeFilePicker {
  FakeFilePicker(WidgetTester tester) {
    const channel = MethodChannel('privatium/import_file');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, _answer);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  FakeFile? chosen;

  /// Choosing fails with this code, if it is set.
  String? problem;

  /// Set to let someone take their time with choosing.
  Completer<void>? choosing;

  /// Set to let the next parts of a file take their time.
  Completer<void>? reading;
  FakeFile? _open;

  /// Whether a file was chosen that hasn't been closed again.
  bool get isOpen => _open != null;

  Future<Object?> _answer(MethodCall call) async {
    switch (call.method) {
      case 'choose':
        if (problem case final problem?) throw PlatformException(code: problem);
        await choosing?.future;
        return (_open = chosen)?.length;
      case 'cancel':
        if (choosing case Completer(isCompleted: false)) {
          chosen = null;
          choosing!.complete();
        }
      case 'read':
        final {'start': int start, 'count': int count} = call.arguments as Map;
        final file = _open;
        if (file == null) throw PlatformException(code: 'unreadable');
        await reading?.future;
        // The real ones never give a part of another one's memory.
        return Uint8List.fromList(await file.read(start, count));
      case 'close':
        _open = null;
    }
    return null;
  }
}

/// What was asked of the screen of the phone, in order.
List<bool> watchScreen(WidgetTester tester) {
  const channel = MethodChannel('privatium/screen');
  final asked = <bool>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    asked.add(call.arguments as bool);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return asked;
}

/// Lets the app reach [to] on this device whenever it connects to [from]. In a
/// widget test it could otherwise reach nobody.
void redirect(Uri from, {required Uri to}) {
  final before = HttpOverrides.current;
  HttpOverrides.global = _Redirecting(from, to);
  addTearDown(() => HttpOverrides.global = before);
}

final class _Redirecting extends HttpOverrides {
  _Redirecting(this._from, this._to);

  final Uri _from;
  final Uri _to;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _RedirectingClient(super.createHttpClient(context), _from, _to);
}

final class _RedirectingClient implements HttpClient {
  _RedirectingClient(this._client, this._from, this._to);

  final HttpClient _client;
  final Uri _from;
  final Uri _to;

  @override
  Duration? get connectionTimeout => _client.connectionTimeout;

  @override
  set connectionTimeout(Duration? timeout) =>
      _client.connectionTimeout = timeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    expect(url.origin, _from.origin, reason: 'It connects to another host.');
    return _client.getUrl(
      url.replace(scheme: _to.scheme, host: _to.host, port: _to.port),
    );
  }

  @override
  void close({bool force = false}) => _client.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
