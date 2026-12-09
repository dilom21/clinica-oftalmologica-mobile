import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:clinica_oftalmologica_mobile/features/citas/models/cita_models.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/models/turno_digital.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/pages/mi_codigo_qr_page.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/pages/mi_turno_page.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/services/turnos_digitales_service.dart';

const Map<String, String> _headers = <String, String>{
  'content-type': 'application/json',
};

Cita _cita() => Cita(
  id: 77,
  pacienteId: 31,
  oftalmologoId: 12,
  fecha: DateTime(2026, 12, 8),
  horaInicio: '14:00:00',
  horaFin: '14:30:00',
  estado: 'PROGRAMADA',
);

CodigoQrTurno _qr({DateTime? expiraEn}) => CodigoQrTurno(
  citaId: 77,
  qrPayload: 'tqr:v1:payload-de-prueba',
  expiraEn: expiraEn ?? DateTime.now().add(const Duration(minutes: 5)),
  estado: EstadoTurnoDigital.pendienteCheckin,
);

TurnoPaciente _turno({
  int citaId = 77,
  int? numero = 12,
  String estado = 'EN_ESPERA',
  int pacientesDelante = 3,
}) => TurnoPaciente(
  id: 8,
  citaId: citaId,
  oftalmologoId: 12,
  oftalmologoNombre: 'Dra. Ruiz',
  numero: numero,
  estado: estado,
  fecha: DateTime(2026, 12, 8),
  llegadaAt: DateTime.utc(2026, 12, 8, 13, 58),
  pacientesDelante: pacientesDelante,
);

