import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/wallet_payment.dart';

class WalletApi extends DeliveryApi {
  WalletApi() : super(baseUrl: 'https://example.test');
  String orderState = 'payment_pending', state = 'awaiting_verification';
  String? claim;
  int reports = 0;
  bool offline = false;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (offline) throw Exception('offline');
    if (method == 'PUT') {
      reports++;
      expect(retry, false);
      claim = (body as Map)['message'];
      return null;
    }
    return {
      'orderState': orderState,
      'payment': {'state': state, 'amount': 2700},
      'destination': {
        'holder': 'Plataforma QA',
        'account': '999111222',
        'qrUrl': 'https://example.test/qr.png'
      },
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .toIso8601String(),
      'customerReference': claim
    };
  }
}

void main() {
  late WalletApi api;
  setUp(() => api = WalletApi());
  tearDown(() => api.dispose());
  testWidgets(
      'reporting transfer is visibly pending and does not claim payment confirmation',
      (tester) async {
    await tester.pumpWidget(
        MaterialApp(home: WalletPayment(api: api, orderId: 'order-1')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Reportar transferencia realizada'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.enterText(
        find.widgetWithText(TextField, 'Referencia de tu transferencia'),
        'BANK-1');
    await tester.pump();
    await tester.tap(find.text('Reportar transferencia realizada'));
    await tester.pumpAndSettle();
    expect(api.reports, 1);
    expect(api.state, 'awaiting_verification');
    expect(find.textContaining('Esperando verificación'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'cancelled order hides QR even before compensation updates payment',
      (tester) async {
    api.orderState = 'cancelled';
    await tester
        .pumpWidget(MaterialApp(home: WalletPayment(api: api, orderId: 'o')));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.text('Reportar transferencia realizada'), findsNothing);
    expect(
        find.textContaining('No realices otra transferencia'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('failed refresh removes previous payment instructions',
      (tester) async {
    await tester
        .pumpWidget(MaterialApp(home: WalletPayment(api: api, orderId: 'o')));
    await tester.pumpAndSettle();
    api.offline = true;
    await tester.tap(find.text('Actualizar pago pendiente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Titular de la plataforma'), findsNothing);
    expect(find.textContaining('sin conexión'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
