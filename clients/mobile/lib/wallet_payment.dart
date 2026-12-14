import 'package:flutter/material.dart';
import 'dart:async';
import 'api.dart';
import 'presentation.dart';

class WalletPayment extends StatefulWidget {
  const WalletPayment({super.key, required this.api, required this.orderId});
  final DeliveryApi api;
  final String orderId;
  @override
  State<WalletPayment> createState() => _WalletPaymentState();
}

class _WalletPaymentState extends State<WalletPayment> {
  Timer? expiry;
  final labels = const {
    'awaiting_verification': 'Pendiente de verificación',
    'captured': 'Pago verificado',
    'refund_pending': 'Devolución pendiente',
    'refunded': 'Devuelto',
    'cancelled': 'Cancelado',
    'expired': 'Vencido',
    'rejected': 'Rechazado'
  };
  dynamic data;
  bool busy = false;
  String? error;
  final reference = TextEditingController();
  @override
  void initState() {
    super.initState();
    load();
    expiry = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    reference.dispose();
    expiry?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      data = await widget.api.call('/orders/${widget.orderId}/manual-payment');
    } catch (_) {
      data = null;
      error =
          'Pago no disponible todavía o sin conexión. Actualiza antes de transferir.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> report() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.call('/orders/${widget.orderId}/manual-payment/report',
          method: 'PUT',
          body: {'message': reference.text.trim()},
          retry: false);
      data = await widget.api.call('/orders/${widget.orderId}/manual-payment');
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expires = DateTime.tryParse(data?['expiresAt']?.toString() ?? '');
    final canPay = data?['orderState'] == 'payment_pending' &&
        data?['payment']['state'] == 'awaiting_verification' &&
        expires != null &&
        expires.isAfter(widget.api.serverNow);
    return Scaffold(
        appBar: AppBar(title: const Text('Pago Yape / Plin')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          OutlinedButton(
              onPressed: busy ? null : load,
              child: const Text('Actualizar pago pendiente')),
          if (data != null) ...[
            Text(
                'Estado: ${labels[data['payment']['state']] ?? data['payment']['state']}'),
            Text(
                'Total: PEN ${(data['payment']['amount'] / 100).toStringAsFixed(2)}'),
            if (canPay) ...[
              Text(
                  'Titular de la plataforma: ${data['destination']['holder']}'),
              Text('Cuenta/número: ${data['destination']['account']}'),
              Text('Límite de verificación: ${localMoment(data['expiresAt'])}'),
              if (data['customerReference'] == null)
                Image.network(data['destination']['qrUrl'],
                    height: 260,
                    errorBuilder: (_, __, ___) => const Text(
                        'No se pudo cargar el QR. No transfieras sin comprobar el destino.')),
              const Text(
                  'Comprueba titular e importe exacto. Si ya pagaste, no vuelvas a transferir al actualizar o reabrir.'),
              if (data['customerReference'] != null)
                Text(
                    'Referencia reportada: ${data['customerReference']}. Esperando verificación; no pagues de nuevo.')
              else ...[
                TextField(
                    controller: reference,
                    maxLength: 100,
                    enabled: !busy,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Referencia de tu transferencia')),
                FilledButton(
                    onPressed:
                        busy || reference.text.trim().isEmpty ? null : report,
                    child: const Text('Reportar transferencia realizada'))
              ],
              const Text(
                  'Este reporte no confirma el abono. Un operador verificará la cuenta antes de enviar el pedido al restaurante.'),
            ] else
              const Text(
                  'No realices otra transferencia. Si pagaste y está vencido o cancelado, contacta con soporte para revisar el abono y devolución.'),
          ]
        ]));
  }
}