void main() {
  testWidgets('muestra el QR entregado por backend y su cuenta regresiva', (
    WidgetTester tester,
  ) async {
    final client = MockClient((_) async => http.Response('[]', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: MiCodigoQrPage(
          cita: _cita(),
          oftalmologoNombre: 'Dra. Ruiz',
          codigoInicial: _qr(),
          service: TurnosDigitalesService(
            client: client,
            leerToken: () async => 'jwt-test',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('turno-qr')), findsOneWidget);
    expect(find.textContaining('Válido por'), findsOneWidget);
    expect(find.textContaining('Presenta este código'), findsOneWidget);
    expect(find.text('Dra. Ruiz'), findsOneWidget);
  });

  testWidgets('oculta un QR ya expirado usando expira_en del servidor', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MiCodigoQrPage(
          cita: _cita(),
          oftalmologoNombre: 'Dra. Ruiz',
          codigoInicial: _qr(
            expiraEn: DateTime.now().subtract(const Duration(seconds: 1)),
          ),
          service: TurnosDigitalesService(
            client: MockClient((_) async => http.Response('[]', 200)),
            leerToken: () async => 'jwt-test',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('turno-qr')), findsNothing);
    expect(find.text('El código QR expiró'), findsOneWidget);
  });

  testWidgets('detecta check-in asociado a la cita correcta y abre Mi turno', (
    WidgetTester tester,
  ) async {
    final client = MockClient((http.Request request) async {
      expect(request.url.queryParameters['fecha'], '2026-12-08');
      return http.Response(
        jsonEncode(<dynamic>[
          <String, dynamic>{
            'id': 6,
            'cita_id': 76,
            'oftalmologo_id': 12,
            'oftalmologo_nombre': 'Dra. Ruiz',
            'numero': 4,
            'estado': 'EN_ESPERA',
            'fecha': '2026-12-08',
            'llegada_at': '2026-12-08T13:50:00Z',
            'pacientes_delante': 0,
          },
          <String, dynamic>{
            'id': 8,
            'cita_id': 77,
            'oftalmologo_id': 12,
            'oftalmologo_nombre': 'Dra. Ruiz',
            'numero': 12,
            'estado': 'EN_ESPERA',
            'fecha': '2026-12-08',
            'llegada_at': '2026-12-08T13:58:00Z',
            'pacientes_delante': 3,
          },
        ]),
        200,
        headers: _headers,
      );
    });
    await tester.pumpWidget(
      MaterialApp(
        home: MiCodigoQrPage(
          cita: _cita(),
          oftalmologoNombre: 'Dra. Ruiz',
          codigoInicial: _qr(),
          service: TurnosDigitalesService(
            client: client,
            leerToken: () async => 'jwt-test',
          ),
        ),
      ),
    );
    // El countdown del QR mantiene un Timer.periodic activo; se avanza solo
    // el tiempo de transición de navegación sin esperar que el reloj se pare.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text('Mi turno'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Pacientes por delante'), findsOneWidget);
  });

  testWidgets('Mi turno muestra estado, médico y pacientes por delante', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MiTurnoPage(
          cita: _cita(),
          turnoInicial: _turno(),
          oftalmologoNombre: 'Dra. Ruiz',
          service: TurnosDigitalesService(
            client: MockClient((_) async => http.Response('[]', 200)),
            leerToken: () async => 'jwt-test',
          ),
        ),
      ),
    );

    expect(find.text('12'), findsOneWidget);
    expect(find.text('En espera'), findsOneWidget);
    expect(find.text('Dra. Ruiz'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Actualizar turno'), 240);
    expect(find.text('Actualizar turno'), findsOneWidget);
  });

  testWidgets('un turno terminal detiene el sondeo periódico', (
    WidgetTester tester,
  ) async {
    int consultas = 0;
    final service = TurnosDigitalesService(
      client: MockClient((_) async {
        consultas++;
        return http.Response('[]', 200, headers: _headers);
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiTurnoPage(
          cita: _cita(),
          turnoInicial: _turno(estado: 'ATENDIDO'),
          oftalmologoNombre: 'Dra. Ruiz',
          service: service,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 30));

    expect(consultas, 0);
    expect(find.text('Tu atención ha finalizado.'), findsOneWidget);
  });

  testWidgets('consulta a los 15 segundos y no hace peticiones superpuestas', (
    WidgetTester tester,
  ) async {
    int consultas = 0;
    final service = TurnosDigitalesService(
      client: MockClient((_) async {
        consultas++;
        return http.Response('[]', 200, headers: _headers);
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiTurnoPage(
          cita: _cita(),
          turnoInicial: _turno(),
          oftalmologoNombre: 'Dra. Ruiz',
          service: service,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 14));
    expect(consultas, 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(consultas, 1);
    await tester.pump(const Duration(seconds: 45));
    await tester.pump();
    expect(consultas, 4);
  });

  testWidgets('suspende el sondeo en segundo plano y actualiza al reanudar', (
    WidgetTester tester,
  ) async {
    int consultas = 0;
    final service = TurnosDigitalesService(
      client: MockClient((_) async {
        consultas++;
        return http.Response('[]', 200, headers: _headers);
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiCodigoQrPage(
          cita: _cita(),
          oftalmologoNombre: 'Dra. Ruiz',
          codigoInicial: _qr(),
          service: service,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(consultas, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(consultas, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(consultas, 2);
  });

  testWidgets('salir de Mi turno libera el temporizador de actualización', (
    WidgetTester tester,
  ) async {
    int consultas = 0;
    final service = TurnosDigitalesService(
      client: MockClient((_) async {
        consultas++;
        return http.Response('[]', 200, headers: _headers);
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiTurnoPage(
          cita: _cita(),
          turnoInicial: _turno(),
          oftalmologoNombre: 'Dra. Ruiz',
          service: service,
        ),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 30));
    expect(consultas, 0);
  });

  testWidgets('refresca el turno manualmente y conserva datos ante error', (
    WidgetTester tester,
  ) async {
    int consultas = 0;
    final service = TurnosDigitalesService(
      client: MockClient((_) async {
        consultas++;
        return http.Response(
          jsonEncode(<String, String>{'detail': 'conexión temporal'}),
          503,
          headers: _headers,
        );
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiTurnoPage(
          cita: _cita(),
          turnoInicial: _turno(estado: 'LLAMADO'),
          oftalmologoNombre: 'Dra. Ruiz',
          service: service,
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Actualizar turno'), 240);
    await tester.tap(find.text('Actualizar turno'));
    await tester.pump();
    await tester.pump();

    expect(consultas, 1);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Es tu turno'), findsOneWidget);
    expect(find.text('conexión temporal'), findsOneWidget);
  });

  testWidgets('la renovación repetida no envía solicitudes simultáneas', (
    WidgetTester tester,
  ) async {
    int renovaciones = 0;
    final Completer<http.Response> respuesta = Completer<http.Response>();
    final service = TurnosDigitalesService(
      client: MockClient((http.Request request) async {
        if (request.method == 'POST') {
          renovaciones++;
          return respuesta.future;
        }
        return http.Response('[]', 200, headers: _headers);
      }),
      leerToken: () async => 'jwt-test',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MiCodigoQrPage(
          cita: _cita(),
          oftalmologoNombre: 'Dra. Ruiz',
          codigoInicial: _qr(
            expiraEn: DateTime.now().subtract(const Duration(seconds: 1)),
          ),
          service: service,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Renovar código QR'));
    await tester.pump();
    await tester.tap(find.text('Renovar código QR'));
    await tester.pump();

    expect(renovaciones, 1);
    respuesta.complete(
      http.Response(
        jsonEncode(<String, dynamic>{
          'cita_id': 77,
          'qr_payload': 'tqr:v1:nuevo-payload',
          'expira_en': DateTime.now()
              .add(const Duration(minutes: 2))
              .toUtc()
              .toIso8601String(),
          'estado': 'PENDIENTE_CHECKIN',
        }),
        200,
        headers: _headers,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('turno-qr')), findsOneWidget);
  });
}
