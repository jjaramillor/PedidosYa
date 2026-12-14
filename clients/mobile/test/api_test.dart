import 'dart:convert';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:delivery_mobile/api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, String> storage;
  setUp(() {
    storage = {'delivery.refresh': 'saved-refresh'};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final key = args['key'] as String;
      switch (call.method) {
        case 'read':
          return storage[key];
        case 'write':
          storage[key] = args['value'] as String;
          return null;
        case 'delete':
          storage.remove(key);
          return null;
      }
      throw StateError('Unexpected storage operation: ${call.method}');
    });
  });

  test('offer clock follows server time instead of a drifting device clock',
      () async {
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async => http.Response('{}', 200,
            headers: {'date': 'Mon, 01 Jan 2001 12:00:00 GMT'})));
    addTearDown(api.dispose);
    await api.call('/clock-fixture');
    expect(api.serverNow.year, 2001);
    expect(api.serverNow.isBefore(DateTime.utc(2001, 1, 1, 12, 0, 3)), isTrue);
    expect(api.serverNow.isAfter(DateTime.utc(2001, 1, 1, 12)), isTrue);
  });
  for (final entry in {'90': 90, 'invalid': 60}.entries) {
    test('OTP throttling exposes retry-after ${entry.key} without replay',
        () async {
      var requests = 0;
      final api = DeliveryApi(
          baseUrl: 'https://example.test',
          client: MockClient((r) async {
            requests++;
            return http.Response(
                '{"title":"Espera","code":"otp_cooldown"}', 429,
                headers: {'retry-after': entry.key});
          }));
      addTearDown(api.dispose);
      await expectLater(
          api.call('/identity/login',
              method: 'POST', body: {'email': 'qa@example.test'}, retry: false),
          throwsA(isA<DeliveryApiException>()
              .having((e) => e.retryAfterSeconds, 'retry wait', entry.value)
              .having((e) => e.code, 'code', 'otp_cooldown')));
      expect(requests, 1);
    });
  }
  test(
      'pending checkout survives client recreation only for the authenticated owner and never stores a card token',
      () async {
    final client = MockClient((r) async => http.Response(
        '{"accessToken":"token","refreshToken":"refresh","user":{"id":"alice"}}',
        200));
    final api = DeliveryApi(baseUrl: 'https://example.test', client: client);
    addTearDown(api.dispose);
    await api.verify('c', '123456');
    await api.saveCheckout({
      'operationId': 'o',
      'quoteId': 'q',
      'method': 'plin',
      'cardToken': 'secret'
    });
    expect(await api.pendingCheckout(),
        {'operationId': 'o', 'quoteId': 'q', 'method': 'plin'});
    expect(storage['delivery.checkout.alice'], isNot(contains('secret')));
    await api.forgetSession();
    expect(await api.pendingCheckout(), isNull);
    final restored = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async => http.Response(
            '{"accessToken":"token","refreshToken":"refresh","user":{"id":"alice"}}',
            200)));
    addTearDown(restored.dispose);
    await restored.verify('c', '123456');
    expect((await restored.pendingCheckout())?['operationId'], 'o');
    await restored.clearCheckout();
    expect(await restored.pendingCheckout(), isNull);
  });

  test('logout invalidates a delayed refresh and prevents silent restoration',
      () async {
    final started = Completer<void>();
    final response = Completer<http.Response>();
    var requests = 0;
    String? notice;
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          requests++;
          started.complete();
          return response.future;
        }));
    addTearDown(api.dispose);
    api.onSessionEnded = (message) => notice = message;
    final restoring =
        expectLater(api.restore(), throwsA(isA<DeliveryApiException>()));
    await started.future;
    await api.forgetSession(message: 'Cierre confirmado');
    response.complete(
        http.Response('{"accessToken":"old","refreshToken":"old"}', 200));
    await restoring;
    expect(storage, isEmpty);
    expect(notice, 'Cierre confirmado');
    await expectLater(api.restore(), throwsA(isA<DeliveryApiException>()));
    expect(requests, 1);
  });

  test('an old refresh cannot erase credentials from a new OTP login',
      () async {
    final started = Completer<void>();
    final response = Completer<http.Response>();
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/refresh')) {
            started.complete();
            return response.future;
          }
          if (r.url.path.endsWith('/verify')) {
            return http.Response(
                '{"accessToken":"new","refreshToken":"new"}', 200);
          }
          expect(r.headers['Authorization'], 'Bearer new');
          return http.Response('{}', 200);
        }));
    addTearDown(api.dispose);
    final restoring =
        expectLater(api.restore(), throwsA(isA<DeliveryApiException>()));
    await started.future;
    await api.forgetSession();
    await api.verify('challenge', '123456');
    response.complete(http.Response('{}', 401));
    await restoring;
    expect(storage['delivery.refresh'], 'new');
    await api.call('/identity/me');
  });

  test(
      'a malformed Date does not erase the last server clock or fail the response',
      () async {
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async => http.Response('{}', 200, headers: {
              'date': r.url.path.endsWith('/valid')
                  ? 'Mon, 01 Jan 2001 12:00:00 GMT'
                  : 'invalid-date'
            })));
    addTearDown(api.dispose);
    await api.call('/clock/valid');
    await api.call('/clock/malformed');
    expect(api.serverNow.year, 2001);
  });

  test('refresh survives a network failure and succeeds on manual retry',
      () async {
    var online = false;
    var requests = 0;
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          requests++;
          if (!online) throw http.ClientException('Offline');
          expect(jsonDecode(r.body)['refreshToken'], 'saved-refresh');
          return http.Response(
              jsonEncode({'accessToken': 'access', 'refreshToken': 'rotated'}),
              200);
        }));
    addTearDown(api.dispose);
    await expectLater(api.restore(), throwsA(isA<http.ClientException>()));
    expect(storage['delivery.refresh'], 'saved-refresh');
    expect(requests, 1);
    online = true;
    await api.restore();
    expect(storage['delivery.refresh'], 'rotated');
    expect(requests, 2);
  });

  for (final status in [429, 500, 503]) {
    test('refresh preserves credentials after HTTP $status', () async {
      final api = DeliveryApi(
          baseUrl: 'https://example.test',
          client: MockClient((r) async => http.Response('{}', status)));
      addTearDown(api.dispose);
      await expectLater(api.restore(), throwsA(isA<DeliveryApiException>()));
      expect(storage['delivery.refresh'], 'saved-refresh');
    });
  }

  test(
      'a response lost after rotation keeps the old token until rejection and recovers by OTP',
      () async {
    var rotations = 0;
    var requests = 0;
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          requests++;
          if (r.url.path.endsWith('/sessions/refresh')) {
            expect(jsonDecode(r.body)['refreshToken'], 'saved-refresh');
            if (rotations++ == 0) {
              throw http.ClientException('Response lost after server commit');
            }
            return http.Response('{}', 401);
          }
          if (r.url.path.endsWith('/otp/verify')) {
            return http.Response(
                jsonEncode({
                  'accessToken': 'new-access',
                  'refreshToken': 'new-family'
                }),
                200);
          }
          expect(r.headers['Authorization'], 'Bearer new-access');
          return http.Response('{}', 200);
        }));
    addTearDown(api.dispose);
    await expectLater(api.restore(), throwsA(isA<http.ClientException>()));
    expect(requests, 1);
    expect(storage['delivery.refresh'], 'saved-refresh');
    await expectLater(
        api.restore(),
        throwsA(isA<DeliveryApiException>()
            .having((e) => e.statusCode, 'status', 401)));
    expect(requests, 2);
    expect(storage.containsKey('delivery.refresh'), isFalse);
    await api.verify('new-challenge', '123456');
    await api.call('/identity/me');
    expect(storage['delivery.refresh'], 'new-family');
    expect(requests, 4);
  });

  test('concurrent automatic and manual refresh share one rotation', () async {
    var rotations = 0;
    final response = Completer<http.Response>();
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/sessions/refresh')) {
            rotations++;
            return response.future;
          }
          return http.Response(
              '{}', r.headers['Authorization'] == 'Bearer access' ? 200 : 401);
        }));
    addTearDown(api.dispose);
    final manual = api.restore();
    final automatic = api.call('/identity/me');
    await Future<void>.delayed(Duration.zero);
    response.complete(http.Response(
        jsonEncode({'accessToken': 'access', 'refreshToken': 'rotated'}), 200));
    await Future.wait([manual, automatic]);
    expect(rotations, 1);
    expect(storage['delivery.refresh'], 'rotated');
  });

  test('a definitively revoked refresh token is removed', () async {
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async => http.Response('{}', 401)));
    addTearDown(api.dispose);
    await expectLater(api.restore(), throwsA(isA<DeliveryApiException>()));
    expect(storage.containsKey('delivery.refresh'), isFalse);
  });

  test('an incorrect delivery PIN does not refresh or resend the action',
      () async {
    final paths = <String>[];
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          paths.add(r.url.path);
          return http.Response(
              '{"code":"invalid_delivery_pin","title":"PIN incorrecto"}', 422);
        }));
    addTearDown(api.dispose);
    await expectLater(
        api.call('/deliveries/order/actions',
            method: 'POST', body: {'pin': '000000'}),
        throwsA(isA<DeliveryApiException>()
            .having((e) => e.statusCode, 'status', 422)));
    expect(paths, ['/api/v1/deliveries/order/actions']);
    expect(storage['delivery.refresh'], 'saved-refresh');
  });

  test('a lost mutation response is not automatically replayed', () async {
    var requests = 0;
    final api = DeliveryApi(
        baseUrl: 'https://example.test',
        client: MockClient((r) async {
          requests++;
          throw http.ClientException('Connection closed after sending');
        }));
    addTearDown(api.dispose);
    await expectLater(
        api.call('/deliveries/order/actions', method: 'POST', body: {}),
        throwsA(isA<http.ClientException>()));
    expect(requests, 1);
  });
}
