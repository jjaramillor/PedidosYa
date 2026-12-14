import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import 'api.dart';
import 'offers.dart';
import 'customer.dart';
import 'presentation.dart';
import 'notifications.dart';
import 'account.dart';
import 'order_history.dart';
import 'settlement_details.dart';
import 'courier_work.dart';
import 'courier_history.dart';
import 'earnings_movements.dart';
import 'otp_flow.dart';

void main() => runApp(const DeliveryApp());

class DeliveryApp extends StatelessWidget {
  const DeliveryApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'Delivery', theme: deliveryTheme(), home: const CourierHome());
}

class CourierHome extends StatefulWidget {
  const CourierHome(
      {super.key,
      this.api,
      this.now,
      this.positionProvider,
      this.positionStreamProvider,
      this.photoProvider});
  final DeliveryApi? api;
  final DateTime Function()? now;
  final Future<Position> Function()? positionProvider;
  final Stream<Position> Function()? positionStreamProvider;
  final Future<String?> Function(ImageSource)? photoProvider;
  @override
  State<CourierHome> createState() => _CourierHomeState();
}

class _CourierHomeState extends State<CourierHome> with WidgetsBindingObserver {
  late final api = widget.api ??
      DeliveryApi(
          baseUrl: const String.fromEnvironment('API_URL',
              defaultValue: 'https://localhost:8080'));
  DateTime get now => widget.now?.call() ?? api.serverNow;
  final scroll = ScrollController();
  final email = TextEditingController();
  final code = TextEditingController();
  final pin = TextEditingController();
  final reason = TextEditingController();
  String? challenge;
  String? otpEmail, otpPath;
  DateTime? otpExpires;
  Map<String, dynamic>? otpRequest;
  late final otpCooldown = OtpCooldown(() => now);
  int get otpSeconds {
    final remaining = otpExpires?.difference(now).inMilliseconds ?? 0;
    return remaining <= 0 ? 0 : (remaining / 1000).ceil();
  }

  void changeOtpEmail() {
    setState(() {
      challenge = null;
      otpExpires = null;
      otpEmail = null;
      otpRequest = null;
      otpPath = null;
      code.clear();
      error = null;
      acceptedPolicies = false;
    });
  }

