import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:clinica_oftalmologica_mobile/core/config/api_config.dart';
import 'package:clinica_oftalmologica_mobile/core/storage/token_storage.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/models/cita_models.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/services/agenda_service.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/controllers/lista_espera_controller.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/models/lista_espera_models.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/mis_solicitudes_page.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/oferta_cita_detalle_page.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/registro_lista_espera_page.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/services/lista_espera_service.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/pages/notificaciones_page.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/services/notificaciones_service.dart';

const _activo = bool.fromEnvironment('LISTA_ESPERA_CIERRE_REAL');
const _base = 'http://127.0.0.1:8000';
const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

class _Local extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = (uri) {
          if (uri.host != '127.0.0.1') {
            throw StateError('Solo loopback autorizado');
          }
          return 'DIRECT';
        };
}

class _SinReuso extends http.BaseClient {
  _SinReuso(this.io);
  final IOClient io;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.persistentConnection = false;
    return io.send(request);
  }

  @override
  void close() => io.close();
}

class _Recorrido {
  _Recorrido(this.t, this.nombre);
  final WidgetTester t;
  final String nombre;
  final key = GlobalKey();
  final values = <String, String>{};
  late final http.Client client = _SinReuso(IOClient(HttpClient()));
  ListaEsperaController? controller;
  ListaEsperaService? api;
  AgendaService? agenda;
  late DateTime dia;
  late int origen;
  String token = '';

  Future<T> red<T>(Future<T> Function() action) async =>
      (await t.runAsync(action)) as T;
  Future<Map<String, dynamic>> json(String path, {bool post = false}) async {
    final r = await red(
      () => post
          ? client.post(Uri.parse('$_base$path'))
          : client.get(Uri.parse('$_base$path')),
    );
    expect(r.statusCode, 200, reason: path);
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<void> esperar(bool Function() ready) async {
    for (var i = 0; i < 300; i++) {
      await red(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 16));
      if (ready()) {
        await t.pump(const Duration(milliseconds: 400));
        return;
      }
    }
    fail('No terminó la operación real: $nombre');
  }

