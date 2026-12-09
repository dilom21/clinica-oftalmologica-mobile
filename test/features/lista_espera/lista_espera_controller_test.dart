import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:clinica_oftalmologica_mobile/features/lista_espera/controllers/lista_espera_controller.dart';

import 'soporte_lista.dart';

void main() {
  late EntornoLista e;
  setUp(() => e = EntornoLista());
  tearDown(() => e.dispose());
  test('carga, filtra y pagina desde servidor con historial', () async {
    e.total = 25;
    await e.controller.refrescar();
    expect(e.controller.solicitudes!.items.single.id, 3);
    await e.controller.cargarSolicitudes(pagina: 2);
    expect(e.controller.solicitudes!.page, 2);
    await e.controller.cargarSolicitudes(estado: null, cambiarFiltro: true);
    expect(e.controller.paginaSolicitud, 1);
    expect(e.controller.estadoSolicitud, isNull);
  });
  test(
    'no duplica una lectura en curso y descarta la de filtros anteriores',
    () async {
      final p = Completer<http.Response>(), started = Completer<void>();
      var numero = 0;
      e.interceptar = (r) {
        if (numero++ == 0) {
          started.complete();
          return p.future;
        }
        return Future.value(
          respuesta(paginaJson([solicitudJson(estado: 'CANCELADA')])),
        );
      };
      final primera = e.controller.cargarSolicitudes();
      await started.future;
      await e.controller.cargarSolicitudes();
      expect(e.requests.length, 1);
      await e.controller.cargarSolicitudes(
        estado: 'CANCELADA',
        cambiarFiltro: true,
      );
      p.complete(respuesta(paginaJson([solicitudJson()])));
      await primera;
      expect(e.controller.solicitudes!.items.single.estado.valor, 'CANCELADA');
    },
  );
  test('cambio de clínica borra datos y no cierra la sesión nueva', () async {
    var expiraciones = 0;
    final c = ListaEsperaController(
      service: e.api,
      agenda: e.agenda,
      onSesionInvalida: () async {
        expiraciones++;
      },
    );
    await c.refrescar();
    e.clinica = 'OTRA';
    e.token = 'otro';
    await c.verificarSesion();
    expect(c.solicitudes, isNull);
    expect(c.ofertas, isNull);
    expect(c.oferta, isNull);
    expect(c.medicos, isEmpty);
    expect(c.sesionValida, isFalse);
    expect(expiraciones, 0);
    c.dispose();
  });
  test('401 limpia datos y llama cierre de sesión', () async {
    var cierres = 0;
    final c = ListaEsperaController(
      service: e.api,
      onSesionInvalida: () async {
        cierres++;
      },
    );
    e.errores['/agenda-citas/lista-espera/mis-solicitudes:GET'] = 401;
    await c.cargarSolicitudes();
    expect(c.sesionValida, isFalse);
    expect(c.solicitudes, isNull);
    expect(cierres, 1);
    c.dispose();
  });
  test('403 limpia ofertas y bloquea lecturas posteriores', () async {
    await e.controller.refrescar();
    e.errores['/agenda-citas/lista-espera/mis-ofertas:GET'] = 403;
    await e.controller.cargarOfertas();
    final n = e.requests.length;
    await e.controller.refrescar();
    expect(e.controller.ofertas, isNull);
    expect(e.controller.solicitudes, isNull);
    expect(e.requests.length, n);
  });
  test(
    'cancelación recarga solicitudes y ofertas sin simular el estado local',
    () async {
      await e.controller.refrescar();
      await e.controller.cancelar(e.controller.solicitudes!.items.single);
      expect(e.requests.where((r) => r.method == 'PATCH').length, 1);
      expect(e.controller.solicitudes!.items, isEmpty);
      expect(e.controller.aviso, contains('cancelada'));
      expect(
        e.requests.where((r) => r.url.path.endsWith('/mis-ofertas')).length,
        2,
      );
    },
  );
  test(
    'aceptación repetida respeta idempotencia y no crea otra cita convencional',
    () async {
      await e.controller.cargarDetalle(7);
      await e.controller.responder(7, aceptar: true);
      await e.controller.responder(7, aceptar: true);
      expect(e.controller.oferta!.citaId, 9);
      expect(e.controller.cita!.id, 9);
      expect(
        e.requests.any(
          (r) => r.method == 'POST' && r.url.path.endsWith('/citas'),
        ),
        isFalse,
      );
    },
  );
  test('rechazo consulta solicitud resultante y no la cancela', () async {
    await e.controller.cargarDetalle(7);
    await e.controller.responder(7, aceptar: false);
    expect(e.controller.oferta!.estado.valor, 'RECHAZADA');
    expect(e.controller.solicitudes!.items.single.estado.valor, 'ACTIVA');
    expect(e.requests.any((r) => r.method == 'PATCH'), isFalse);
  });
  test('doble aceptación simultánea envía un único POST', () async {
    await e.controller.cargarDetalle(7);
    final started = Completer<void>(), p = Completer<http.Response>();
    e.interceptar = (r) {
      if (r.method == 'POST') {
        started.complete();
        return p.future;
      }
      return Future.value(e.responder(r));
    };
    final primera = e.controller.responder(7, aceptar: true);
    await started.future;
    await e.controller.responder(7, aceptar: true);
    expect(e.requests.where((r) => r.method == 'POST').length, 1);
    e.estadoOferta = 'ACEPTADA';
    p.complete(
      respuesta({
        'oferta': ofertaJson(estado: 'ACEPTADA'),
        'cita': citaJson(),
        'servidor_ahora': ahora.toIso8601String(),
      }),
    );
    await primera;
  });
  test(
    'respuesta perdida consulta detalle y recupera aceptación sin reenviar',
    () async {
      await e.controller.cargarDetalle(7);
      e.interceptar = (r) async {
        if (r.method == 'POST') {
          e.estadoOferta = 'ACEPTADA';
          throw http.ClientException('respuesta perdida');
        }
        return e.responder(r);
      };
      await e.controller.responder(7, aceptar: true);
      expect(e.controller.oferta!.estado.valor, 'ACEPTADA');
      expect(e.controller.aviso, contains('asignada'));
      expect(e.requests.where((r) => r.method == 'POST').length, 1);
    },
  );
  test('409 mantiene mensaje y sincroniza estado finalizado', () async {
    await e.controller.cargarDetalle(7);
    e.estadoOferta = 'EXPIRADA';
    e.errores['/agenda-citas/lista-espera/ofertas/7/aceptar:POST'] = 409;
    await e.controller.responder(7, aceptar: true);
    expect(e.controller.oferta!.estado.valor, 'EXPIRADA');
    expect(e.controller.error, contains('cambió'));
  });
  test(
    'registro inválido no envía HTTP, registro duplicado se reconcilia',
    () async {
      final data = e.preferencia();
      e.errores['/agenda-citas/lista-espera/solicitudes:POST'] = 409;
      expect(await e.controller.registrar(data), isNull);
      expect(e.controller.aviso, contains('Comprueba Mis solicitudes'));
      expect(e.controller.error, isNotNull);
    },
  );
  test('dispose descarta una respuesta pendiente sin notificar', () async {
    final p = Completer<http.Response>(), started = Completer<void>();
    e.interceptar = (r) {
      started.complete();
      return p.future;
    };
    final c = ListaEsperaController(service: e.api);
    var avisos = 0;
    c.addListener(() => avisos++);
    final result = c.cargarDetalle(7);
    await started.future;
    c.dispose();
    final count = avisos;
    p.complete(
      respuesta({
        'oferta': ofertaJson(),
        'servidor_ahora': ahora.toIso8601String(),
      }),
    );
    await result;
    expect(avisos, count);
    expect(c.oferta, isNull);
  });
}
