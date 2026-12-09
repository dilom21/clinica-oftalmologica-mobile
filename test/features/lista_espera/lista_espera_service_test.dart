import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/services/lista_espera_service.dart';

import 'soporte_lista.dart';

void main() {
  late EntornoLista e;
  setUp(() => e = EntornoLista());
  tearDown(() => e.dispose());
  test(
    'registro POST real del contrato sin paciente ni tenant, con JWT',
    () async {
      expect((await e.api.registrar(e.preferencia())).solicitud.id, 3);
      final r = e.requests.single;
      expect(r.method, 'POST');
      expect(r.url.path, '/agenda-citas/lista-espera/solicitudes');
      expect(r.headers['Authorization'], 'Bearer jwt-sintetico-a');
      expect(r.body, isNot(contains('paciente_id')));
      expect(r.body, isNot(contains('tenant')));
    },
  );
  test('GET propios con estado y paginación y sin filtros vacíos', () async {
    await e.api.solicitudes(estado: 'ACTIVA', page: 2, pageSize: 10);
    expect(e.requests.last.url.queryParameters, {
      'estado': 'ACTIVA',
      'page': '2',
      'page_size': '10',
    });
    await e.api.ofertas();
    expect(e.requests.last.url.path, endsWith('/mis-ofertas'));
    expect(e.requests.last.url.queryParameters.containsKey('estado'), isFalse);
    expect(e.requests.any((r) => r.url.path.endsWith('/ofertas')), isFalse);
  });
  test('PATCH cancelar sin cuerpo y respuestas tipadas', () async {
    expect((await e.api.cancelar(3)).solicitud.estado.valor, 'CANCELADA');
    expect(e.requests.last.method, 'PATCH');
    expect(e.requests.last.body, isEmpty);
  });
  test(
    'detalle, aceptación y rechazo usan únicamente rutas de paciente',
    () async {
      expect((await e.api.detalle(7)).oferta.id, 7);
      final data = await e.api.aceptar(7);
      expect(data.cita!.id, 9);
      await e.api.rechazar(7);
      expect(e.requests.map((r) => r.method), ['GET', 'POST', 'POST']);
      expect(e.requests.map((r) => r.url.path), [
        '/agenda-citas/lista-espera/ofertas/7',
        '/agenda-citas/lista-espera/ofertas/7/aceptar',
        '/agenda-citas/lista-espera/ofertas/7/rechazar',
      ]);
    },
  );
  for (final code in [400, 401, 403, 404, 409, 422, 503, 500]) {
    test('HTTP $code conserva código y oculta detalles internos', () async {
      e.errores['/agenda-citas/lista-espera/ofertas/7:GET'] = code;
      await expectLater(
        e.api.detalle(7),
        throwsA(
          isA<ListaEsperaException>()
              .having((x) => x.status, 'status', code)
              .having(
                (x) => x.mensaje,
                'mensaje seguro',
                isNot(contains('interno')),
              ),
        ),
      );
    });
  }
  test('sesión ausente no realiza HTTP', () async {
    e.token = null;
    await expectLater(
      e.api.ofertas(),
      throwsA(
        isA<ListaEsperaException>().having((x) => x.status, 'status', 401),
      ),
    );
    expect(e.requests, isEmpty);
  });
  test('descarta respuesta tardía tras cambio de usuario o clínica', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    e.interceptar = (r) {
      started.complete();
      return pending.future;
    };
    final result = e.api.detalle(7);
    await started.future;
    e.token = 'otro-jwt';
    e.clinica = 'CLINICA_B';
    final check = expectLater(
      result,
      throwsA(
        isA<ListaEsperaException>().having(
          (x) => x.sesionCambiada,
          'sesión cambiada',
          isTrue,
        ),
      ),
    );
    pending.complete(
      respuesta({
        'oferta': ofertaJson(),
        'servidor_ahora': ahora.toIso8601String(),
      }),
    );
    await check;
  });
  test('timeout de escritura queda incierto y no repite POST', () async {
    var calls = 0;
    final api = ListaEsperaService(
      client: MockClient((r) {
        calls++;
        return Completer<http.Response>().future;
      }),
      leerToken: () async => 'jwt',
      leerClinica: () async => 'A',
      timeout: const Duration(milliseconds: 1),
    );
    await expectLater(
      api.aceptar(7),
      throwsA(
        isA<ListaEsperaException>().having(
          (x) => x.incierto,
          'incierto',
          isTrue,
        ),
      ),
    );
    expect(calls, 1);
    api.dispose();
  });
  test('respuesta de escritura incompleta exige reconciliar estado', () async {
    e.interceptar = (r) async => respuesta({
      'oferta': ofertaJson(estado: 'ACEPTADA'),
      'servidor_ahora': ahora.toIso8601String(),
    });
    await expectLater(
      e.api.aceptar(7),
      throwsA(
        isA<ListaEsperaException>().having(
          (x) => x.incierto,
          'incierto',
          isTrue,
        ),
      ),
    );
  });
  test('conexión interrumpida no se convierte en lista vacía', () async {
    e.interceptar = (r) async => throw http.ClientException('red');
    await expectLater(
      e.api.solicitudes(),
      throwsA(isA<ListaEsperaException>()),
    );
  });
}
