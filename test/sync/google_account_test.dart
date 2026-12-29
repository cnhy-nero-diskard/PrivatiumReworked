// These wait for a browser, which should never take long.
@Timeout(Duration(seconds: 10))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:privatium/sync/drive_storage.dart';
import 'package:privatium/sync/google_account.dart';
import 'package:privatium/sync/google_client.dart';
import 'package:privatium/sync/storage.dart';

import '../support/fake_drive.dart';
import '../support/memory_storage.dart';

Matcher _problem(StorageProblem problem, [Object? reason = anything]) =>
    throwsA(
      isA<StorageException>()
          .having((error) => error.problem, 'problem', problem)
          .having((error) => error.reason, 'reason', reason),
    );

/// Stands in for Google's sign-in and Drive behind it.
final class _FakeGoogle {
  final folder = MemoryFolder();

  /// What the browser was asked to open.
  final opened = <Uri>[];

  /// What was sent to get tokens.
  final asked = <Map<String, String>>[];

  /// What Google says to that, instead of giving tokens.
  http.Response? answer;
  String scope = DriveStorage.scope;
  int _tokens = 0;

  /// The tokens for Drive that work.
  final valid = <String>{};

  late final _drive = FakeDrive(folder)..tokens = valid;

  GoogleClient client() => GoogleClient(
    MockClient.streaming((request, body) async {
      if (request.url.host == 'www.googleapis.com') {
        final copy = http.Request(request.method, request.url)
          ..headers.addAll(request.headers)
          ..bodyBytes = await body.toBytes();
        return _drive.send(copy);
      }
      expect('${request.url}', 'https://oauth2.googleapis.com/token');
      final text = utf8.decode(await body.toBytes());
      final form = Uri.splitQueryString(text);
      asked.add(form);
      final response = answer ?? _tokensFor(form);
      return http.StreamedResponse(
        Stream.value(response.bodyBytes),
        response.statusCode,
      );
    }),
  );

