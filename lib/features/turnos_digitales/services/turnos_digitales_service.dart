import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';
import '../models/turno_digital.dart';

class TurnosDigitalesException implements Exception {
  const TurnosDigitalesException(
    this.message, {
    this.statusCode,
    this.resultadoIncierto = false,
  });

  final String message;
  final int? statusCode;
  final bool resultadoIncierto;

  @override
  String toString() => message;
}

/// Cliente autenticado de los dos endpoints de turnos propios.
class TurnosDigitalesService {
  TurnosDigitalesService({
    http.Client? client,
    Future<String?> Function()? leerToken,
  }) : _client = client ?? http.Client(),
       _leerToken = leerToken ?? (() => TokenStorage().getToken());

  final http.Client _client;
  final Future<String?> Function() _leerToken;
  static const Duration _timeout = Duration(seconds: 20);

  /// Emite o renueva el payload opaco generado por FastAPI.
  Future<CodigoQrTurno> generarQr(int citaId) async {
    final http.Response response = await _request(
      'POST',
      '/turnos/citas/$citaId/qr',
      escritura: true,
    );
    if (response.statusCode != 200) _throwResponse(response);
    try {
      final Object? body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        throw const FormatException('Cuerpo de respuesta inesperado');
      }
      return CodigoQrTurno.fromJson(body);
    } on FormatException {
      throw const TurnosDigitalesException(
        'El servidor devolvió una respuesta QR inesperada.',
      );
    } on TypeError {
      throw const TurnosDigitalesException(
        'La respuesta QR no tiene el formato esperado.',
      );
    }
  }

  /// Consulta solo turnos del paciente autenticado y de la fecha solicitada.
  Future<List<TurnoPaciente>> listarMios(DateTime fecha) async {
    final http.Response response = await _request(
      'GET',
      '/turnos/mios',
      query: <String, String>{'fecha': _fechaIso(fecha)},
    );
    if (response.statusCode != 200) _throwResponse(response);
    try {
      final Object? body = jsonDecode(response.body);
      if (body is! List) {
        throw const FormatException('Cuerpo de respuesta inesperado');
      }
      return <TurnoPaciente>[
        for (final Object? item in body)
          if (item is Map<String, dynamic>)
            TurnoPaciente.fromJson(item)
          else
            throw const FormatException('Elemento de turno inválido'),
      ];
    } on FormatException {
      throw const TurnosDigitalesException(
        'El servidor devolvió una lista de turnos inesperada.',
      );
    } on TypeError {
      throw const TurnosDigitalesException(
        'Un turno no tiene el formato esperado.',
      );
    }
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Map<String, String>? query,
    bool escritura = false,
  }) async {
    final String? token = await _leerToken();
    if (token == null || token.isEmpty) {
      throw const TurnosDigitalesException(
        'Tu sesión venció. Vuelve a iniciar sesión.',
        statusCode: 401,
      );
    }

    final Uri uri = Uri.parse('${ApiConfig.baseUrl}$path')
        .replace(queryParameters: query);
    final Map<String, String> headers = <String, String>{
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    };
    try {
      final Future<http.Response> request = method == 'POST'
          ? _client.post(uri, headers: headers)
          : _client.get(uri, headers: headers);
      return await request.timeout(_timeout);
    } on TimeoutException {
      throw TurnosDigitalesException(
        escritura
            ? 'El servidor tardó demasiado. No se pudo confirmar la emisión '
                  'del código; consulta el estado antes de renovar.'
            : 'El servidor tardó demasiado en responder. Inténtalo de nuevo.',
        resultadoIncierto: escritura,
      );
    } on http.ClientException {
      throw TurnosDigitalesException(
        escritura
            ? 'Se interrumpió la conexión y no se pudo confirmar la emisión '
                  'del código. Consulta el estado antes de renovar.'
            : 'No se pudo conectar con el servidor. Verifica tu conexión.',
        resultadoIncierto: escritura,
      );
    } on Exception {
      throw TurnosDigitalesException(
        escritura
            ? 'Ocurrió un error de conexión. Consulta el estado antes de renovar.'
            : 'Ocurrió un error de conexión inesperado.',
        resultadoIncierto: escritura,
      );
    }
  }

  Never _throwResponse(http.Response response) {
    String mensaje;
    switch (response.statusCode) {
      case 401:
        mensaje = 'Tu sesión venció. Vuelve a iniciar sesión.';
        break;
      case 403:
        mensaje = 'Tu usuario no tiene permiso para acceder a tus turnos.';
        break;
      case 404:
        mensaje = 'No se encontró la cita o el turno solicitado.';
        break;
      case 409:
        mensaje =
            'La cita cambió de estado o está fuera de la ventana de check-in.';
        break;
      case 410:
        mensaje = 'El código QR expiró. Puedes solicitar uno nuevo si la cita sigue habilitada.';
        break;
      case 422:
        mensaje = 'La solicitud no tiene los datos válidos para esta cita.';
        break;
      default:
        mensaje =
            'No se pudo consultar el turno (HTTP ${response.statusCode}).';
        break;
    }
    try {
      final Object? body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['detail'] is String) {
        final String detalle = (body['detail'] as String).trim();
        if (detalle.isNotEmpty) mensaje = detalle;
      }
    } on FormatException {
      // Se conserva el mensaje seguro por estado HTTP.
    }
    throw TurnosDigitalesException(mensaje, statusCode: response.statusCode);
  }

  static String _fechaIso(DateTime fecha) =>
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';
}
