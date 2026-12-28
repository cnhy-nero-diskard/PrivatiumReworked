import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'drive_storage.dart';
import 'google_client.dart';
import 'storage.dart';
import 'sync_account.dart';

/// The native halves are GoogleAccount.kt and GoogleAccount.swift.
const _channel = MethodChannel('privatium/google_account');

/// A Google account on Android, where Google Play services signs in.
///
/// It asks which account to use, and remembers that the app may use its folder in
/// there. The app only ever gets a token that works for an hour, and keeps
/// nothing.
final class AndroidGoogleAccount implements SyncAccount {
  const AndroidGoogleAccount();

  @override
  bool get isAvailable => true;

  @override
  Future<String?> signIn() async =>
      await _token(mayAsk: true) == null ? null : '';

  @override
  void cancel() => unawaited(_channel.invokeMethod('cancel'));

  @override
  SyncStorage open(String signIn) => DriveStorage(_AndroidAccess());

  /// Null if someone was asked and decided not to.
  static Future<String?> _token({required bool mayAsk}) async {
    try {
      return await _channel.invokeMethod<String>('token', mayAsk);
    } on PlatformException catch (error) {
      throw StorageException(switch (error.code) {
        'offline' => StorageProblem.offline,
        'signed_out' => StorageProblem.signedOut,
        _ => StorageProblem.refused,
      }, error.message);
    }
  }
}

final class _AndroidAccess implements GoogleAccess {
  /// Asking each time would take longer than what it is for.
  String? _token;

  @override
  Future<String> token() async => _token ??=
      await AndroidGoogleAccount._token(mayAsk: false) ??
      (throw const StorageException(StorageProblem.signedOut));

  @override
  Future<void> renew(String refused) async {
    _token = null;
    // Google Play services would only hand out the same one again.
    await _channel.invokeMethod<void>('forget', refused);
  }
}

/// A Google account on a computer, where the browser signs in.
///
/// This is Google's way for desktop apps. The browser comes back with a code, to
/// an address on this computer that only exists while someone is signing in. The
/// code is of no use to anyone else who sees it, as only this app knows what it
/// was made for.
final class DesktopGoogleAccount implements SyncAccount {
  DesktopGoogleAccount({
    required this._clientId,
    required this._clientSecret,
    this._browse = _openBrowser,
    this._newClient = GoogleClient.new,
  });

  /// With what this copy of the app was built with. See the README.
  DesktopGoogleAccount.ofThisBuild()
    : this(
        clientId: const String.fromEnvironment('GOOGLE_DESKTOP_CLIENT_ID'),
        clientSecret: const String.fromEnvironment(
          'GOOGLE_DESKTOP_CLIENT_SECRET',
        ),
      );

  final String _clientId;

  /// Google wants to see it, but doesn't count on it to stay a secret in an app
  /// that people have on their computer.
  final String _clientSecret;

  final Future<void> Function(Uri address) _browse;
  final GoogleClient Function() _newClient;

  static Future<void> _openBrowser(Uri address) async {
    try {
      await _channel.invokeMethod<void>('browse', '$address');
    } on PlatformException {
      throw const StorageException(StorageProblem.refused, 'no browser');
    }
  }

  /// Where the browser is waited for.
  HttpServer? _server;

  @override
  bool get isAvailable => _clientId.isNotEmpty && _clientSecret.isNotEmpty;

