import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';

class NotificationButton extends StatelessWidget {
  const NotificationButton({super.key, required this.api});
  final DeliveryApi api;
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: 'Notificaciones',
      icon: const Icon(Icons.notifications_outlined),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => NotificationInbox(api: api))));
}

class NotificationInbox extends StatefulWidget {
  const NotificationInbox({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<NotificationInbox> createState() => _NotificationInboxState();
}

class _NotificationInboxState extends State<NotificationInbox>
    with WidgetsBindingObserver {
  List<dynamic> items = [];
  bool busy = false, unreadOnly = false, foreground = true;
  String? error;
  Timer? timer;
  int get unread => items.where((item) => item['read'] != true).length;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (foreground && (ModalRoute.of(context)?.isCurrent ?? false)) {
        unawaited(refresh());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) unawaited(refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      final rows = await widget.api.call('/notifications');
      if (mounted) {
        setState(() {
          items = List<dynamic>.from(rows);
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No pudimos actualizar los avisos. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> markRead(List<dynamic> rows) async {
    if (busy || rows.isEmpty) return;
    final ids = rows.map((item) => item['id']).toSet();
    setState(() => busy = true);
    try {
      await widget.api.call('/notifications/read',
          method: 'POST', body: {'ids': ids.toList()});
      if (mounted) {
        setState(() {
          items = items
              .map((item) => ids.contains(item['id'])
                  ? {...Map<String, dynamic>.from(item), 'read': true}
                  : item)
              .toList();
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo guardar la lectura. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String dateLabel(dynamic value) {
    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final visible = unreadOnly
        ? items.where((item) => item['read'] != true).toList()
        : items;
    return Scaffold(
        appBar: AppBar(title: const Text('Notificaciones'), actions: [
          IconButton(
              tooltip: 'Actualizar avisos',
              onPressed: busy ? null : refresh,
              icon: const Icon(Icons.refresh)),
        ]),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
              padding: const EdgeInsets.all(16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (busy) const LinearProgressIndicator(),
                const Text(
                    'Últimos 100 avisos de tus pedidos. Se actualizan cada 20 segundos mientras esta pantalla está abierta.'),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
                Wrap(spacing: 8, children: [
                  ChoiceChip(
                      label: const Text('Todos'),
                      selected: !unreadOnly,
                      onSelected: (_) => setState(() => unreadOnly = false)),
                  ChoiceChip(
                      label: Text('Sin leer ($unread)'),
                      selected: unreadOnly,
                      onSelected: (_) => setState(() => unreadOnly = true)),
                ]),
                OutlinedButton(
                    onPressed: busy || unread == 0
                        ? null
                        : () => markRead(items
                            .where((item) => item['read'] != true)
                            .toList()),
                    child: const Text('Marcar estos avisos como leídos')),
                if (!busy && visible.isEmpty)
                  Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(unreadOnly
                          ? 'No tienes avisos sin leer.'
                          : 'Tus novedades de pedidos aparecerán aquí.')),
                for (final item in visible)
                  Card(
                      color: item['read'] == true
                          ? null
                          : Theme.of(context).colorScheme.secondaryContainer,
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item['title'].toString(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 8),
                                Text(item['body'].toString()),
                                const SizedBox(height: 8),
                                Text(dateLabel(item['createdAt'])),
                                Text(item['read'] == true
                                    ? 'Leída'
                                    : 'Sin leer'),
                                if (item['read'] != true)
                                  TextButton(
                                      onPressed:
                                          busy ? null : () => markRead([item]),
                                      child: const Text('Marcar leída')),
                              ]))),
              ]),
        ));
  }
}
