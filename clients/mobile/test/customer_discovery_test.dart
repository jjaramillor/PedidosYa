import 'package:delivery_mobile/api.dart';
import 'package:delivery_mobile/customer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class DiscoveryApi extends DeliveryApi {
  DiscoveryApi() : super(baseUrl: 'http://localhost');
  bool covered = true;
  final searches = <Uri>[];
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/addresses' || path == '/orders') return [];
    if (path == '/payments/settings') return {'provider': 'sandbox'};
    if (path == '/cart') return null;
    if (path == '/coverage') {
      if (!covered) throw Exception('Fuera de cobertura');
      return {'name': 'Lima QA'};
    }
    if (path.startsWith('/catalog/search?')) {
      searches.add(Uri.parse(path));
      return [
        {
          'branch': {'id': 'restaurant-qa', 'name': 'Restaurante QA'},
          'etaMinutes': 25,
          'rating': 4.5
        }
      ];
    }
    throw Exception('Unexpected $path');
  }
}

void main() {
  testWidgets(
      'Customer filters send encoded category, monetary minor units and delivery estimate',
      (tester) async {
    final api = DiscoveryApi();
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Filtros de búsqueda'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('Filtros de búsqueda'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Categoría'), 'Café & postres');
    await tester.ensureVisible(
        find.widgetWithText(TextField, 'Precio máximo de producto (S/)'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Precio máximo de producto (S/)'),
        '25.50');
    await tester.ensureVisible(
        find.widgetWithText(TextField, 'Tiempo máximo estimado (minutos)'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Tiempo máximo estimado (minutos)'),
        '40');
    await tester.ensureVisible(find.text('Aplicar filtros'));
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();
    final params = api.searches.last.queryParameters;
    expect(params['category'], 'Café & postres');
    expect(params['maximumPrice'], '2550');
    expect(params['maximumMinutes'], '40');
    expect(params['onlyOpen'], 'true');
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
  testWidgets(
      'Lost coverage clears previous restaurants instead of showing obsolete matches',
      (tester) async {
    final api = DiscoveryApi();
    await tester.pumpWidget(MaterialApp(home: CustomerArea(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Restaurante QA'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    expect(find.text('Restaurante QA'), findsOneWidget);
    api.covered = false;
    await tester.scrollUntilVisible(find.text('Buscar restaurantes'), -200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('Buscar restaurantes'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurante QA'), findsNothing);
    expect(api.searches.length, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    api.dispose();
  });
}
