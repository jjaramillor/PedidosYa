import 'package:delivery_mobile/account_privacy.dart';
import 'package:delivery_mobile/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class PrivacyApi extends DeliveryApi {
  PrivacyApi() : super(baseUrl: 'https://example.test');
  final writes = <Map<String, dynamic>>[];
  final history = <dynamic>[
    {
      'kind': 'privacy',
      'version': 'p1',
      'accepted': true,
      'recordedAt': '2026-12-13T12:00:00Z'
    }
  ];
  String? ended;
  Exception? failure;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (method == 'GET') {
      if (path == '/identity/policies') {
        return {
          'termsVersion': 't2',
          'privacyVersion': 'p2',
          'marketingVersion': 'm3'
        };
      }
      return List<dynamic>.from(history);
    }
    writes.add({'path': path, 'method': method, 'body': body, 'retry': retry});
    if (failure != null) throw failure!;
    if (path == '/identity/consents') {
      history.insert(0, {...body as Map, 'recordedAt': '2026-12-13T13:00:00Z'});
    }
    return null;
  }

  @override
  Future<void> forgetSession(
      {String message = 'Sesión cerrada en este dispositivo.'}) async {
    ended = message;
  }
}

void main() {
  late PrivacyApi api;
  setUp(() => api = PrivacyApi());
  tearDown(() => api.dispose());
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: AccountPrivacy(api: api)));
    await tester.pumpAndSettle();
  }

  Future<void> reach(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 180,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
  }

  Future<void> expand(WidgetTester tester, String text) async {
    await reach(tester, text);
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'marketing persists the published version and updates consent history',
      (tester) async {
    await open(tester);
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Guardar preferencia'));
    await tester.pumpAndSettle();
    expect(api.writes.single['body'],
        {'kind': 'marketing', 'version': 'm3', 'accepted': true});
    expect(api.ended, isNull);
    await expand(tester, 'Historial de consentimientos');
    expect(find.textContaining('Versión m3 · Aceptado'), findsOneWidget);
    expect(find.textContaining('Versión p1 · Aceptado'), findsOneWidget);
  });

  testWidgets(
      'logout all requires confirmation and does not retry the mutation',
      (tester) async {
    await open(tester);
    await reach(tester, 'Cerrar todas las sesiones');
    await tester.tap(find.text('Cerrar todas las sesiones'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await tester.tap(find.text('Cerrar todas'));
    await tester.pumpAndSettle();
    expect(api.writes.single['path'], '/identity/logout-all');
    expect(api.writes.single['retry'], false);
    expect(api.ended, contains('todas tus sesiones'));
  });

  testWidgets(
      'mandatory withdrawal requires typed confirmation and uses privacy version',
      (tester) async {
    await open(tester);
    await expand(tester, 'Retirar consentimiento obligatorio');
    await reach(tester, 'Retirar consentimiento');
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Retirar consentimiento'))
            .onPressed,
        isNull);
    await tester.enterText(
        find.widgetWithText(TextField, 'Escribe RETIRAR'), 'RETIRAR');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirar consentimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar retiro'));
    await tester.pumpAndSettle();
    expect(api.writes.single['body'],
        {'kind': 'privacy', 'version': 'p2', 'accepted': false});
    expect(api.writes.single['retry'], false);
    expect(api.ended, contains('desactivada'));
  });

  testWidgets(
      'account closure allows cancellation then deletes and clears the session',
      (tester) async {
    await open(tester);
    await expand(tester, 'Cerrar cuenta');
    await reach(tester, 'Cerrar mi cuenta');
    expect(
        tester
            .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Cerrar mi cuenta'))
            .onPressed,
        isNull);
    await tester.enterText(
        find.widgetWithText(TextField, 'Escribe CERRAR'), 'CERRAR');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await tester.tap(find.text('Cerrar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar cierre'));
    await tester.pumpAndSettle();
    expect(api.writes.single['method'], 'DELETE');
    expect(api.writes.single['path'], '/identity/account');
    expect(api.ended, contains('anonimizó'));
  });

  for (final status in [409, 503]) {
    testWidgets(
        'HTTP $status preserves rejection or reports uncertain logout without replay',
        (tester) async {
      api.failure = DeliveryApiException(status, 'Operación rechazada');
      await open(tester);
      await reach(tester, 'Cerrar todas las sesiones');
      await tester.tap(find.text('Cerrar todas las sesiones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar todas'));
      await tester.pumpAndSettle();
      expect(api.writes, hasLength(1));
      if (status == 409) {
        expect(api.ended, isNull);
        expect(find.text('Operación rechazada'), findsOneWidget);
      } else {
        expect(api.ended, contains('No pudimos confirmar'));
      }
    });
  }
}
