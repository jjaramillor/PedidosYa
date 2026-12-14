import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

class SettlementDetails extends StatefulWidget {
  const SettlementDetails({super.key, required this.api, required this.id});
  final DeliveryApi api;
  final String id;
  @override
  State<SettlementDetails> createState() => _SettlementDetailsState();
}

class _SettlementDetailsState extends State<SettlementDetails> {
  dynamic detail;
  List<dynamic> rows = [];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  String money(dynamic amount) =>
      '${detail?['settlement']['currency'] ?? 'PEN'} ${(amount / 100).toStringAsFixed(2)}';
  String kind(String value) =>
      const {
        'delivery': 'Ganancia de entrega',
        'capture': 'Efectivo recibido',
        'refund': 'Devolución',
        'incentive': 'Incentivo',
        'cash-collection': 'Rendición de efectivo'
      }[value] ??
      value;
  Future<void> load({bool more = false}) async {
    if (busy) return;
    final cursor = more ? (detail?['nextCursor']) : null;
    if (more && cursor == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.api.call(
          '/settlements/${widget.id}?limit=50${cursor == null ? '' : '&after=$cursor'}');
      if (!mounted) return;
      rows = more
          ? [...rows, ...result['movements']]
          : List<dynamic>.from(result['movements']);
      detail = result;
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No pudimos cargar la liquidación. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Detalle de liquidación'), actions: [
        IconButton(
            tooltip: 'Actualizar liquidación',
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh))
      ]),
      body: RefreshIndicator(
          onRefresh: () => load(),
          child: ListView(
              padding: const EdgeInsets.all(20),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (detail != null) ...[
                  Text(
                      'Importe liquidado: ${money(detail['settlement']['amount'])}',
                      style: Theme.of(context).textTheme.titleLarge),
                  SelectableText('Código: ${detail['settlement']['id']}'),
                  Text(
                      'Cierre: ${localMoment(detail['settlement']['closedAt'])}'),
                  Text(detail['settlement']['paidAt'] == null
                      ? 'Sin registro de pago'
                      : 'Pago registrado: ${localMoment(detail['settlement']['paidAt'])}'),
                  if (detail['settlement']['externalReference'] != null)
                    Text(
                        'Referencia: ${detail['settlement']['externalReference']}'),
                  const Text(
                      'El registro de pago no verifica una transferencia bancaria.'),
                  const Divider(),
                  Text(detail['consistent'] == true
                      ? 'La suma de movimientos coincide con el importe liquidado.'
                      : 'La suma no coincide. Solicita revisión de Finanzas.'),
                  Text(
                      'Total de movimientos: ${money(detail['movementTotal'])}'),
                  Text(
                      '${rows.length} de ${detail['movementCount']} movimientos'),
                  for (final row in rows)
                    Card(
                        child: ListTile(
                            title: Text(
                                '${kind(row['kind'])} · ${money(row['amount'])}'),
                            subtitle: Text(
                                '${localMoment(row['at'])}${row['orderId'] == '00000000-0000-0000-0000-000000000000' ? '' : '\nPedido #${row['orderId'].toString().substring(0, 8)}'}'))),
                  if (detail['nextCursor'] != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => load(more: true),
                        child: const Text('Ver más movimientos')),
                ],
                if (error != null)
                  OutlinedButton(
                      onPressed: busy ? null : () => load(),
                      child: const Text('Reintentar consulta')),
              ])));
}
