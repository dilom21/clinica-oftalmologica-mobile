import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/models/mediciones_models.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/services/mediciones_service.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/pages/mis_mediciones_page.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/widgets/grafico_evolucion.dart';

void main() {
  final fixture = decodificar(
    File('test/features/mediciones_oftalmologicas/contratos.json')
        .readAsStringSync(),
  );
  final listado = objeto(fixture['paciente_lista']);
  final grafica = objeto(fixture['paciente_evolucion_con_cualitativo']);
  test('conserva Snellen, logMAR y cualitativos sin ceros artificiales', () {
    final p = PaginaMediciones.fromJson(listado);
    expect(
      p.items.firstWhere((m) => m.original['snellen'] != null).valorNumerico,
      '0.30103',
    );
    final cual = p.items.firstWhere((m) => m.original['cualitativo'] != null);
    expect(cual.valorNumerico, isNull);
    expect(cual.valor, 'Contar dedos');
  });
  test('refracción parcial conserva negativo, cero y ausencia', () {
    final base = Map<String, dynamic>.from((listado['items'] as List).first);
    final m = MedicionAutorizada.fromJson({
      ...base,
      'tipo_medicion': 'REFRACCION',
      'unidad': 'D',
      'esfera': '0.000',
      'cilindro': '-1.250',
      'eje': 90,
      'convencion_cilindro': 'NEGATIVO',
      'valor_original': {'esfera': '0', 'cilindro': '-1.250', 'eje': '90'},
    });
    expect(m.valor, contains('-1.250'));
    expect(m.esfera, '0.000');
    final parcial = MedicionAutorizada.fromJson({
      ...base,
      'esfera': '0.000',
      'cilindro': null,
      'eje': null,
    });
    expect(parcial.cilindro, isNull);
  });
  test('rechaza números JSON en lugar de cadenas decimales', () {
    final base = Map<String, dynamic>.from((listado['items'] as List).first);
    expect(
      () => MedicionAutorizada.fromJson({...base, 'valor_numerico': 0.3}),
      throwsFormatException,
    );
  });
  test('evolución conserva contexto, último y anterior del servidor', () {
    final e = EvolucionVisual.fromJson(grafica);
    expect(e.series.single.puntos.length, 2);
    expect(e.series.single.anterior!.id, e.series.single.puntos.first.id);
    expect(e.noGraficables.single.motivo, 'CUALITATIVO');
    final puntos = GeometriaSerie(e.series.single)
        .posiciones(const Size(400, 220));
    expect(puntos.first.dx, 45);
    expect(puntos.last.dx, 380);
  });
  test(
    'coordenadas con una fecha, valores iguales y negativos son finitas',
    () {
      final serie = Map<String, dynamic>.from(
        (grafica['series'] as List).first,
      );
      final punto = Map<String, dynamic>.from((serie['puntos'] as List).first)
        ..['valor_grafica'] = '-1';
      final s = SerieVisual.fromJson({
        ...serie,
        'puntos': [punto, punto],
        'ultimo': punto,
        'anterior': punto,
      });
      final puntos = GeometriaSerie(s).posiciones(const Size(300, 220));
      expect(puntos.every((p) => p.dx.isFinite && p.dy.isFinite), isTrue);
      expect(puntos.first, puntos.last);
    },
  );
  for (final code in [401, 403, 404, 422, 503, 500]) {
    test('HTTP $code se presenta como error', () async {
      final api = MedicionesService(
        client: MockClient((r) async => http.Response('{}', code)),
        leerToken: () async => 'token',
      );
      await expectLater(
        api.consultar(),
        throwsA(
          isA<MedicionesException>().having(
            (e) => e.statusCode,
            'código',
            code,
          ),
        ),
      );
    });
  }
  test('usa exclusivamente GET del paciente y filtros/paginación', () async {
    final requests = <http.Request>[];
    final api = MedicionesService(
      client: MockClient((r) async {
        requests.add(r);
        return http.Response(
          jsonEncode(
            r.url.path.endsWith('mi-evolucion-visual') ? grafica : listado,
          ),
          200,
        );
      }),
      leerToken: () async => 'token',
    );
    await api.consultar(filtros: const FiltrosMediciones(ojo: 'OI'), pagina: 2);
    await api.consultar(consultaId: 100);
    await api.evolucion(const FiltrosMediciones(tipo: 'AGUDEZA_VISUAL'));
    expect(
      requests.every(
        (r) =>
            r.method == 'GET' && r.headers['Authorization'] == 'Bearer token',
      ),
      isTrue,
    );
    expect(requests[0].url.queryParameters['page'], '2');
    expect(requests[0].url.queryParameters.containsKey('paciente_id'), isFalse);
    expect(
      requests[1].url.path,
      endsWith('/mi-informacion/consultas/100/mediciones'),
    );
  });
  test('descarta respuesta tardía tras cambio de token', () async {
    String token = 'anterior';
    final espera = Completer<http.Response>();
    final api = MedicionesService(
      client: MockClient((r) => espera.future),
      leerToken: () async => token,
    );
    final future = api.consultar();
    await Future<void>.delayed(Duration.zero);
    token = 'nuevo';
    espera.complete(http.Response(jsonEncode(listado), 200));
    await expectLater(
      future,
      throwsA(
        isA<MedicionesException>().having((e) => e.statusCode, 'sesión', 401),
      ),
    );
  });
  testWidgets('historial consulta autorizado y actualiza ante revocación', (
    t,
  ) async {
    var contenido = listado;
    final api = MedicionesService(
      client: MockClient(
        (r) async => http.Response(jsonEncode(contenido), 200),
      ),
      leerToken: () async => 'token',
    );
    await t.pumpWidget(MaterialApp(home: MisMedicionesPage(servicio: api)));
    await t.pumpAndSettle();
    expect(find.textContaining('Contar dedos'), findsOneWidget);
    expect(find.text('Autorizar'), findsNothing);
    contenido = {'items': [], 'total': 0, 'page': 1, 'page_size': 20};
    await t.tap(find.byTooltip('Actualizar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Contar dedos'), findsNothing);
    expect(find.byKey(const Key('mediciones-vacias')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('evolución renderiza datos sin acciones de escritura', (t) async {
    final api = MedicionesService(
      client: MockClient((r) async => http.Response(jsonEncode(grafica), 200)),
      leerToken: () async => 'token',
    );
    await t.pumpWidget(
      MaterialApp(home: MisMedicionesPage(evolucion: true, servicio: api)),
    );
    await t.pumpAndSettle();
    expect(find.byType(GraficoEvolucion), findsOneWidget);
    expect(find.text('Corregir'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('error de revalidación retira los datos previos', (t) async {
    var falla = false;
    final api = MedicionesService(
      client: MockClient(
        (r) async => http.Response(
          falla ? '{}' : jsonEncode(listado),
          falla ? 503 : 200,
        ),
      ),
      leerToken: () async => 'token',
    );
    await t.pumpWidget(MaterialApp(home: MisMedicionesPage(servicio: api)));
    await t.pumpAndSettle();
    falla = true;
    await t.tap(find.byTooltip('Actualizar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Contar dedos'), findsNothing);
    expect(find.byKey(const Key('mediciones-error')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
