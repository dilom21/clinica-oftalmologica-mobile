import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';
import '../models/lista_espera_models.dart';

class ListaEsperaException implements Exception {
  const ListaEsperaException(
    this.mensaje, {
    this.status,
    this.incierto = false,
    this.sesionCambiada = false,
  });
  final String mensaje;
  final int? status;
  final bool incierto, sesionCambiada;
  @override
  String toString() => mensaje;
}

class ListaEsperaService {
  ListaEsperaService({
    http.Client? client,
    Future<String?> Function()? leerToken,
    Future<String?> Function()? leerClinica,
    String? baseUrl,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _propio = client == null,
       _token = leerToken ?? (() => TokenStorage().getToken()),
       _clinica = leerClinica ?? (() => TokenStorage().getEmpresaCodigo()),
       _base = baseUrl ?? ApiConfig.baseUrl;
  final http.Client _client;
  final bool _propio;
  final Future<String?> Function() _token, _clinica;
  final String _base;
  final Duration timeout;
  bool _cerrado = false;
  static const _prefijo = '/agenda-citas/lista-espera';

  Future<String?> huellaSesion() async {
    final token = await _token(), clinica = await _clinica();
    if (token == null || token.isEmpty || clinica == null || clinica.isEmpty) {
      return null;
    }
    return sha256.convert(utf8.encode('$clinica\u0000$token')).toString();
  }

  Future<Map<String, dynamic>> _enviar(
    String metodo,
    String ruta, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    if (_cerrado) {
      throw const ListaEsperaException(
        'La pantalla se cerró.',
        sesionCambiada: true,
      );
    }
    final token = await _token(), huella = await huellaSesion();
    if (token == null || huella == null) {
      throw const ListaEsperaException(
        'Tu sesión expiró. Vuelve a ingresar.',
        status: 401,
      );
    }
    if (token != await _token()) {
      throw const ListaEsperaException(
        'La sesión cambió.',
        sesionCambiada: true,
      );
    }
    final uri = Uri.parse('$_base$_prefijo$ruta')
        .replace(queryParameters: query);
    final headers = {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };
    final escribe = metodo != 'GET';
    try {
      final http.Response response = await (switch (metodo) {
        'POST' => _client.post(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
        'PATCH' => _client.patch(uri, headers: headers),
        _ => _client.get(uri, headers: headers),
      }).timeout(timeout);
      if (_cerrado || huella != await huellaSesion()) {
        throw const ListaEsperaException(
          'La sesión cambió. Se descartó la respuesta.',
          sesionCambiada: true,
        );
      }
      if (response.statusCode != 200 && response.statusCode != 201) {
        const mensajes = {
          400: 'La fecha o franja está fuera de vigencia. Revisa tus preferencias.',
          401: 'Tu sesión expiró. Vuelve a ingresar.',
          403: 'No tienes autorización para esta operación.',
          404: 'La oferta o solicitud no existe o no pertenece a tu sesión.',
          409: 'El estado o la disponibilidad cambió. Actualiza antes de continuar.',
          422: 'Revisa la fecha, la franja horaria y el motivo.',
          503: 'La clínica no está disponible o aún no habilitó la lista de espera.',
        };
        throw ListaEsperaException(
          mensajes[response.statusCode] ?? 'No se pudo completar la operación.',
          status: response.statusCode,
        );
      }
      return objetoEspera(jsonDecode(utf8.decode(response.bodyBytes)));
    } on ListaEsperaException {
      rethrow;
    } on TimeoutException {
      throw ListaEsperaException(
        'El servidor tardó demasiado. Actualiza para comprobar el resultado.',
        incierto: escribe,
      );
    } on FormatException {
      throw ListaEsperaException(
        'El servidor devolvió una respuesta incompleta. Actualiza antes de continuar.',
        incierto: escribe,
      );
    } on Exception {
      throw ListaEsperaException(
        'No se pudo conectar. Comprueba tu conexión y actualiza.',
        incierto: escribe,
      );
    }
  }

  Future<T> _leer<T>(
    Future<Map<String, dynamic>> respuesta,
    T Function(Map<String, dynamic>) parse, {
    bool escritura = false,
  }) async {
    final j = await respuesta;
    try {
      return parse(j);
    } on Object {
      throw ListaEsperaException(
        'La respuesta del servidor no tiene el formato esperado. Actualiza para comprobar el estado.',
        incierto: escritura,
      );
    }
  }

  Map<String, String> _params(String? estado, int page, int pageSize) => {
    if (estado != null && estado.isNotEmpty) 'estado': estado,
    'page': '$page',
    'page_size': '$pageSize',
  };
  Future<SolicitudOperacion> registrar(PreferenciaEspera datos) => _leer(
    _enviar('POST', '/solicitudes', body: datos.toJson()),
    SolicitudOperacion.fromJson,
    escritura: true,
  );
  Future<PaginaEspera<SolicitudEspera>> solicitudes({
    String? estado,
    int page = 1,
    int pageSize = 20,
  }) => _leer(
    _enviar('GET', '/mis-solicitudes', query: _params(estado, page, pageSize)),
    (j) => PaginaEspera.fromJson(j, SolicitudEspera.fromJson),
  );
  Future<SolicitudOperacion> cancelar(int id) => _leer(
    _enviar('PATCH', '/solicitudes/$id/cancelar'),
    SolicitudOperacion.fromJson,
    escritura: true,
  );
  Future<PaginaEspera<OfertaEspera>> ofertas({
    String? estado,
    int page = 1,
    int pageSize = 20,
  }) => _leer(
    _enviar('GET', '/mis-ofertas', query: _params(estado, page, pageSize)),
    (j) => PaginaEspera.fromJson(j, OfertaEspera.fromJson),
  );
  Future<OfertaOperacion> detalle(int id) =>
      _leer(_enviar('GET', '/ofertas/$id'), OfertaOperacion.fromJson);
  Future<OfertaOperacion> aceptar(int id) =>
      _leer(_enviar('POST', '/ofertas/$id/aceptar'), (j) {
        final r = OfertaOperacion.fromJson(j);
        if (r.cita == null || r.oferta.estado != EstadoEspera.aceptada) {
          throw const FormatException('Aceptación incompleta');
        }
        return r;
      }, escritura: true);
  Future<OfertaOperacion> rechazar(int id) => _leer(
    _enviar('POST', '/ofertas/$id/rechazar'),
    OfertaOperacion.fromJson,
    escritura: true,
  );
  void dispose() {
    _cerrado = true;
    if (_propio) _client.close();
  }
}
