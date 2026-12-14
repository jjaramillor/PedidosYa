import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

String movementLabel(String kind) =>
    const {
      'delivery': 'Ganancia de entrega',
      'incentive': 'Incentivo',
      'capture': 'Efectivo recibido',
      'cash-collection': 'Rendición de efectivo',
      'refund': 'Reembolso',
      'refund-distribution': 'Ajuste por reembolso'
    }[kind] ??
    kind;

List<dynamic> filterMovements(
        List<dynamic> rows, String kind, int days, DateTime now) =>
    rows.where((row) {
      final at = DateTime.tryParse(row['at'].toString());
      return (kind == 'all' || row['kind'] == kind) &&
          (days == 0 ||
              (at != null &&
                  !at.isBefore(now.subtract(Duration(days: days))) &&
                  !at.isAfter(now)));
    }).toList();

class EarningsMovements extends StatefulWidget {
  const EarningsMovements({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<EarningsMovements> createState() => _EarningsMovementsState();
}

class _EarningsMovementsState extends State<EarningsMovements> {
  dynamic statement;
  bool busy = false;
  String? error;
  String kind = 'all';
  int days = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = (await widget.api.call('/identity/me'))['id'];
      statement = await widget.api.call('/statements/courier/$id');
      if (![for (final row in statement['movements']) row['kind']]
          .contains(kind)) kind = 'all';
    } catch (_) {
      statement = null;
      error =
          'No pudimos consultar tus movimientos. Actualiza para reintentar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = filterMovements(
        List<dynamic>.from(statement?['movements'] ?? []),
        kind,
        days,
        widget.api.serverNow);
    final total = rows.fold<num>(0, (sum, r) => sum + r['amount']);
    final currency = statement?['currency'] ?? 'PEN';
    return Scaffold(
        appBar: AppBar(title: const Text('Movimientos de ganancias'), actions: [
          IconButton(
              tooltip: 'Actualizar movimientos',
              onPressed: busy ? null : load,
              icon: const Icon(Icons.refresh))
        ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          DropdownButton<int>(
              value: days,
              items: const [
                DropdownMenuItem(value: 0, child: Text('Todos los cargados')),
                DropdownMenuItem(value: 7, child: Text('Últimos 7 días')),
                DropdownMenuItem(value: 30, child: Text('Últimos 30 días'))
              ],
              onChanged: busy ? null : (v) => setState(() => days = v!)),
          DropdownButton<String>(
              value: kind,
              isExpanded: true,
              items: [
                const DropdownMenuItem(
                    value: 'all', child: Text('Todos los tipos')),
                for (final value in {
                  for (final r in statement?['movements'] ?? [])
                    r['kind'] as String
                })
                  DropdownMenuItem(
                      value: value, child: Text(movementLabel(value)))
              ],
              onChanged: busy ? null : (v) => setState(() => kind = v!)),
          if (statement != null) ...[
            Text(
                '${rows.length} movimientos · Neto filtrado: $currency ${(total / 100).toStringAsFixed(2)}'),
            const Text(
                'Filtros sobre los últimos 200 movimientos cargados. El neto filtrado no es el saldo disponible ni un pago bancario.'),
            if (rows.isEmpty)
              const Text('No hay movimientos para estos filtros.'),
            for (final row in rows)
              ListTile(
                  title: Text(movementLabel(row['kind'])),
                  subtitle: Text(
                      '${localMoment(row['at'])}\nPedido ${row['orderId']}'),
                  trailing: Text(
                      '$currency ${(row['amount'] / 100).toStringAsFixed(2)}')),
          ]
        ]));
  }
}
