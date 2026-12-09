import 'package:clinica_oftalmologica_mobile/features/notificaciones/models/notificacion_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('acepta la preferencia nueva ausente en respuestas anteriores como desactivada', () {
    final preferencias = PreferenciasNotificacion.fromJson({
      'push_habilitado': true,
      'citas_creadas': true,
      'citas_confirmadas': true,
      'citas_reprogramadas': true,
      'citas_canceladas': true,
      'recordatorios': true,
    });
    expect(preferencias.recordatoriosMedicamentos, isFalse);

    final activa = PreferenciasNotificacion.fromJson({
      'push_habilitado': true,
      'citas_creadas': true,
      'citas_confirmadas': true,
      'citas_reprogramadas': true,
      'citas_canceladas': true,
      'recordatorios': true,
      'recordatorios_medicamentos': true,
    });
    expect(activa.recordatoriosMedicamentos, isTrue);
  });

  test('marca recordatorio de tratamiento solo con tipo o ruta de navegación del backend', () {
    final notificacion = NotificacionPaciente.fromJson({
      'id': 5,
      'tipo': 'RECORDATORIO_MEDICAMENTO',
      'titulo': 'Recordatorio de medicamento',
      'cuerpo': 'Tienes una aplicación programada.',
      'datos': {
        'ruta': '/seguimiento-tratamientos/mios',
        'pantalla': 'tratamientos',
      },
      'cita_id': null,
      'leida': false,
      'fecha_creacion': '2026-12-09T12:00:00Z',
    });
    expect(notificacion.esRecordatorioMedicamento, isTrue);
    expect(notificacion.citaIdNavegable, isNull);

    final arbitrary = NotificacionPaciente.fromJson({
      'id': 6,
      'tipo': 'OTRO',
      'titulo': 'Aviso',
      'cuerpo': 'Aviso general.',
      'datos': {'ruta': 'https://example.test', 'pantalla': 'tratamientos'},
      'cita_id': null,
      'leida': true,
      'fecha_creacion': '2026-12-09T12:00:00Z',
    });
    expect(arbitrary.esRecordatorioMedicamento, isFalse);
  });
}
