import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/main.dart';
import 'package:delivery_mobile/otp_flow.dart';

class OtpApi extends DeliveryApi {
  OtpApi(this.clock) : super(baseUrl: 'https://example.test');
  final DateTime Function() clock;
  int requests = 0, verifications = 0;
  bool lost = false, limited = false;
  final bodies = <Map<String, dynamic>>[];
  @override
  Future<void> restore() async {
    throw DeliveryApiException(401, 'Inicia sesión');
  }

  @override
  Future<void> verify(String challenge, String code) async {
    verifications++;
    throw DeliveryApiException(401, 'Código inválido', 'invalid_otp');
  }

  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/identity/policies') {
      return {'termsVersion': 't1', 'privacyVersion': 'p1'};
    }
    requests++;
    bodies.add({'path': path, ...body as Map});
    expect(retry, false);
    if (limited) throw DeliveryApiException(429, 'Espera', 'otp_cooldown', 120);
    if (lost) throw Exception('network lost');
    return {
      'challengeId': 'challenge-$requests',
      'expiresAt': clock().add(const Duration(minutes: 5)).toIso8601String(),
      'retryAfterSeconds': 60
    };
  }
}

void main() {
  test(
      'cooldown is email scoped normalized and never shortened by another failure',
      () {
    var now = DateTime.utc(2026, 12, 14);
    final cooldown = OtpCooldown(() => now);
    cooldown.wait(' USER@EXAMPLE.COM ', 120);
    expect(cooldown.remaining('user@example.com'), 120);
    cooldown.wait('user@example.com', 60);
    expect(cooldown.remaining('user@example.com'), 120);
    expect(cooldown.remaining('other@example.com'), 0);
    now = now.add(const Duration(seconds: 120));
    expect(cooldown.remaining('USER@example.com'), 0);
  });
  testWidgets(
      'invalid OTP preserves the challenge and resend targets the locked original email',
      (tester) async {
    var now = DateTime.utc(2026, 12, 14);
    final api = OtpApi(() => now);
    await tester
        .pumpWidget(MaterialApp(home: CourierHome(api: api, now: () => now)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Correo'), 'user@example.com');
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar código'));
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud para user@example.com'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Correo'))
            .enabled,
        false);
    await tester.enterText(
        find.widgetWithText(TextField, 'Código OTP'), '123456');
    await tester.pump();
    await tester.ensureVisible(find.text('Confirmar'));
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(api.verifications, 1);
    expect(find.text('Solicitud para user@example.com'), findsOneWidget);
    now = now.add(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Reenviar código'));
    await tester.tap(find.text('Reenviar código'));
    await tester.pumpAndSettle();
    expect(api.requests, 2);
    expect(api.bodies.last['email'], 'user@example.com');
    await tester.scrollUntilVisible(find.text('Cambiar correo'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('Cambiar correo'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Correo'))
            .enabled,
        true);
    expect(find.textContaining('Enviar código en'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'expired challenge cannot verify while lost initial send waits without replay',
      (tester) async {
    var now = DateTime.utc(2026, 12, 14);
    final api = OtpApi(() => now);
    await tester
        .pumpWidget(MaterialApp(home: CourierHome(api: api, now: () => now)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Correo'), 'a@example.com');
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar código'));
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    now = now.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Confirmar'))
            .onPressed,
        isNull);
    await tester.scrollUntilVisible(find.text('Cambiar correo'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('Cambiar correo'));
    await tester.pumpAndSettle();
    api.lost = true;
    await tester.ensureVisible(find.text('Enviar código'));
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(api.requests, 2);
    expect(find.textContaining('Enviar código en'), findsOneWidget);
    expect(find.text('Confirmar'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      '429 wait survives changing email away and back without automatic requests',
      (tester) async {
    var now = DateTime.utc(2026, 12, 14);
    final api = OtpApi(() => now)..limited = true;
    await tester
        .pumpWidget(MaterialApp(home: CourierHome(api: api, now: () => now)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Correo'), 'a@example.com');
    await tester.pump();
    await tester.ensureVisible(find.text('Enviar código'));
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar código en 120 s'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Correo'), 'b@example.com');
    await tester.pump();
    expect(find.text('Enviar código'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Correo'), ' A@EXAMPLE.COM ');
    await tester.pump();
    expect(find.text('Enviar código en 120 s'), findsOneWidget);
    expect(api.requests, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
