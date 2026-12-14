import 'package:delivery_mobile/account.dart';
import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/customer.dart';
import 'package:delivery_mobile/order_history.dart';
import 'package:delivery_mobile/support_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FunctionalApi extends DeliveryApi {
  FunctionalApi() : super(baseUrl: 'http://localhost');
  String name = 'Cliente QA', orderState = 'confirmed', caseState = 'open';
  String? revoked;
  final notes = <Map<String, dynamic>>[];
  final cancellations = <Map<String, dynamic>>[];
  dynamic get order => {
        'id': 'order-1',
        'state': orderState,
        'method': 'card',
        'quote': {
          'branch': {'name': 'Restaurante QA'},
          'address': {'street': 'Calle QA'},
          'total': 2500
        }
      };
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/identity/me') {
      return {'id': 'user-1', 'email': 'qa@mvp.test', 'displayName': name};
    }
    if (path == '/identity/account' && method == 'PATCH') {
      name = (body as Map)['displayName'];
      return null;
    }
    if (path == '/identity/session') return {'sessionId': 'current'};
    if (path == '/identity/sessions') {
      return [
        for (final id in ['current', 'other'])
          {
            'id': id,
            'deviceName': id == 'current' ? 'Este móvil QA' : 'Tablet QA',
            'createdAt': '2026-12-01T12:00:00Z',
            'expiresAt':
                DateTime.now().add(const Duration(days: 1)).toIso8601String(),
            'revokedAt': id == revoked ? '2026-12-02T12:00:00Z' : null
          }
      ];
    }
    if (path.startsWith('/identity/sessions/') && method == 'DELETE') {
      revoked = path.split('/').last;
      return null;
    }
    if (path == '/support/cases') {
      return [
        {
          'id': 'case-1',
          'orderId': 'order-1',
          'openedBy': 'user-1',
          'subject': 'Ayuda QA',
          'state': caseState
        },
        {
          'id': 'case-foreign',
          'orderId': 'order-2',
          'openedBy': 'other-user',
          'subject': 'Solicitud ajena',
          'state': 'open'
        },
      ];
    }
    if (path == '/support/cases/case-1') {
      return {
        'case': {'subject': 'Ayuda QA', 'state': caseState},
        'description': 'Consulta de entrega',
        'resolution': caseState == 'resolved' ? 'Entrega revisada' : null,
        'notes': notes
      };
    }
    if (path == '/support/cases/case-1/notes' && method == 'POST') {
      notes.add({
        'actor': 'user-1',
        'message': (body as Map)['message'],
        'at': '2026-12-02T12:00:00Z'
      });
      return null;
    }
    if (path == '/orders/order-1/timeline') {
      return [
        {
          'to': 'preparing',
          'at': '2026-12-02T12:00:00Z',
          'reason': 'Preparación QA'
        },
        {
          'to': 'ready',
          'at': '2026-12-02T12:15:00Z',
          'reason': 'Retiro disponible'
        },
      ];
    }
    if (path == '/addresses' || path.startsWith('/catalog/search?')) return [];
    if (path == '/coverage') return {'name': 'Lima QA'};
    if (path == '/payments/settings') return {'provider': 'sandbox'};
    if (path == '/cart') return null;
    if (path == '/orders') return [order];
    if (path == '/orders/order-1') return order;
    if (path == '/deliveries/order-1') return {'state': orderState};
    if (path == '/orders/order-1/actions' && method == 'POST') {
      cancellations.add(Map<String, dynamic>.from(body as Map));
      orderState = 'cancelled';
      throw Exception('Respuesta perdida');
    }
    throw Exception('Unexpected $method $path');
  }
}

void main() {
  testWidgets(
      'Mobile profile saves the trimmed display name and reads the persisted result',
      (tester) async {
    final api = FunctionalApi();
    await tester.pumpWidget(MaterialApp(home: AccountPage(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Nombre'), '  Ana QA  ');
    await tester.tap(find.text('Guardar nombre'));
    await tester.pumpAndSettle();
    expect(api.name, 'Ana QA');
    expect(find.text('Nombre actualizado.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
      'Session management closes the confirmed other device and preserves the current device',
      (tester) async {
    final api = FunctionalApi();
    await tester.pumpWidget(MaterialApp(home: SessionsPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Este dispositivo'), findsOneWidget);
    expect(find.text('Cerrar'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(api.revoked, 'other');
    expect(find.text('Cerrar'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
      'Support shows own cases, posts a message and makes resolved threads read-only',
      (tester) async {
    final api = FunctionalApi();
    await tester.pumpWidget(MaterialApp(home: SupportInbox(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud ajena'), findsNothing);
    await tester.tap(find.text('Ayuda QA'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Mensaje para soporte'),
        'Necesito información');
    await tester.ensureVisible(find.text('Enviar mensaje'));
    await tester.tap(find.text('Enviar mensaje'));
    await tester.pumpAndSettle();
    expect(api.notes.single['message'], 'Necesito información');
    api.caseState = 'resolved';
    await tester.tap(find.byTooltip('Actualizar ayuda'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar mensaje'), findsNothing);
    expect(find.textContaining('Entrega revisada'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('Order history displays readable stages and recorded reasons',
      (tester) async {
    final api = FunctionalApi();
    await tester.pumpWidget(
        MaterialApp(home: OrderHistory(api: api, orderId: 'order-1')));
    await tester.pumpAndSettle();
    expect(find.text('En cocina'), findsOneWidget);
    expect(find.text('Listo para retiro'), findsOneWidget);
    expect(find.textContaining('Retiro disponible'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
      'Customer cancellation confirms intent and resolves a lost reply by reading order state',
      (tester) async {
    final api = FunctionalApi();
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedidos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restaurante QA'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cancelar pedido'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar pedido'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo de cancelación'),
        'Cambio de planes');
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester
        .tap(find.widgetWithText(FilledButton, 'Confirmar cancelación'));
    await tester.pumpAndSettle();
    expect(api.cancellations.length, 1);
    expect(api.cancellations.single['reason'], 'Cambio de planes');
    expect(api.cancellations.single['operationId'], isNotEmpty);
    expect(find.text('Cancelar pedido'), findsNothing);
    expect(find.text('Estado: Cancelado'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
}
