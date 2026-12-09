import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:clinica_oftalmologica_mobile/core/config/api_config.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/models/mediciones_models.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/services/mediciones_service.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/pages/mis_mediciones_page.dart';

import 'mediciones_http_real_test.dart' as infra;

void main() {
  testWidgets(
    'Integral Angular, PostgreSQL y Flutter, escenarios A a F',
    (t) async {
      const base = 'http://127.0.0.1:8000';
      expect(ApiConfig.baseUrl, base);
      final client = HttpOverrides.runWithHttpOverrides(
        () => infra.SinReuso(IOClient(HttpClient())),
        infra.Local(),
      );
      addTearDown(client.close);
      Future<T> red<T>(Future<T> Function() f) async =>
          (await t.runAsync(f)) as T;
      Future<String> sesion(int user, int rol, int tenant) async =>
          decodificar(
                (await red(
                  () => client.get(
                    Uri.parse(
                      '$base/__mediciones/session?user=$user&rol=$rol&tenant=$tenant',
                    ),
                  ),
                )).body,
              )['token']
              as String;
      var token = await sesion(10, 3, 1);
      final api = MedicionesService(
        client: client,
        leerToken: () async => token,
      );
      Future<void> angular(String modo) async {
        final r = await red(
          () => Process.run('node', [
            'scripts/mediciones_integral_angular.cjs',
            modo,
          ]),
        );
        expect(r.exitCode, 0, reason: '$modo: ${r.stderr}\n${r.stdout}');
      }

      Future<void> esperar() async {
        for (var i = 0; i < 180; i++) {
          await red(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 20));
          if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
            await t.pump(const Duration(milliseconds: 100));
            return;
          }
        }
        fail('La vista no terminó de actualizar');
      }

      t.view.physicalSize = const Size(430, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final pair in [
        ('Roboto', 'roboto-regular.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        final bytes = await red(
          () =>
              File('D:/flutter/bin/cache/artifacts/material_fonts/${pair.$2}')
                  .readAsBytes(),
        );
        await (FontLoader(
          pair.$1,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      final boundary = GlobalKey();
      Future<void> capturar(String nombre) async {
        await t.pump();
        await red(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final p = File(
            'docs/evidencias/mediciones-integral/flutter-$nombre.png',
          );
          await p.parent.create(recursive: true);
          await p.writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      Future<void> mostrar(
        String nombre, {
        bool evolucion = false,
        int? consulta,
      }) async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: boundary,
              child: MisMedicionesPage(
                servicio: api,
                evolucion: evolucion,
                consultaId: consulta,
              ),
            ),
          ),
        );
        await esperar();
        await capturar(nombre);
      }

      await angular('registro');
      expect((await red(() => api.consultar())).total, 0);
      await mostrar('A-privado');
      expect(find.byKey(const Key('mediciones-vacias')), findsOneWidget);
      await mostrar('A-consulta-privada', consulta: 1);
      expect(find.byKey(const Key('mediciones-vacias')), findsOneWidget);
      await angular('publicar');
      expect((await red(() => api.consultar())).total, 6);
      await mostrar('B-publicado');
      expect(
        find.textContaining('Nota profesional sintética privada'),
        findsNothing,
      );
      await mostrar('B-consulta-publicada', consulta: 1);
      await angular('segunda');
      final e = await red(
        () =>
            api.evolucion(const FiltrosMediciones(tipo: 'PRESION_INTRAOCULAR')),
      );
      expect(e.series.length, 2);
      expect(e.series.every((s) => s.puntos.length == 2), isTrue);
      expect(
        e.series.firstWhere((s) => s.ojo == 'OD').ultimo.valor,
        '14.75000',
      );
      expect(
        e.series.firstWhere((s) => s.ojo == 'OD').anterior!.valor,
        '15.50000',
      );
      final av = await red(
        () => api.evolucion(const FiltrosMediciones(tipo: 'AGUDEZA_VISUAL')),
      );
      expect(av.series.single.puntos.map((p) => p.valor), [
        '0.30103',
        '0.00000',
      ]);
      expect(av.noGraficables.single.motivo, 'CUALITATIVO');
      expect(
        (await red(() => api.evolucion(const FiltrosMediciones(tipo: 'EJE'))))
            .series,
        isEmpty,
      );
      expect(
        (await red(
          () => api.consultar(
            filtros: const FiltrosMediciones(tipo: 'REFRACCION'),
          ),
        )).items.any((m) => m.esfera == '0.000' && m.cilindro == null),
        isTrue,
      );
      await mostrar('C-agudeza', evolucion: true);
      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Presión intraocular').last);
      await esperar();
      await capturar('C-presion');
      await t.tap(find.byType(DropdownButtonFormField<String>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Esfera').last);
      await esperar();
      await capturar('C-refraccion');
      await angular('corregir');
      expect((await red(() => api.consultar())).total, 9);
      await mostrar('D-corregida-privada', consulta: 1);
      expect(
        (await red(() => api.consultar())).items
            .any((m) => m.original['valor'] == '17.125'),
        isFalse,
      );
      await angular('nueva-publicada');
      expect(
        (await red(() => api.consultar())).items
            .any((m) => m.original['valor'] == '17.125'),
        isTrue,
      );
      await mostrar('D-nueva-publicada', consulta: 1);
      await angular('revocar');
      // La pantalla permanece montada. Simula la vuelta desde segundo plano.
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await esperar();
      expect(find.textContaining('17.125'), findsNothing);
      await capturar('E-revocada-resume');
      expect(
        (await red(() => api.consultar(consultaId: 1))).items
            .any((m) => m.original['valor'] == '17.125'),
        isFalse,
      );
      final rev = await red(
        () =>
            api.evolucion(const FiltrosMediciones(tipo: 'PRESION_INTRAOCULAR')),
      );
      expect(rev.series.firstWhere((s) => s.ojo == 'OD').anterior, isNull);
      // Polling visible: debe revalidar y mantener exclusivamente datos autorizados.
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(seconds: 2));
        await red(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      await esperar();
      expect(find.textContaining('17.125'), findsNothing);
      token = await sesion(20, 3, 1);
      expect((await red(() => api.consultar())).total, 0);
      await t.pump(const Duration(seconds: 2));
      await esperar();
      expect(find.byKey(const Key('mediciones-error')), findsOneWidget);
      token = await sesion(10, 3, 2);
      expect((await red(() => api.consultar())).total, 0);
      await t.pumpWidget(const SizedBox());
      final resumen = {
        'escenarios': ['A', 'B', 'C', 'D', 'E', 'F'],
        'resultado': 'aprobado',
        'versiones_conservadas': true,
        'duplicados': 0,
        'autenticacion': 'JWT sintético y conexiones tenant de prueba',
        'flutter': 'WidgetTester con HTTP real, sin dispositivo físico',
      };
      await red(() async {
        File('docs/evidencias/mediciones-integral/resultado.json')
            .writeAsStringSync(jsonEncode(resumen));
      });
    },
    skip: !const bool.fromEnvironment('MEDICIONES_INTEGRAL_REAL'),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
