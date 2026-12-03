import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

class SupportInbox extends StatefulWidget {
  const SupportInbox({super.key, required this.api, this.orderId});
  final DeliveryApi api;
  final String? orderId;
  @override
  State<SupportInbox> createState() => _SupportInboxState();
}

class _SupportInboxState extends State<SupportInbox>
    with WidgetsBindingObserver {
  List<dynamic> cases = [];
  dynamic detail;
  String? selectedId, userId, error;
  final message = TextEditingController();
  bool busy = false, foreground = true;
  Timer? timer;
  final labels = const {
    'open': 'Abierta',
    'investigating': 'En investigación',
    'resolved': 'Resuelta',
    'closed': 'Cerrada'
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    run(load);
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (foreground && (ModalRoute.of(context)?.isCurrent ?? false)) run(load);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) run(load);
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    message.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (exception) {
      if (mounted) {
        setState(
            () => error = exception.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    if (selectedId != null) {
      final id = selectedId;
      final result = await widget.api.call('/support/cases/$id');
      if (mounted && selectedId == id) detail = result;
    } else {
      userId ??= (await widget.api.call('/identity/me'))['id'];
      final rows = await widget.api.call('/support/cases') as List<dynamic>;
      if (mounted) {
        cases = rows
            .where((item) =>
                item['openedBy'] == userId &&
                (widget.orderId == null || item['orderId'] == widget.orderId))
            .toList();
      }
    }
  }

  Future<void> open(String id) async {
    selectedId = id;
    detail = null;
    message.clear();
    await load();
  }

  Future<void> send() async {
    final text = message.text.trim();
    if (text.isEmpty || text.length > 3000) {
      throw Exception('Escribe un mensaje de hasta 3000 caracteres.');
    }
    try {
      await widget.api.call('/support/cases/$selectedId/notes',
          method: 'POST', body: {'message': text});
    } catch (_) {
      try {
        await load();
      } catch (_) {/* Preserve the uncertain send message. */}
      throw Exception(
          'No pudimos confirmar el envío. Revisa la conversación antes de reenviar.');
    }
    message.clear();
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: const Text('Mis solicitudes de ayuda'),
          leading: selectedId == null
              ? null
              : IconButton(
                  tooltip: 'Volver a solicitudes',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: busy
                      ? null
                      : () => run(() async {
                            selectedId = null;
                            detail = null;
                            message.clear();
                            await load();
                          })),
          actions: [
            IconButton(
                tooltip: 'Actualizar ayuda',
                onPressed: busy ? null : () => run(load),
                icon: const Icon(Icons.refresh))
          ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (selectedId == null) ...[
          if (!busy && cases.isEmpty)
            const Text('No tienes solicitudes de ayuda para mostrar.'),
          for (final item in cases)
            Card(
                child: ListTile(
                    title: Text(item['subject']),
                    subtitle: Text(labels[item['state']] ?? item['state']),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => run(() => open(item['id'])))),
        ],
        if (detail != null) ...[
          Text(detail['case']['subject'],
              style: Theme.of(context).textTheme.titleLarge),
          Text(labels[detail['case']['state']] ?? detail['case']['state']),
          Text(detail['description']),
          if ((detail['resolution'] ?? '').toString().trim().isNotEmpty)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child:
                        Text('Respuesta de soporte: ${detail['resolution']}'))),
          for (final note in detail['notes'])
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(note['actor'] == userId ? 'Tú' : 'Soporte'),
                          Text(note['message']),
                          Text(localMoment(note['at'])),
                        ]))),
          if (['open', 'investigating'].contains(detail['case']['state'])) ...[
            TextField(
                controller: message,
                enabled: !busy,
                maxLength: 3000,
                minLines: 2,
                maxLines: 5,
                decoration:
                    const InputDecoration(labelText: 'Mensaje para soporte')),
            FilledButton(
                onPressed: busy ? null : () => run(send),
                child: const Text('Enviar mensaje')),
          ] else
            const Text(
                'Esta solicitud ya está resuelta. La conversación permanece disponible para consulta.'),
        ],
      ]));
}
