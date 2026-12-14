import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';
import 'order_history.dart';

class CourierHistory extends StatefulWidget {
  const CourierHistory({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<CourierHistory> createState() => _CourierHistoryState();
}

class _CourierHistoryState extends State<CourierHistory> {
  final rows = <dynamic>[];
  String? nextAt, nextId, error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load(true);
  }

  Future<void> load(bool reset) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final query = Uri(queryParameters: {
        'limit': '20',
        if (!reset && nextId != null) ...{
          'beforeId': nextId!,
          'beforeAt': nextAt!
        }
      }).query;
      final result = await widget.api.call('/couriers/history?$query');
      if (!mounted) return;
      if (reset) rows.clear();
      final ids = rows.map((r) => r['orderId']).toSet();
      rows.addAll(
          (result['items'] as List).where((r) => ids.add(r['orderId'])));
      nextAt = result['nextAt'];
      nextId = result['nextId'];
    } catch (_) {
      error = 'No pudimos cargar el historial. Puedes reintentar.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Entregas finalizadas'), actions: [
        IconButton(
            tooltip: 'Actualizar entregas finalizadas',
            onPressed: busy ? null : () => load(true),
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (!busy && rows.isEmpty && error == null)
          const Text('Aún no tienes entregas finalizadas.'),
        for (final row in rows)
          ListTile(
              title: Text('Pedido ${row['orderId']}'),
              subtitle: Text(
                  '${deliveryStateLabel(row['state'])} · ${localMoment(row['updatedAt'])}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => CourierDeliveryRecord(
                          api: widget.api, orderId: row['orderId'])))),
        if (nextId != null)
          OutlinedButton(
              onPressed: busy ? null : () => load(false),
              child: const Text('Cargar más entregas')),
        if (error != null && rows.isEmpty)
          OutlinedButton(
              onPressed: busy ? null : () => load(true),
              child: const Text('Reintentar historial')),
      ]));
}

class CourierDeliveryRecord extends StatefulWidget {
  const CourierDeliveryRecord(
      {super.key, required this.api, required this.orderId});
  final DeliveryApi api;
  final String orderId;
  @override
  State<CourierDeliveryRecord> createState() => _CourierDeliveryRecordState();
}

class _CourierDeliveryRecordState extends State<CourierDeliveryRecord> {
  dynamic order;
  bool busy = false;
  String? error;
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
      order = await widget.api.call('/orders/${widget.orderId}');
    } catch (_) {
      order = null;
      error = 'No pudimos consultar esta entrega o ya no tienes acceso.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Registro de entrega')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!),
          OutlinedButton(
              onPressed: busy ? null : load,
              child: const Text('Reintentar detalle'))
        ],
        if (order != null) ...[
          Text(order['quote']['branch']['name']),
          Text(deliveryStateLabel(order['state'])),
          Text('Pedido ${widget.orderId}'),
          Text(localMoment(order['createdAt'])),
          for (final line in order['quote']['lines'])
            ListTile(
                title: Text('${line['quantity']} × ${line['name']}'),
                subtitle: Text([
                  for (final option in line['modifiers']) option['name']
                ].join(', '))),
          Text(
              'Total del pedido: ${order['quote']['currency']} ${(order['quote']['total'] / 100).toStringAsFixed(2)}'),
          Text(
              'Método: ${order['method'] == 'cash' ? 'Efectivo' : order['method'] == 'card' ? 'Tarjeta' : order['method'].toString().toUpperCase()}'),
          const Text(
              'Registro de solo lectura. El total del pedido no es tu ganancia.'),
          OutlinedButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => OrderHistory(
                          api: widget.api, orderId: widget.orderId))),
              child: const Text('Consultar historial de estados')),
        ]
      ]));
}