  Future<void> iniciar() async {
    expect(ApiConfig.baseUrl, _base);
    t.view.physicalSize = const Size(430, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          final key = call.arguments?['key'] as String?;
          if (call.method == 'read') {
            return values[key];
          }
          if (call.method == 'write') {
            values[key!] = call.arguments['value'] as String;
          }
          if (call.method == 'delete') {
            values.remove(key);
          }
          return null;
        });
    final estado = await json('/__mobile/status');
    expect(estado['entorno'], 'sprint5-mobile-postgres-aislado');
    final setup = await json('/__integral/preparar/$nombre', post: true);
    dia = DateTime.parse(setup['fecha'] as String);
    origen = setup['cita_origen'] as int;
    expect(setup['oferta_minutos'], 1);
    final fonts =
        '${Platform.environment['FLUTTER_ROOT'] ?? 'D:/flutter'}/bin/cache/artifacts/material_fonts';
    for (final pair in [
      ('Roboto', 'roboto-regular.ttf'),
      ('MaterialIcons', 'materialicons-regular.otf'),
    ]) {
      final bytes = await red(() => File('$fonts/${pair.$2}').readAsBytes());
      await (FontLoader(
        pair.$1,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  }

  Future<void> montar(Widget page) async {
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'Roboto',
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          ),
          home: page,
        ),
      ),
    );
    await t.pump();
  }

  Future<void> usuario(int user) async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
    controller?.dispose();
    api?.dispose();
    token = (await json('/__integral/session/$user'))['token'] as String;
    values.addAll({
      'access_token': token,
      'empresa_codigo': 'SPRINT5-LOCAL-1',
      'empresa_nombre': 'Clínica temporal',
    });
    api = ListaEsperaService(
      client: client,
      leerToken: () async => token,
      leerClinica: () async => 'SPRINT5-LOCAL-1',
    );
    agenda = AgendaService(client: client, leerToken: () async => token);
    controller = ListaEsperaController(service: api, agenda: agenda);
  }

  Future<void> tocar(String text) async {
    final finder = find.text(text);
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

  Future<void> hora(String boton, String minuto) async {
    await tocar(boton);
    await t.pumpAndSettle();
    final teclado = find.byIcon(Icons.keyboard_outlined);
    if (teclado.evaluate().isNotEmpty) {
      await t.tap(teclado);
      await t.pumpAndSettle();
    }
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextFormField),
    );
    await t.enterText(fields.at(0), '09');
    await t.enterText(fields.at(1), minuto);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
  }

  Future<int> registrar(int user) async {
    await usuario(user);
    final medicos = await red(() => agenda!.listarOftalmologos());
    await montar(
      RegistroListaEsperaPage(
        controller: controller,
        oftalmologo: medicos.firstWhere((m) => m.id == 1),
        fecha: dia,
      ),
    );
    await esperar(
      () => find.text('Hora inicial: Seleccionar').evaluate().isNotEmpty,
    );
    await hora('Hora inicial: Seleccionar', '00');
    await hora('Hora final: Seleccionar', '30');
    await tocar('Registrar solicitud');
    await esperar(
      () => find.text('Consultar Mis solicitudes').evaluate().isNotEmpty,
    );
    return (await red(() => api!.solicitudes(estado: 'ACTIVA')))
        .items
        .single
        .id;
  }

  Future<void> angular(String mode) async {
    final result = await red(
      () => Process.run('node', [
        'scripts/verificar_lista_espera_angular_integral.cjs',
        mode,
      ]),
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
  }

  Future<void> foto(String suffix) async {
    await t.pump();
    await red(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory('docs/evidencias/integral').create(recursive: true);
      await File('docs/evidencias/integral/$nombre-flutter-$suffix.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<AgendaService> agendaDe(int user) async {
    final jwt = (await json('/__integral/session/$user'))['token'] as String;
    return AgendaService(client: client, leerToken: () async => jwt);
  }

  Future<void> liberar() async {
    final owner = await agendaDe(30);
    await red(() => owner.cambiarEstadoCita(origen, 'CANCELADA'));
  }

  Future<OfertaEspera> abrirOferta(int user) async {
    await usuario(user);
    final oferta = (await red(() => api!.ofertas(estado: 'PENDIENTE')))
        .items
        .single;
    await montar(
      OfertaCitaDetallePage(ofertaId: oferta.id, controller: controller),
    );
    await esperar(
      () => controller!.oferta != null && !controller!.cargandoDetalle,
    );
    return oferta;
  }

  Future<void> responder(bool aceptar) async {
    await tocar(aceptar ? 'Aceptar cita' : 'Rechazar oferta');
    await t.pumpAndSettle();
    await tocar('Confirmar');
    await esperar(
      () =>
          !controller!.operando &&
          !controller!.cargandoDetalle &&
          !controller!.cargandoSolicitudes &&
          !controller!.cargandoOfertas,
    );
    expect(controller!.error, isNull);
    expect(
      controller!.oferta!.estado,
      aceptar ? EstadoEspera.aceptada : EstadoEspera.rechazada,
    );
  }

  Future<void> bloqueoConvencional() async {
    final owner = await agendaDe(30);
    await red(() async {
      await expectLater(
        owner.crearCita(
          CitaCreate(
            pacienteId: 103,
            oftalmologoId: 1,
            fecha: dia,
            horaInicio: '09:00:00',
          ),
        ),
        throwsA(
          isA<AgendaException>().having(
            (e) => e.statusCode,
            'reserva temporal',
            409,
          ),
        ),
      );
    });
  }

  Future<Map<String, dynamic>> evidencia() async {
    final snap = await json('/__integral/evidencia', post: true);
    for (final key in [
      'duplicados_intentos',
      'duplicados_reservas',
      'duplicados_eventos',
      'duplicados_notificaciones',
    ]) {
      expect(snap[key], 0, reason: key);
    }
    final ofertas = snap['ofertas'] as List;
    final notifications = snap['notificaciones'] as List;
    expect(notifications.length, ofertas.length);
    for (final n in notifications) {
      expect(n['tipo'], 'ACTUALIZACION_OPERATIVA');
      expect(n['evento_clave'], 'oferta:${n['datos']['oferta_id']}:generada');
      expect(n['usuario_id'], n['datos']['oferta_id'] == 1 ? 10 : 20);
      expect(n['cancelada_en'], isNotNull);
    }
    expect((snap['entregas'] as List).length, ofertas.length);
    for (final e in snap['entregas'] as List) {
      expect(e['estado'], 'OMITIDO');
      expect(e['codigo_ultimo_error'], 'OFERTA_FINALIZADA');
    }
    expect(
      (snap['eventos'] as List)
          .where((e) => e['tipo'] == 'CITA_ESTADO_CAMBIADO')
          .length,
      1,
    );
    return snap;
  }

  Future<void> cerrar() async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
    controller?.dispose();
    api?.dispose();
    client.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  }
}

void main() {
  for (final nombre in ['A', 'B', 'C', 'D-paciente', 'D-admin']) {
    testWidgets(
      'Cierre integral $nombre: clientes reales, runner y PostgreSQL',
      (t) async {
        await HttpOverrides.runWithHttpOverrides(() async {
          final r = _Recorrido(t, nombre);
          try {
            await r.iniciar();
            await r.registrar(10);
            if (nombre != 'C') {
              await r.registrar(20);
            }
            await r.angular('solicitudes');
            if (nombre == 'A') {
              await r.angular('lectura');
            }
            await r.liberar();
            await r.bloqueoConvencional();
            final primera = await r.abrirOferta(10);
            expect(primera.id, 1);
            await r.foto('oferta-inicial');
            final reservado = await r.json('/__integral/snapshot');
            expect((reservado['ofertas'] as List).length, 1);
            expect(reservado['ofertas'][0]['lista_espera_id'], 1);
            if (nombre == 'A' || nombre == 'C') {
              await r.responder(false);
              await r.foto('rechazo');
            } else if (nombre == 'B') {
              // Espera real de una oferta configurada a un minuto, sin escribir estados ni alterar el reloj del servidor.
              while (DateTime.now().toUtc().isBefore(primera.expira)) {
                final faltan = primera.expira
                    .difference(DateTime.now().toUtc())
                    .inMilliseconds;
                await r.red(
                  () => Future<void>.delayed(
                    Duration(milliseconds: faltan.clamp(1, 45000) + 50),
                  ),
                );
              }
              final antes = await r.json('/__integral/snapshot');
              expect(
                antes['ofertas'][0]['estado'],
                'PENDIENTE',
                reason: 'El cliente no persiste expiraciones',
              );
              final runner = await r.json('/__integral/runner', post: true);
              expect(runner['exit_code'], 0);
              expect(runner['firebase_configurado'], false);
              final reinicio = await r.json('/__integral/runner', post: true);
              expect(reinicio['exit_code'], 0);
              await r.red(() => r.controller!.cargarDetalle(primera.id));
              await r.esperar(
                () => r.controller!.oferta?.estado == EstadoEspera.expirada,
              );
              expect(find.text('Aceptar cita'), findsNothing);
              await r.foto('expirada-runner');
            } else if (nombre == 'D-paciente') {
              await r.montar(MisSolicitudesPage(controller: r.controller));
              await r.esperar(
                () => find.text('Cancelar solicitud').evaluate().isNotEmpty,
              );
              await r.tocar('Cancelar solicitud');
              await t.pumpAndSettle();
              await r.tocar('Confirmar');
              await r.esperar(
                () =>
                    !r.controller!.operando &&
                    !r.controller!.cargandoSolicitudes,
              );
              await r.foto('cancelacion');
            } else {
              // CU39 ya cargó la notificación: el administrador cancela mientras esa bandeja está abierta.
              await r.montar(
                NotificacionesPage(
                  service: NotificacionesService(
                    client: r.client,
                    tokenStorage: TokenStorage(),
                  ),
                ),
              );
              await r.esperar(
                () => find
                    .text('Tienes una oferta de cita')
                    .evaluate()
                    .isNotEmpty,
              );
              await r.angular('cancelar');
              await r.tocar('Tienes una oferta de cita');
              await r.esperar(
                () => find.text('Cancelada').evaluate().isNotEmpty,
              );
              expect(find.text('Aceptar cita'), findsNothing);
              await r.foto('cu39-oferta-obsoleta');
            }
            final intermedio = await r.json('/__integral/snapshot');
            expect(
              intermedio['solicitudes'][0]['estado'],
              nombre.startsWith('D') ? 'CANCELADA' : 'ACTIVA',
            );
            if (nombre != 'C') {
              expect((intermedio['ofertas'] as List).length, 2);
              if (nombre != 'A') {
                await r.red(() async {
                  await expectLater(
                    r.api!.aceptar(primera.id),
                    throwsA(
                      isA<ListaEsperaException>().having(
                        (e) => e.status,
                        'oferta finalizada',
                        409,
                      ),
                    ),
                  );
                });
              }
              await r.abrirOferta(20);
              await r.responder(true);
              await r.foto('aceptacion-siguiente');
              final id = r.controller!.oferta!.citaId!;
              expect((await r.red(() => r.api!.aceptar(2))).cita!.id, id);
              expect(
                (await r.red(() => r.agenda!.listarCitas()))
                    .any((c) => c.id == id),
                true,
              );
              final finalizado = await r.evidencia();
              expect(finalizado['vacantes'][0]['estado'], 'ASIGNADA');
              expect(finalizado['solicitudes'][1]['estado'], 'CUMPLIDA');
              expect(
                (finalizado['citas'] as List)
                    .where((c) => c['estado'] != 'CANCELADA')
                    .length,
                1,
              );
              expect(
                (finalizado['ofertas'] as List)
                    .where((o) => o['lista_espera_id'] == 1)
                    .length,
                1,
                reason: 'No volver a ofrecer la misma vacante a B',
              );
              await r.bloqueoConvencional();
            } else {
              final disponible = await r.red(
                () => r.agenda!.obtenerDisponibilidad(
                  oftalmologoId: 1,
                  fecha: r.dia,
                ),
              );
              expect(
                generarRanurasDisponibles(disponible.intervalosDisponibles)
                    .any((s) => s.horaInicio == '09:00:00'),
                true,
              );
              final owner = await r.agendaDe(30);
              await r.red(
                () => owner.crearCita(
                  CitaCreate(
                    pacienteId: 103,
                    oftalmologoId: 1,
                    fecha: r.dia,
                    horaInicio: '09:00:00',
                  ),
                ),
              );
              await r.bloqueoConvencional();
              final finalizado = await r.evidencia();
              expect(finalizado['vacantes'][0]['estado'], 'LIBERADA');
              expect(
                (finalizado['citas'] as List)
                    .where((c) => c['estado'] != 'CANCELADA')
                    .length,
                1,
              );
            }
            await r.angular('final');
            if (nombre == 'D-paciente') {
              // El backend excluye de la bandeja las notificaciones cuyas ofertas finalizaron.
              await r.usuario(10);
              await r.montar(
                NotificacionesPage(
                  service: NotificacionesService(
                    client: r.client,
                    tokenStorage: TokenStorage(),
                  ),
                ),
              );
              await r.esperar(
                () => find
                    .text('No tienes notificaciones.')
                    .evaluate()
                    .isNotEmpty,
              );
              expect(find.text('Tienes una oferta de cita'), findsNothing);
              await r.foto('cu39-sin-ofertas-obsoletas');
            }
          } finally {
            await r.cerrar();
          }
        }, _Local());
      },
      skip: !_activo,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
