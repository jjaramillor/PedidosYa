import 'dart:async';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delivery_mobile/main.dart';
import 'package:delivery_mobile/api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
            (call) async => null);
  });
  testWidgets('An unauthenticated courier must sign in before seeing offers',
      (tester) async {
    await tester.pumpWidget(const DeliveryApp());
    await tester.pumpAndSettle();
    expect(find.text('Enviar código'), findsOneWidget);
    expect(find.text('Ofertas'), findsNothing);
    expect(find.text('Disponible para pedidos'), findsNothing);
  });
  testWidgets(
      'main pause action works after GPS fails on a restored active shift',
      (tester) async {
    final api = PausingCourierApi();
    var positions = 0;
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: api,
            positionProvider: () async {
              positions++;
              throw Exception('GPS apagado');
            })));
    await tester.pumpAndSettle();
    expect(positions, 1);
    await tester.ensureVisible(find.text('Dejar de recibir ofertas'));
    await tester.tap(find.text('Dejar de recibir ofertas'));
    await tester.pumpAndSettle();
    expect(positions, 1);
    expect(api.pauses, 1);
    expect(find.text('Disponible para pedidos'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('session invalidation removes private routes and returns to OTP',
      (tester) async {
    final api = CourierApi();
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(
        builder: (_) =>
            const Scaffold(body: Text('Detalle privado de cuenta'))));
    await tester.pumpAndSettle();
    await api.forgetSession(message: 'Se cerraron todas tus sesiones.');
    await tester.pumpAndSettle();
    expect(find.text('Detalle privado de cuenta'), findsNothing);
    expect(find.text('Enviar código'), findsOneWidget);
    expect(find.text('Se cerraron todas tus sesiones.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Opening a delivery exposes actions without scrolling past history',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: CourierApi())));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurante de prueba'), findsOneWidget);
    expect(find.text('Llegué al restaurante'), findsOneWidget);
    expect(find.text('Solicitud de alta'), findsNothing);
    await tester.tap(find.text('Llegué al restaurante'));
    await tester.pumpAndSettle();
    expect(find.text('Indica el motivo de la acción.'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo / observación'),
        'Llegada de prueba');
    await tester.tap(find.text('Llegué al restaurante'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar retiro'), findsOneWidget);
    await tester.tap(find.text('Volver a ofertas y entregas'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud de alta'), findsNothing);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud de alta'), findsOneWidget);
    expect(find.text('Llegué al restaurante'), findsNothing);
  });
  testWidgets(
      'A rejected runtime session returns to OTP without retaining delivery controls',
      (tester) async {
    final api = RevokedCourierApi();
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    api.revoked = true;
    await tester.ensureVisible(find.text('Actualizar ofertas y entregas'));
    await tester.tap(find.text('Actualizar ofertas y entregas'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Enviar código'));
    expect(find.text('Enviar código'), findsOneWidget);
    expect(find.text('Ofertas'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Reintentar sesión guardada'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('A saved session can be retried after connectivity returns',
      (tester) async {
    final api = RecoveringCourierApi();
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Ofertas'), findsNothing);
    expect(find.text('Reintentar sesión guardada'), findsOneWidget);
    await tester.tap(find.text('Reintentar sesión guardada'));
    await tester.pumpAndSettle();
    expect(api.attempts, 2);
    expect(find.text('Ofertas'), findsOneWidget);
    expect(find.text('Enviar código'), findsNothing);
  });

  testWidgets('A lost response is resolved by reading state without replaying',
      (tester) async {
    final api = CourierApi()..loseActionResponse = true;
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo / observación'), 'Prueba');
    await tester.ensureVisible(find.text('Llegué al restaurante'));
    await tester.tap(find.text('Llegué al restaurante'));
    await tester.pumpAndSettle();
    expect(api.actions, 1);
    await tester.scrollUntilVisible(find.text('Respuesta perdida'), -150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Respuesta perdida'), findsOneWidget);
    await tester.ensureVisible(find.text('Actualizar estado de entrega'));
    await tester.tap(find.text('Actualizar estado de entrega'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar retiro'), findsOneWidget);
    expect(api.actions, 1);
  });
  testWidgets('An offer disappears when it expires without a manual reload',
      (tester) async {
    var now = DateTime.now();
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(api: ExpiringOfferApi(), now: () => now)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Aceptar'), 200);
    expect(find.text('Aceptar'), findsOneWidget);
    now = now.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Aceptar'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'A courier can open support for the selected delivery without sharing its PIN',
      (tester) async {
    final api = CourierApi()..state = 'arrived';
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo / observación'),
        'PIN bloqueado: necesito asistencia');
    await tester.enterText(
        find.widgetWithText(TextField, 'Código de retiro o entrega'), '123456');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Solicitar ayuda con esta entrega'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solicitar ayuda con esta entrega'));
    await tester.pumpAndSettle();
    expect(api.supportBody, {
      'orderId': 'order-1',
      'subject': 'Ayuda con la entrega',
      'description': 'PIN bloqueado: necesito asistencia',
      'evidenceIds': <String>[]
    });
    expect(find.text('Solicitud enviada a soporte'), findsOneWidget);
    final button = tester.widget<OutlinedButton>(find.ancestor(
        of: find.text('Solicitud enviada a soporte'),
        matching:
            find.byWidgetPredicate((widget) => widget is OutlinedButton)));
    expect(button.onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'A late GPS rejection cannot turn completed delivery into an error',
      (tester) async {
    final api = DelayedLocationApi()..state = 'in_transit';
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: api,
            positionProvider: () async => Position(
                latitude: -12.04,
                longitude: -77.04,
                timestamp: DateTime.now(),
                accuracy: 1,
                altitude: 0,
                altitudeAccuracy: 1,
                heading: 0,
                headingAccuracy: 1,
                speed: 0,
                speedAccuracy: 1))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo / observación'), 'Prueba GPS');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Compartir ubicación durante esta entrega'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compartir ubicación durante esta entrega'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(api.locations, 2);
    await tester.ensureVisible(find.text('Confirmar entrega'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar entrega'));
    await tester.pumpAndSettle();
    api.pending.completeError(
        DeliveryApiException(409, 'El seguimiento no está activo.'));
    await tester.pumpAndSettle();
    expect(find.text('Estado: Entregado'), findsOneWidget);
    expect(find.textContaining('El seguimiento no está activo'), findsNothing);
    await tester.pump(const Duration(seconds: 21));
    expect(api.locations, 2);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Android tracking survives pause, retries a temporary read failure and stops on terminal state',
      (tester) async {
    const channel = MethodChannel('delivery/tracking');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => true);
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final api = StreamingLocationApi()..state = 'in_transit';
    final positions = StreamController<Position>.broadcast();
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: api,
            positionProvider: () async => Position(
                latitude: -12.04,
                longitude: -77.04,
                timestamp: DateTime.now(),
                accuracy: 1,
                altitude: 0,
                altitudeAccuracy: 1,
                heading: 0,
                headingAccuracy: 1,
                speed: 0,
                speedAccuracy: 1),
            positionStreamProvider: () => positions.stream)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Continuar al bloquear la pantalla'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Compartir ubicación durante esta entrega'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Compartir ubicación durante esta entrega'));
    await tester.pumpAndSettle();
    expect(api.locations, 1);
    expect(positions.hasListener, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    api.failRead = true;
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(api.locations, 1);
    expect(positions.hasListener, isTrue);
    api.failRead = false;
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(api.locations, 2);
    api.state = 'delivered';
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(api.locations, 2);
    expect(positions.hasListener, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
    await positions.close();
  });
  testWidgets('Android notification denial never starts the position stream',
      (tester) async {
    const channel = MethodChannel('delivery/tracking');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => false);
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final api = StreamingLocationApi()..state = 'in_transit';
    var started = false;
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: api,
            positionStreamProvider: () {
              started = true;
              return const Stream<Position>.empty();
            })));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Continuar al bloquear la pantalla'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Compartir ubicación durante esta entrega'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Compartir ubicación durante esta entrega'));
    await tester.pumpAndSettle();
    expect(started, isFalse);
    expect(api.locations, 0);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Support resolution is selected for the open delivery from stored cases',
      (tester) async {
    final api = CourierApi()
      ..supportCases = [
        {'id': 'unrelated-case', 'orderId': 'another-order'},
        {'id': 'case-current', 'orderId': 'order-1'}
      ]
      ..supportDetail = {
        'case': {'state': 'resolved'},
        'resolution': 'Comercio contactado; continúa con el retiro.'
      };
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Consultar respuesta de soporte'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar respuesta de soporte'));
    await tester.pumpAndSettle();
    expect(
        find.text(
            'Última solicitud: Resuelta\nComercio contactado; continúa con el retiro.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('An order without support cases shows a clear empty state',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: CourierApi())));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 300);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Consultar respuesta de soporte'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar respuesta de soporte'));
    await tester.pumpAndSettle();
    expect(find.text('No hay solicitudes de ayuda para esta entrega.'),
        findsOneWidget);
    expect(find.text('Solicitud enviada a soporte'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Courier profile persists review state and hides repeat applications',
      (tester) async {
    final api = ProfileCourierApi();
    await tester.pumpWidget(MaterialApp(home: CourierHome(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Aprobado para repartir'), findsOneWidget);
    expect(find.text('Solicitud de alta'), findsNothing);
    api.status = 'suspended';
    await tester.tap(find.text('Actualizar estado de afiliación'));
    await tester.pumpAndSettle();
    expect(find.text('Afiliación suspendida'), findsOneWidget);
    expect(find.text('Revisión de documentos QA'), findsOneWidget);
    expect(find.text('Solicitud de alta'), findsNothing);
    api.status = 'rejected';
    await tester.tap(find.text('Actualizar estado de afiliación'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitud rechazada'), findsOneWidget);
    expect(find.text('Solicitud de alta'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Gallery evidence is submitted without a PIN and terminal delivery hides its PIN field',
      (tester) async {
    final api = PhotoCourierApi();
    ImageSource? chosen;
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: api,
            photoProvider: (source) async {
              chosen = source;
              return 'own-photo-qa';
            })));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 250);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Motivo / observación'), 'Entrega QA');
    await tester.ensureVisible(find.text('Adjuntar fotografía de entrega'));
    await tester.tap(find.text('Adjuntar fotografía de entrega'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir de la galería'));
    await tester.pumpAndSettle();
    expect(chosen, ImageSource.gallery);
    expect(find.text('Fotografía adjunta'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirmar entrega'));
    await tester.tap(find.text('Confirmar entrega'));
    await tester.pumpAndSettle();
    expect(api.deliveryBody['evidenceId'], 'own-photo-qa');
    expect(api.deliveryBody['pin'], null);
    expect(find.widgetWithText(TextField, 'Código de retiro o entrega'),
        findsNothing);
    expect(find.text('Adjuntar fotografía de entrega'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Cancelling photo replacement keeps the previously attached evidence',
      (tester) async {
    var selections = 0;
    await tester.pumpWidget(MaterialApp(
        home: CourierHome(
            api: PhotoCourierApi(),
            photoProvider: (_) async =>
                ++selections == 1 ? 'own-photo-qa' : null)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido order-1'), 250);
    await tester.tap(find.text('Pedido order-1'));
    await tester.pumpAndSettle();
    for (final button in [
      'Adjuntar fotografía de entrega',
      'Fotografía adjunta'
    ]) {
      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elegir de la galería'));
      await tester.pumpAndSettle();
    }
    expect(selections, 2);
    expect(find.text('Fotografía adjunta'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

class CourierApi extends DeliveryApi {
  CourierApi() : super(baseUrl: 'https://example.test');
  String state = 'assigned';
  bool loseActionResponse = false;
  int actions = 0;
  Object? supportBody;
  List<dynamic> supportCases = [];
  dynamic supportDetail;
  @override
  Future<void> restore() async {}
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/support/cases' && method == 'GET') return supportCases;
    if (path == '/support/cases/case-current' && method == 'GET') {
      return supportDetail;
    }
    if (path == '/support/cases' && method == 'POST') {
      supportBody = body;
      return {'id': 'case-1'};
    }
    if (path == '/deliveries/order-1/actions' && method == 'POST') {
      actions++;
      state = (body as Map)['state'] as String;
      if (loseActionResponse) throw Exception('Respuesta perdida');
      return null;
    }
    return switch (path) {
      '/couriers/offers' => <dynamic>[],
      '/couriers/profile' => {'profile': null},
      '/couriers/deliveries' => ['order-1'],
      '/orders/order-1' => {
          'id': 'order-1',
          'method': 'card',
          'quote': {
            'branch': {'name': 'Restaurante de prueba'},
            'address': {'street': 'Dirección de prueba'}
          }
        },
      '/deliveries/order-1' => {'state': state},
      _ => throw StateError('Unexpected request: $path')
    };
  }
}

class StreamingLocationApi extends CourierApi {
  int locations = 0;
  bool failRead = false;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/deliveries/order-1' && failRead) {
      throw DeliveryApiException(503, 'Temporalmente no disponible');
    }
    if (path == '/deliveries/order-1/location') {
      locations++;
      return null;
    }
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class RecoveringCourierApi extends CourierApi {
  int attempts = 0;
  @override
  Future<void> restore() async {
    attempts++;
    if (attempts == 1) throw Exception('Sin conexión');
  }
}

class ExpiringOfferApi extends CourierApi {
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/couriers/offers') {
      return [
        {
          'id': 'offer-1',
          'orderId': 'order-2',
          'state': 'pending',
          'expiresAt':
              DateTime.now().add(const Duration(seconds: 2)).toIso8601String()
        }
      ];
    }
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class DelayedLocationApi extends CourierApi {
  int locations = 0;
  final pending = Completer<dynamic>();
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/deliveries/order-1/location') {
      locations++;
      if (locations > 1) return pending.future;
      return null;
    }
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class RevokedCourierApi extends CourierApi {
  bool revoked = false;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (revoked) throw DeliveryApiException(401, 'Ingresa de nuevo con OTP.');
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class PausingCourierApi extends CourierApi {
  int pauses = 0;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/couriers/profile') {
      return {
        'profile': {'status': 'approved', 'available': true}
      };
    }
    if (path == '/couriers/pause') {
      pauses++;
      return null;
    }
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class ProfileCourierApi extends CourierApi {
  String status = 'approved';
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/couriers/profile') {
      return {
        'profile': {
          'status': status,
          'available': false,
          'documentIds': ['doc-qa'],
          'decisionReason': 'Revisión de documentos QA'
        }
      };
    }
    if (path == '/couriers/deliveries') return <dynamic>[];
    return super.call(path, method: method, body: body, retry: retry);
  }
}

class PhotoCourierApi extends CourierApi {
  PhotoCourierApi() {
    state = 'in_transit';
  }
  dynamic deliveryBody;
  @override
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    if (path == '/deliveries/order-1/actions' && method == 'POST') {
      deliveryBody = body;
    }
    return super.call(path, method: method, body: body, retry: retry);
  }
}
