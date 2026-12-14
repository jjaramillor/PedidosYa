import 'package:flutter/material.dart';
import 'api.dart';
import 'support_inbox.dart';
import 'presentation.dart';
import 'account_privacy.dart';

class AccountButton extends StatelessWidget {
  const AccountButton({super.key, required this.api});
  final DeliveryApi api;
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: 'Mi cuenta',
      icon: const Icon(Icons.person_outline),
      onPressed: () => Navigator.push(context,
          MaterialPageRoute<void>(builder: (_) => AccountPage(api: api))));
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final name = TextEditingController();
  dynamic profile;
  bool busy = false;
  String? error, notice;
  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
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
    final result = await widget.api.call('/identity/me');
    if (!mounted) return;
    profile = result;
    name.text = result['displayName'];
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || name.text.trim().length > 100) {
      throw Exception('Indica un nombre de hasta 100 caracteres.');
    }
    await widget.api.call('/identity/account',
        method: 'PATCH', body: {'displayName': name.text.trim()});
    await load();
    notice = 'Nombre actualizado.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Mi cuenta')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (notice != null) Text(notice!),
        if (profile != null) ...[
          Text(profile['email'].toString()),
          TextField(
              controller: name,
              enabled: !busy,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Nombre')),
          FilledButton(
              onPressed: busy ? null : () => run(save),
              child: const Text('Guardar nombre')),
        ],
        ListTile(
            title: const Text('Sesiones y dispositivos'),
            subtitle: const Text('Consulta y cierra otras sesiones activas.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => SessionsPage(api: widget.api)))),
        ListTile(
            title: const Text('Privacidad y seguridad'),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => AccountPrivacy(api: widget.api)))),
        ListTile(
            title: const Text('Mis solicitudes de ayuda'),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => SupportInbox(api: widget.api)))),
      ]));
}

class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  List<dynamic> sessions = [];
  String? currentId, error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) {
        setState(
            () => error = 'No pudimos actualizar las sesiones. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    final current = await widget.api.call('/identity/session');
    final rows = await widget.api.call('/identity/sessions');
    if (!mounted) return;
    currentId = current['sessionId'];
    sessions = List<dynamic>.from(rows);
  }

  Future<void> revoke(dynamic session) async {
    if (session['id'] == currentId) return;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('¿Cerrar esta sesión?'),
                content: Text(session['deviceName'].toString()),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Conservar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Cerrar sesión'))
                ]));
    if (accepted != true || !mounted) return;
    await run(() async {
      await widget.api
          .call('/identity/sessions/${session['id']}', method: 'DELETE');
      await load();
    });
  }

  bool active(dynamic session) {
    final expires = DateTime.tryParse(session['expiresAt'].toString());
    return session['revokedAt'] == null &&
        expires != null &&
        expires.isAfter(widget.api.serverNow);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Sesiones y dispositivos'), actions: [
        IconButton(
            tooltip: 'Actualizar sesiones',
            onPressed: busy ? null : () => run(load),
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const Text(
            'Para cerrar este dispositivo usa Cerrar sesión en la pantalla principal.'),
        for (final session in sessions)
          Card(
              child: ListTile(
                  title: Text(session['deviceName'].toString()),
                  subtitle: Text(
                      '${session['id'] == currentId ? 'Este dispositivo' : active(session) ? 'Activa' : 'Cerrada o vencida'}\nInicio: ${localMoment(session['createdAt'])}'),
                  trailing: session['id'] != currentId && active(session)
                      ? TextButton(
                          onPressed: busy ? null : () => revoke(session),
                          child: const Text('Cerrar'))
                      : null)),
        if (!busy && error == null && sessions.isEmpty)
          const Text('No hay sesiones para mostrar.'),
      ]));
}
