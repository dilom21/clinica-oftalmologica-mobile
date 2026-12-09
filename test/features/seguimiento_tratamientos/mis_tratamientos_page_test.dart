import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/seguimiento_tratamientos/pages/mis_tratamientos_page.dart';
import 'package:clinica_oftalmologica_mobile/features/seguimiento_tratamientos/services/seguimiento_tratamientos_service.dart';

final _horaActual = DateTime.utc(2026, 12, 9, 12);
const _fecha = '2026-12-09';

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
    'detalle': {
      'id': 12,
      'receta_id': 5,
      'medicamento': 'Timolol',
      'presentacion': 'Colirio 0,5%',
      'dosis': '1 gota',
      'frecuencia': 'Dos veces al día',
      'duracion': '30 días',
      'indicaciones': 'Uso oftálmico',
    },
  },
  'horarios': [
    {
      'id': 15,
      'dia_semana': 3,
      'hora_local': '08:30:00',
      'vigencia_desde': '2026-12-01',
      'vigencia_hasta': '2026-12-30',
    },
  ],
  'paciente': null,
};

Map<String, dynamic> _aplicacion({
  String estado = 'PENDIENTE',
  String instant = '2026-12-09T11:00:00Z',
  int version = 1,
}) => {
  'id': 27,
  'seguimiento_id': 9,
  'horario_id': 15,
  'fecha_local': _fecha,
  'hora_local': '08:30:00',
  'instante_programado': instant,
  'estado': estado,
  'registrado_por_usuario_id': null,
  'registrado_en': null,
  'actualizado_en': instant,
  'version': version,
};

Map<String, dynamic> _totales({Object? porcentaje = 75.0}) => {
  'total_aplicaciones': 4,
  'realizadas': 2,
  'omitidas': 1,
  'pendientes': 0,
  'vencidas_sin_confirmacion': 1,
  'anuladas': 0,
  'futuras': 0,
  'total_evaluable': 4,
  'porcentaje': porcentaje,
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

SeguimientoTratamientosService _service({
  String estado = 'PENDIENTE',
  String instant = '2026-12-09T11:00:00Z',
  bool porcentajeNull = false,
  int patchStatus = 200,
  void Function(String method, String path)? requestLog,
}) => SeguimientoTratamientosService(
  leerToken: () async => 'jwt-paciente-test',
  client: MockClient((request) async {
    requestLog?.call(request.method, request.url.path);
    if (request.url.path.endsWith('/mios') && request.method == 'GET') {
      return _json({
        'items': [_seguimiento()],
        'pagina': 1,
        'tamano_pagina': 20,
        'total': 1,
      });
    }
    if (request.url.path.endsWith('/mios/9')) return _json(_seguimiento());
    if (request.url.path.endsWith('/9/aplicaciones')) {
      return _json({
        'items': [_aplicacion(estado: estado, instant: instant)],
        'fecha_desde': _fecha,
        'fecha_hasta': _fecha,
        'total': 1,
        'pagina': 1,
        'tamano_pagina': 100,
      });
    }
    if (request.url.path.endsWith('/9/adherencia')) {
      return _json({
        'seguimiento_id': 9,
        'fecha_desde': _fecha,
        'fecha_hasta': _fecha,
        'zona_horaria': 'America/La_Paz',
        'agrupacion': request.url.queryParameters['agrupacion'],
        'totales': _totales(porcentaje: porcentajeNull ? null : 75.0),
        'serie': [],
      });
    }
    if (request.method == 'PATCH') {
      if (patchStatus != 200) {
        return _json({
          'detail': 'La aplicación cambió; actualiza la información',
        }, patchStatus);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      return _json(
        _aplicacion(
          estado: body['estado'] as String,
          instant: instant,
          version: 2,
        ),
      );
    }
    return _json({'detail': 'Ruta inesperada'}, 500);
  }),
);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    350,
    scrollable: find.byType(Scrollable).last,
  );
}

