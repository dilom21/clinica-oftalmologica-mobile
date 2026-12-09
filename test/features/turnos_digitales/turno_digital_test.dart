import 'package:flutter_test/flutter_test.dart';
import 'package:clinica_oftalmologica_mobile/features/turnos_digitales/models/turno_digital.dart';

void main() {
  test('interpreta el contrato real de la respuesta QR', () {
    final CodigoQrTurno qr = CodigoQrTurno.fromJson(<String, dynamic>{
      'cita_id': 77,
      'qr_payload': 'tqr:v1:payload-opaco-entregado-por-fastapi',
      'expira_en': '2026-12-08T15:05:00+00:00',
      'estado': 'PENDIENTE_CHECKIN',
    });

    expect(qr.citaId, 77);
    expect(qr.qrPayload, 'tqr:v1:payload-opaco-entregado-por-fastapi');
    expect(qr.expiraEn.toUtc(), DateTime.utc(2026, 12, 8, 15, 5));
    expect(qr.estado, EstadoTurnoDigital.pendienteCheckin);
  });

  test('rechaza una respuesta QR incompleta', () {
    expect(
      () => CodigoQrTurno.fromJson(<String, dynamic>{'cita_id': 77}),
      throwsFormatException,
    );
  });

  test('acepta campos nulos antes del check-in', () {
    final TurnoPaciente turno = TurnoPaciente.fromJson(<String, dynamic>{
      'id': 9,
      'cita_id': 77,
      'oftalmologo_id': 12,
      'oftalmologo_nombre': 'Dra. Ruiz',
      'numero': null,
      'estado': 'PENDIENTE_CHECKIN',
      'fecha': '2026-12-08',
      'llegada_at': null,
      'pacientes_delante': 0,
    });

    expect(turno.numero, isNull);
    expect(turno.llegadaAt, isNull);
    expect(turno.fecha, DateTime(2026, 12, 8));
  });

  test('mapea estados terminales y mensajes sin estimaciones', () {
    expect(EstadoTurnoDigital.esTerminal('ATENDIDO'), isTrue);
    expect(EstadoTurnoDigital.esTerminal('CANCELADO'), isTrue);
    expect(EstadoTurnoDigital.esTerminal('EN_ESPERA'), isFalse);
    expect(
      EstadoTurnoDigital.mensaje('LLAMADO'),
      'Es tu turno. Acércate al área de atención.',
    );
  });

  test('presenta una instrucción definida para cada estado del backend', () {
    const Map<String, String> mensajes = <String, String>{
      'PENDIENTE_CHECKIN': 'Presenta tu código QR en recepción.',
      'EN_ESPERA': 'Tu llegada fue registrada. Espera a que llamen tu turno.',
      'LLAMADO': 'Es tu turno. Acércate al área de atención.',
      'EN_ATENCION': 'Tu consulta está en curso.',
      'ATENDIDO': 'Tu atención ha finalizado.',
      'CANCELADO': 'Tu turno ha sido cancelado.',
    };
    for (final MapEntry<String, String> estado in mensajes.entries) {
      expect(EstadoTurnoDigital.mensaje(estado.key), estado.value);
      expect(EstadoTurnoDigital.etiqueta(estado.key), isNotEmpty);
    }
  });
}
