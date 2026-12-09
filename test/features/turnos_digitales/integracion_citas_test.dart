import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:clinica_oftalmologica_mobile/features/citas/pages/cita_detalle_page.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/services/agenda_service.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/services/turnos_digitales_service.dart';

const Map<String, String> _headers = <String, String>{
  'content-type': 'application/json',
};

String _fecha(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _citaJson(DateTime fecha) => <String, dynamic>{
  'id': 77,
  'paciente_id': 31,
  'oftalmologo_id': 12,
  'fecha': _fecha(fecha),
  'hora_inicio': '14:00:00',
  'hora_fin': '14:30:00',
  'estado': 'PROGRAMADA',
  'motivo': null,
  'observaciones': null,
  'fecha_registro': null,
  'fecha_actualizacion': null,
};

void main() {
  Future<void> mostrarDetalle(
    WidgetTester tester, {
    required Map<String, dynamic>? turno,
  }) async {
    final DateTime fecha = DateTime.now().add(const Duration(days: 1));
    final AgendaService agenda = AgendaService(
      client: MockClient((http.Request request) async {
        if (request.url.path == '/agenda-citas/citas/77') {
          return http.Response(
            jsonEncode(_citaJson(fecha)),
            200,
            headers: _headers,
          );
        }
        if (request.url.path == '/agenda-citas/oftalmologos') {
          return http.Response(
            jsonEncode(<dynamic>[
              <String, dynamic>{
                'id': 12,
                'matricula': 'MAT-12',
                'nombres': 'Rosa',
                'apellidos': 'Ruiz',
                'especialidad': null,
              },
            ]),
            200,
            headers: _headers,
          );
        }
        fail('Petición inesperada de agenda: ${request.url.path}');
      }),
      leerToken: () async => 'jwt-test',
    );
    final TurnosDigitalesService turnos = TurnosDigitalesService(
      client: MockClient((http.Request request) async {
        expect(request.url.path, '/turnos/mios');
        expect(request.url.queryParameters['fecha'], _fecha(fecha));
        return http.Response(
          jsonEncode(turno == null ? <dynamic>[] : <dynamic>[turno]),
          200,
          headers: _headers,
        );
      }),
      leerToken: () async => 'jwt-test',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CitaDetallePage(
          citaId: 77,
          agendaService: agenda,
          turnosDigitalesService: turnos,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('ofrece Mostrar código QR cuando no existe turno asignado', (
    WidgetTester tester,
  ) async {
    await mostrarDetalle(tester, turno: null);
    await tester.scrollUntilVisible(find.text('Mostrar código QR'), 260);
    expect(find.text('Mostrar código QR'), findsOneWidget);
    expect(find.text('Reprogramar cita'), findsOneWidget);
    expect(find.text('Cancelar cita'), findsOneWidget);
  });

  testWidgets('ofrece Consultar mi turno tras check-in y no emite otro QR', (
    WidgetTester tester,
  ) async {
    final DateTime fecha = DateTime.now().add(const Duration(days: 1));
    await mostrarDetalle(
      tester,
      turno: <String, dynamic>{
        'id': 8,
        'cita_id': 77,
        'oftalmologo_id': 12,
        'oftalmologo_nombre': 'Rosa Ruiz',
        'numero': 12,
        'estado': 'EN_ESPERA',
        'fecha': _fecha(fecha),
        'llegada_at': '2026-12-08T13:58:00Z',
        'pacientes_delante': 3,
      },
    );
    await tester.scrollUntilVisible(find.text('Consultar mi turno'), 260);
    expect(find.text('Consultar mi turno'), findsOneWidget);
    expect(find.text('Mostrar código QR'), findsNothing);
  });
}
