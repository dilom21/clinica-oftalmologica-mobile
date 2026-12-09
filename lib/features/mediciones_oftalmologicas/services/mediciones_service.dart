import 'dart:async';

import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';
import '../models/mediciones_models.dart';

class MedicionesException implements Exception {
  const MedicionesException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class MedicionesService {
  MedicionesService({
    http.Client? client,
    Future<String?> Function()? leerToken,
  }) : _client = client ?? http.Client(),
       _leerToken = leerToken ?? TokenStorage().getToken;
  final http.Client _client;
  final Future<String?> Function() _leerToken;
  Future<String?> identidad() => _leerToken();
  void cerrar() => _client.close();
  Future<Map<String, dynamic>> _get(
    String ruta,
    Map<String, String> filtros,
  ) async {
    final token = await identidad();
    if (token == null || token.isEmpty) {
      throw const MedicionesException(
        'Tu sesión expiró. Inicia sesión nuevamente.',
        statusCode: 401,
      );
    }
    try {
      final r = await _client
          .get(
            Uri.parse('${ApiConfig.baseUrl}/historial-clinico/$ruta')
                .replace(queryParameters: filtros),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (await identidad() != token) {
        throw const MedicionesException('La sesión cambió.', statusCode: 401);
      }
      if (r.statusCode != 200) {
        const mensajes = {
          401: 'Tu sesión expiró. Inicia sesión nuevamente.',
          403: 'No tienes autorización para consultar estos resultados.',
          404: 'La consulta o el resultado ya no está disponible.',
          422: 'Revisa los filtros seleccionados.',
          503: 'La clínica no está disponible. Reintenta más tarde.',
        };
        throw MedicionesException(
          mensajes[r.statusCode] ?? 'No se pudieron consultar las mediciones.',
          statusCode: r.statusCode,
        );
      }
      return decodificar(r.body);
    } on MedicionesException {
      rethrow;
    } on TimeoutException {
      throw const MedicionesException(
        'El servidor tardó demasiado. Reintenta la consulta.',
      );
    } on FormatException {
      throw const MedicionesException(
        'La respuesta del servidor tiene un formato inválido.',
      );
    } on Exception {
      throw const MedicionesException(
        'No se pudo revalidar el acceso. Revisa tu conexión.',
      );
    }
  }

  Future<PaginaMediciones> consultar({
    int? consultaId,
    FiltrosMediciones filtros = const FiltrosMediciones(),
    int pagina = 1,
    int tamano = 20,
  }) async {
    final j = await _get(
      consultaId == null
          ? 'mis-mediciones'
          : 'mi-informacion/consultas/$consultaId/mediciones',
      {...filtros.parametros, 'page': '$pagina', 'page_size': '$tamano'},
    );
    return PaginaMediciones.fromJson(j);
  }

  Future<EvolucionVisual> evolucion(FiltrosMediciones filtros) async =>
      EvolucionVisual.fromJson(
        await _get('mi-evolucion-visual', filtros.parametros),
      );
}
