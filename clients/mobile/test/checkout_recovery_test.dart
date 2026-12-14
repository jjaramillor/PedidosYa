import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/customer.dart';

class RecoveryApi extends DeliveryApi {
  RecoveryApi() : super(baseUrl: 'https://example.test');
  Map<String, dynamic>? saved, placed;
  int posts = 0, cartWrites = 0;
  final quote = {
    'id': 'quote-1',
    'branch': {'name': 'Restaurante QA'},
    'address': {'street': 'Calle QA'},
    'subtotal': 1000,
    'total': 1500,
    'delivery': 400,
    'service': 100,
    'discount': 0,
    'tip': 0
  };
  @override
  Future<Map<String, dynamic>?> pendingCheckout() async => saved;
  @override
  Future<void> saveCheckout(Map<String, dynamic> value) async {
    saved = Map<String, dynamic>.from(value);
  }

  @override
  Future<void> clearCheckout() async {
    saved = null;
  }

  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/orders' && method == 'POST') {
      posts++;
      final request = body as Map;
      placed = {
        'id': request['operationId'],
        'state': 'payment_pending',
        'branchId': 'branch-1',
        'method': request['method'],
        'quote': quote
      };
      throw Exception('Respuesta perdida después de crear el pedido');
    }
    if (path == '/orders') return placed == null ? [] : [placed];
    if (path.startsWith('/orders/')) return placed;
    if (path.startsWith('/deliveries/')) throw Exception('Not assigned');
    if (path == '/quotes') return quote;
    if (path == '/addresses') {
      return [
        {
          'id': 'address-1',
          'street': 'Calle QA',
          'label': 'Casa',
          'location': {'latitude': -12.05, 'longitude': -77.05}
        }
      ];
    }
    if (path == '/payments/settings') {
      return {
        'provider': 'none',
        'wallets': [
          {'method': 'yape'}
        ]
      };
    }
    if (path == '/cart' && method == 'PUT') {
      cartWrites++;
      return null;
    }
    if (path == '/cart') {
      return {
        'branchId': 'branch-1',
        'lines': [
          {'productId': 'product-1', 'quantity': 1, 'modifierIds': <String>[]}
        ]
      };
    }
    if (path == '/catalog/branches/branch-1') {
      return {
        'products': [
          {
            'id': 'product-1',
            'name': 'Almuerzo QA',
            'stock': 10,
            'price': 1000,
            'available': true,
            'modifiers': <dynamic>[]
          }
        ]
      };
    }
    if (path == '/coverage') return {'name': 'Lima QA'};
    if (path.startsWith('/catalog/search')) return [];
    throw StateError('Unexpected $path');
  }
}

void main() {
  testWidgets(
      'lost checkout response survives reopening and recovers same order without another POST or deleting cart',
      (tester) async {
    final api = RecoveryApi();
    addTearDown(api.dispose);
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carrito'));
    await tester.pumpAndSettle();
    Future<void> reach(String label) async {
      await tester.scrollUntilVisible(find.text(label), 200,
          scrollable: find
              .descendant(
                  of: find.byType(ListView), matching: find.byType(Scrollable))
              .first);
      await tester.pumpAndSettle();
    }

    await reach('Calcular total');
    await tester.tap(find.text('Calcular total'));
    await tester.pumpAndSettle();
    await reach('Confirmar pedido');
    await tester.tap(find.text('Efectivo (si está habilitado)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YAPE · verificación manual').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pumpAndSettle();
    expect(api.posts, 1);
    expect(api.saved?['method'], 'yape');
    expect(api.cartWrites, 0);
    final orderId = api.saved!['operationId'];
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedidos'));
    await tester.pumpAndSettle();
    await reach('Recuperar solicitud de compra');
    await tester.tap(find.text('Recuperar solicitud de compra'));
    await tester.pumpAndSettle();
    expect(api.posts, 1);
    expect(api.saved, isNull);
    expect(api.placed!['id'], orderId);
    expect(api.cartWrites, 0);
    await reach('Ver pago Yape / Plin pendiente');
    await tester.pumpWidget(const SizedBox());
  });
}
