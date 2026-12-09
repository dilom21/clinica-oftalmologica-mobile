import 'package:flutter_test/flutter_test.dart';
import 'package:clinica_oftalmologica_mobile/features/lista_espera/models/lista_espera_models.dart';

import 'soporte_lista.dart';

void main() {
  test('solicitud propia, opcionales y fecha local sin identidad enviada', () {
    final s = SolicitudEspera.fromJson(solicitudJson());
    expect(s.id, 3);
    expect(s.motivo, isNull);
    expect(s.fecha.day, dia.day);
    expect(s.franja, '09:00 – 09:30');
    final json = EntornoLista().preferencia().toJson();
    expect(
      json.keys,
      unorderedEquals([
        'oftalmologo_id',
        'fecha_preferida',
        'hora_inicio_preferida',
        'hora_fin_preferida',
      ]),
    );
  });
  for (final estado in ['ACTIVA', 'CUMPLIDA', 'CANCELADA', 'EXPIRADA']) {
    test(
      'deserializa solicitud $estado',
      () => expect(
        SolicitudEspera.fromJson(solicitudJson(estado: estado)).estado.valor,
        estado,
      ),
    );
  }
  for (final estado in [
    'PENDIENTE',
    'ACEPTADA',
    'RECHAZADA',
    'EXPIRADA',
    'CANCELADA',
    'INVALIDADA',
  ]) {
    test('deserializa oferta $estado sin información de otro paciente', () {
      final row = OfertaEspera.fromJson(ofertaJson(estado: estado));
      expect(row.estado.valor, estado);
      expect(row.estado.etiqueta, isNotEmpty);
    });
  }
  test('aceptación conserva la cita real y verifica consistencia', () {
    final data = {
      'oferta': ofertaJson(estado: 'ACEPTADA'),
      'cita': citaJson(),
      'servidor_ahora': ahora.toIso8601String(),
    };
    expect(OfertaOperacion.fromJson(data).cita!.estado, 'PROGRAMADA');
    expect(
      () => OfertaOperacion.fromJson({
        ...data,
        'cita': {...citaJson(), 'id': 99},
      }),
      throwsFormatException,
    );
  });
  test(
    'aceptación incompleta no muestra datos por defecto como una cita real',
    () {
      expect(
        () => OfertaOperacion.fromJson({
          'oferta': ofertaJson(estado: 'ACEPTADA'),
          'cita': {'id': 9},
          'servidor_ahora': ahora.toIso8601String(),
        }),
        throwsFormatException,
      );
    },
  );
  for (final entry in <String, Object?>{
    'id': 0,
    'fecha_preferida': '2026-02-31',
    'hora_inicio_preferida': '25:00:00',
    'estado': 'INVENTADO',
    'fecha_expiracion': '2026-12-08T14:00:00',
  }.entries) {
    test(
      'rechaza solicitud inválida: ${entry.key}',
      () => expect(
        () => SolicitudEspera.fromJson({
          ...solicitudJson(),
          entry.key: entry.value,
        }),
        throwsFormatException,
      ),
    );
  }
  test('paginación inválida no produce un historial vacío ficticio', () {
    expect(
      () => PaginaEspera.fromJson({
        ...paginaJson([]),
        'items': [null],
      }, SolicitudEspera.fromJson),
      throwsFormatException,
    );
    expect(
      () => PaginaEspera.fromJson({
        ...paginaJson([]),
        'total': -1,
      }, SolicitudEspera.fromJson),
      throwsFormatException,
    );
  });
  test('valida franja, futuro, horizonte absoluto y longitud', () {
    final env = EntornoLista();
    expect(env.preferencia().validar(ahora: ahora), isNull);
    for (final data in [
      PreferenciaEspera(
        oftalmologoId: 0,
        fecha: dia,
        inicio: '09:00:00',
        fin: '09:30:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia,
        inicio: '10:00:00',
        fin: '09:30:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia,
        inicio: '09:00:00',
        fin: '09:10:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia,
        inicio: '09:00:01',
        fin: '09:30:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia.subtract(const Duration(days: 4)),
        inicio: '09:00:00',
        fin: '09:30:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia.add(const Duration(days: 366)),
        inicio: '09:00:00',
        fin: '09:30:00',
      ),
      PreferenciaEspera(
        oftalmologoId: 1,
        fecha: dia,
        inicio: '09:00:00',
        fin: '09:30:00',
        motivo: 'a' * 256,
      ),
    ]) {
      expect(data.validar(ahora: ahora), isNotNull);
    }
  });
  test('convierte instantes a Bolivia sin cambiar DATE/HORA clínica', () {
    expect(
      mostrarInstante(DateTime.parse('2026-12-09T01:30:00Z')),
      '08/12/2026 21:30',
    );
    expect(
      instanteEspera('2026-12-08T21:30:00-04:00'),
      DateTime.parse('2026-12-09T01:30:00Z'),
    );
  });
  test('contador monotónico, latencia acotada y cero sin negativos', () {
    var elapsed = Duration.zero;
    final reloj = RelojOferta(transcurrido: () => elapsed);
    reloj.sincronizar(ahora, const Duration(milliseconds: 200));
    final fin = ahora.add(const Duration(seconds: 10));
    expect(reloj.segundos(fin), 10);
    elapsed = const Duration(seconds: 7);
    expect(reloj.segundos(fin), 3);
    elapsed = const Duration(days: 1);
    expect(reloj.segundos(fin), 0);
    reloj.dispose();
  });
}
