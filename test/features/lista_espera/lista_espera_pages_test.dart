import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinica_oftalmologica_mobile/features/citas/models/agenda_models.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/controllers/lista_espera_controller.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/models/lista_espera_models.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/mis_solicitudes_page.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/oferta_cita_detalle_page.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/pages/registro_lista_espera_page.dart';

import 'soporte_lista.dart';

void main() {
  late EntornoLista e;
  setUp(() => e = EntornoLista());
  tearDown(() => e.dispose());
  Future<void> montar(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: page));
    await t.pumpAndSettle();
  }

  testWidgets(
    'solicitudes, historial, ofertas y contador renderizan datos propios',
    (t) async {
      await montar(t, MisSolicitudesPage(controller: e.controller));
      expect(find.text('Ana Pérez'), findsOneWidget);
      expect(find.text('Cancelar solicitud'), findsOneWidget);
      await t.tap(find.text('Ofertas'));
      await t.pumpAndSettle();
      expect(find.text('Mis ofertas de citas'), findsOneWidget);
      expect(find.textContaining('restantes'), findsOneWidget);
      await t.tap(find.text('Ver oferta #7'));
      await t.pumpAndSettle();
      expect(find.text('¡Tenemos una cita para ti!'), findsOneWidget);
    },
  );
  testWidgets('cancelación exige confirmación y consulta estado posterior', (
    t,
  ) async {
    await montar(t, MisSolicitudesPage(controller: e.controller));
    await t.tap(find.text('Cancelar solicitud'));
    await t.pumpAndSettle();
    expect(find.textContaining('oferta pendiente asociada'), findsOneWidget);
    expect(e.requests.where((r) => r.method == 'PATCH'), isEmpty);
    await t.tap(find.text('Confirmar'));
    await t.pumpAndSettle();
    expect(e.requests.where((r) => r.method == 'PATCH').length, 1);
    expect(find.textContaining('No tienes solicitudes'), findsOneWidget);
  });
  testWidgets(
    'aceptación confirmada muestra cita generada y reutiliza su detalle',
    (t) async {
      await montar(
        t,
        OfertaCitaDetallePage(ofertaId: 7, controller: e.controller),
      );
      await t.ensureVisible(find.text('Aceptar cita'));
      await t.tap(find.text('Aceptar cita'));
      await t.pumpAndSettle();
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();
      expect(find.text('Consultar cita asignada'), findsOneWidget);
      await t.ensureVisible(find.text('Consultar cita asignada'));
      await t.tap(find.text('Consultar cita asignada'));
      await t.pumpAndSettle();
      expect(e.requests.any((r) => r.url.path.endsWith('/citas/9')), isTrue);
    },
  );
  testWidgets(
    'rechazo con confirmación conserva solicitud activa según backend',
    (t) async {
      await montar(
        t,
        OfertaCitaDetallePage(ofertaId: 7, controller: e.controller),
      );
      await t.ensureVisible(find.text('Rechazar oferta'));
      await t.tap(find.text('Rechazar oferta'));
      await t.pumpAndSettle();
      expect(find.textContaining('podrá continuar activa'), findsOneWidget);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();
      expect(find.text('Rechazada'), findsOneWidget);
      expect(e.estadoSolicitud, 'ACTIVA');
    },
  );
  testWidgets('oferta inexistente presenta error y reintento sin acciones', (
    t,
  ) async {
    e.errores['/agenda-citas/lista-espera/ofertas/7:GET'] = 404;
    await montar(
      t,
      OfertaCitaDetallePage(ofertaId: 7, controller: e.controller),
    );
    expect(find.textContaining('no existe o no pertenece'), findsOneWidget);
    expect(find.text('Aceptar cita'), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
  });
  testWidgets('estado vacío y error de conexión no se confunden', (t) async {
    e.vacio = true;
    await montar(t, MisSolicitudesPage(controller: e.controller));
    expect(find.textContaining('No tienes solicitudes'), findsOneWidget);
    e.errores['/agenda-citas/lista-espera/mis-solicitudes:GET'] = 503;
    await e.controller.cargarSolicitudes();
    await t.pump();
    expect(find.textContaining('clínica no está disponible'), findsOneWidget);
  });
  testWidgets(
    'formulario mantiene médico y fecha y rechaza ausencia de horas',
    (t) async {
      await montar(
        t,
        RegistroListaEsperaPage(
          controller: e.controller,
          oftalmologo: OftalmologoAgenda.fromJson(medicoJson()),
          fecha: dia,
        ),
      );
      expect(find.text('Ana Pérez'), findsOneWidget);
      await t.ensureVisible(find.text('Registrar solicitud'));
      await t.tap(find.text('Registrar solicitud'));
      await t.pumpAndSettle();
      expect(find.textContaining('Selecciona ambas horas'), findsOneWidget);
      expect(e.requests.where((r) => r.method == 'POST'), isEmpty);
    },
  );
  testWidgets(
    'contador llega a cero, consulta una vez y no persiste expiración',
    (t) async {
      var elapsed = Duration.zero;
      e.expira = ahora.add(const Duration(seconds: 2));
      final c = ListaEsperaController(
        service: e.api,
        agenda: e.agenda,
        reloj: RelojOferta(transcurrido: () => elapsed),
      );
      await montar(t, OfertaCitaDetallePage(ofertaId: 7, controller: c));
      elapsed = const Duration(seconds: 3);
      e.estadoOferta = 'EXPIRADA';
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(c.oferta!.estado, EstadoEspera.expirada);
      expect(e.requests.where((r) => r.method != 'GET'), isEmpty);
      final n = e.requests.length;
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(e.requests.length, n);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  testWidgets('reanudar refresca con servidor y dispose detiene temporizador', (
    t,
  ) async {
    await montar(
      t,
      OfertaCitaDetallePage(ofertaId: 7, controller: e.controller),
    );
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final n = e.requests.length;
    await t.pump(const Duration(seconds: 31));
    expect(e.requests.length, n);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(e.requests.length, greaterThan(n));
    await t.pumpWidget(const SizedBox());
    e.controller.dispose();
    final after = e.requests.length;
    await t.pump(const Duration(seconds: 32));
    expect(e.requests.length, after);
  });
}
