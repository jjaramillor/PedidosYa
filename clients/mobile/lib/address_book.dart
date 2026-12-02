import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';

class AddressBook extends StatefulWidget {
  const AddressBook({super.key, required this.api, this.selectedId});
  final DeliveryApi api;
  final String? selectedId;
  @override
  State<AddressBook> createState() => _AddressBookState();
}

class _AddressBookState extends State<AddressBook> {
  List<dynamic> addresses = [];
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await widget.api.call('/addresses');
      if (mounted) setState(() => addresses = List<dynamic>.from(rows));
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No pudimos cargar tus direcciones. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? initial]) async {
    final saved = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => AddressEditor(api: widget.api, initial: initial)));
    if (saved != null && mounted) Navigator.pop(context, saved);
  }

  Future<void> remove(dynamic item) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('¿Eliminar dirección?'),
                content: Text(
                    '${item['label']} · ${item['street']}\nLos pedidos anteriores conservan su destino.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Conservar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Eliminar'))
                ]));
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.call('/addresses/${item['id']}', method: 'DELETE');
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo eliminar la dirección. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && error == null) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Mis direcciones'), actions: [
        IconButton(
            tooltip: 'Actualizar direcciones',
            onPressed: busy ? null : reload,
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        FilledButton.icon(
            onPressed: busy ? null : () => edit(),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Nueva dirección')),
        if (!busy && addresses.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Guarda una dirección para recibir tus pedidos.')),
        for (final item in addresses)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['label'],
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(item['street']),
                        if ((item['reference'] ?? '').toString().isNotEmpty)
                          Text(item['reference']),
                        if (item['id'] == widget.selectedId)
                          const Text('Dirección seleccionada'),
                        Wrap(spacing: 8, children: [
                          TextButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.pop(context, item['id']),
                              child: const Text('Entregar aquí')),
                          TextButton(
                              onPressed: busy
                                  ? null
                                  : () => edit(Map<String, dynamic>.from(item)),
                              child: const Text('Editar')),
                          TextButton(
                              onPressed: busy ? null : () => remove(item),
                              child: const Text('Eliminar')),
                        ])
                      ]))),
      ]));
}

class AddressEditor extends StatefulWidget {
  const AddressEditor(
      {super.key, required this.api, this.initial, this.positionProvider});
  final DeliveryApi api;
  final Map<String, dynamic>? initial;
  final Future<Position> Function()? positionProvider;
  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  final form = GlobalKey<FormState>();
  final label = TextEditingController(),
      street = TextEditingController(),
      reference = TextEditingController();
  final latitude = TextEditingController(), longitude = TextEditingController();
  late final String id = widget.initial?['id'] ?? const Uuid().v4();
  bool busy = false;
  String? error, coverage;
  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      label.text = initial['label'];
      street.text = initial['street'];
      reference.text = initial['reference'] ?? '';
      latitude.text = initial['location']['latitude'].toString();
      longitude.text = initial['location']['longitude'].toString();
    }
    latitude.addListener(clearCoverage);
    longitude.addListener(clearCoverage);
  }

  void clearCoverage() {
    if (mounted) setState(() => coverage = null);
  }

  @override
  void dispose() {
    label.dispose();
    street.dispose();
    reference.dispose();
    latitude.dispose();
    longitude.dispose();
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
    } catch (exception) {
      if (mounted) {
        setState(
            () => error = exception.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> locate() async {
    Position point;
    if (widget.positionProvider != null) {
      point = await widget.positionProvider!();
    } else {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Activa la ubicación o indica el punto manualmente.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception(
            'Puedes indicar el punto manualmente sin dar permiso de ubicación.');
      }
      point = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 15)));
    }
    if (!mounted) return;
    latitude.text = point.latitude.toString();
    longitude.text = point.longitude.toString();
    await checkCoverage();
  }

  Map<String, double> point() {
    final lat = double.tryParse(latitude.text.trim()),
        lon = double.tryParse(longitude.text.trim());
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180) {
      throw Exception('Indica un punto válido o usa tu ubicación actual.');
    }
    return {'latitude': lat, 'longitude': lon};
  }

  Future<void> checkCoverage() async {
    setState(() => coverage = null);
    final result =
        await widget.api.call('/coverage', method: 'POST', body: point());
    if (mounted) setState(() => coverage = result['name'].toString());
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    await checkCoverage();
    if (!mounted) return;
    // The ID is stable across uncertain responses and edits; PUT is an upsert owned by this account.
    await widget.api.call('/addresses/$id', method: 'PUT', body: {
      'label': label.text.trim(),
      'street': street.text.trim(),
      'reference': reference.text.trim(),
      'location': point(),
    });
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(
              widget.initial == null ? 'Nueva dirección' : 'Editar dirección')),
      body: Form(
          key: form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            TextFormField(
                controller: label,
                enabled: !busy,
                maxLength: 50,
                decoration: const InputDecoration(
                    labelText: 'Etiqueta', hintText: 'Casa, trabajo…'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Indica una etiqueta.' : null),
            TextFormField(
                controller: street,
                enabled: !busy,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Dirección'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Indica la dirección.' : null),
            TextFormField(
                controller: reference,
                enabled: !busy,
                maxLength: 500,
                decoration:
                    const InputDecoration(labelText: 'Referencia (opcional)')),
            OutlinedButton.icon(
                onPressed: busy ? null : () => run(locate),
                icon: const Icon(Icons.my_location),
                label: const Text('Usar mi ubicación actual')),
            ExpansionTile(
                title: const Text('Punto de entrega'),
                subtitle: const Text(
                    'Puedes usar coordenadas si no permites el GPS.'),
                initiallyExpanded: widget.initial == null,
                children: [
                  TextField(
                      controller: latitude,
                      enabled: !busy,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Latitud')),
                  TextField(
                      controller: longitude,
                      enabled: !busy,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration: const InputDecoration(labelText: 'Longitud')),
                ]),
            OutlinedButton(
                onPressed: busy ? null : () => run(checkCoverage),
                child: const Text('Comprobar cobertura')),
            if (coverage != null) Text('Cobertura disponible: $coverage'),
            FilledButton(
                onPressed: busy ? null : () => run(save),
                child: const Text('Guardar dirección')),
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Cancelar')),
          ])));
}
