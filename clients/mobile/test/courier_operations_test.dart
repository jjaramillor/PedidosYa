import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/courier_work.dart';
import 'package:delivery_mobile/courier_history.dart';
import 'package:delivery_mobile/earnings_movements.dart';

class WorkApi extends DeliveryApi {
  WorkApi() : super(baseUrl: 'https://example.test');
  bool available = true, failPage = false;
  final writes = <Map<String, dynamic>>[];
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (method != 'GET') {
      writes.add({'path': path, 'body': body, 'retry': retry});
      if (path == '/couriers/pause') available = false;
      if (path == '/couriers/availability') available = true;
      if (path == '/coverage') return {'zoneId': 'zone-1', 'name': 'Lince'};
      return null;
    }
    if (path == '/couriers/profile') {
      return {
        'profile': {
          'status': 'approved',
          'available': available,
          'zoneId': 'zone-1',
          'location': {'latitude': -12.08, 'longitude': -77.03},
          'locatedAt': '2001-01-01T00:00:00Z'
        }
      };
    }
    if (path.startsWith('/couriers/history')) {
      final next = Uri.parse(path).queryParameters['beforeId'] != null;
      if (next && failPage) throw Exception('offline');
      return {
        'items': [
          {
            'orderId': next ? 'order-2' : 'order-1',
            'state': next ? 'returned' : 'delivered',
            'updatedAt': '2026-12-13T12:00:00Z'
          }
        ],
        'nextAt': next ? null : '2026-12-13T12:00:00Z',
        'nextId': next ? null : 'order-1'
      };
    }
    if (path == '/orders/order-1') {
      return {
        'id': 'order-1',
        'state': 'closed',
        'method': 'cash',
        'createdAt': '2026-12-13T12:00:00Z',
        'quote': {
          'branch': {'name': 'Restaurante QA'},
          'currency': 'PEN',
          'total': 2700,
          'lines': [
            {
              'name': 'Almuerzo',
              'quantity': 1,
              'modifiers': [
                {'name': 'Extra'}
              ]
            }
          ]
        }
      };
    }
    if (path == '/identity/me') return {'id': 'courier-1'};
    if (path.startsWith('/statements')) {
      return {
        'currency': 'PEN',
        'movements': [
          {
            'kind': 'delivery',
            'amount': 700,
            'at': DateTime.now()
                .toUtc()
                .subtract(const Duration(days: 1))
                .toIso8601String(),
            'orderId': 'order-1'
          },
          {
            'kind': 'capture',
            'amount': -2700,
            'at': DateTime.now()
                .toUtc()
                .subtract(const Duration(days: 20))
                .toIso8601String(),
            'orderId': 'order-2'
          }
        ]
      };
    }
    throw StateError('Unexpected $path');
  }
}

void main() {
  late WorkApi api;
  setUp(() => api = WorkApi());
  tearDown(() => api.dispose());
  testWidgets('pause works with denied GPS and restores server availability',
      (tester) async {
    var locations = 0;
    await tester.pumpWidget(MaterialApp(
        home: CourierWork(
            api: api,
            locate: () async {
              locations++;
              throw Exception('GPS denied');
            })));
    await tester.pumpAndSettle();
    expect(find.text('Recibiendo ofertas'), findsOneWidget);
    await tester.tap(find.text('Pausar ofertas sin GPS'));
    await tester.pumpAndSettle();
    expect(locations, 0);
    expect(api.writes.single['path'], '/couriers/pause');
    expect(api.writes.single['retry'], false);
    expect(find.text('Ofertas pausadas'), findsOneWidget);
  });
  testWidgets(
      'work position checks coverage and writes returned zone before reloading',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: CourierWork(
            api: api,
            locate: () async => {'latitude': -12.08, 'longitude': -77.03})));
    await tester.pumpAndSettle();
    expect(find.textContaining('Actualiza tu posición'), findsOneWidget);
    await tester.tap(find.text('Actualizar posición y zona'));
    await tester.pumpAndSettle();
    expect(api.writes.map((r) => r['path']),
        ['/coverage', '/couriers/availability']);
    expect(api.writes.last['body'], {
      'available': true,
      'zoneId': 'zone-1',
      'location': {'latitude': -12.08, 'longitude': -77.03}
    });
    expect(find.text('Cobertura comprobada: Lince'), findsOneWidget);
  });
  testWidgets(
      'history preserves loaded records after page failure and retry avoids duplicates',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: CourierHistory(api: api)));
    await tester.pumpAndSettle();
    api.failPage = true;
    await tester.tap(find.text('Cargar más entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido order-1'), findsOneWidget);
    expect(find.textContaining('No pudimos cargar'), findsOneWidget);
    api.failPage = false;
    await tester.tap(find.text('Cargar más entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido order-1'), findsOneWidget);
    expect(find.text('Pedido order-2'), findsOneWidget);
    expect(find.text('Cargar más entregas'), findsNothing);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurante QA'), findsOneWidget);
    expect(find.text('Total del pedido: PEN 27.00'), findsOneWidget);
    expect(find.text('Confirmar entrega'), findsNothing);
    expect(find.text('Consultar historial de estados'), findsOneWidget);
  });
  testWidgets('earnings filters loaded types and dates and displays signed net',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: EarningsMovements(api: api)));
    await tester.pumpAndSettle();
    expect(
        find.text('2 movimientos · Neto filtrado: PEN -20.00'), findsOneWidget);
    await tester.tap(find.text('Todos los cargados'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Últimos 7 días').last);
    await tester.pumpAndSettle();
    expect(
        find.text('1 movimientos · Neto filtrado: PEN 7.00'), findsOneWidget);
    await tester.tap(find.text('Todos los tipos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo recibido').last);
    await tester.pumpAndSettle();
    expect(find.text('No hay movimientos para estos filtros.'), findsOneWidget);
  });
  test(
      'movement filters include exact boundary and exclude future and malformed dates',
      () {
    final now = DateTime.utc(2026, 12, 13);
    final rows = [
      {'kind': 'delivery', 'amount': 1, 'at': '2026-12-06T00:00:00Z'},
      {'kind': 'capture', 'amount': -2, 'at': '2026-12-05T23:59:59Z'},
      {'kind': 'delivery', 'amount': 3, 'at': '2026-12-14T00:00:00Z'},
      {'kind': 'delivery', 'amount': 4, 'at': 'invalid'}
    ];
    expect(filterMovements(rows, 'all', 7, now), [rows.first]);
    expect(filterMovements(rows, 'capture', 0, now), [rows[1]]);
  });
}