  bool authenticated = false;
  int destination = 0;
  bool busy = false;
  String? error;
  String? sessionNotice;
  void sessionEnded(String message) {
    if (!mounted) return;
    stopTracking();
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      authenticated = false;
      available = false;
      order = null;
      fulfillment = null;
      offers = [];
      deliveries = [];
      earnings = null;
      userId = null;
      evidence = null;
      cashCollected = false;
      supportRequested = false;
      supportMessage = null;
      documents.clear();
      courierProfile = null;
      applicationMessage = null;
      email.clear();
      code.clear();
      displayName.clear();
      pin.clear();
      reason.clear();
      challenge = null;
      destination = 0;
      backgroundTracking = false;
      otpEmail = null;
      otpExpires = null;
      otpPath = null;
      otpRequest = null;
      error = null;
      sessionNotice = message;
    });
  }

  final displayName = TextEditingController();
  bool registering = false;
  bool acceptedPolicies = false;
  List<dynamic> offers = [];
  List<dynamic> deliveries = [];
  Map<String, dynamic>? order;
  Map<String, dynamic>? fulfillment;
  Timer? gps;
  StreamSubscription<Position>? backgroundPositions;
  Future<void> trackingShutdown = Future<void>.value();
  Position? latestTrackingPosition;
  DateTime? lastTrackingValidation;
  bool backgroundTracking = false;
  bool sendingLocation = false;
  int trackingEpoch = 0;
  String? trackingMessage;
  bool get androidTracking =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  void stopTracking() {
    trackingEpoch++;
    gps?.cancel();
    gps = null;
    final subscription = backgroundPositions;
    if (subscription != null) trackingShutdown = subscription.cancel();
    backgroundPositions = null;
    latestTrackingPosition = null;
    lastTrackingValidation = null;
    trackedOrder = null;
    trackingMessage = null;
  }

  Timer? offerExpiry;
  String? trackedOrder;
  bool available = false;
  bool cashCollected = false;
  bool supportRequested = false;
  String? supportMessage;
  String? applicationMessage;
  Map<String, dynamic>? courierProfile;
  String get applicationStatus =>
      const {
        'pending': 'Pendiente de revisión',
        'approved': 'Aprobado para repartir',
        'rejected': 'Solicitud rechazada',
        'suspended': 'Afiliación suspendida'
      }[courierProfile?['status']] ??
      'Sin solicitud de alta';
  bool get canApply =>
      courierProfile == null || courierProfile!['status'] == 'rejected';
  Future<void> loadProfile() async {
    applicationMessage = null;
    final result = await api.call('/couriers/profile');
    courierProfile = result['profile'] == null
        ? null
        : Map<String, dynamic>.from(result['profile']);
    available = courierProfile?['available'] == true;
  }

  String vehicle = 'bicycle';
  final documents = <String>[];
  String? evidence;
  dynamic earnings;
  String? userId;
  Future<String?> photograph(ImageSource source) async {
    if (widget.photoProvider != null) return widget.photoProvider!(source);
    final image = await ImagePicker()
        .pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (image == null) return null;
    final bytes = await image.readAsBytes();
    final png = bytes.length >= 4 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71;
    return api.upload(image.name, bytes, png ? 'image/png' : 'image/jpeg');
  }

  Future<void> attachDeliveryPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (sheet) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                    leading: const Icon(Icons.camera_alt_outlined),
                    title: const Text('Tomar fotografía'),
                    onTap: () => Navigator.pop(sheet, ImageSource.camera)),
                ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Elegir de la galería'),
                    onTap: () => Navigator.pop(sheet, ImageSource.gallery)),
              ]),
            ));
    if (source == null || !mounted) return;
    await run(() async {
      final uploaded = await photograph(source);
      if (uploaded != null) evidence = uploaded;
    });
  }

  Future<void> apply() async {
    await api.call('/couriers/apply',
        method: 'POST', body: {'vehicle': vehicle, 'documentIds': documents});
    documents.clear();
    await loadProfile();
    applicationMessage = 'Solicitud enviada al equipo de operación.';
  }

  Future<void> report() async {
    userId ??= (await api.call('/identity/me'))['id'] as String;
    earnings = await api.call('/statements/courier/$userId');
  }

  @override
  void initState() {
    super.initState();
    api.onSessionEnded = sessionEnded;
    WidgetsBinding.instance.addObserver(this);
    offerExpiry = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!authenticated &&
          (challenge != null || otpCooldown.remaining(email.text) > 0)) {
        setState(() {});
      }
      if (offers.isEmpty) return;
      final active = actionableOffers(offers, now);
      if (active.length != offers.length) setState(() => offers = active);
    });
    run(restoreSession);
  }

  @override
  void dispose() {
    api.onSessionEnded = null;
    offerExpiry?.cancel();
    stopTracking();
    WidgetsBinding.instance.removeObserver(this);
    api.dispose();
    scroll.dispose();
    email.dispose();
    code.dispose();
    pin.dispose();
    reason.dispose();
    displayName.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !backgroundTracking) {
      stopTracking();
    }
  }

  Future<void> restoreSession() async {
    try {
      await api.restore();
      authenticated = true;
      await loadProfile();
      await reload();
    } on DeliveryApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      authenticated = false;
    }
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
        if (exception is DeliveryApiException &&
            exception.statusCode == 401 &&
            authenticated) {
          stopTracking();
          authenticated = false;
          available = false;
          order = null;
          fulfillment = null;
          offers = [];
          deliveries = [];
          earnings = null;
          userId = null;
          challenge = null;
          pin.clear();
          reason.clear();
          evidence = null;
          cashCollected = false;
          supportRequested = false;
          supportMessage = null;
          documents.clear();
          courierProfile = null;
          applicationMessage = null;
          code.clear();
          destination = 0;
        }
        setState(
            () => error = exception.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Position> position() async {
    if (widget.positionProvider != null) return widget.positionProvider!();
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Activa la ubicación del dispositivo.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Se necesita permiso de ubicación durante el servicio.');
    }
    return Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
  }

  Future<void> reload() async {
    if (available) {
      final point = await position();
      final location = {
        'latitude': point.latitude,
        'longitude': point.longitude
      };
      final zone = await api.call('/coverage', method: 'POST', body: location);
      await api.call('/couriers/availability', method: 'PUT', body: {
        'available': true,
        'zoneId': zone['zoneId'],
        'location': location
      });
    }
    offers = actionableOffers(
        await api.call('/couriers/offers') as List<dynamic>, now);
    deliveries = await api.call('/couriers/deliveries');
  }

  Future<void> login() async {
    sessionNotice = null;
    final target = email.text.trim();
    if (otpCooldown.remaining(target) > 0) {
      throw Exception(
          'Espera antes de solicitar otro código para este correo.');
    }
    dynamic body = {'email': email.text.trim(), 'deviceName': 'App móvil'};
    if (registering) {
      if (!acceptedPolicies) {
        throw Exception('Acepta los términos y la política de privacidad.');
      }
      final policies = await api.call('/identity/policies');
      body = {
        'email': email.text.trim(),
        'displayName': displayName.text.trim(),
        'deviceName': 'App móvil',
        'purpose': 'register',
        'acceptTerms': true,
        'acceptPrivacy': true,
        'termsVersion': policies['termsVersion'],
        'privacyVersion': policies['privacyVersion']
      };
    }
    await requestOtp(registering ? '/identity/otp/request' : '/identity/login',
        Map<String, dynamic>.from(body));
  }

  Future<void> requestOtp(String path, Map<String, dynamic> body) async {
    final target = body['email'] as String;
    try {
      final result =
          await api.call(path, method: 'POST', body: body, retry: false);
      challenge = result['challengeId'];
      otpEmail = target;
      otpPath = path;
      otpRequest = Map<String, dynamic>.from(body);
      otpExpires = DateTime.tryParse(result['expiresAt']?.toString() ?? '');
      otpCooldown.wait(
          target, (result['retryAfterSeconds'] as num?)?.toInt() ?? 60);
      code.clear();
    } catch (e) {
      if (e is DeliveryApiException && e.statusCode == 429) {
        otpCooldown.wait(
            target, e.retryAfterSeconds > 0 ? e.retryAfterSeconds : 60);
      } else if (e is! DeliveryApiException || e.statusCode >= 500) {
        otpCooldown.wait(target, 60);
        throw Exception(
            'No pudimos confirmar el envío. Si llega un código puedes usarlo solo si tienes una solicitud activa; espera antes de solicitar otro.');
      }
      rethrow;
    }
  }

  Future<void> resendOtp() async {
    if (otpRequest == null ||
        otpPath == null ||
        otpCooldown.remaining(otpEmail ?? '') > 0) return;
    // An uncertain resend may have invalidated the previous code. Do not verify that old challenge.
    final path = otpPath!;
    final body = Map<String, dynamic>.from(otpRequest!);
    challenge = null;
    otpExpires = null;
    code.clear();
    await requestOtp(path, body);
  }

  Future<void> verify() async {
    if (challenge == null ||
        otpSeconds == 0 ||
        !RegExp(r'^\d{6}$').hasMatch(code.text)) {
      throw Exception('Ingresa seis dígitos de un código vigente.');
    }
    try {
      await api.verify(challenge!, code.text);
    } on DeliveryApiException catch (e) {
      if (e.statusCode == 401) code.clear();
      rethrow;
    }
    sessionNotice = null;
    authenticated = true;
    challenge = null;
    otpEmail = null;
    otpExpires = null;
    otpPath = null;
    otpRequest = null;
    code.clear();
    await loadProfile();
    await reload();
  }

  Future<void> availability() async {
    if (available) {
      await api.call('/couriers/pause', method: 'POST', body: {}, retry: false);
      available = false;
      return;
    }
    final point = await position();
    final location = {'latitude': point.latitude, 'longitude': point.longitude};
    final zone = await api.call('/coverage', method: 'POST', body: location);
    await api.call('/couriers/availability', method: 'PUT', body: {
      'available': true,
      'zoneId': zone['zoneId'],
      'location': location
    });
    available = true;
  }

  Future<void> open(String id) async {
    if (order?['id'] != id) {
      stopTracking();
      evidence = null;
      cashCollected = false;
      supportRequested = false;
      supportMessage = null;
      pin.clear();
      reason.clear();
    }
    order = Map<String, dynamic>.from(await api.call('/orders/$id'));
    fulfillment = Map<String, dynamic>.from(await api.call('/deliveries/$id'));
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> act(String state) async {
    if (reason.text.trim().isEmpty) {
      throw Exception('Indica el motivo de la acción.');
    }
    await api
        .call('/deliveries/${order!['id']}/actions', method: 'POST', body: {
      'operationId': const Uuid().v4(),
      'state': state,
      'pin': pin.text.isEmpty ? null : pin.text,
      'evidenceId': state == 'delivered' ? evidence : null,
      'cashCollected': cashCollected,
      'reason': reason.text.trim()
    });
    if (['delivered', 'returned', 'cancelled'].contains(state)) {
      stopTracking();
      evidence = null;
    }
    pin.clear();
    await open(order!['id']);
    await reload();
  }

  Future<void> requestSupport() async {
    final description = reason.text.trim();
    if (description.isEmpty) {
      throw Exception('Describe el problema en Motivo / observación.');
    }
    await api.call('/support/cases', method: 'POST', body: {
      'orderId': order!['id'],
      'subject': 'Ayuda con la entrega',
      'description': description,
      'evidenceIds': <String>[]
    });
    supportRequested = true;
    supportMessage = 'Solicitud pendiente de revisión.';
  }

  Future<void> loadSupportResponse() async {
    final cases = await api.call('/support/cases') as List<dynamic>;
    final matching = cases.where((item) => item['orderId'] == order!['id']);
    if (matching.isEmpty) {
      supportMessage = 'No hay solicitudes de ayuda para esta entrega.';
      return;
    }
    final detail = await api.call('/support/cases/${matching.first['id']}');
    final state = detail['case']['state'] as String;
    final label = {
          'open': 'Pendiente de revisión',
          'investigating': 'En investigación',
          'resolved': 'Resuelta',
          'closed': 'Cerrada'
        }[state] ??
        'En revisión';
    final resolution = (detail['resolution'] as String?)?.trim();
    supportRequested = !['resolved', 'closed'].contains(state);
    supportMessage = 'Última solicitud: $label';
    if (resolution != null && resolution.isNotEmpty) {
      supportMessage = '$supportMessage\n$resolution';
    }
  }

  Future<void> sendLocation(String id, int epoch) async {
    final fresh = await api.call('/deliveries/$id');
    if (trackedOrder != id || trackingEpoch != epoch) return;
    if (!['assigned', 'arrived', 'picked_up', 'in_transit', 'incident']
        .contains(fresh['state'])) {
      stopTracking();
      return;
    }
    lastTrackingValidation = api.serverNow;
    final point =
        backgroundTracking ? latestTrackingPosition : await position();
    if (point == null || trackedOrder != id || trackingEpoch != epoch) return;
    if (backgroundTracking &&
        api.serverNow.difference(point.timestamp).inSeconds > 120) {
      throw Exception('Esperando una ubicación GPS reciente.');
    }
    await api.call('/deliveries/$id/location',
        method: 'POST',
        body: {'latitude': point.latitude, 'longitude': point.longitude});
  }

  Future<void> startTracking() async {
    final id = order!['id'] as String;
    stopTracking();
    final epoch = trackingEpoch;
    await trackingShutdown;
    if (!mounted || epoch != trackingEpoch) return;
    if (backgroundTracking && androidTracking) {
      final granted = await const MethodChannel('delivery/tracking')
          .invokeMethod<bool>('ensureNotifications');
      if (granted != true) {
        throw Exception(
            'Activa las notificaciones para mostrar el aviso de ubicación. También puedes usar seguimiento solo con la app abierta.');
      }
      latestTrackingPosition = await position();
      if (!mounted || epoch != trackingEpoch) return;
      backgroundPositions = (widget.positionStreamProvider?.call() ??
              Geolocator.getPositionStream(
                  locationSettings: AndroidSettings(
                      accuracy: LocationAccuracy.high,
                      distanceFilter: 0,
                      intervalDuration: const Duration(seconds: 20),
                      foregroundNotificationConfig:
                          const ForegroundNotificationConfig(
                        notificationTitle: 'Delivery · ubicación compartida',
                        notificationText:
                            'Entrega activa. Abre Delivery para detener la ubicación.',
                        notificationChannelName: 'Seguimiento de entrega',
                        enableWakeLock: true,
                        setOngoing: true,
                      ))))
          .listen((point) {
        if (trackingEpoch == epoch) latestTrackingPosition = point;
      }, onError: (Object exception) {
        if (trackingEpoch != epoch) return;
        stopTracking();
        if (mounted) {
          setState(() => error =
              'Ubicación detenida. Comprueba el GPS y vuelve a activar el seguimiento.');
        }
      }, onDone: () {
        if (trackingEpoch != epoch) return;
        stopTracking();
        if (mounted) {
          setState(() => error =
              'El seguimiento se interrumpió. Vuelve a activarlo desde la entrega.');
        }
      });
    }
    if (!mounted || epoch != trackingEpoch) return;
    trackedOrder = id;
    try {
      await sendLocation(id, epoch);
    } catch (_) {
      stopTracking();
      rethrow;
    }
    if (trackedOrder != id || trackingEpoch != epoch) return;
    trackingMessage = 'Ubicación compartida durante esta entrega.';
    gps = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (busy ||
          sendingLocation ||
          trackedOrder != id ||
          trackingEpoch != epoch) return;
      sendingLocation = true;
      try {
        await sendLocation(id, epoch);
        if (trackingEpoch == epoch && trackedOrder == id) {
          trackingMessage = 'Ubicación actualizada.';
        }
      } catch (exception) {
        if (trackedOrder != id || trackingEpoch != epoch) return;
        if (exception is DeliveryApiException &&
            [401, 403, 404, 409].contains(exception.statusCode)) {
          stopTracking();
          if (mounted) {
            setState(() => error =
                'Seguimiento detenido: la entrega o la sesión ya no está activa.');
          }
        } else {
          if (lastTrackingValidation != null &&
              api.serverNow.difference(lastTrackingValidation!).inSeconds >=
                  120) {
            stopTracking();
            if (mounted) {
              setState(() => error =
                  'Ubicación detenida al no poder confirmar la entrega. Recupera la conexión y actívala de nuevo.');
            }
          } else {
            trackingMessage =
                'Sin actualización. Reintentaremos en 20 segundos; no se guardan recorridos sin conexión.';
          }
        }
      } finally {
        sendingLocation = false;
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> navigate() async {
    final quote = order!['quote'];
    final pickup = ['assigned', 'arrived'].contains(fulfillment!['state']);
    final destination =
        pickup ? quote['branch']['location'] : quote['address']['location'];
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${destination['latitude']},${destination['longitude']}',
      'travelmode': 'driving'
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw Exception('No se pudo abrir la navegación.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(authenticated ? 'delivery · repartidor' : 'delivery'),
          actions: [
            if (authenticated) AccountButton(api: api),
            if (authenticated) NotificationButton(api: api),
            if (authenticated)
              IconButton(
                  tooltip: 'Cerrar sesión',
                  icon: const Icon(Icons.logout),
                  onPressed: busy
                      ? null
                      : () => run(() async {
                            stopTracking();
                            try {
                              await api.logout();
                            } finally {
                              authenticated = false;
                              available = false;
                              order = null;
                              fulfillment = null;
                              offers = [];
                              deliveries = [];
                              earnings = null;
                              userId = null;
                              evidence = null;
                              cashCollected = false;
                              supportRequested = false;
                              supportMessage = null;
                              documents.clear();
                              courierProfile = null;
                              applicationMessage = null;
                              email.clear();
                              code.clear();
                              displayName.clear();
                              pin.clear();
                              reason.clear();
                              challenge = null;
                            }
                          }))
          ]),
      bottomNavigationBar: authenticated && order == null
          ? NavigationBar(
              selectedIndex: destination,
              onDestinationSelected: busy
                  ? null
                  : (value) {
                      setState(() {
                        destination = value;
                        if (scroll.hasClients) scroll.jumpTo(0);
                      });
                      if (value == 2) run(loadProfile);
                    },
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.delivery_dining_outlined),
                    selectedIcon: Icon(Icons.delivery_dining),
                    label: 'Entregas'),
                NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    label: 'Ganancias'),
                NavigationDestination(
                    icon: Icon(Icons.person_outline), label: 'Perfil')
              ],
            )
          : null,
      body: SafeArea(
          top: false,
          child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (sessionNotice != null) Text(sessionNotice!),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
                if (!authenticated) ...[
                  if (error != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => run(restoreSession),
                        child: const Text('Reintentar sesión guardada')),
                  const IntroPanel(
                      eyebrow: 'BIENVENIDO A DELIVERY',
                      title: 'Tu próximo destino empieza aquí.',
                      description:
                          'Ingresa con el código de tu correo. Desde tu cuenta puedes repartir o pedir comida.',
                      icon: Icons.near_me_outlined),
                  TextField(
                      controller: email,
                      enabled: !busy && challenge == null,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Correo'),
                      keyboardType: TextInputType.emailAddress),
                  if (registering && challenge == null) ...[
                    TextField(
                        controller: displayName,
                        decoration:
                            const InputDecoration(labelText: 'Nombre visible')),
                    CheckboxListTile(
                        title: const Text(
                            'Acepto los términos y la política de privacidad'),
                        value: acceptedPolicies,
                        onChanged: busy
                            ? null
                            : (value) => setState(
                                () => acceptedPolicies = value == true))
                  ],
                  if (challenge == null)
                    TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() => registering = !registering),
                        child: Text(registering
                            ? 'Ya tengo cuenta'
                            : 'Crear una cuenta')),
                  if (challenge == null)
                    FilledButton(
                        onPressed: busy || otpCooldown.remaining(email.text) > 0
                            ? null
                            : () => run(login),
                        child: Text(otpCooldown.remaining(email.text) > 0
                            ? 'Enviar código en ${otpCooldown.remaining(email.text)} s'
                            : 'Enviar código'))
                  else ...[
                    Text('Solicitud para $otpEmail'),
                    Text(otpSeconds > 0
                        ? 'Código válido por $otpSeconds s'
                        : 'El código venció. Solicita uno nuevo.'),
                    TextField(
                        controller: code,
                        enabled: !busy && otpSeconds > 0,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        autofillHints: const [AutofillHints.oneTimeCode],
                        onChanged: (_) => setState(() {}),
                        decoration:
                            const InputDecoration(labelText: 'Código OTP'),
                        keyboardType: TextInputType.number,
                        maxLength: 6),
                    FilledButton(
                        onPressed: busy ||
                                otpSeconds == 0 ||
                                !RegExp(r'^\d{6}$').hasMatch(code.text)
                            ? null
                            : () => run(verify),
                        child: const Text('Confirmar')),
                    OutlinedButton(
                        onPressed:
                            busy || otpCooldown.remaining(otpEmail ?? '') > 0
                                ? null
                                : () => run(resendOtp),
                        child: Text(otpCooldown.remaining(otpEmail ?? '') > 0
                            ? 'Reenviar código en ${otpCooldown.remaining(otpEmail ?? '')} s'
                            : 'Reenviar código')),
                    TextButton(
                        onPressed: busy ? null : changeOtpEmail,
                        child: const Text('Cambiar correo')),
                  ],
                  const Text(
                      'Si no llega, revisa correo no deseado y que la dirección sea correcta. Solicitar un código nuevo invalida el anterior.'),
                ],
                if (authenticated) ...[
                  if (order == null) ...[
                    if (destination == 2) ...[
                      if (applicationMessage != null) Text(applicationMessage!),
                      const SectionTitle('Tu perfil',
                          subtitle:
                              'Afiliación y acceso al espacio de cliente.'),
                      Text(applicationStatus,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (courierProfile?['decisionReason'] != null)
                        Text(courierProfile!['decisionReason'] as String),
                      if (courierProfile != null)
                        Text(
                            'Documentos enviados: ${(courierProfile!['documentIds'] as List).length}'),
                      OutlinedButton(
                          onPressed: busy ? null : () => run(loadProfile),
                          child: const Text('Actualizar estado de afiliación')),
                      FilledButton(
                          onPressed: busy
                              ? null
                              : () {
                                  stopTracking();
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              CustomerArea(api: api)));
                                },
                          child: const Text('Pedir comida como cliente')),
                      if (canApply)
                        ExpansionTile(
                            title: const Text('Solicitud de alta'),
                            children: [
                              DropdownButton<String>(
                                  value: vehicle,
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'bicycle',
                                        child: Text('Bicicleta')),
                                    DropdownMenuItem(
                                        value: 'motorbike',
                                        child: Text('Moto')),
                                    DropdownMenuItem(
                                        value: 'car', child: Text('Auto'))
                                  ],
                                  onChanged: (value) =>
                                      setState(() => vehicle = value!)),
                              OutlinedButton(
                                  onPressed: busy
                                      ? null
                                      : () => run(() async {
                                            final id = await photograph(
                                                ImageSource.gallery);
                                            if (id != null) documents.add(id);
                                          }),
                                  child: Text(
                                      'Adjuntar documento (${documents.length})')),
                              FilledButton(
                                  onPressed: busy || documents.isEmpty
                                      ? null
                                      : () => run(apply),
                                  child: const Text('Enviar solicitud'))
                            ]),
                    ],
                    if (destination == 1) ...[
                      const SectionTitle('Tus ganancias',
                          subtitle:
                              'Consulta saldos, movimientos y liquidaciones.'),
                      OutlinedButton(
                          onPressed: busy ? null : () => run(report),
                          child: const Text('Ver ganancias y liquidaciones')),
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          EarningsMovements(api: api))),
                          child:
                              const Text('Filtrar movimientos de ganancias')),
                      if (earnings != null) ...[
                        Text(
                            'Saldo pendiente: S/ ${(earnings['pending'] / 100).toStringAsFixed(2)}'),
                        for (final movement in earnings['movements'])
                          ListTile(
                              title: Text(movement['kind'] == 'incentive'
                                  ? 'Incentivo'
                                  : movement['kind'] == 'delivery'
                                      ? 'Ganancia de entrega'
                                      : movement['kind'] == 'capture'
                                          ? 'Efectivo recibido para rendir'
                                          : 'Ajuste financiero'),
                              subtitle: Text(movement['at']),
                              trailing: Text(
                                  'S/ ${(movement['amount'] / 100).toStringAsFixed(2)}')),
                        for (final settlement in earnings['settlements'])
                          ListTile(
                              trailing: const Icon(Icons.chevron_right),
                              onTap: busy
                                  ? null
                                  : () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) => SettlementDetails(
                                              api: api, id: settlement['id']))),
                              title: Text(
                                  'Liquidación: S/ ${(settlement['amount'] / 100).toStringAsFixed(2)}'),
                              subtitle: Text(settlement['paidAt'] == null
                                  ? 'Pendiente de pago'
                                  : 'Pagada'))
                      ],
                    ],
                    if (destination == 0) ...[
                      IntroPanel(
                          eyebrow: 'TU JORNADA',
                          title:
                              available ? 'Listo para salir.' : 'A tu ritmo.',
                          description: available
                              ? 'Estás disponible para recibir ofertas. Revisa los pedidos antes de aceptar.'
                              : 'Activa tu disponibilidad cuando estés listo para recibir pedidos.',
                          icon: Icons.delivery_dining),
                      FilledButton(
                          onPressed: busy ? null : () => run(availability),
                          child: Text(available
                              ? 'Dejar de recibir ofertas'
                              : 'Disponible para pedidos')),
                      OutlinedButton(
                          onPressed: busy ? null : () => run(reload),
                          child: const Text('Actualizar ofertas y entregas')),
                      const SizedBox(height: 20),
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  await Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) => CourierWork(
                                              api: api,
                                              locate: () async {
                                                final point = await position();
                                                return {
                                                  'latitude': point.latitude,
                                                  'longitude': point.longitude
                                                };
                                              })));
                                  if (mounted) await run(loadProfile);
                                },
                          child: const Text('Zona y disponibilidad')),
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          CourierHistory(api: api))),
                          child: const Text('Entregas finalizadas')),
                      const SectionTitle('Ofertas'),
                      if (offers.isEmpty)
                        const Text(
                            'No hay ofertas disponibles. Actualiza para consultar nuevas oportunidades.'),
                      for (final offer in offers)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      OfferDetails(offer: offer),
                                      Row(children: [
                                        TextButton(
                                            onPressed:
                                                busy || offer['preview'] is! Map
                                                    ? null
                                                    : () => run(() async {
                                                          await api.call(
                                                              '/couriers/offers/${offer['id']}/decision',
                                                              method: 'POST',
                                                              body: {
                                                                'accept': true
                                                              });
                                                          await reload();
                                                        }),
                                            child: const Text('Aceptar')),
                                        TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => run(() async {
                                                      await api.call(
                                                          '/couriers/offers/${offer['id']}/decision',
                                                          method: 'POST',
                                                          body: {
                                                            'accept': false
                                                          });
                                                      await reload();
                                                    }),
                                            child: const Text('Rechazar'))
                                      ])
                                    ]))),
                      const SectionTitle('Mis entregas'),
                      if (deliveries.isEmpty)
                        const Text(
                            'Tus entregas aparecerán aquí cuando aceptes un pedido.'),
                      for (final item in deliveries)
                        ListTile(
                            title: Text('Pedido $item'),
                            subtitle: const Text('Ver estado y dirección'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: busy
                                ? null
                                : () => run(() => open(item as String))),
                    ],
                  ],
                  if (order != null && fulfillment != null) ...[
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                  order = null;
                                  fulfillment = null;
                                  error = null;
                                  if (scroll.hasClients) scroll.jumpTo(0);
                                }),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Volver a ofertas y entregas')),
                    Text('Pedido ${order!['id']}'),
                    Text(order!['quote']['branch']['name'],
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    Text('Destino: ${order!['quote']['address']['street']}'),
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => OrderHistory(
                                        api: api, orderId: order!['id']))),
                        icon: const Icon(Icons.history),
                        label: const Text('Historial del pedido')),
                    Text(
                        'Estado: ${deliveryStateLabel(fulfillment!['state'] as String)}'),
                    OutlinedButton(
                        onPressed:
                            busy ? null : () => run(() => open(order!['id'])),
                        child: const Text('Actualizar estado de entrega')),
                    OutlinedButton(
                        onPressed: busy ? null : () => run(navigate),
                        child: const Text('Abrir navegación')),
                    TextField(
                        controller: reason,
                        decoration: const InputDecoration(
                            labelText: 'Motivo / observación')),
                    if (['arrived', 'in_transit', 'incident']
                        .contains(fulfillment!['state']))
                      TextField(
                          controller: pin,
                          decoration: const InputDecoration(
                              labelText: 'Código de retiro o entrega'),
                          keyboardType: TextInputType.number,
                          maxLength: 6),
                    if (['in_transit', 'incident']
                        .contains(fulfillment!['state']))
                      OutlinedButton(
                          onPressed: busy ? null : attachDeliveryPhoto,
                          child: Text(evidence == null
                              ? 'Adjuntar fotografía de entrega'
                              : 'Fotografía adjunta')),
                    if (order!['method'] == 'cash' &&
                        ['in_transit', 'incident']
                            .contains(fulfillment!['state']))
                      CheckboxListTile(
                          title: Text(
                              'Recibí S/ ${(order!['quote']['total'] / 100).toStringAsFixed(2)} en efectivo'),
                          value: cashCollected,
                          onChanged: busy
                              ? null
                              : (value) => setState(
                                  () => cashCollected = value == true)),
                    for (final action in switch (fulfillment!['state']) {
                      'assigned' => ['arrived'],
                      'arrived' => ['picked_up'],
                      'picked_up' => ['in_transit'],
                      'in_transit' => ['delivered', 'incident'],
                      'incident' => ['in_transit', 'delivered', 'returned'],
                      _ => <String>[]
                    })
                      FilledButton(
                          onPressed: busy ? null : () => run(() => act(action)),
                          child: Text({
                            'arrived': 'Llegué al restaurante',
                            'picked_up': 'Confirmar retiro',
                            'in_transit': 'Iniciar ruta',
                            'delivered': 'Confirmar entrega',
                            'incident': 'Reportar incidencia',
                            'returned': 'Confirmar devolución'
                          }[action]!)),
                    if (androidTracking &&
                        [
                          'assigned',
                          'arrived',
                          'picked_up',
                          'in_transit',
                          'incident'
                        ].contains(fulfillment!['state']))
                      SwitchListTile.adaptive(
                          title:
                              const Text('Continuar al bloquear la pantalla'),
                          subtitle: const Text(
                              'Muestra una notificación mientras compartes tu ubicación. Puede aumentar el consumo de batería.'),
                          value: backgroundTracking,
                          onChanged: busy || gps != null
                              ? null
                              : (value) =>
                                  setState(() => backgroundTracking = value)),
                    if ([
                      'assigned',
                      'arrived',
                      'picked_up',
                      'in_transit',
                      'incident'
                    ].contains(fulfillment!['state']))
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => run(() async {
                                    if (gps != null) {
                                      stopTracking();
                                    } else {
                                      await startTracking();
                                    }
                                  }),
                          child: Text(gps == null
                              ? 'Compartir ubicación durante esta entrega'
                              : 'Detener ubicación')),
                    if (trackingMessage != null) Text(trackingMessage!),
                    Text(backgroundTracking && androidTracking
                        ? 'Comparte solo durante la entrega activa. Detén el seguimiento desde esta pantalla o desde los controles del sistema. Si Android cierra la app, tendrás que activarlo de nuevo.'
                        : 'La ubicación se comparte solo con la app abierta y durante una entrega activa.'),
                    OutlinedButton.icon(
                        onPressed: busy || supportRequested
                            ? null
                            : () => run(requestSupport),
                        icon: const Icon(Icons.support_agent),
                        label: Text(supportRequested
                            ? 'Solicitud enviada a soporte'
                            : 'Solicitar ayuda con esta entrega')),
                    OutlinedButton(
                        onPressed: busy ? null : () => run(loadSupportResponse),
                        child: const Text('Consultar respuesta de soporte')),
                    if (supportMessage != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(supportMessage!,
                              semanticsLabel: supportMessage))
                  ]
                ]
              ])));
}
