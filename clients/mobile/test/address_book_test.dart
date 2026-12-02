import 'package:delivery_mobile/address_book.dart';
import 'package:delivery_mobile/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class AddressApi extends DeliveryApi {
  AddressApi() : super(baseUrl: 'http://localhost');
  bool covered = true, loseSaveResponse = false;
  final saves = <String>[];
  final bodies = <Map<String, dynamic>>[];
  int deletes = 0;
  final row = <String, dynamic>{
    'id': 'address-qa',
    'label': 'Casa',
    'street': 'Calle QA',
    'reference': 'Puerta azul',
    'location': {'latitude': -12.05, 'longitude': -77.04}
  };
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/coverage') {
      if (!covered) throw Exception('Fuera de cobertura');
      return {'name': 'Lima QA'};
    }
    if (path == '/addresses' && method == 'GET') {
      return deletes > 0 ? [] : [row];
    }
    if (path.startsWith('/addresses/') && method == 'DELETE') {
      deletes++;
      return null;
    }
    if (path.startsWith('/addresses/') && method == 'PUT') {
      saves.add(path);
      bodies.add(Map<String, dynamic>.from(body as Map));
      if (loseSaveResponse) {
        loseSaveResponse = false;
        throw Exception('Respuesta perdida');
      }
      return {'id': path.split('/').last};
    }
    throw Exception('Unexpected $path');
  }
}

void main() {
  testWidgets(
      'Editing preserves address identity and coordinates without requesting GPS',
      (tester) async {
    final api = AddressApi();
    await tester.pumpWidget(
        MaterialApp(home: AddressEditor(api: api, initial: api.row)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Etiqueta'), 'Trabajo');
    await tester.ensureVisible(find.text('Guardar dirección'));
    await tester.tap(find.text('Guardar dirección'));
    await tester.pumpAndSettle();
    expect(api.saves, ['/addresses/address-qa']);
    expect(api.bodies.single['label'], 'Trabajo');
    expect(api.bodies.single['location'], api.row['location']);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
  testWidgets(
      'Coverage failure prevents saving and explicit retry keeps the same identifier',
      (tester) async {
    final api = AddressApi()..covered = false;
    await tester.pumpWidget(
        MaterialApp(home: AddressEditor(api: api, initial: api.row)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar dirección'));
    await tester.tap(find.text('Guardar dirección'));
    await tester.pumpAndSettle();
    expect(api.saves, isEmpty);
    api.covered = true;
    api.loseSaveResponse = true;
    await tester.ensureVisible(find.text('Guardar dirección'));
    await tester.tap(find.text('Guardar dirección'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar dirección'));
    await tester.tap(find.text('Guardar dirección'));
    await tester.pumpAndSettle();
    expect(api.saves, ['/addresses/address-qa', '/addresses/address-qa']);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
  testWidgets(
      'Deletion requires confirmation and cancelling leaves the address intact',
      (tester) async {
    final api = AddressApi();
    await tester.pumpWidget(
        MaterialApp(home: AddressBook(api: api, selectedId: 'address-qa')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conservar'));
    await tester.pumpAndSettle();
    expect(api.deletes, 0);
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(api.deletes, 1);
    expect(find.text('Casa'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
}
