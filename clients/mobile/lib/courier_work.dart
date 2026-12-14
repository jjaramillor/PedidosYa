import 'package:flutter/material.dart';
import 'api.dart';
import 'presentation.dart';

class CourierWork extends StatefulWidget {
  const CourierWork({super.key, required this.api, required this.locate});
  final DeliveryApi api;
  final Future<Map<String, double>> Function() locate;
  @override
  State<CourierWork> createState() => _CourierWorkState();
}

class _CourierWorkState extends State<CourierWork> {
  dynamic profile;
  bool busy = false;
  String? error, zoneName, namedZoneId;
  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> load() async {
    profile = (await widget.api.call('/couriers/profile'))['profile'];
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
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> updatePosition() async {
    final location = await widget.locate();
    final zone =
        await widget.api.call('/coverage', method: 'POST', body: location);
    // Do not claim the write succeeded if its response is uncertain.
    try {
      await widget.api.call('/couriers/availability',
          method: 'PUT',
          retry: false,
          body: {
            'available': true,
            'zoneId': zone['zoneId'],
            'location': location
          });
    } catch (_) {
      profile = null;
      rethrow;
    }
    zoneName = zone['name'];
    namedZoneId = zone['zoneId'];
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final at = DateTime.tryParse(profile?['locatedAt']?.toString() ?? '');
    final fresh = at != null &&
        !at.isAfter(widget.api.serverNow) &&
        widget.api.serverNow.difference(at).inSeconds < 120;
    return Scaffold(
        appBar: AppBar(title: const Text('Zona y disponibilidad'), actions: [
          IconButton(
              tooltip: 'Actualizar jornada',
              onPressed: busy ? null : () => run(load),
              icon: const Icon(Icons.refresh))
        ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (profile == null && !busy)
            const Text('Actualiza para consultar tu estado de jornada.'),
          if (profile != null) ...[
            Text(profile['available'] == true
                ? 'Recibiendo ofertas'
                : 'Ofertas pausadas'),
            Text('Zona registrada: ${profile['zoneId'] ?? 'Sin zona'}'),
            if (zoneName != null && namedZoneId == profile['zoneId'])
              Text('Cobertura comprobada: $zoneName'),
            if (profile['location'] != null)
              Text(
                  'Posición registrada: ${profile['location']['latitude']}, ${profile['location']['longitude']}'),
            if (at != null)
              Text('Última posición: ${localMoment(profile['locatedAt'])}'),
            Text(fresh
                ? 'Posición reciente'
                : 'Actualiza tu posición para poder recibir nuevas asignaciones.'),
            if (profile['status'] == 'approved')
              FilledButton(
                  onPressed: busy ? null : () => run(updatePosition),
                  child: Text(profile['available'] == true
                      ? 'Actualizar posición y zona'
                      : 'Activar con mi ubicación actual')),
          ],
          OutlinedButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                        try {
                          await widget.api.call('/couriers/pause',
                              method: 'POST', body: {}, retry: false);
                        } catch (_) {
                          profile = null;
                          rethrow;
                        }
                        await load();
                      }),
              child: const Text('Pausar ofertas sin GPS')),
          const Text(
              'Pausar impide nuevas asignaciones. No cancela ofertas ya recibidas ni entregas aceptadas. La posición de jornada no sustituye el seguimiento de una entrega.'),
        ]));
  }
}
