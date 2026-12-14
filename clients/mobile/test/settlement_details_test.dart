import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/settlement_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class SettlementApi extends DeliveryApi {
  SettlementApi() : super(baseUrl: 'http://localhost');
  bool failMore = false, paid = false;
  final paths = <String>[];
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    paths.add(path);
    final more = path.contains('after=cursor-1');
    if (more && failMore) throw Exception('Temporary failure');
    return {
      'settlement': {
        'id': 'settlement-qa',
        'currency': 'PEN',
        'amount': 900,
        'closedAt': '2026-12-13T12:00:00Z',
        'paidAt': paid ? '2026-12-13T13:00:00Z' : null,
        'externalReference': paid ? 'QA-REFERENCE' : null
      },
      'movementCount': 2,
      'movementTotal': 900,
      'consistent': true,
      'nextCursor': more ? null : 'cursor-1',
      'movements': [
        {
          'id': more ? 'line-2' : 'line-1',
          'orderId': '00000000-0000-0000-0000-000000000000',
          'kind': more ? 'refund' : 'delivery',
          'amount': more ? -100 : 1000,
          'at': '2026-12-13T12:00:00Z'
        }
      ],
    };
  }
}

void main() {
  testWidgets(
      'Settlement shows net total, loads negative adjustment once and preserves pages after failure',
      (tester) async {
    final api = SettlementApi();
    await tester.pumpWidget(
        MaterialApp(home: SettlementDetails(api: api, id: 'settlement-qa')));
    await tester.pumpAndSettle();
    expect(find.text('Importe liquidado: PEN 9.00'), findsOneWidget);
    expect(find.text('1 de 2 movimientos'), findsOneWidget);
    api.failMore = true;
    await tester.scrollUntilVisible(find.text('Ver más movimientos'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver más movimientos'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 2 movimientos'), findsOneWidget);
    api.failMore = false;
    await tester.ensureVisible(find.text('Ver más movimientos'));
    await tester.tap(find.text('Ver más movimientos'));
    await tester.pumpAndSettle();
    expect(find.text('2 de 2 movimientos'), findsOneWidget);
    expect(find.text('Devolución · PEN -1.00'), findsOneWidget);
    expect(find.text('Ver más movimientos'), findsNothing);
    expect(
        api.paths.where((path) => path.contains('after=cursor-1')).length, 2);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
      'Refreshing a settlement reads the new payment reference and resets pagination',
      (tester) async {
    final api = SettlementApi();
    await tester.pumpWidget(
        MaterialApp(home: SettlementDetails(api: api, id: 'settlement-qa')));
    await tester.pumpAndSettle();
    expect(find.text('Sin registro de pago'), findsOneWidget);
    api.paid = true;
    await tester.tap(find.byTooltip('Actualizar liquidación'));
    await tester.pumpAndSettle();
    expect(find.text('Referencia: QA-REFERENCE'), findsOneWidget);
    expect(find.text('1 de 2 movimientos'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
}