void main() {
  testWidgets(
    'consulta solo datos propios y muestra prescripción, horarios y aplicaciones',
    (tester) async {
      final calls = <String>[];
      final service = _service(
        requestLog: (method, path) => calls.add('$method $path'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MisTratamientosPage(service: service, ahora: () => _horaActual),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Timolol'), findsOneWidget);
      expect(find.textContaining('Dosis: 1 gota'), findsOneWidget);
      expect(calls.single, 'GET /seguimiento-tratamientos/mios');

      await tester.tap(find.byKey(const Key('tratamiento-9')));
      await tester.pumpAndSettle();
      expect(
        find.text('Horarios indicados por tu oftalmólogo'),
        findsOneWidget,
      );
      expect(find.text('Miércoles · 08:30'), findsOneWidget);
      final nota = find.textContaining(
        'El cumplimiento corresponde a tu registro personal del tratamiento.',
      );
      await _scrollTo(tester, nota);
      expect(nota, findsOneWidget);
      expect(calls, contains('GET /seguimiento-tratamientos/mios/9'));
      expect(calls.any((call) => call.contains('paciente_id')), isFalse);
    },
  );

  testWidgets(
    'solo confirma éxito tras respuesta del backend con la versión actualizada',
    (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: MisTratamientosPage(
            service: _service(
              requestLog: (method, path) => calls.add('$method $path'),
            ),
            ahora: () => _horaActual,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tratamiento-9')));
      await tester.pumpAndSettle();
      final registrar = find.byKey(const Key('registrar-realizada-27'));
      await _scrollTo(tester, registrar);
      await tester.tap(registrar);
      await tester.pumpAndSettle();
      expect(find.textContaining('¿Confirmas que registras'), findsOneWidget);
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(find.text('Tu registro fue guardado.'), findsOneWidget);
      expect(calls.where((call) => call.startsWith('PATCH ')), hasLength(1));
      expect(
        calls
            .where(
              (call) => call == 'GET /seguimiento-tratamientos/9/aplicaciones',
            )
            .length,
        greaterThanOrEqualTo(2),
      );
    },
  );

  testWidgets(
    'aplicación futura y anulada no muestran acciones para registrarla',
    (tester) async {
      for (final estado in ['FUTURA', 'ANULADA', 'VENCIDA_SIN_CONFIRMACION']) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(estado),
            home: MisTratamientosPage(
              ahora: () => _horaActual,
              service: _service(
                estado: estado,
                instant: estado == 'FUTURA'
                    ? '2026-12-09T13:00:00Z'
                    : estado == 'VENCIDA_SIN_CONFIRMACION'
                    ? '2026-12-07T11:00:00Z'
                    : '2026-12-09T11:00:00Z',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tratamiento-9')));
        await tester.pumpAndSettle();
        final mensaje = find.text(
          estado == 'FUTURA'
              ? 'Podrás registrar esta aplicación en su horario programado.'
              : estado == 'ANULADA'
              ? 'Esta aplicación ya no está programada.'
              : 'El plazo de registro o corrección terminó.',
        );
        await _scrollTo(tester, mensaje);
        expect(find.byKey(const Key('registrar-realizada-27')), findsNothing);
        expect(find.byKey(const Key('registrar-omitida-27')), findsNothing);
      }
    },
  );

  testWidgets('porcentaje null se presenta como sin aplicaciones evaluables', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MisTratamientosPage(
          service: _service(porcentajeNull: true),
          ahora: () => _horaActual,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tratamiento-9')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi adherencia'));
    await tester.pumpAndSettle();
    final sinEvaluables = find.text('Sin aplicaciones evaluables.');
    await _scrollTo(tester, sinEvaluables);
    expect(sinEvaluables, findsOneWidget);
    expect(find.text('0.0%'), findsNothing);
  });

  testWidgets(
    'conflicto 409 no anuncia éxito y vuelve a consultar la aplicación',
    (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: MisTratamientosPage(
            service: _service(
              patchStatus: 409,
              requestLog: (method, path) => calls.add('$method $path'),
            ),
            ahora: () => _horaActual,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tratamiento-9')));
      await tester.pumpAndSettle();
      final registrar = find.byKey(const Key('registrar-omitida-27'));
      await _scrollTo(tester, registrar);
      await tester.tap(registrar);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(find.text('Tu registro fue guardado.'), findsNothing);
      expect(find.textContaining('La aplicación cambió'), findsOneWidget);
      expect(
        calls
            .where(
              (call) => call == 'GET /seguimiento-tratamientos/9/aplicaciones',
            )
            .length,
        greaterThanOrEqualTo(2),
      );
    },
  );
}
