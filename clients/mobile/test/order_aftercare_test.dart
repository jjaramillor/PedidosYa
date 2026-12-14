import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/order_aftercare.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> fixtureOrder() => {
      'id': 'order-1',
      'branchId': 'branch-1',
      'state': 'closed',
      'createdAt': '2026-12-13T12:00:00Z',
      'quote': {
        'branch': {'name': 'Restaurante QA'},
        'address': {'street': 'Calle QA'},
        'currency': 'PEN',
        'lines': [
          {
            'productId': 'p1',
            'name': 'Almuerzo',
            'quantity': 2,
            'unitPrice': 2700,
            'modifiers': [
              {'id': 'm1', 'name': 'Extra'}
            ]
          }
        ],
        'subtotal': 5400,
        'discount': 400,
        'delivery': 500,
        'service': 100,
        'tax': 0,
        'tip': 200,
        'total': 5800
      }
    };

class AftercareApi extends DeliveryApi {
  AftercareApi() : super(baseUrl: 'https://example.test');
  dynamic saved;
  bool lostRating = false,
      lostCart = false,
      unavailable = false,
      paymentFails = false,
      ratingReadFails = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (method == 'GET') {
      if (path.endsWith('/payment')) {
        if (paymentFails) throw Exception('offline');
        return {
          'method': 'card',
          'state': 'captured',
          'amount': 5800,
          'captured': 5800,
          'refunded': 1200
        };
      }
      if (path.endsWith('/rating')) {
        if (ratingReadFails) throw Exception('offline');
        return saved;
      }
      if (path.startsWith('/catalog')) {
        return {
          'products': [
            {
              'id': 'p1',
              'stock': unavailable ? 0 : 10,
              'available': true,
              'modifiers': [
                {
                  'id': 'm1',
                  'group': 'extras',
                  'minimumSelections': 0,
                  'maximumSelections': 1
                }
              ]
            }
          ]
        };
      }
    }
    writes.add({'path': path, 'method': method, 'body': body, 'retry': retry});
    if (path.endsWith('/rating')) {
      saved = {...body as Map, 'createdAt': '2026-12-13T13:00:00Z'};
      if (lostRating) throw Exception('lost response');
    }
    if (path == '/cart' && lostCart) throw Exception('lost response');
    return null;
  }
}

void main() {
  late AftercareApi api;
  setUp(() => api = AftercareApi());
  tearDown(() => api.dispose());
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => OrderAftercare(
                                api: api, order: fixtureOrder()))),
                    child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> reach(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
  }

  testWidgets('receipt uses original amounts and payment shows partial refund',
      (tester) async {
    await open(tester);
    expect(find.text('2 × Almuerzo'), findsOneWidget);
    expect(find.text('PEN 54.00'), findsWidgets);
    await reach(tester, 'Total');
    expect(find.text('PEN 58.00'), findsOneWidget);
    await reach(tester, 'Reembolsado: PEN 12.00');
    expect(find.text('Cobrado: PEN 58.00'), findsOneWidget);
    expect(api.writes, isEmpty);
  });
  testWidgets(
      'rating requires both stars and resolves a lost response by reading once',
      (tester) async {
    api.lostRating = true;
    await open(tester);
    await reach(tester, 'Enviar valoración');
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Enviar valoración'))
            .onPressed,
        isNull);
    await tester.tap(find.byTooltip('Restaurante: 5 estrellas'));
    await tester.tap(find.byTooltip('Repartidor: 4 estrellas'));
    await tester.pump();
    await tester.tap(find.text('Enviar valoración'));
    await tester.pumpAndSettle();
    expect(api.writes, hasLength(1));
    expect(api.writes.single['retry'], false);
    expect(find.text('Restaurante: 5/5'), findsOneWidget);
    expect(find.text('Enviar valoración'), findsNothing);
  });
  testWidgets('saved rating remains read only even when payment cannot load',
      (tester) async {
    api.paymentFails = true;
    api.saved = {
      'merchantStars': 3,
      'courierStars': 5,
      'comment': 'Guardado',
      'createdAt': '2026-12-13T13:00:00Z'
    };
    await open(tester);
    await reach(tester, 'Tu valoración');
    expect(find.text('Guardado'), findsOneWidget);
    expect(find.text('Enviar valoración'), findsNothing);
    expect(find.textContaining('No pudimos consultar el pago'), findsOneWidget);
  });
  testWidgets('unread rating prevents a new submission', (tester) async {
    api.ratingReadFails = true;
    await open(tester);
    await reach(tester, 'Tu valoración');
    expect(find.text('Enviar valoración'), findsNothing);
    expect(find.textContaining('Actualiza antes de enviar'), findsOneWidget);
  });
  for (final unavailable in [false, true]) {
    testWidgets(
        'repeat checks stock and requires explicit replacement: unavailable=$unavailable',
        (tester) async {
      api.unavailable = unavailable;
      await open(tester);
      await reach(tester, 'Repetir pedido');
      await tester.tap(find.text('Repetir pedido'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await tester.tap(find.text('Repetir pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reemplazar carrito'));
      await tester.pumpAndSettle();
      if (unavailable) {
        expect(api.writes, isEmpty);
        await tester.scrollUntilVisible(
            find.text(
                'No se puede repetir: revisa Almuerzo en el catálogo actual. Tu carrito no se cambió.'),
            -250,
            scrollable: find
                .descendant(
                    of: find.byType(ListView),
                    matching: find.byType(Scrollable))
                .first);
      } else {
        expect(api.writes.single['body'], {
          'branchId': 'branch-1',
          'lines': [
            {
              'productId': 'p1',
              'quantity': 2,
              'modifierIds': ['m1']
            }
          ]
        });
        expect(api.writes.single['retry'], false);
        expect(find.text('Abrir'), findsOneWidget);
      }
    });
  }
  testWidgets(
      'uncertain cart response blocks repetition until saved cart is consulted',
      (tester) async {
    api.lostCart = true;
    await open(tester);
    await reach(tester, 'Repetir pedido');
    await tester.tap(find.text('Repetir pedido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reemplazar carrito'));
    await tester.pumpAndSettle();
    await reach(tester, 'Consultar carrito guardado');
    expect(find.text('Repetir pedido'), findsNothing);
    expect(api.writes, hasLength(1));
  });
}
