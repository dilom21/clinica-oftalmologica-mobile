import 'package:flutter/services.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:clinica_oftalmologica_mobile/core/config/api_config.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/models/mediciones_models.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/services/mediciones_service.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/pages/mis_mediciones_page.dart';

class Local extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = (uri) {
          if (uri.host != '127.0.0.1') throw StateError('Solo loopback');
          return 'DIRECT';
        };
}

class SinReuso extends http.BaseClient {
  SinReuso(this.io);
  final IOClient io;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) {
    r.persistentConnection = false;
    return io.send(r);
  }

  @override
  void close() => io.close();
}

void main() {
  testWidgets(
    'HTTP PostgreSQL: privado, publicación, evolución, corrección y revocación',
    (t) async {
      const base = 'http://127.0.0.1:8000';
      expect(ApiConfig.baseUrl, base);
      final client = HttpOverrides.runWithHttpOverrides(
        () => SinReuso(IOClient(HttpClient())),
        Local(),
      );
      addTearDown(client.close);
      Future<http.Response> request(
        String ruta, {
        String? token,
        String method = 'GET',
        Object? body,
        String? key,
      }) async => (await t.runAsync(
        () => client
            .send(
              http.Request(method, Uri.parse('$base$ruta'))
                ..headers.addAll({
                  'Content-Type': 'application/json',
                  if (token case final String value)
                    'Authorization': 'Bearer $value',
                  'Idempotency-Key': ?key,
                })
                ..body = body == null ? '' : jsonEncode(body),
            )
            .then(http.Response.fromStream),
      ))!;
      Future<String> token(int user, int rol, int tenant) async =>
          decodificar(
                (await request(
                  '/__mediciones/session?user=$user&rol=$rol&tenant=$tenant',
                )).body,
              )['token']
              as String;
      final medico = await token(2, 2, 1);
      var paciente = await token(10, 3, 1);
      Map<String, dynamic> av(String ojo, String valor) => {
        'tipo_medicion': 'AGUDEZA_VISUAL',
        'ojo': ojo,
        'unidad': 'SNELLEN',
        'metodo': 'CARTILLA_SNELLEN',
        'condicion_medicion': 'SIN_CORRECCION',
        'distancia_cm': '600',
        'valor_original': {'snellen': valor},
        'observaciones_profesionales': 'Nota privada sintética',
      };
      final refraccion = {
        'tipo_medicion': 'REFRACCION',
        'ojo': 'OD',
        'unidad': 'D',
        'metodo': 'SUBJETIVA',
        'condicion_medicion': 'NO_APLICA',
        'esfera': '0',
        'cilindro': '-0.50',
        'eje': 90,
        'convencion_cilindro': 'NEGATIVO',
        'valor_original': {'esfera': '0', 'cilindro': '-0.50', 'eje': '90'},
      };
      final cual = {
        'tipo_medicion': 'AGUDEZA_VISUAL',
        'ojo': 'OI',
        'unidad': 'CUALITATIVO',
        'metodo': 'CUALITATIVO',
        'condicion_medicion': 'SIN_CORRECCION',
        'valor_original': {'cualitativo': 'CONTAR_DEDOS'},
        'distancia_cm': '100',
      };
      Future<List<dynamic>> registrar(
        int consulta,
        List<Map<String, dynamic>> entradas,
        String fecha,
      ) async {
        final r = await request(
          '/historial-clinico/consultas/$consulta/mediciones',
          token: medico,
          method: 'POST',
          key: 'movil-$consulta',
          body: {'fecha_medicion': fecha, 'mediciones': entradas},
        );
        expect(r.statusCode, 201, reason: r.body);
        return decodificar(r.body)['mediciones'] as List;
      }

      final primeras = await registrar(1, [
        av('OD', '20/40'),
        cual,
        refraccion,
      ], '2026-12-09T10:00:00-04:00');
      final segundas = await registrar(2, [
        av('OD', '20/20'),
        av('OI', '6/12'),
      ], '2026-12-10T10:00:00-04:00');
      await registrar(5, [
        {
          'tipo_medicion': 'REFRACCION',
          'ojo': 'OI',
          'unidad': 'D',
          'metodo': 'SUBJETIVA',
          'condicion_medicion': 'NO_APLICA',
          'esfera': '0',
          'valor_original': {'esfera': '0'},
        },
        {
          'tipo_medicion': 'PRESION_INTRAOCULAR',
          'ojo': 'OI',
          'unidad': 'mmHg',
          'metodo': 'GOLDMANN',
          'condicion_medicion': 'NO_APLICA',
          'valor_numerico': '14.125',
          'valor_original': {'valor': '14.125'},
        },
      ], '2026-12-09T11:00:00-04:00');
      final api = MedicionesService(
        client: client,
        leerToken: () async => paciente,
      );
      Future<T> red<T>(Future<T> Function() f) async =>
          (await t.runAsync(f)) as T;
      expect((await red(() => api.consultar())).total, 0);
      for (final m in [...primeras, ...segundas]) {
        final r = await request(
          '/historial-clinico/mediciones/${m['id']}/visibilidad',
          token: medico,
          method: 'PATCH',
          body: {
            'visible_paciente': true,
            'revision_esperada': 1,
            'motivo': 'Publicación sintética',
          },
        );
        expect(r.statusCode, 200, reason: r.body);
      }
      final lista = await red(() => api.consultar());
      expect(lista.total, 5);
      expect(
        lista.items.every(
          (m) => !m.original.containsKey('observaciones_profesionales'),
        ),
        isTrue,
      );
      expect((await red(() => api.consultar(consultaId: 1))).total, 3);
      final e = await red(
        () => api.evolucion(const FiltrosMediciones(tipo: 'AGUDEZA_VISUAL')),
      );
      expect(e.series.length, 2); // Snellen 20, Snellen 6 y ojos separados.
      expect(
        e.series.firstWhere((s) => s.ojo == 'OD').anterior!.valor,
        '0.30103',
      );
      expect(e.noGraficables.single.motivo, 'CUALITATIVO');
      expect(
        (await red(() => api.evolucion(const FiltrosMediciones(tipo: 'EJE'))))
            .noGraficables
            .single
            .motivo,
        'EJE_TABULAR',
      );
      t.view.physicalSize = const Size(430, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final fonts = 'D:/flutter/bin/cache/artifacts/material_fonts';
      for (final pair in [
        ('Roboto', 'roboto-regular.ttf'),
        ('MaterialIcons', 'materialicons-regular.otf'),
      ]) {
        final bytes = await red(() => File('$fonts/${pair.$2}').readAsBytes());
        await (FontLoader(
          pair.$1,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
      final boundary = GlobalKey();
      Future<void> mostrar(bool grafica, String nombre) async {
        await t.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: boundary,
              child: MisMedicionesPage(evolucion: grafica, servicio: api),
            ),
          ),
        );
        for (var i = 0; i < 100; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 20));
          if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
        }
        await t.pump(const Duration(milliseconds: 100));
        await t.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final f = File('docs/evidencias/mediciones/$nombre.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(data!.buffer.asUint8List());
        });
        await t.pumpWidget(const SizedBox());
      }

      await mostrar(false, 'http-mis-mediciones');
      await mostrar(true, 'http-evolucion');
      final anterior = primeras.first;
      final corregida = await request(
        '/historial-clinico/mediciones/${anterior['id']}/correcciones',
        method: 'POST',
        token: medico,
        key: 'movil-correccion',
        body: {
          'revision_esperada': 2,
          'motivo': 'Corrección sintética',
          'nueva_medicion': av('OD', '20/25'),
        },
      );
      expect(corregida.statusCode, 201, reason: corregida.body);
      expect((await red(() => api.consultar())).total, 4);
      final nueva = (decodificar(corregida.body)['mediciones'] as List).single;
      await request(
        '/historial-clinico/mediciones/${nueva['id']}/visibilidad',
        method: 'PATCH',
        token: medico,
        body: {
          'visible_paciente': true,
          'revision_esperada': 1,
          'motivo': 'Revisión',
        },
      );
      expect(
        (await red(() => api.consultar())).items
            .any((m) => m.id == nueva['id']),
        isTrue,
      );
      await request(
        '/historial-clinico/mediciones/${nueva['id']}/visibilidad',
        method: 'PATCH',
        token: medico,
        body: {
          'visible_paciente': false,
          'revision_esperada': 2,
          'motivo': 'Revocación',
        },
      );
      final despues = await red(() => api.consultar());
      expect(despues.items.any((m) => m.id == nueva['id']), isFalse);
      expect(
        (await red(
          () => api.evolucion(const FiltrosMediciones(tipo: 'AGUDEZA_VISUAL')),
        )).series.firstWhere((s) => s.ojo == 'OD').anterior,
        isNull,
      );
      await mostrar(false, 'http-tras-revocacion');
      paciente = await token(20, 3, 1);
      expect((await red(() => api.consultar())).total, 0);
      paciente = await token(10, 3, 2);
      expect((await red(() => api.consultar())).total, 0);
      await t.runAsync(() async {
        File(
          'docs/evidencias/mediciones/http-resultados.json',
        ).writeAsStringSync(
          jsonEncode({
            'escenarios': [
              'privado',
              'publicación',
              'evolución',
              'corrección',
              'revocación',
              'otro paciente',
              'otro tenant',
            ],
            'registros_publicados': lista.total,
            'registros_tras_revocacion': despues.total,
            'sql': decodificar(
              '{"items":${(await client.get(Uri.parse('$base/__mediciones/sql'))).body}}',
            ),
          }),
        );
      });
    },
    skip: !const bool.fromEnvironment('MEDICIONES_HTTP_REAL'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
