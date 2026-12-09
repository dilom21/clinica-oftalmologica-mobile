import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/seguimiento_tratamientos/services/seguimiento_tratamientos_service.dart';

const _detalle = {
  'id': 12,
  'receta_id': 5,
  'medicamento': 'Timolol',
  'presentacion': 'Colirio',
  'dosis': '1 gota',
  'frecuencia': 'Dos veces al día',
  'duracion': '30 días',
  'indicaciones': null,
};

Map<String, dynamic> _seguimiento() => {
  'id': 9,
  'detalle_receta_id': 12,
  'estado': 'ACTIVO',
  'fecha_inicio': '2026-12-01',
  'fecha_fin': '2026-12-30',
  'zona_horaria': 'America/La_Paz',
  'version': 1,
  'receta': {
    'id': 5,
    'consulta_clinica_id': 7,
    'fecha_emision': '2026-11-30T16:00:00Z',
    'observaciones': null,
    'detalle': _detalle,
  },
  'horarios': [],
  'paciente': null,
};

Map<String, dynamic> _aplicacion({
  String estado = 'REALIZADA',
  int version = 2,
}) => {
  'id': 27,
  'seguimiento_id': 9,
  'horario_id': 15,
  'fecha_local': '2026-12-09',
  'hora_local': '08:30:00',
  'instante_programado': '2026-12-09T12:30:00Z',
  'estado': estado,
  'registrado_por_usuario_id': 7,
  'registrado_en': '2026-12-09T12:40:00Z',
  'actualizado_en': '2026-12-09T12:40:00Z',
  'version': version,
};

Map<String, dynamic> _totales() => {
  'total_aplicaciones': 1,
  'realizadas': 1,
  'omitidas': 0,
  'pendientes': 0,
  'vencidas_sin_confirmacion': 0,
  'anuladas': 0,
  'futuras': 0,
  'total_evaluable': 1,
  'porcentaje': 100.0,
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  final base = '/seguimiento-tratamientos';

  test('consulta solamente mios y no agrega paciente_id al contrato', () async {
    final service = SeguimientoTratamientosService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '$base/mios');
        expect(request.url.queryParameters, {
          'pagina': '2',
          'tamano_pagina': '10',
        });
        expect(request.url.queryParameters.containsKey('paciente_id'), isFalse);
        expect(request.headers['Authorization'], 'Bearer jwt-paciente-prueba');
        return _json({
          'items': [_seguimiento()],
          'pagina': 2,
          'tamano_pagina': 10,
          'total': 11,
        });
      }),
      leerToken: () async => 'jwt-paciente-prueba',
    );
    final page = await service.misTratamientos(pagina: 2, tamanoPagina: 10);
    expect(page.items.single.detalle.medicamento, 'Timolol');
    expect(page.total, 11);
  });

  test('consulta un tratamiento propio en su endpoint específico', () async {
    final service = SeguimientoTratamientosService(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '$base/mios/9');
        return _json(_seguimiento());
      }),
      leerToken: () async => 'token',
    );
    expect((await service.miTratamiento(9)).version, 1);
  });

  test('consulta aplicaciones y adherencia con fechas calendario y agrupación exacta', () async {
    final service = SeguimientoTratamientosService(
      client: MockClient((request) async {
        if (request.url.path == '$base/9/aplicaciones') {
          expect(request.url.queryParameters, {
            'fecha_desde': '2026-12-09',
            'fecha_hasta': '2026-12-09',
            'pagina': '1',
            'tamano_pagina': '100',
          });
          return _json({
            'items': [_aplicacion()],
            'fecha_desde': '2026-12-09',
            'fecha_hasta': '2026-12-09',
            'total': 1,
            'pagina': 1,
            'tamano_pagina': 100,
          });
        }
        expect(request.url.path, '$base/9/adherencia');
        expect(request.url.queryParameters['agrupacion'], 'DIA');
        return _json({
          'seguimiento_id': 9,
          'fecha_desde': '2026-12-09',
          'fecha_hasta': '2026-12-09',
          'zona_horaria': 'America/La_Paz',
          'agrupacion': 'DIA',
          'totales': _totales(),
          'serie': [],
        });
      }),
      leerToken: () async => 'token',
    );
    final fecha = DateTime(2026, 12, 9);
    final aplicaciones = await service.aplicaciones(
      seguimientoId: 9,
      fechaDesde: fecha,
      fechaHasta: fecha,
    );
    final adherencia = await service.adherencia(
      seguimientoId: 9,
      fechaDesde: fecha,
      fechaHasta: fecha,
      agrupacion: 'DIA',
    );
    expect(aplicaciones.items.single.estado, 'REALIZADA');
    expect(adherencia.totales.porcentaje, 100.0);
  });

  test('PATCH envía estado y versión, y refleja versión confirmada', () async {
    final service = SeguimientoTratamientosService(
      client: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '$base/aplicaciones/27');
        expect(jsonDecode(request.body), {'estado': 'OMITIDA', 'version': 2});
        return _json(_aplicacion(estado: 'OMITIDA', version: 3));
      }),
      leerToken: () async => 'token',
    );
    final result = await service.actualizarAplicacion(
      aplicacionId: 27,
      estado: 'OMITIDA',
      version: 2,
    );
    expect(result.estado, 'OMITIDA');
    expect(result.version, 3);
  });

  test('traduce 401, 403, 404, 409, 422 y errores de conexión', () async {
    for (final status in [401, 403, 404, 409, 422]) {
      final service = SeguimientoTratamientosService(
        client: MockClient(
          (_) async => _json({'detail': 'Error de prueba'}, status),
        ),
        leerToken: () async => 'token',
      );
      await expectLater(
        service.misTratamientos(),
        throwsA(
          isA<SeguimientoTratamientosException>().having(
            (e) => e.statusCode,
            'status',
            status,
          ),
        ),
      );
    }
    final offline = SeguimientoTratamientosService(
      client: MockClient((_) async => throw http.ClientException('offline')),
      leerToken: () async => 'token',
    );
    await expectLater(
      offline.misTratamientos(),
      throwsA(
        isA<SeguimientoTratamientosException>().having(
          (e) => e.statusCode,
          'status',
          isNull,
        ),
      ),
    );
  });

  test('sin token falla antes de cualquier llamada HTTP', () async {
    var calls = 0;
    final service = SeguimientoTratamientosService(
      client: MockClient((_) async {
        calls++;
        return _json({});
      }),
      leerToken: () async => null,
    );
    await expectLater(
      service.misTratamientos(),
      throwsA(
        isA<SeguimientoTratamientosException>().having(
          (e) => e.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(calls, 0);
  });
}
