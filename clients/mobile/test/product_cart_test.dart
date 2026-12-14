import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/customer.dart';
import 'package:delivery_mobile/product_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> sandwich() => {
      'id': 'product-1',
      'name': 'Sándwich QA',
      'description': 'Preparado al momento',
      'allergens': ['Gluten'],
      'price': 1000,
      'stock': 5,
      'available': true,
      'modifiers': [
        {
          'id': 'a',
          'name': 'Pollo',
          'price': 200,
          'group': 'Relleno',
          'minimumSelections': 1,
          'maximumSelections': 1
        },
        {
          'id': 'b',
          'name': 'Queso',
          'price': 300,
          'group': 'Relleno',
          'minimumSelections': 1,
          'maximumSelections': 1
        },
      ]
    };

class SavedCartApi extends DeliveryApi {
  SavedCartApi() : super(baseUrl: 'http://localhost');
  int quantity = 2;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/cart' && method == 'GET') {
      return {
        'branchId': 'branch-1',
        'lines': [
          {
            'productId': 'product-1',
            'quantity': quantity,
            'modifierIds': ['a']
          }
        ]
      };
    }
    if (path == '/cart' && method == 'PUT') {
      quantity = (((body as Map)['lines'] as List).single as Map)['quantity'];
      throw Exception('Respuesta perdida');
    }
    if (path == '/catalog/branches/branch-1') {
      return {
        'products': [sandwich()]
      };
    }
    if (path == '/addresses' ||
        path == '/orders' ||
        path.startsWith('/catalog/search?')) return [];
    if (path == '/payments/settings') return {'provider': 'sandbox'};
    if (path == '/coverage') return {'name': 'Lima QA'};
    throw Exception('Unexpected $path');
  }
}

void main() {
  test('Selection enforces required, exclusive and unknown options', () {
    final product = sandwich();
    expect(productSelectionError(product, []), isNotNull);
    expect(productSelectionError(product, ['a', 'b']), isNotNull);
    expect(productSelectionError(product, ['missing']), isNotNull);
    expect(productSelectionError(product, ['a']), isNull);
  });
  test(
      'Matching options merge and variants share stock without mutating original cart',
      () {
    final product = sandwich();
    final first = addCartSelection([], product, 'branch-1', 2, ['a']);
    final merged = addCartSelection(first, product, 'branch-1', 1, ['a']);
    expect(first.single['quantity'], 2);
    expect(merged.single['quantity'], 3);
    final other = addCartSelection(merged, product, 'branch-1', 2, ['b']);
    expect(other.length, 2);
    expect(() => addCartSelection(other, product, 'branch-1', 1, ['b']),
        throwsException);
    expect(() => addCartSelection(first, product, 'other-branch', 1, ['a']),
        throwsException);
  });
  testWidgets(
      'Product detail requires an option, replaces exclusive choice and calculates total',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ProductDetails(product: sandwich(), remainingStock: 2)));
    await tester.pumpAndSettle();
    expect(find.text('Gluten'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await tester.ensureVisible(find.text('Pollo (+S/ 2.00)'));
    await tester.tap(find.text('Pollo (+S/ 2.00)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Queso (+S/ 3.00)'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .where((tile) => tile.value == true)
            .length,
        1);
    await tester.ensureVisible(find.byTooltip('Aumentar cantidad'));
    await tester.tap(find.byTooltip('Aumentar cantidad'));
    await tester.pumpAndSettle();
    expect(find.text('Añadir · S/ 26.00'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find.byWidgetPredicate((widget) =>
                widget is IconButton && widget.tooltip == 'Aumentar cantidad'))
            .onPressed,
        isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Saved cart restores options and resolves a lost write by explicit refresh',
      (tester) async {
    final api = SavedCartApi();
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carrito'));
    await tester.pumpAndSettle();
    expect(find.text('2 × Sándwich QA'), findsOneWidget);
    expect(find.text('Pollo'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Aumentar unidades'));
    await tester.tap(find.byTooltip('Aumentar unidades'));
    await tester.pumpAndSettle();
    expect(find.text('2 × Sándwich QA'), findsOneWidget);
    expect(api.quantity, 3);
    await tester.scrollUntilVisible(
        find.text('Actualizar carrito guardado'), -150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actualizar carrito guardado'));
    await tester.pumpAndSettle();
    expect(find.text('3 × Sándwich QA'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
}
