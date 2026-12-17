import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/form_dialog.dart';

void main() {
  testWidgets('focused form survives exit while the next confirmation opens',
      (tester) async {
    Map<String, String>? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<Map<String, String>>(
                      context: context,
                      builder: (_) => const FormDialog(
                          title: 'Motivo',
                          labels: ['Razón'],
                          actionLabel: 'Continuar'));
                  if (!context.mounted || result == null) return;
                  await showDialog<void>(
                      context: context,
                      builder: (_) => AlertDialog(
                              title: const Text('Confirmación'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cerrar'))
                              ]));
                },
                child: const Text('Abrir')))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '  Prueba física  ');
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    expect(result, {'Razón': 'Prueba física'});
    expect(find.text('Confirmación'), findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
