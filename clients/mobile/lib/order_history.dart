import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

class OrderHistory extends StatefulWidget {
  const OrderHistory({super.key, required this.api, required this.orderId});
  final DeliveryApi api;
  final String orderId;
  @override
  State<OrderHistory> createState() => _OrderHistoryState();
}

class _OrderHistoryState extends State<OrderHistory> {
  List<dynamic> events = [];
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
      final result =
          await widget.api.call('/orders/${widget.orderId}/timeline');
      if (mounted) events = List<dynamic>.from(result);
    } catch (_) {
      if (mounted) error = 'No pudimos cargar el historial. Reintenta.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Historial del pedido'), actions: [
        IconButton(
            tooltip: 'Actualizar historial',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        for (final event in events)
          ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text(deliveryStateLabel(event['to'])),
              subtitle: Text('${localMoment(event['at'])}\n${event['reason']}'),
              isThreeLine: true),
        if (!busy && error == null && events.isEmpty)
          const Text('Todavía no hay cambios de estado registrados.'),
      ]));
}
