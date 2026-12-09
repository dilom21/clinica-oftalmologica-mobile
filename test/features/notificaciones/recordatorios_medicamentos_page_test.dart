import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/pages/notificaciones_page.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/services/notificaciones_service.dart';
import 'package:clinica_oftalmologica_mobile/features/seguimiento_tratamientos/services/seguimiento_tratamientos_service.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);
const _secureStorage = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

Map<String, dynamic> _preferencias(bool medicamentos) => {
  'push_habilitado': true,
  'citas_creadas': true,
  'citas_confirmadas': true,
  'citas_reprogramadas': true,
  'citas_canceladas': true,
  'recordatorios': true,
  'recordatorios_medicamentos': medicamentos,
  'fecha_actualizacion': '2026-12-09T12:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async {
          if (call.method == 'read') return 'jwt-paciente-test';
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, null);
  });

  testWidgets(
    'muestra preferencia independiente y solo refleja el valor confirmado por API',
    (tester) async {
      var activa = false;
      var escrituras = 0;
      final service = NotificacionesService(
        client: MockClient((request) async {
          if (request.url.path == '/notificaciones' &&
              request.method == 'GET') {
            return _json({
              'items': [],
              'total': 0,
              'page': 1,
              'page_size': 20,
              'total_pages': 0,
            });
          }
          if (request.url.path == '/notificaciones/preferencias' &&
              request.method == 'GET') {
            return _json(_preferencias(activa));
          }
          expect(request.url.path, '/notificaciones/preferencias');
          expect(request.method, 'PUT');
          expect(jsonDecode(request.body), {
            'recordatorios_medicamentos': true,
          });
          escrituras++;
          activa = true;
          return _json(_preferencias(activa));
        }),
      );

      await tester.pumpWidget(
        MaterialApp(home: NotificacionesPage(service: service)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preferencias'));
      await tester.pumpAndSettle();
      final tile = find.byKey(
        const Key('preferencia-recordatorios-medicamentos'),
      );
      expect(tile, findsOneWidget);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(escrituras, 1);
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      expect(find.text('Recordatorios de medicamentos'), findsOneWidget);
    },
  );

  testWidgets('abre Mis tratamientos al pulsar un recordatorio del tipo real', (
    tester,
  ) async {
    final notifications = NotificacionesService(
      client: MockClient((request) async {
        if (request.url.path == '/notificaciones' && request.method == 'GET') {
          return _json({
            'items': [
              {
                'id': 5,
                'tipo': 'RECORDATORIO_MEDICAMENTO',
                'titulo': 'Recordatorio de medicamento',
                'cuerpo': 'Tienes una aplicación programada.',
                'datos': {
                  'ruta': '/seguimiento-tratamientos/mios',
                  'pantalla': 'tratamientos',
                },
                'cita_id': null,
                'leida': false,
                'fecha_creacion': '2026-12-09T12:00:00Z',
              },
            ],
            'total': 1,
            'page': 1,
            'page_size': 20,
            'total_pages': 1,
          });
        }
        if (request.url.path == '/notificaciones/preferencias') {
          return _json(_preferencias(false));
        }
        if (request.url.path == '/notificaciones/5/leida') {
          return _json({'ok': true});
        }
        return _json({'detail': 'Ruta inesperada'}, 500);
      }),
    );
    final treatments = SeguimientoTratamientosService(
      leerToken: () async => 'jwt-paciente-test',
      client: MockClient(
        (request) async =>
            _json({'items': [], 'pagina': 1, 'tamano_pagina': 20, 'total': 0}),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NotificacionesPage(
          service: notifications,
          servicioSeguimiento: treatments,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recordatorio de medicamento'));
    await tester.pumpAndSettle();
    expect(find.text('Mis tratamientos'), findsOneWidget);
    expect(find.text('No tienes tratamientos para mostrar.'), findsOneWidget);
  });
}
