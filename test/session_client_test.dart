import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oline_shop/core/network/session_client.dart';

void main() {
  const storage = FlutterSecureStorage();
  const token = 'test-session';
  const cookie = 'online_shop_session=$token';
  final api = Uri.parse('https://shop.example/api');
  final me = Uri.parse('$api/auth/me');
  final key = 'online_shop_session:$api';

  SessionClient clientFor(MockClientHandler handler, {Uri? baseUrl}) {
    final client = SessionClient(
      MockClient(handler),
      baseUrl ?? api,
      storage: storage,
    );
    addTearDown(client.close);
    return client;
  }

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'registration stores the session for the next profile request',
    () async {
      final client = clientFor((request) async {
        if (request.url == me) {
          expect(request.headers['cookie'], cookie);
          return http.Response('{}', 200);
        }
        expect(request.followRedirects, isFalse);
        return http.Response(
          '{}',
          201,
          headers: {'set-cookie': '$cookie; HttpOnly; Path=/'},
        );
      });
      await client.post(Uri.parse('$api/auth/register'));
      await client.get(me);
      expect(await storage.readAll(), {key: token});
    },
  );

  test('saves only the session value and restores it for its API', () async {
    final client = clientFor(
      (request) async => http.Response(
        '',
        204,
        headers: {'set-cookie': '$cookie; HttpOnly; Path=/; SameSite=Strict'},
      ),
    );
    await client.post(Uri.parse('$api/auth/login'));
    expect(await storage.readAll(), {key: token});

    final restored = clientFor((request) async {
      final target = request.url == me;
      expect(request.headers['cookie'], target ? cookie : null);
      expect(request.followRedirects, !target);
      return http.Response('', 200);
    });
    await restored.get(me);
    await restored.get(Uri.parse('http://shop.example/api/auth/me'));
    await restored.get(Uri.parse('https://shop.example:8443/api/auth/me'));
    await restored.get(Uri.parse('https://shop.example/api-other/auth/me'));

    final otherApi = Uri.parse('https://shop.example/other');
    final other = clientFor((request) async {
      expect(request.headers['cookie'], isNull);
      return http.Response('', 401);
    }, baseUrl: otherApi);
    await other.get(Uri.parse('$otherApi/auth/me'));
    expect(await storage.readAll(), {key: token});
  });

  test(
    'keeps the token after a network error and clears it on me 401',
    () async {
      FlutterSecureStorage.setMockInitialValues({key: token});
      var offline = true;
      final client = clientFor((request) async {
        expect(request.headers['cookie'], cookie);
        if (offline) throw http.ClientException('Offline');
        return http.Response('', 401);
      });
      await expectLater(client.get(me), throwsA(isA<http.ClientException>()));
      expect(await storage.read(key: key), token);
      offline = false;
      expect((await client.get(me)).statusCode, 401);
      expect(await storage.read(key: key), isNull);
    },
  );

  for (final endpoint in ['logout', 'password']) {
    test('clears the token only after a successful $endpoint', () async {
      FlutterSecureStorage.setMockInitialValues({key: token});
      var status = 503;
      final client = clientFor((request) async {
        expect(request.headers['cookie'], status == 200 ? null : cookie);
        return http.Response('', status);
      });
      final uri = Uri.parse('$api/auth/$endpoint');
      await client.post(uri);
      expect(await storage.read(key: key), token);
      status = 204;
      await client.post(uri);
      expect(await storage.read(key: key), isNull);
      status = 200;
      await client.get(me);
    });
  }
}
