import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:http/http.dart' as transport;
import 'package:clinica_oftalmologica_mobile/core/config/api_config.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/models/preseleccion_cita.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/pages/agendar_cita_view.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/services/agenda_service.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/models/lista_espera_models.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/services/lista_espera_service.dart';

const habilitado = bool.fromEnvironment('LISTA_ESPERA_HTTP_REAL');
const local = 'http://127.0.0.1:8000';

class _SoloLocal extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = (uri) {
          if (uri.host != '127.0.0.1') {
            throw StateError('Origen externo bloqueado');
          }
          return 'DIRECT';
        };
}

// Los sockets no se reutilizan entre el reloj virtual de WidgetTester y runAsync.
class _ClienteLocal extends transport.BaseClient {
  _ClienteLocal(this.io);
  final IOClient io;
  @override
  Future<transport.StreamedResponse> send(transport.BaseRequest request) {
    request.persistentConnection = false;
    return io.send(request);
  }

  @override
  void close() => io.close();
}

void main() {
  testWidgets(
    'Flutter real: registro, Angular, oferta, aceptación, cita y aislamiento PostgreSQL',
    (t) async {
      expect(
        ApiConfig.baseUrl,
        local,
        reason: 'No ejecutar contra una API remota',
      );
      t.view.physicalSize = const Size(430, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final http = HttpOverrides.runWithHttpOverrides(
        () => _ClienteLocal(IOClient(HttpClient())),
        _SoloLocal(),
      );
      final status = jsonDecode(
        (await t.runAsync(() => http.get(Uri.parse('$local/__mobile/status'))))!
            .body,
      ) as Map<String, dynamic>;
      expect(status['entorno'], 'sprint5-mobile-postgres-aislado');
      final dia = DateTime.parse(status['fecha'] as String);
      final token =
          (jsonDecode(
                (await t.runAsync(
                  () => http.get(Uri.parse('$local/__mobile/session/10')),
                ))!.body,
              ) as Map<String, dynamic>)['token']
              as String;
      final api = ListaEsperaService(
        client: http,
        leerToken: () async => token,
        leerClinica: () async => 'SPRINT5-LOCAL-1',
      );
      final agenda = AgendaService(client: http, leerToken: () async => token);
      final boundary = GlobalKey();
      final fonts =
          '${Platform.environment['FLUTTER_ROOT'] ?? 'D:/flutter'}/bin/cache/artifacts/material_fonts';
      for (final pair in [
        ('Roboto', 'roboto-regular.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        final bytes = await t.runAsync(
          () => File('$fonts/${pair.$2}').readAsBytes(),
        );
        await (FontLoader(
          pair.$1,
        )..addFont(Future.value(ByteData.sublistView(bytes!)))).load();
      }
      Future<void> esperar(bool Function() listo) async {
        for (var i = 0; i < 250; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await t.pump(const Duration(milliseconds: 16));
          if (listo()) {
            await t.pump(const Duration(milliseconds: 400));
            return;
          }
        }
        fail('La interfaz no terminó la operación HTTP local');
      }

      Future<void> foto(String nombre) async {
        await t.pump();
        await t.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('docs/evidencias').create(recursive: true);
          await File('docs/evidencias/$nombre.png')
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> angular(String fase) async {
        final result = await t.runAsync(
          () => Process.run('node', [
            'scripts/validar_lista_espera_angular.cjs',
            fase,
          ]),
        );
        expect(result!.exitCode, 0, reason: '${result.stderr}');
      }

      Future<void> tocar(String texto) async {
        final finder = find.text(texto);
        if (finder.evaluate().isEmpty) {
          await t.scrollUntilVisible(
            finder,
            250,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await t.ensureVisible(finder);
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(finder);
        await t.pump();
      }

      Future<void> elegirHora(String boton, String hora, String minutos) async {
        await tocar(boton);
        await t.pumpAndSettle();
        final teclado = find.byIcon(Icons.keyboard_outlined);
        if (teclado.evaluate().isNotEmpty) {
          await t.tap(teclado);
          await t.pumpAndSettle();
        }
        final campos = find.descendant(
          of: find.byType(TimePickerDialog),
          matching: find.byType(TextFormField),
        );
        await t.enterText(campos.at(0), hora);
        await t.enterText(campos.at(1), minutos);
        await t.tap(find.text('OK'));
        await t.pumpAndSettle();
      }

      try {
        await t.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                fontFamily: 'Roboto',
                colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
              ),
              home: Scaffold(
                body: SafeArea(
                  child: AgendarCitaView(
                    agendaService: agenda,
                    listaEsperaService: api,
                    preseleccion: PreseleccionCita(
                      oftalmologoId: 1,
                      fecha: dia,
                      horaInicio: '09:00:00',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await esperar(
          () => find.text('No hay horarios disponibles').evaluate().isNotEmpty,
        );
        await t.ensureVisible(find.text('No hay horarios disponibles'));
        await t.pumpAndSettle();
        await foto('mobile-01-sin-disponibilidad');
        await tocar('Ingresar a lista de espera');
        await esperar(
          () => find.text('Hora inicial: Seleccionar').evaluate().isNotEmpty,
        );
        await elegirHora('Hora inicial: Seleccionar', '09', '00');
        await elegirHora('Hora final: Seleccionar', '09', '30');
        await foto('mobile-02-formulario');
        await tocar('Registrar solicitud');
        await esperar(
          () => find.text('Consultar Mis solicitudes').evaluate().isNotEmpty,
        );
        await tocar('Consultar Mis solicitudes');
        await esperar(
          () => find.text('Cancelar solicitud').evaluate().isNotEmpty,
        );
        await foto('mobile-03-solicitud-activa');
        await angular('solicitudes');
        final liberar = await t.runAsync(
          () => http.post(Uri.parse('$local/__mobile/liberar')),
        );
        expect(liberar!.statusCode, 200);
        await t.tap(find.byTooltip('Actualizar'));
        await t.pump();
        await esperar(
          () => find.byType(LinearProgressIndicator).evaluate().isEmpty,
        );
        await tocar('Ofertas');
        await esperar(
          () => find.textContaining('Ver oferta #').evaluate().isNotEmpty,
        );
        final oferta = (await t.runAsync(() => api.ofertas()))!.items.single;
        await tocar('Ver oferta #${oferta.id}');
        await esperar(
          () => find.text('¡Tenemos una cita para ti!').evaluate().isNotEmpty,
        );
        await foto('mobile-04-oferta-contador');
        // Persiste la notificación real en la bandeja; no se afirma entrega física FCM.
        final bandeja = await t.runAsync(
          () => http.get(
            Uri.parse('$local/notificaciones'),
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        expect(bandeja!.statusCode, 200);
        expect(bandeja.body, contains('oferta_id'));
        await tocar('Aceptar cita');
        await t.pumpAndSettle();
        await tocar('Confirmar');
        await esperar(
          () => find.text('Consultar cita asignada').evaluate().isNotEmpty,
        );
        await foto('mobile-05-aceptacion');
        final aceptada = (await t.runAsync(() => api.detalle(oferta.id)))!
            .oferta;
        expect(aceptada.estado, EstadoEspera.aceptada);
        expect(
          (await t.runAsync(() => api.aceptar(oferta.id)))!.cita!.id,
          aceptada.citaId,
          reason: 'Idempotencia real',
        );
        expect(
          (await t.runAsync(() => agenda.listarCitas()))!
              .any((c) => c.id == aceptada.citaId),
          isTrue,
        );
        await tocar('Consultar cita asignada');
        await esperar(
          () => find.textContaining('Programada').evaluate().isNotEmpty,
        );
        await foto('mobile-06-cita-asignada');
        await angular('reasignaciones');
        final disponible = await t.runAsync(
          () => agenda.obtenerDisponibilidad(oftalmologoId: 1, fecha: dia),
        );
        expect(
          disponible!.intervalosDisponibles,
          isEmpty,
          reason: 'El intervalo reasignado sigue ocupado',
        );
        final tokenAjeno =
            (jsonDecode(
                  (await t.runAsync(
                    () => http.get(Uri.parse('$local/__mobile/session/20')),
                  ))!.body,
                ) as Map<String, dynamic>)['token']
                as String;
        final ajena = await t.runAsync(
          () => http.get(
            Uri.parse('$local/agenda-citas/lista-espera/ofertas/${oferta.id}'),
            headers: {'Authorization': 'Bearer $tokenAjeno'},
          ),
        );
        expect(ajena!.statusCode, 404);
        final tokenB =
            (jsonDecode(
                  (await t.runAsync(
                    () => http.get(
                      Uri.parse('$local/__mobile/session/10?tenant=2'),
                    ),
                  ))!.body,
                ) as Map<String, dynamic>)['token']
                as String;
        final clinicaB = ListaEsperaService(
          client: http,
          leerToken: () async => tokenB,
          leerClinica: () async => 'SPRINT5-LOCAL-2',
        );
        expect((await t.runAsync(() => clinicaB.ofertas()))!.items, isEmpty);
        await t.runAsync(() async {
          await expectLater(
            clinicaB.detalle(oferta.id),
            throwsA(
              isA<ListaEsperaException>().having(
                (e) => e.status,
                'otra clínica',
                404,
              ),
            ),
          );
        });
        clinicaB.dispose();
      } finally {
        await t.pumpWidget(const SizedBox());
        await t.pump();
        api.dispose();
        http.close();
      }
    },
    skip: !habilitado,
  );
}
