import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';
import '../models/seguimiento_tratamiento_models.dart';

class SeguimientoTratamientosException implements Exception {
  const SeguimientoTratamientosException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Cliente de los endpoints protegidos para el paciente autenticado.
/// No recibe ni envía `paciente_id`: la identidad siempre procede del JWT.
class SeguimientoTratamientosService {
  SeguimientoTratamientosService({
    http.Client? client,
    Future<String?> Function()? leerToken,
  }) : _client = client ?? http.Client(),
       _leerToken = leerToken ?? (() => TokenStorage().getToken());

  final http.Client _client;
  final Future<String?> Function() _leerToken;
  static const Duration _timeout = Duration(seconds: 20);
  String get _base => '${ApiConfig.baseUrl}/seguimiento-tratamientos';

  Future<PaginaSeguimientosTratamiento> misTratamientos({
    int pagina = 1,
    int tamanoPagina = 20,
  }) async {
    final response = await _request(
      'GET',
      '$_base/mios?pagina=$pagina&tamano_pagina=$tamanoPagina',
    );
    return PaginaSeguimientosTratamiento.fromJson(_map(response));
  }

  Future<SeguimientoTratamiento> miTratamiento(int seguimientoId) async {
    final response = await _request('GET', '$_base/mios/$seguimientoId');
    return SeguimientoTratamiento.fromJson(_map(response));
  }

  Future<PaginaAplicacionesTratamiento> aplicaciones({
    required int seguimientoId,
    required DateTime fechaDesde,
    required DateTime fechaHasta,
    int pagina = 1,
    int tamanoPagina = 100,
  }) async {
    final query = Uri(
      queryParameters: {
        'fecha_desde': fechaTratamiento(fechaDesde),
        'fecha_hasta': fechaTratamiento(fechaHasta),
        'pagina': '$pagina',
        'tamano_pagina': '$tamanoPagina',
      },
    ).query;
    final response = await _request(
      'GET',
      '$_base/$seguimientoId/aplicaciones?$query',
    );
    return PaginaAplicacionesTratamiento.fromJson(_map(response));
  }

  Future<AdherenciaTratamiento> adherencia({
    required int seguimientoId,
    required DateTime fechaDesde,
    required DateTime fechaHasta,
    required String agrupacion,
  }) async {
    if (agrupacion != 'DIA' && agrupacion != 'SEMANA') {
      throw ArgumentError.value(agrupacion, 'agrupacion');
    }
    final query = Uri(
      queryParameters: {
        'fecha_desde': fechaTratamiento(fechaDesde),
        'fecha_hasta': fechaTratamiento(fechaHasta),
        'agrupacion': agrupacion,
      },
    ).query;
    final response = await _request(
      'GET',
      '$_base/$seguimientoId/adherencia?$query',
    );
    return AdherenciaTratamiento.fromJson(_map(response));
  }

  Future<AplicacionTratamiento> actualizarAplicacion({
    required int aplicacionId,
    required String estado,
    required int version,
  }) async {
    if (estado != 'REALIZADA' && estado != 'OMITIDA') {
      throw ArgumentError.value(estado, 'estado');
    }
    final response = await _request(
      'PATCH',
      '$_base/aplicaciones/$aplicacionId',
      body: {'estado': estado, 'version': version},
    );
    return AplicacionTratamiento.fromJson(_map(response));
  }

  Future<http.Response> _request(
    String method,
    String url, {
    Map<String, Object?>? body,
  }) async {
    final token = await _leerToken();
    if (token == null || token.isEmpty) {
      throw const SeguimientoTratamientosException(
        'Tu sesión no es válida. Vuelve a iniciar sesión.',
        statusCode: 401,
      );
    }
    final request = http.Request(method, Uri.parse(url))
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 200) throw _error(response);
      return response;
    } on SeguimientoTratamientosException {
      rethrow;
    } on TimeoutException {
      throw const SeguimientoTratamientosException(
        'El servidor tardó demasiado en responder. Intenta nuevamente.',
      );
    } on http.ClientException {
      throw const SeguimientoTratamientosException(
        'No se pudo conectar con el servidor. Revisa tu conexión.',
      );
    }
  }

  Map<String, dynamic> _map(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Se informa un error seguro abajo, sin registrar la respuesta.
    }
    throw const SeguimientoTratamientosException(
      'El servidor devolvió una respuesta inesperada.',
    );
  }

  SeguimientoTratamientosException _error(http.Response response) {
    String? detail;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        detail = (decoded['detail'] as String).trim();
      }
    } on FormatException {
      // El cuerpo no se imprime y nunca se incluyen tokens en el mensaje.
    }
    final mensaje = detail?.isNotEmpty == true
        ? detail!
        : switch (response.statusCode) {
            401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
            403 => 'No tienes permiso para consultar este tratamiento.',
            404 => 'El tratamiento o la aplicación no están disponibles.',
            409 => 'La aplicación cambió o ya no se puede registrar. Actualiza los datos.',
            422 => 'La solicitud no es válida. Revisa los datos e intenta nuevamente.',
            _ => 'No se pudo completar la operación. Intenta nuevamente.',
          };
    return SeguimientoTratamientosException(
      mensaje,
      statusCode: response.statusCode,
    );
  }
}
