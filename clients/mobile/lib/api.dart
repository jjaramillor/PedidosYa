import 'dart:convert';
import 'dart:io' show HttpDate, HttpException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class DeliveryApiException implements Exception {
  DeliveryApiException(this.statusCode, this.message,
      [this.code = '', this.retryAfterSeconds = 0]);
  final int retryAfterSeconds;
  final String code;
  final int statusCode;
  final String message;
  @override
  String toString() => 'Exception: $message';
}

class DeliveryApi {
  DeliveryApi({required this.baseUrl, http.Client? client})
      : _client = client ?? http.Client();
  final String baseUrl;
  final http.Client _client;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? _access;
  String? _userId;
  String? get userId => _userId;
  Future<Map<String, dynamic>?> pendingCheckout() async {
    if (_userId == null) return null;
    final raw = await _storage.read(key: 'delivery.checkout.$_userId');
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCheckout(Map<String, dynamic> value) async {
    if (_userId == null) {
      throw Exception(
          'No se pudo identificar la cuenta para recuperar la compra. Ingresa de nuevo.');
    }
    await _storage.write(
        key: 'delivery.checkout.$_userId',
        value: jsonEncode({
          'operationId': value['operationId'],
          'quoteId': value['quoteId'],
          'method': value['method']
        }));
  }

  Future<void> clearCheckout() async {
    if (_userId != null) {
      await _storage.delete(key: 'delivery.checkout.$_userId');
    }
  }

  void Function(String message)? onSessionEnded;
  int _credentialEpoch = 0;
  bool _locallySignedOut = false;
  Future<void> _credentialWrites = Future<void>.value();
  DateTime? _serverTime;
  final _serverAge = Stopwatch();
  DateTime get serverNow =>
      _serverTime?.add(_serverAge.elapsed) ?? DateTime.now();
  void _observeServerDate(String? value) {
    if (value == null) return;
    try {
      // HTTP Date has second precision; retire offers conservatively at the boundary.
      _serverTime = HttpDate.parse(value).add(const Duration(seconds: 1));
      _serverAge
        ..reset()
        ..start();
    } on HttpException {
      // A malformed Date must not fail a successful business response.
    } on FormatException {
      // Keep the last trustworthy server clock.
    }
  }

  Future<void>? _refreshing;
  Future<dynamic> call(String path,
      {String method = 'GET', Object? body, bool retry = true}) async {
    final epoch = _credentialEpoch;
    final uri = Uri.parse('$baseUrl/api/v1$path');
    if (uri.scheme != 'https' && !const bool.fromEnvironment('ALLOW_HTTP')) {
      throw Exception('La conexión requiere HTTPS.');
    }
    final request = http.Request(method, uri);
    request.headers['Content-Type'] = 'application/json';
    if (_access != null) request.headers['Authorization'] = 'Bearer $_access';
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 30)));
    if (epoch != _credentialEpoch) {
      throw DeliveryApiException(
          401, 'La sesión cambió. Inicia sesión de nuevo.');
    }
    _observeServerDate(response.headers['date']);
    if (response.statusCode == 401 &&
        retry &&
        path != '/identity/sessions/refresh' &&
        path != '/identity/login' &&
        !path.startsWith('/identity/otp/')) {
      await restore();
      return call(path, method: method, body: body, retry: false);
    }
    dynamic value;
    if (response.body.isNotEmpty) {
      try {
        value = jsonDecode(response.body);
      } catch (_) {
        value = null;
      }
    }
    if (response.statusCode >= 400) {
      throw DeliveryApiException(
          response.statusCode,
          value is Map
              ? value['detail'] ??
                  value['title'] ??
                  'No se pudo completar la operación.'
              : 'Servicio no disponible.',
          value is Map ? value['code']?.toString() ?? '' : '',
          response.statusCode == 429
              ? (int.tryParse(response.headers['retry-after'] ?? '') ?? 60)
                  .clamp(1, 3600)
              : 0);
    }
    return value;
  }

  Future<void> verify(String challenge, String code) async {
    final epoch = ++_credentialEpoch;
    final session = await call('/identity/otp/verify',
        method: 'POST',
        body: {'challengeId': challenge, 'code': code},
        retry: false);
    await _store(session, epoch);
  }

  Future<void> restore() {
    if (_locallySignedOut) {
      return Future<void>.error(
          DeliveryApiException(401, 'Inicia sesión para continuar.'));
    }
    return _refreshing ??= _restore().whenComplete(() => _refreshing = null);
  }

  Future<void> _restore() async {
    final epoch = _credentialEpoch;
    await _credentialWrites.catchError((Object _) {});
    final refresh = await _storage.read(key: 'delivery.refresh');
    if (epoch != _credentialEpoch || _locallySignedOut) {
      throw DeliveryApiException(401, 'Inicia sesión para continuar.');
    }
    if (refresh == null) {
      throw DeliveryApiException(401, 'Inicia sesión para continuar.');
    }
    try {
      final session = await call('/identity/sessions/refresh',
          method: 'POST', body: {'refreshToken': refresh}, retry: false);
      await _store(session, epoch);
    } on DeliveryApiException catch (error) {
      // Only a definitive authentication rejection invalidates the saved session.
      // Network errors, rate limits and server outages must remain recoverable.
      if (error.statusCode == 401 && epoch == _credentialEpoch) {
        await forgetSession(
            message: 'La sesión ya no es válida. Ingresa de nuevo.');
        throw DeliveryApiException(401,
            'La sesión ya no es válida. Ingresa de nuevo con el código de tu correo.');
      }
      rethrow;
    }
  }

  Future<void> _store(dynamic session, int epoch) {
    final write = _credentialWrites.catchError((Object _) {}).then((_) async {
      if (epoch != _credentialEpoch) {
        throw DeliveryApiException(401, 'La sesión cambió.');
      }
      await _storage.write(
          key: 'delivery.refresh', value: session['refreshToken']);
      if (epoch != _credentialEpoch) {
        throw DeliveryApiException(401, 'La sesión cambió.');
      }
      _access = session['accessToken'];
      _userId = session['user']?['id'];
      _locallySignedOut = false;
    });
    _credentialWrites = write;
    return write;
  }

  Future<void> forgetSession(
      {String message = 'Sesión cerrada en este dispositivo.'}) {
    _credentialEpoch++;
    _locallySignedOut = true;
    _access = null;
    _userId = null;
    final deletion = _credentialWrites
        .catchError((Object _) {})
        .then((_) => _storage.delete(key: 'delivery.refresh'));
    _credentialWrites = deletion;
    onSessionEnded?.call(message);
    return deletion;
  }

  Future<void> logout() async {
    try {
      await call('/identity/logout', method: 'POST', body: {});
    } finally {
      await forgetSession();
    }
  }

  Future<String> upload(String name, List<int> bytes, String type) async {
    final uri = Uri.parse('$baseUrl/api/v1/documents');
    if (uri.scheme != 'https' && !const bool.fromEnvironment('ALLOW_HTTP')) {
      throw Exception('La conexión requiere HTTPS.');
    }
    if (bytes.length > 5242880) {
      throw Exception('La fotografía debe pesar menos de 5 MB.');
    }
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $_access';
    request.files.add(http.MultipartFile.fromBytes('file', bytes,
        filename: name, contentType: MediaType.parse(type)));
    final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 30)));
    if (response.statusCode >= 400) {
      throw Exception('No se pudo adjuntar el documento.');
    }
    return jsonDecode(response.body)['id'] as String;
  }

  void dispose() => _client.close();
}
