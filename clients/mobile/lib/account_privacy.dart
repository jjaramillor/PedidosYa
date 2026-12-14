import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

class AccountPrivacy extends StatefulWidget {
  const AccountPrivacy({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<AccountPrivacy> createState() => _AccountPrivacyState();
}

class _AccountPrivacyState extends State<AccountPrivacy> {
  bool busy = false, marketing = false;
  dynamic policies;
  List<dynamic> history = [];
  String withdrawKind = 'privacy';
  String? error, notice;
  final withdrawal = TextEditingController(), closure = TextEditingController();
  final labels = const {
    'terms': 'Términos del servicio',
    'privacy': 'Privacidad',
    'marketing': 'Comunicaciones comerciales'
  };
  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    withdrawal.dispose();
    closure.dispose();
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
    final versions = await widget.api.call('/identity/policies');
    final rows = await widget.api.call('/identity/consents') as List<dynamic>;
    if (!mounted) return;
    policies = versions;
    history = rows;
    marketing = rows
            .where((row) => row['kind'] == 'marketing')
            .firstOrNull?['accepted'] ==
        true;
  }

  Future<void> saveMarketing() async {
    await widget.api.call('/identity/consents', method: 'PUT', body: {
      'kind': 'marketing',
      'version': policies['marketingVersion'],
      'accepted': marketing
    });
    await load();
    notice = 'Preferencia de comunicaciones guardada.';
  }

  Future<bool> confirm(String title, String description, String button) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: Text(title),
                  content: Text(description),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(button)),
                  ])) ??
      false;
  Future<void> endSessions(
      String path, String method, Object? body, String successMessage) async {
    try {
      await widget.api.call(path, method: method, body: body, retry: false);
    } catch (exception) {
      if (exception is DeliveryApiException && exception.statusCode == 401) {
        await widget.api.forgetSession(
            message:
                'La sesión no permite confirmar la solicitud. Ingresa de nuevo para verificar el estado.');
        return;
      }
      if (exception is DeliveryApiException &&
          exception.statusCode >= 400 &&
          exception.statusCode < 500) rethrow;
      // Do not replay an action whose response may have been lost after revocation.
      await widget.api.forgetSession(
          message:
              'No pudimos confirmar la solicitud. Se cerró este dispositivo; verifica el estado al intentar acceder de nuevo.');
      return;
    }
    await widget.api.forgetSession(message: successMessage);
  }

  Future<void> logoutAll() async {
    if (!await confirm(
        '¿Cerrar todas las sesiones?',
        'Se cerrarán los dispositivos conectados, incluido este móvil. Tendrás que ingresar de nuevo.',
        'Cerrar todas')) return;
    if (!mounted) return;
    await run(() => endSessions('/identity/logout-all', 'POST', {},
        'Se cerraron todas tus sesiones. Ingresa de nuevo para continuar.'));
  }

  Future<void> withdraw() async {
    if (withdrawal.text.trim() != 'RETIRAR' || policies == null) return;
    final kind = withdrawKind;
    final version =
        policies[kind == 'terms' ? 'termsVersion' : 'privacyVersion'];
    if (!await confirm(
        '¿Retirar ${labels[kind]}?',
        'Este consentimiento es necesario para usar el servicio. La cuenta quedará desactivada y se cerrarán sus sesiones.',
        'Confirmar retiro')) return;
    if (!mounted) return;
    await run(() => endSessions(
        '/identity/consents',
        'PUT',
        {'kind': kind, 'version': version, 'accepted': false},
        'Consentimiento retirado. Tu cuenta quedó desactivada y tus sesiones se cerraron.'));
  }

  Future<void> closeAccount() async {
    if (closure.text.trim() != 'CERRAR') return;
    if (!await confirm(
        '¿Cerrar tu cuenta?',
        'Se anonimizará tu perfil y se cerrarán tus sesiones. El historial operativo del sistema no se elimina con esta acción.',
        'Confirmar cierre')) return;
    if (!mounted) return;
    await run(() => endSessions('/identity/account', 'DELETE', null,
        'Tu cuenta se cerró y el perfil se anonimizó.'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Privacidad y seguridad'), actions: [
        IconButton(
            tooltip: 'Actualizar privacidad',
            onPressed: busy ? null : () => run(load),
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (notice != null) Text(notice!),
        if (policies != null) ...[
          SwitchListTile(
              title: const Text('Recibir comunicaciones comerciales'),
              subtitle: const Text(
                  'Esta preferencia es opcional y no cierra tu cuenta.'),
              value: marketing,
              onChanged:
                  busy ? null : (value) => setState(() => marketing = value)),
          FilledButton(
              onPressed: busy ? null : () => run(saveMarketing),
              child: const Text('Guardar preferencia')),
          ExpansionTile(
              title: const Text('Historial de consentimientos'),
              subtitle: const Text('Últimos 100 registros'),
              children: [
                for (final record in history)
                  ListTile(
                      title: Text(labels[record['kind']] ?? record['kind']),
                      subtitle: Text(
                          'Versión ${record['version']} · ${record['accepted'] == true ? 'Aceptado' : 'Retirado'}\n${localMoment(record['recordedAt'])}')),
                if (history.isEmpty)
                  const Text('No hay registros para mostrar.'),
              ]),
        ],
        const Divider(),
        OutlinedButton(
            onPressed: busy ? null : logoutAll,
            child: const Text('Cerrar todas las sesiones')),
        if (policies != null)
          ExpansionTile(
              title: const Text('Retirar consentimiento obligatorio'),
              children: [
                const Text(
                    'Retirar términos o privacidad desactiva la cuenta. Escribe RETIRAR y confirma para continuar.'),
                DropdownButton<String>(
                    value: withdrawKind,
                    items: const [
                      DropdownMenuItem(
                          value: 'privacy', child: Text('Privacidad')),
                      DropdownMenuItem(
                          value: 'terms', child: Text('Términos del servicio'))
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() {
                              withdrawKind = value!;
                              withdrawal.clear();
                            })),
                TextField(
                    controller: withdrawal,
                    enabled: !busy,
                    decoration:
                        const InputDecoration(labelText: 'Escribe RETIRAR'),
                    onChanged: (_) => setState(() {})),
                OutlinedButton(
                    onPressed: busy || withdrawal.text.trim() != 'RETIRAR'
                        ? null
                        : withdraw,
                    child: const Text('Retirar consentimiento')),
              ]),
        ExpansionTile(title: const Text('Cerrar cuenta'), children: [
          const Text(
              'Tu perfil se anonimizará. Escribe CERRAR y revisa la confirmación final.'),
          TextField(
              controller: closure,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'Escribe CERRAR'),
              onChanged: (_) => setState(() {})),
          OutlinedButton(
              onPressed:
                  busy || closure.text.trim() != 'CERRAR' ? null : closeAccount,
              child: const Text('Cerrar mi cuenta')),
        ]),
      ]));
}
