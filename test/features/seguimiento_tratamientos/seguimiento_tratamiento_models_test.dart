import 'package:flutter_test/flutter_test.dart';
import 'package:clinica_oftalmologica_mobile/features/seguimiento_tratamientos/models/seguimiento_tratamiento_models.dart';

Map<String, dynamic> _detalle() => {
  'id': 12,
  'receta_id': 5,
  'medicamento': 'Timolol',
  'presentacion': 'Colirio 0,5%',
  'dosis': '1 gota',
  'frecuencia': 'Dos veces al día',
  'duracion': '30 días',
  'indicaciones': null,
};

Map<String, dynamic> _seguimiento({String estado = 'ACTIVO'}) => {
  'id': 9,
  'detalle_receta_id': 12,
  'estado': estado,
  'fecha_inicio': '2026-12-01',
  'fecha_fin': '2026-12-30',
  'zona_horaria': 'America/La_Paz',
  'version': 4,
  'receta': {
    'id': 5,
    'consulta_clinica_id': 7,
    'fecha_emision': '2026-11-30T16:00:00Z',
    'observaciones': null,
    'detalle': _detalle(),
  },
  'horarios': [
    {
      'id': 15,
      'dia_semana': 1,
      'hora_local': '08:30:00',
      'vigencia_desde': '2026-12-01',
      'vigencia_hasta': '2026-12-30',
    },
  ],
  'paciente': null,
};

Map<String, dynamic> _totales({Object? porcentaje = 80.0}) => {
  'total_aplicaciones': 4,
  'realizadas': 2,
  'omitidas': 1,
  'pendientes': 0,
  'vencidas_sin_confirmacion': 1,
  'anuladas': 0,
  'futuras': 0,
  'total_evaluable': 4,
  'porcentaje': porcentaje,
};

Map<String, dynamic> _aplicacion({
  String estado = 'VENCIDA_SIN_CONFIRMACION',
}) => {
  'id': 27,
  'seguimiento_id': 9,
  'horario_id': 15,
  'fecha_local': '2026-12-09',
  'hora_local': '08:30:00',
  'instante_programado': '2026-12-09T12:30:00Z',
  'estado': estado,
  'registrado_por_usuario_id': null,
  'registrado_en': null,
  'actualizado_en': '2026-12-09T12:30:00Z',
  'version': 2,
};

void main() {
  test('parsea receta, horario ISO y fechas clínicas sin desplazar el día', () {
    final item = SeguimientoTratamiento.fromJson(_seguimiento());
    expect(item.detalle.medicamento, 'Timolol');
    expect(item.detalle.frecuencia, 'Dos veces al día');
    expect(item.fechaInicio, DateTime(2026, 12, 1));
    expect(item.paciente, isNull);
    expect(item.horarios.single.diaSemana, 1);
    expect(horaTratamiento(item.horarios.single.horaLocal), '08:30');
  });

  test('parsea todos los estados de aplicación reales y distingue vencida', () {
    for (final estado in [
      'PENDIENTE',
      'REALIZADA',
      'OMITIDA',
      'ANULADA',
      'FUTURA',
      'VENCIDA_SIN_CONFIRMACION',
    ]) {
      final item = AplicacionTratamiento.fromJson(_aplicacion(estado: estado));
      expect(item.estado, estado);
      expect(etiquetaEstadoAplicacion(estado), isNotEmpty);
    }
    expect(
      etiquetaEstadoAplicacion('VENCIDA_SIN_CONFIRMACION'),
      'Vencida sin confirmación',
    );
    expect(etiquetaEstadoAplicacion('OMITIDA'), 'Omitida');
  });

  test('null en porcentaje se mantiene null; no se transforma en cero', () {
    final result = AdherenciaTratamiento.fromJson({
      'seguimiento_id': 9,
      'fecha_desde': '2026-12-01',
      'fecha_hasta': '2026-12-07',
      'zona_horaria': 'America/La_Paz',
      'agrupacion': 'SEMANA',
      'totales': _totales(porcentaje: null),
      'serie': [
        {
          'periodo_desde': '2026-12-01',
          'periodo_hasta': '2026-12-07',
          'totales': _totales(porcentaje: null),
        },
      ],
    });
    expect(result.totales.porcentaje, isNull);
    expect(result.totales.vencidasSinConfirmacion, 1);
    expect(result.serie.single.totales.porcentaje, isNull);
  });

  test('modela paginación y formato ISO de fechas solicitado al backend', () {
    final pagina = PaginaSeguimientosTratamiento.fromJson({
      'items': [_seguimiento(estado: 'SUSPENDIDO')],
      'pagina': 2,
      'tamano_pagina': 20,
      'total': 21,
    });
    expect(pagina.items.single.estado, 'SUSPENDIDO');
    expect(pagina.pagina, 2);
    expect(fechaTratamiento(DateTime(2026, 12, 9)), '2026-12-09');
    expect(etiquetaDiaSemana(7), 'Domingo');
  });
}