  @override
  Future<String?> signIn() async {
    cancel();
    final server = _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final client = _newClient();
    try {
      final returnTo = 'http://127.0.0.1:${server.port}';
      final verifier = _random();
      final state = _random();
      await _browse(
        Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
          'client_id': _clientId,
          'redirect_uri': returnTo,
          'response_type': 'code',
          'scope': DriveStorage.scope,
          'code_challenge': _withoutPadding(
            sha256.convert(ascii.encode(verifier)).bytes,
          ),
          'code_challenge_method': 'S256',
          'state': state,
        }),
      );
      final answer = await _waitForBrowser(server, state);
      if (answer == null || answer['error'] == 'access_denied') return null;
      final code = answer['code'];
      if (code == null) {
        throw StorageException(StorageProblem.refused, answer['error']);
      }
      final tokens = await _ask(client, {
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': returnTo,
      });
      final scopes = '${tokens['scope']}'.split(' ');
      final token = tokens['refresh_token'];
      // They can sign in and still say no to this.
      if (!scopes.contains(DriveStorage.scope) || token is! String) {
        throw const StorageException(StorageProblem.signedOut);
      }
      return token;
    } finally {
      client.close();
      await server.close(force: true);
      if (_server == server) _server = null;
    }
  }

  @override
  void cancel() {
    unawaited(_server?.close(force: true));
    _server = null;
  }

  @override
  SyncStorage open(String signIn) {
    final client = _newClient();
    return DriveStorage(_DesktopAccess(this, client, signIn), client: client);
  }

  /// What the browser says when it comes back. Null if [cancel] was quicker.
  static Future<Map<String, String>?> _waitForBrowser(
    HttpServer server,
    String state,
  ) async {
    await for (final request in server) {
      // Anything on this computer could ask for something here.
      final answer = _answerIn(request.uri);
      final isIt =
          request.method == 'GET' &&
          request.uri.path == '/' &&
          answer['state'] == state;
      final response = request.response;
      if (isIt) {
        response.headers
          ..contentType = ContentType.html
          ..set('cache-control', 'no-store')
          ..set(
            'content-security-policy',
            "default-src 'none'; style-src 'unsafe-inline'",
          );
        response.write(_page);
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      try {
        await response.close();
      } on IOException {
        // The browser didn't wait for it.
      }
      if (isIt) return answer;
    }
    return null;
  }

  static Map<String, String> _answerIn(Uri uri) {
    try {
      return uri.queryParameters;
    } catch (_) {
      return const {}; // It isn't from Google if it can't be read.
    }
  }

  static const _page =
      '<!doctype html><html lang="en"><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width">'
      '<meta name="color-scheme" content="light dark"><title>Privatium</title>'
      '<style>body{font:1.1em system-ui;max-width:26em;margin:20vh auto;'
      'padding:0 1em}</style><h1>Go back to Privatium</h1>'
      '<p>You can close this page.</p>';

  /// Asks Google for tokens.
  Future<Map<String, Object?>> _ask(
    http.Client client,
    Map<String, String> request,
  ) async {
    final http.Response response;
    final Object? json;
    try {
      response = await client.post(
        Uri.https('oauth2.googleapis.com', '/token'),
        body: {
          'client_id': _clientId,
          'client_secret': _clientSecret,
          ...request,
        },
      );
      if (response.statusCode >= 500) throw const HttpException('Not now');
      json = jsonDecode(response.body);
    } on Exception catch (error) {
      if (error is StorageException) rethrow;
      throw const StorageException(StorageProblem.offline);
    }
    if (json is! Map<String, Object?>) {
      throw const StorageException(StorageProblem.offline);
    }
    if (response.statusCode == 200) return json;
    final reason = '${json['error']}';
    throw StorageException(
      // They have taken the permission back, or it has lapsed.
      reason == 'invalid_grant'
          ? StorageProblem.signedOut
          : StorageProblem.refused,
      reason,
    );
  }

  static String _random() {
    final random = Random.secure();
    return _withoutPadding([for (var i = 0; i < 32; i++) random.nextInt(256)]);
  }

  static String _withoutPadding(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');
}

final class _DesktopAccess implements GoogleAccess {
  _DesktopAccess(this._account, this._client, this._refreshToken);

  final DesktopGoogleAccount _account;
  final http.Client _client;
  final String _refreshToken;
  String? _token;

  @override
  Future<String> token() async => _token ??=
      (await _account._ask(_client, {
            'grant_type': 'refresh_token',
            'refresh_token': _refreshToken,
          }))['access_token']!
          as String;

  @override
  Future<void> renew(String refused) async => _token = null;
}