  http.Response _tokensFor(Map<String, String> form) {
    final token = 'access ${++_tokens}';
    valid.add(token);
    return http.Response(
      jsonEncode({
        'access_token': token,
        'expires_in': 3599,
        'scope': scope,
        'token_type': 'Bearer',
        if (form['grant_type'] == 'authorization_code')
          'refresh_token': 'refresh',
      }),
      200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // It has every request fail, also those that stay on this computer.
  HttpOverrides.global = null;

  group('on a computer', () {
    late _FakeGoogle google;

    /// What someone does in the browser.
    late Future<void> Function(Uri address) browse;

    setUp(() => google = _FakeGoogle());

    DesktopGoogleAccount account() => DesktopGoogleAccount(
      clientId: 'the client',
      clientSecret: 'the secret',
      browse: (address) async {
        google.opened.add(address);
        unawaited(browse(address));
      },
      newClient: google.client,
    );

    /// Comes back from Google, as the browser does.
    Future<http.Response> comeBack(
      Uri from,
      Map<String, String> answer, {
      String path = '/',
      String? state,
    }) => http.get(
      Uri.parse(from.queryParameters['redirect_uri']!).replace(
        path: path,
        queryParameters: {
          'state': state ?? from.queryParameters['state']!,
          ...answer,
        },
      ),
    );

    test('someone signs in with the browser', () async {
      late http.Response page;
      browse = (address) async {
        page = await comeBack(address, {'code': 'the code', 'scope': 'x'});
      };
      expect(await account().signIn(), 'refresh');

      final question = google.opened.single;
      expect(question.origin, 'https://accounts.google.com');
      expect(question.path, '/o/oauth2/v2/auth');
      final MapEntry(:value) = question.queryParameters.entries.firstWhere(
        (part) => part.key == 'redirect_uri',
      );
      expect(value, matches(r'^http://127\.0\.0\.1:\d+$'));
      expect(
        question.queryParameters,
        containsPair('scope', endsWith('/auth/drive.appdata')),
      );
      expect(question.queryParameters, containsPair('client_id', 'the client'));
      expect(question.queryParameters, containsPair('response_type', 'code'));
      expect(
        question.queryParameters,
        containsPair('code_challenge_method', 'S256'),
      );
      expect('$question', isNot(contains('secret')));

      final sent = google.asked.single;
      expect(sent, containsPair('code', 'the code'));
      expect(sent, containsPair('client_secret', 'the secret'));
      expect(sent, containsPair('redirect_uri', value));
      // By RFC 7636: the hash of this is what the browser was sent off with.
      final verifier = sent['code_verifier']!;
      expect(verifier, matches(r'^[A-Za-z0-9_-]{43}$'));
      expect(
        question.queryParameters['code_challenge'],
        base64Url
            .encode(sha256.convert(ascii.encode(verifier)).bytes)
            .replaceAll('=', ''),
      );

      await pumpEventQueue();
      expect(page.statusCode, 200);
      expect(page.body, contains('Go back to Privatium'));
      expect(page.body, isNot(contains('the code')));
      // Nobody is there any more.
      await expectLater(
        http.get(Uri.parse(value)),
        throwsA(isA<SocketException>()),
      );
    });

    test('nothing is the same the next time', () async {
      browse = (address) => comeBack(address, {'code': 'the code'});
      await account().signIn();
      await account().signIn();
      final [first, second] = google.opened;
      for (final part in ['state', 'code_challenge']) {
        expect(
          first.queryParameters[part],
          isNot(second.queryParameters[part]),
        );
      }
    });

    test('someone can say no', () async {
      browse = (address) => comeBack(address, {'error': 'access_denied'});
      expect(await account().signIn(), isNull);
      expect(google.asked, isEmpty);
    });

    test('someone can give up', () async {
      final waiting = Completer<Uri>();
      browse = (address) async => waiting.complete(address);
      final signing = account();
      final result = signing.signIn();
      final address = await waiting.future;
      signing.cancel();
      expect(await result, isNull);
      await expectLater(
        comeBack(address, {'code': 'the code'}),
        throwsA(isA<SocketException>()),
      );
      signing.cancel();
    });

    test('starting again takes the first question back', () async {
      final questions = <Uri>[];
      browse = (address) async => questions.add(address);
      final signing = account();
      final first = signing.signIn();
      await pumpEventQueue();
      final second = signing.signIn();
      expect(await first, isNull);
      while (questions.length < 2) {
        await pumpEventQueue();
      }
      await comeBack(questions.last, {'code': 'the code'});
      expect(await second, 'refresh');
    });

    test('what anyone else asks there is no answer', () async {
      browse = (address) async {
        for (final (path, state) in [
          ('/favicon.ico', null),
          ('/', 'a guess'),
          ('/', ''),
          ('/other', null),
        ]) {
          final response = await comeBack(
            address,
            {'code': 'not the code'},
            path: path,
            state: state,
          );
          expect(response.statusCode, 404);
          expect(response.body, isEmpty);
        }
        // One that can't even be read.
        final port = Uri.parse(address.queryParameters['redirect_uri']!).port;
        final socket = await Socket.connect('127.0.0.1', port);
        socket.write('GET /?code=%FF HTTP/1.1\r\nHost: localhost\r\n\r\n');
        expect(ascii.decode(await socket.first), startsWith('HTTP/1.1 404'));
        socket.destroy();
        await comeBack(address, {'code': 'the code'});
      };
      expect(await account().signIn(), 'refresh');
      expect(google.asked.single['code'], 'the code');
    });

    test('Google can say no', () async {
      browse = (address) => comeBack(address, {'error': 'org_internal'});
      await expectLater(
        account().signIn(),
        _problem(StorageProblem.refused, 'org_internal'),
      );
      browse = (address) => comeBack(address, {'code': 'the code'});
      google.answer = http.Response('{"error": "invalid_client"}', 401);
      await expectLater(
        account().signIn(),
        _problem(StorageProblem.refused, 'invalid_client'),
      );
      google.answer = http.Response('Not now', 503);
      await expectLater(account().signIn(), _problem(StorageProblem.offline));
      google.answer = http.Response('<html>', 200);
      await expectLater(account().signIn(), _problem(StorageProblem.offline));
      google.answer = null;
      // They have signed in, but not allowed this.
      google.scope = 'openid';
      await expectLater(account().signIn(), _problem(StorageProblem.signedOut));
    });

    test('it is only there if the app was built with a client', () {
      expect(account().isAvailable, isTrue);
      expect(DesktopGoogleAccount.ofThisBuild().isAvailable, isFalse);
      for (final (id, secret) in [('', ''), ('id', ''), ('', 'secret')]) {
        expect(
          DesktopGoogleAccount(clientId: id, clientSecret: secret).isAvailable,
          isFalse,
        );
      }
    });

    test('the folder opens without asking anyone again', () async {
      browse = (_) => fail('Nobody should have to sign in.');
      final storage = account().open('refresh');
      await storage.write('a', utf8.encode('hello'));
      expect(utf8.decode(await storage.read('a')), 'hello');
      expect(google.asked, [
        {
          'client_id': 'the client',
          'client_secret': 'the secret',
          'grant_type': 'refresh_token',
          'refresh_token': 'refresh',
        },
      ]);
      // An hour later.
      google.valid.clear();
      expect(await storage.list(), hasLength(1));
      expect(google.asked, hasLength(2));
    });

    test('the folder stays closed once Google has been told so', () async {
      google.answer = http.Response('{"error": "invalid_grant"}', 400);
      await expectLater(
        account().open('refresh').list(),
        _problem(StorageProblem.signedOut, 'invalid_grant'),
      );
    });
  });

  group('on Android', () {
    const channel = MethodChannel('privatium/google_account');
    const account = AndroidGoogleAccount();
    late List<String> calls;
    late Object? Function(MethodCall call) answer;

    setUp(() {
      calls = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add('${call.method} ${call.arguments}');
        return answer(call);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    test('someone is asked, and nothing is kept', () async {
      answer = (_) => 'a token';
      expect(account.isAvailable, isTrue);
      expect(await account.signIn(), '');
      answer = (_) => null;
      expect(await account.signIn(), isNull);
      expect(calls, ['token true', 'token true']);
      account.cancel();
      expect(calls.last, 'cancel null');
    });

    test('a problem has the reason with it', () async {
      for (final (code, problem) in [
        ('offline', StorageProblem.offline),
        ('signed_out', StorageProblem.signedOut),
        ('refused', StorageProblem.refused),
        ('error', StorageProblem.refused),
      ]) {
        answer = (_) => throw PlatformException(code: code, message: 'Why');
        await expectLater(account.signIn(), _problem(problem, 'Why'));
      }
    });
  });
}
