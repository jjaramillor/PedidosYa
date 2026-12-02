import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class InboxApi extends DeliveryApi {
  InboxApi() : super(baseUrl: 'http://localhost');
  bool fail = false;
  List<Map<String, dynamic>> rows = [
    {
      'id': 'one',
      'title': 'Pedido listo',
      'body': 'Recoge tu pedido',
      'createdAt': '2026-12-01T12:00:00Z',
      'read': false
    },
    {
      'id': 'two',
      'title': 'Pedido confirmado',
      'body': 'Recibido',
      'createdAt': '2026-12-01T11:00:00Z',
      'read': true
    },
  ];
  List<dynamic> submitted = [];
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', dynamic body, bool retry = true}) async {
    if (path == '/notifications' && method == 'GET') {
      return rows.map((row) => {...row}).toList();
    }
    if (path == '/notifications/read') {
      if (fail) throw Exception('temporary failure');
      submitted = List<dynamic>.from(body['ids']);
      rows = rows
          .map((row) =>
              submitted.contains(row['id']) ? {...row, 'read': true} : row)
          .toList();
      return null;
    }
    throw Exception('Unexpected call $path');
  }
}

void main() {
  testWidgets(
      'Inbox filters unread and sends only the displayed unread snapshot',
      (tester) async {
    final api = InboxApi();
    await tester.pumpWidget(MaterialApp(home: NotificationInbox(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Pedido confirmado'), findsOneWidget);
    await tester.tap(find.text('Sin leer (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido confirmado'), findsNothing);
    await tester.tap(find.text('Marcar estos avisos como leídos'));
    await tester.pumpAndSettle();
    expect(api.submitted, ['one']);
    expect(find.text('No tienes avisos sin leer.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
  testWidgets(
      'Failed acknowledgement preserves unread state and supports explicit retry',
      (tester) async {
    final api = InboxApi()..fail = true;
    await tester.pumpWidget(MaterialApp(home: NotificationInbox(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcar leída'));
    await tester.pumpAndSettle();
    expect(
        find.text('No se pudo guardar la lectura. Reintenta.'), findsOneWidget);
    expect(find.text('Sin leer (1)'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.text('Marcar leída'));
    await tester.pumpAndSettle();
    expect(find.text('Sin leer (0)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
}
