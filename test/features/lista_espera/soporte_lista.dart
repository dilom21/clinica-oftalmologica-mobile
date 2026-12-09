import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/controllers/lista_espera_controller.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/models/lista_espera_models.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/services/lista_espera_service.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/services/agenda_service.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/models/cita_models.dart';

final ahora = DateTime.now().toUtc();
final dia = DateTime(
  ahoraBolivia(ahora).year,
  ahoraBolivia(ahora).month,
  ahoraBolivia(ahora).day + 2,
);
Map<String, dynamic> solicitudJson({String estado = 'ACTIVA', int id = 3}) => {
  'id': id,
  'oftalmologo_id': 1,
  'fecha_preferida': fechaIso(dia),
  'hora_inicio_preferida': '09:00:00',
  'hora_fin_preferida': '09:30:00',
  'motivo': null,
  'fecha_solicitud': ahora.toIso8601String(),
  'fecha_expiracion': ahora.add(const Duration(days: 2)).toIso8601String(),
  'fecha_actualizacion': ahora.toIso8601String(),
  'estado': estado,
};
Map<String, dynamic> ofertaJson({
  String estado = 'PENDIENTE',
  DateTime? expira,
}) => {
  'id': 7,
  'lista_espera_id': 3,
  'oftalmologo_id': 1,
  'fecha': fechaIso(dia),
  'hora_inicio': '09:00:00',
  'hora_fin': '09:30:00',
  'fecha_generacion': ahora.toIso8601String(),
  'fecha_expiracion': (expira ?? ahora.add(const Duration(minutes: 5)))
      .toIso8601String(),
  'fecha_respuesta': estado == 'ACEPTADA' ? ahora.toIso8601String() : null,
  'fecha_cierre': null,
  'estado': estado,
  'cita_generada_id': estado == 'ACEPTADA' ? 9 : null,
};
Map<String, dynamic> citaJson() => {
  'id': 9,
  'paciente_id': 101,
  'oftalmologo_id': 1,
  'fecha': fechaIso(dia),
  'hora_inicio': '09:00:00',
  'hora_fin': '09:30:00',
  'estado': 'PROGRAMADA',
  'motivo': null,
  'observaciones': null,
};
Map<String, dynamic> medicoJson() => {
  'id': 1,
  'nombres': 'Ana',
  'apellidos': 'Pérez',
  'matricula': 'PR-1',
  'especialidad': null,
};
Map<String, dynamic> paginaJson(
  List<Object> items, {
  int page = 1,
  int total = 1,
}) => {
  'items': items,
  'page': page,
  'page_size': 20,
  'total': total,
  'total_pages': (total / 20).ceil(),
  'servidor_ahora': ahora.toIso8601String(),
};
http.Response respuesta(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class EntornoLista {
  String? token = 'jwt-sintetico-a', clinica = 'CLINICA_A';
  String estadoSolicitud = 'ACTIVA', estadoOferta = 'PENDIENTE';
  int total = 1;
  bool vacio = false;
  DateTime? expira;
  final requests = <http.Request>[];
  final errores = <String, int>{};
  Future<http.Response> Function(http.Request)? interceptar;
  late final client = MockClient((r) async {
    requests.add(r);
    if (interceptar != null) return interceptar!(r);
    return responder(r);
  });
  late final api = ListaEsperaService(
    client: client,
    leerToken: () async => token,
    leerClinica: () async => clinica,
  );
  late final agenda = AgendaService(
    client: client,
    leerToken: () async => token,
  );
  late final controller = ListaEsperaController(service: api, agenda: agenda);
  http.Response responder(http.Request r) {
    final path = r.url.path;
    final key = '$path:${r.method}';
    if (errores.containsKey(key)) {
      return respuesta({
        'detail': 'mensaje interno no mostrable',
      }, errores[key]!);
    }
    if (path.endsWith('/oftalmologos')) return respuesta([medicoJson()]);
    if (path.endsWith('/mis-solicitudes')) {
      final filtro = r.url.queryParameters['estado'];
      return respuesta(
        paginaJson(
          vacio || (filtro != null && filtro != estadoSolicitud)
              ? []
              : [solicitudJson(estado: estadoSolicitud)],
          page: int.parse(r.url.queryParameters['page'] ?? '1'),
          total: vacio ? 0 : total,
        ),
      );
    }
    if (path.endsWith('/mis-ofertas')) {
      return respuesta(
        paginaJson(
          vacio ? [] : [ofertaJson(estado: estadoOferta, expira: expira)],
        ),
      );
    }
    if (path.endsWith('/cancelar')) {
      estadoSolicitud = 'CANCELADA';
      return respuesta({
        'solicitud': solicitudJson(estado: estadoSolicitud),
        'servidor_ahora': ahora.toIso8601String(),
      });
    }
    if (path.endsWith('/solicitudes') && r.method == 'POST') {
      return respuesta({
        'solicitud': solicitudJson(),
        'servidor_ahora': ahora.toIso8601String(),
      }, 201);
    }
    if (path.endsWith('/aceptar')) {
      estadoOferta = 'ACEPTADA';
      estadoSolicitud = 'CUMPLIDA';
      return respuesta({
        'oferta': ofertaJson(estado: estadoOferta),
        'cita': citaJson(),
        'servidor_ahora': ahora.toIso8601String(),
      });
    }
    if (path.endsWith('/rechazar')) estadoOferta = 'RECHAZADA';
    if (path.contains('/ofertas/')) {
      return respuesta({
        'oferta': ofertaJson(estado: estadoOferta, expira: expira),
        'servidor_ahora': ahora.toIso8601String(),
      });
    }
    if (path.endsWith('/citas/9')) return respuesta(citaJson());
    if (path.endsWith('/citas')) return respuesta([citaJson()]);
    throw StateError('Endpoint inesperado: $path');
  }

  PreferenciaEspera preferencia() => PreferenciaEspera(
    oftalmologoId: 1,
    fecha: dia,
    inicio: '09:00:00',
    fin: '09:30:00',
  );
  void dispose() {
    controller.dispose();
    api.dispose();
    client.close();
  }
}
