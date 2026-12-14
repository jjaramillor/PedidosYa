import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';
import 'product_details.dart';

class OrderAftercare extends StatefulWidget {
  const OrderAftercare({super.key, required this.api, required this.order});
  final DeliveryApi api;
  final Map<String, dynamic> order;
  @override
  State<OrderAftercare> createState() => _OrderAftercareState();
}

class _OrderAftercareState extends State<OrderAftercare> {
  dynamic payment, rating;
  bool busy = false,
      ratingLoaded = false,
      ratingUncertain = false,
      cartUncertain = false;
  String? error, paymentError, ratingError;
  int merchantStars = 0, courierStars = 0;
  final comment = TextEditingController();
  dynamic get quote => widget.order['quote'];
  String get path => '/orders/${widget.order['id']}';
  String money(dynamic value) =>
      '${quote['currency'] ?? 'PEN'} ${(value / 100).toStringAsFixed(2)}';
  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    paymentError = null;
    try {
      payment = await widget.api.call('$path/payment');
    } catch (_) {
      payment = null;
      paymentError = 'No pudimos consultar el pago. Actualiza para reintentar.';
    }
    ratingLoaded = false;
    ratingError = null;
    try {
      rating = await widget.api.call('$path/rating');
      ratingLoaded = true;
      ratingUncertain = false;
    } catch (_) {
      ratingError =
          'No pudimos consultar tu valoración. Actualiza antes de enviar.';
    }
  }

  Future<void> saveRating() async {
    if (!ratingLoaded ||
        ratingUncertain ||
        rating != null ||
        merchantStars == 0 ||
        courierStars == 0) return;
    try {
      await widget.api
          .call('$path/rating', method: 'POST', retry: false, body: {
        'merchantStars': merchantStars,
        'courierStars': courierStars,
        'comment': comment.text.trim()
      });
    } catch (e) {
      ratingUncertain = true;
      try {
        rating = await widget.api.call('$path/rating');
        ratingUncertain = false;
      } catch (_) {}
      if (rating == null) rethrow;
      return;
    }
    // Read what was actually stored: a concurrent request may have won.
    ratingUncertain = true;
    rating = await widget.api.call('$path/rating');
    ratingUncertain = false;
  }

  Future<void> repeat() async {
    if (cartUncertain) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('¿Repetir este pedido?'),
                content: const Text(
                    'Reemplazará tu carrito guardado. Se comprobarán productos y opciones actuales. Precios, cobertura y promociones se recalculan antes del pago.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Reemplazar carrito'))
                ]));
    if (confirmed != true || !mounted) return;
    await run(() async {
      final catalogue = await widget.api
          .call('/catalog/branches/${widget.order['branchId']}');
      final products = List<Map<String, dynamic>>.from(catalogue['products']);
      final lines = <Map<String, dynamic>>[];
      final totals = <String, int>{};
      for (final item in quote['lines']) {
        final id = item['productId'] as String;
        final product = products.where((p) => p['id'] == id).firstOrNull;
        final ids = [
          for (final option in item['modifiers']) option['id'] as String
        ];
        totals[id] = (totals[id] ?? 0) + (item['quantity'] as int);
        if (product == null ||
            product['available'] != true ||
            totals[id]! > product['stock'] ||
            productSelectionError(product, ids) != null) {
          throw Exception(
              'No se puede repetir: revisa ${item['name']} en el catálogo actual. Tu carrito no se cambió.');
        }
        lines.add({
          'productId': id,
          'quantity': item['quantity'],
          'modifierIds': ids
        });
      }
      try {
        await widget.api.call('/cart',
            method: 'PUT',
            retry: false,
            body: {'branchId': widget.order['branchId'], 'lines': lines});
      } catch (e) {
        if (e is! DeliveryApiException || e.statusCode >= 500) {
          cartUncertain = true;
        }
        rethrow;
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  Widget stars(String label, int value, void Function(int) select) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label),
        Wrap(children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
                tooltip: '$label: $i estrellas',
                onPressed: busy ? null : () => setState(() => select(i)),
                icon: Icon(i <= value ? Icons.star : Icons.star_border))
        ])
      ]);
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Detalle y poscompra'), actions: [
        IconButton(
            tooltip: 'Actualizar pago y valoración',
            onPressed: busy ? null : () => run(load),
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        Text(quote['branch']['name'],
            style: Theme.of(context).textTheme.titleLarge),
        Text('Pedido ${widget.order['id']}'),
        Text(localMoment(widget.order['createdAt'])),
        Text('Destino: ${quote['address']['street']}'),
        const Divider(),
        const Text('Detalle del pedido'),
        for (final line in quote['lines'])
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${line['quantity']} × ${line['name']}'),
              subtitle: Text([
                for (final option in line['modifiers']) option['name']
              ].join(', ')),
              trailing: Text(money(line['quantity'] * line['unitPrice']))),
        for (final entry in const {
          'subtotal': 'Subtotal',
          'discount': 'Descuento',
          'delivery': 'Envío',
          'service': 'Servicio',
          'tax': 'Impuestos',
          'tip': 'Propina',
          'total': 'Total'
        }.entries)
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(entry.value),
              trailing: Text(
                  '${entry.key == 'discount' ? '−' : ''}${money(quote[entry.key])}')),
        const Text(
            'Importes del pedido original. No es un comprobante tributario.'),
        const Divider(),
        const Text('Pago y reembolsos'),
        if (paymentError != null) Text(paymentError!),
        if (payment != null) ...[
          Text(
              'Método: ${payment['method'] == 'cash' ? 'Efectivo' : payment['method'] == 'card' ? 'Tarjeta' : payment['method'].toString().toUpperCase()}'),
          Text('Estado: ${const {
                'pending': 'Pendiente',
                'authorized': 'Autorizado',
                'captured': 'Cobrado',
                'cancelled': 'Cancelado',
                'refunded': 'Reembolsado',
                'failed': 'Fallido',
                'rejected': 'Rechazado',
                'awaiting_verification': 'Pendiente de verificación',
                'refund_pending': 'Devolución pendiente',
                'expired': 'Vencido'
              }[payment['state']] ?? payment['state']}'),
          Text('Importe: ${money(payment['amount'])}'),
          Text('Cobrado: ${money(payment['captured'])}'),
          Text('Reembolsado: ${money(payment['refunded'])}'),
          const Text('El estado registrado no confirma el abono en tu banco.')
        ],
        const Divider(),
        const Text('Tu valoración'),
        if (ratingError != null) Text(ratingError!),
        if (rating != null) ...[
          Text('Restaurante: ${rating['merchantStars']}/5'),
          Text('Repartidor: ${rating['courierStars']}/5'),
          Text(rating['comment']),
          Text(localMoment(rating['createdAt'])),
          const Text('Valoración guardada. No se puede modificar.')
        ] else if (ratingLoaded &&
            ['delivered', 'closed'].contains(widget.order['state'])) ...[
          stars('Restaurante', merchantStars, (v) => merchantStars = v),
          stars('Repartidor', courierStars, (v) => courierStars = v),
          TextField(
              controller: comment,
              maxLength: 1000,
              maxLines: 3,
              decoration:
                  const InputDecoration(labelText: 'Comentario opcional')),
          if (ratingUncertain)
            const Text(
                'Envío sin confirmar. Actualiza para comprobar antes de volver a enviar.'),
          FilledButton(
              onPressed: busy ||
                      ratingUncertain ||
                      merchantStars == 0 ||
                      courierStars == 0
                  ? null
                  : () => run(saveRating),
              child: const Text('Enviar valoración'))
        ] else if (ratingLoaded)
          const Text('Podrás valorar cuando se entregue el pedido.'),
        const Divider(),
        if (cartUncertain) ...[
          const Text(
              'No pudimos confirmar el cambio del carrito. Consulta el guardado antes de continuar.'),
          OutlinedButton(
              onPressed: busy ? null : () => Navigator.pop(context, true),
              child: const Text('Consultar carrito guardado'))
        ] else
          OutlinedButton(
              onPressed: busy ? null : repeat,
              child: const Text('Repetir pedido')),
      ]));
}
