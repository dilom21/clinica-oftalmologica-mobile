import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/services/turnos_digitales_service.dart';

const Map<String, String> _headers = <String, String>{
  'content-type': 'application/json',
};

Map<String, dynamic> _turnoJson({Object? numero = 4}) => <String, dynamic>{
  'id': 5,
  'cita_id': 77,
  'oftalmologo_id': 12,
  'oftalmologo_nombre': 'Dra. Ruiz',
  'numero': numero,
  'estado': numero == null ? 'PENDIENTE_CHECKIN' : 'EN_ESPERA',
  'fecha': '2026-12-08',
  'llegada_at': numero == null ? null : '2026-12-08T12:01:00Z',
  'pacientes_delante': numero == null ? 0 : 2,
};

void main() {
  TurnosDigitalesService crearServicio(MockClient client) =>
      TurnosDigitalesService(
        client: client,
        leerToken: () async => 'jwt-de-prueba',
      );

  test(
    'POST QR usa el endpoint, Authorization y el payload exacto del backend',
    () async {
      final client = MockClient((http.Request request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/turnos/citas/77/qr');
        expect(request.headers['Authorization'], 'Bearer jwt-de-prueba');
        expect(request.headers['Accept'], 'application/json');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'cita_id': 77,
            'qr_payload': 'tqr:v1:payload-real-de-prueba',
            'expira_en': '2026-12-08T12:05:00Z',
            'estado': 'PENDIENTE_CHECKIN',
          }),
          200,
          headers: _headers,
        );
      });

      final qr = await crearServicio(client).generarQr(77);
      expect(qr.citaId, 77);
      expect(qr.qrPayload, 'tqr:v1:payload-real-de-prueba');
      expect(qr.expiraEn.toUtc(), DateTime.utc(2026, 12, 8, 12, 5));
    },
  );

  test('GET /mios envía la fecha exacta y asocia filas a cita_id', () async {
    final client = MockClient((http.Request request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/turnos/mios');
      expect(request.url.queryParameters, <String, String>{
        'fecha': '2026-12-08',
      });
      expect(request.headers['Authorization'], 'Bearer jwt-de-prueba');
      return http.Response(
        jsonEncode(<dynamic>[_turnoJson()]),
        200,
        headers: _headers,
      );
    });

    final turnos = await crearServicio(client)
        .listarMios(DateTime(2026, 12, 8));
    expect(turnos.single.citaId, 77);
    expect(turnos.single.numero, 4);
    expect(turnos.single.pacientesDelante, 2);
  });

  test('GET /mios representa número y llegada nulos', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode(<dynamic>[_turnoJson(numero: null)]),
        200,
        headers: _headers,
      ),
    );
    final turnos = await crearServicio(client)
        .listarMios(DateTime(2026, 12, 8));
    expect(turnos.single.numero, isNull);
    expect(turnos.single.llegadaAt, isNull);
    expect(turnos.single.estado, 'PENDIENTE_CHECKIN');
  });

  test('sin JWT genera error de sesión y no emite una solicitud', () async {
    final service = TurnosDigitalesService(
      client: MockClient((_) async => http.Response('[]', 200)),
      leerToken: () async => null,
    );
    await expectLater(
      service.listarMios(DateTime(2026, 12, 8)),
      throwsA(
        isA<TurnosDigitalesException>().having(
          (e) => e.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
  });

  for (final int status in <int>[401, 403, 404, 409, 410, 422]) {
    test('traduce el HTTP $status sin exponer datos del QR', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, String>{'detail': 'fallo controlado'}),
          status,
          headers: _headers,
        ),
      );
      await expectLater(
        crearServicio(client).listarMios(DateTime(2026, 12, 8)),
        throwsA(
          isA<TurnosDigitalesException>()
              .having((e) => e.statusCode, 'statusCode', status)
              .having((e) => e.message, 'message', 'fallo controlado'),
        ),
      );
    });
  }

  test('error de conexión se comunica sin propagar excepción HTTP', () async {
    final client = MockClient((_) async {
      throw http.ClientException('socket unavailable');
    });
    await expectLater(
      crearServicio(client).listarMios(DateTime(2026, 12, 8)),
      throwsA(
        isA<TurnosDigitalesException>()
            .having((e) => e.statusCode, 'statusCode', isNull)
            .having((e) => e.message, 'message', contains('conectar')),
      ),
    );
  });
}
