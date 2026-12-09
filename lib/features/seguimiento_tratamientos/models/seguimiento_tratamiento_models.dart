/// Modelos de los contratos Pydantic del módulo seguimiento_tratamientos.
/// Las fechas de calendario se mantienen locales para evitar desplazamientos
/// por zona horaria al mostrar una fecha `YYYY-MM-DD`.
DateTime _fecha(Object? valor) {
  if (valor is! String || valor.length < 10) {
    throw const FormatException('Fecha de seguimiento inválida.');
  }
  final partes = valor.substring(0, 10).split('-');
  if (partes.length != 3) throw const FormatException('Fecha inválida.');
  final fecha = DateTime(
    int.parse(partes[0]),
    int.parse(partes[1]),
    int.parse(partes[2]),
  );
  if (fecha.year != int.parse(partes[0]) ||
      fecha.month != int.parse(partes[1]) ||
      fecha.day != int.parse(partes[2])) {
    throw const FormatException('Fecha de calendario inválida.');
  }
  return fecha;
}

DateTime _instante(Object? valor) {
  if (valor is! String) throw const FormatException('Instante inválido.');
  final resultado = DateTime.tryParse(valor);
  if (resultado == null) throw const FormatException('Instante inválido.');
  return resultado;
}

int _entero(Object? valor) {
  if (valor is int) return valor;
  if (valor is num) return valor.toInt();
  if (valor is String) return int.parse(valor);
  throw const FormatException('Número inválido.');
}

String _texto(Object? valor) => valor is String ? valor : '';
String? _textoOpcional(Object? valor) => valor is String ? valor : null;

List<T> _lista<T>(Object? valor, T Function(Map<String, dynamic>) convertir) {
  if (valor is! List) return <T>[];
  return <T>[
    for (final item in valor)
      if (item is Map<String, dynamic>) convertir(item),
  ];
}

class DetalleRecetaTratamiento {
  const DetalleRecetaTratamiento({
    required this.id,
    required this.recetaId,
    required this.medicamento,
    required this.presentacion,
    required this.dosis,
    required this.frecuencia,
    required this.duracion,
    required this.indicaciones,
  });

  final int id;
  final int recetaId;
  final String medicamento;
  final String? presentacion;
  final String? dosis;
  final String? frecuencia;
  final String? duracion;
  final String? indicaciones;

  factory DetalleRecetaTratamiento.fromJson(Map<String, dynamic> json) =>
      DetalleRecetaTratamiento(
        id: _entero(json['id']),
        recetaId: _entero(json['receta_id']),
        medicamento: _texto(json['medicamento']),
        presentacion: _textoOpcional(json['presentacion']),
        dosis: _textoOpcional(json['dosis']),
        frecuencia: _textoOpcional(json['frecuencia']),
        duracion: _textoOpcional(json['duracion']),
        indicaciones: _textoOpcional(json['indicaciones']),
      );
}

class RecetaSeguimiento {
  const RecetaSeguimiento({
    required this.id,
    required this.consultaClinicaId,
    required this.fechaEmision,
    required this.observaciones,
    required this.detalle,
  });

  final int id;
  final int consultaClinicaId;
  final DateTime fechaEmision;
  final String? observaciones;
  final DetalleRecetaTratamiento detalle;

  factory RecetaSeguimiento.fromJson(Map<String, dynamic> json) =>
      RecetaSeguimiento(
        id: _entero(json['id']),
        consultaClinicaId: _entero(json['consulta_clinica_id']),
        fechaEmision: _instante(json['fecha_emision']),
        observaciones: _textoOpcional(json['observaciones']),
        detalle: DetalleRecetaTratamiento.fromJson(
          json['detalle'] as Map<String, dynamic>,
        ),
      );
}

class HorarioSeguimiento {
  const HorarioSeguimiento({
    required this.id,
    required this.diaSemana,
    required this.horaLocal,
    required this.vigenciaDesde,
    required this.vigenciaHasta,
  });

  final int id;
  final int diaSemana;
  final String horaLocal;
  final DateTime vigenciaDesde;
  final DateTime vigenciaHasta;

  factory HorarioSeguimiento.fromJson(Map<String, dynamic> json) =>
      HorarioSeguimiento(
        id: _entero(json['id']),
        diaSemana: _entero(json['dia_semana']),
        horaLocal: _texto(json['hora_local']),
        vigenciaDesde: _fecha(json['vigencia_desde']),
        vigenciaHasta: _fecha(json['vigencia_hasta']),
      );
}

class PacienteSeguimientoResumen {
  const PacienteSeguimientoResumen({
    required this.id,
    required this.nombres,
    required this.apellidos,
  });
  final int id;
  final String nombres;
  final String apellidos;

  factory PacienteSeguimientoResumen.fromJson(Map<String, dynamic> json) =>
      PacienteSeguimientoResumen(
        id: _entero(json['id']),
        nombres: _texto(json['nombres']),
        apellidos: _texto(json['apellidos']),
      );
}

class SeguimientoTratamiento {
  const SeguimientoTratamiento({
    required this.id,
    required this.detalleRecetaId,
    required this.estado,
    required this.fechaInicio,
    required this.fechaFin,
    required this.zonaHoraria,
    required this.version,
    required this.receta,
    required this.horarios,
    required this.paciente,
  });

  final int id;
  final int detalleRecetaId;
  final String estado;
  final DateTime fechaInicio;
  final DateTime fechaFin;
  final String zonaHoraria;
  final int version;
  final RecetaSeguimiento receta;
  final List<HorarioSeguimiento> horarios;
  final PacienteSeguimientoResumen? paciente;

  DetalleRecetaTratamiento get detalle => receta.detalle;

  factory SeguimientoTratamiento.fromJson(Map<String, dynamic> json) {
    final paciente = json['paciente'];
    return SeguimientoTratamiento(
      id: _entero(json['id']),
      detalleRecetaId: _entero(json['detalle_receta_id']),
      estado: _texto(json['estado']),
      fechaInicio: _fecha(json['fecha_inicio']),
      fechaFin: _fecha(json['fecha_fin']),
      zonaHoraria: _texto(json['zona_horaria']),
      version: _entero(json['version']),
      receta: RecetaSeguimiento.fromJson(
        json['receta'] as Map<String, dynamic>,
      ),
      horarios: _lista(json['horarios'], HorarioSeguimiento.fromJson),
      paciente: paciente is Map<String, dynamic>
          ? PacienteSeguimientoResumen.fromJson(paciente)
          : null,
    );
  }
}

class PaginaSeguimientosTratamiento {
  const PaginaSeguimientosTratamiento({
    required this.items,
    required this.pagina,
    required this.tamanoPagina,
    required this.total,
  });
  final List<SeguimientoTratamiento> items;
  final int pagina;
  final int tamanoPagina;
  final int total;

  factory PaginaSeguimientosTratamiento.fromJson(Map<String, dynamic> json) =>
      PaginaSeguimientosTratamiento(
        items: _lista(json['items'], SeguimientoTratamiento.fromJson),
        pagina: _entero(json['pagina']),
        tamanoPagina: _entero(json['tamano_pagina']),
        total: _entero(json['total']),
      );
}

class AplicacionTratamiento {
  const AplicacionTratamiento({
    required this.id,
    required this.seguimientoId,
    required this.horarioId,
    required this.fechaLocal,
    required this.horaLocal,
    required this.instanteProgramado,
    required this.estado,
    required this.registradoPorUsuarioId,
    required this.registradoEn,
    required this.actualizadoEn,
    required this.version,
  });

  final int id;
  final int seguimientoId;
  final int horarioId;
  final DateTime fechaLocal;
  final String horaLocal;
  final DateTime instanteProgramado;
  final String estado;
  final int? registradoPorUsuarioId;
  final DateTime? registradoEn;
  final DateTime actualizadoEn;
  final int version;

  factory AplicacionTratamiento.fromJson(Map<String, dynamic> json) =>
      AplicacionTratamiento(
        id: _entero(json['id']),
        seguimientoId: _entero(json['seguimiento_id']),
        horarioId: _entero(json['horario_id']),
        fechaLocal: _fecha(json['fecha_local']),
        horaLocal: _texto(json['hora_local']),
        instanteProgramado: _instante(json['instante_programado']),
        estado: _texto(json['estado']),
        registradoPorUsuarioId: json['registrado_por_usuario_id'] == null
            ? null
            : _entero(json['registrado_por_usuario_id']),
        registradoEn: json['registrado_en'] == null
            ? null
            : _instante(json['registrado_en']),
        actualizadoEn: _instante(json['actualizado_en']),
        version: _entero(json['version']),
      );
}

class PaginaAplicacionesTratamiento {
  const PaginaAplicacionesTratamiento({
    required this.items,
    required this.fechaDesde,
    required this.fechaHasta,
    required this.total,
    required this.pagina,
    required this.tamanoPagina,
  });
  final List<AplicacionTratamiento> items;
  final DateTime fechaDesde;
  final DateTime fechaHasta;
  final int total;
  final int pagina;
  final int tamanoPagina;

  factory PaginaAplicacionesTratamiento.fromJson(Map<String, dynamic> json) =>
      PaginaAplicacionesTratamiento(
        items: _lista(json['items'], AplicacionTratamiento.fromJson),
        fechaDesde: _fecha(json['fecha_desde']),
        fechaHasta: _fecha(json['fecha_hasta']),
        total: _entero(json['total']),
        pagina: _entero(json['pagina']),
        tamanoPagina: _entero(json['tamano_pagina']),
      );
}

class TotalesAdherenciaTratamiento {
  const TotalesAdherenciaTratamiento({
    required this.totalAplicaciones,
    required this.realizadas,
    required this.omitidas,
    required this.pendientes,
    required this.vencidasSinConfirmacion,
    required this.anuladas,
    required this.futuras,
    required this.totalEvaluable,
    required this.porcentaje,
  });

  final int totalAplicaciones;
  final int realizadas;
  final int omitidas;
  final int pendientes;
  final int vencidasSinConfirmacion;
  final int anuladas;
  final int futuras;
  final int totalEvaluable;
  final double? porcentaje;

  factory TotalesAdherenciaTratamiento.fromJson(Map<String, dynamic> json) =>
      TotalesAdherenciaTratamiento(
        totalAplicaciones: _entero(json['total_aplicaciones']),
        realizadas: _entero(json['realizadas']),
        omitidas: _entero(json['omitidas']),
        pendientes: _entero(json['pendientes']),
        vencidasSinConfirmacion: _entero(json['vencidas_sin_confirmacion']),
        anuladas: _entero(json['anuladas']),
        futuras: _entero(json['futuras']),
        totalEvaluable: _entero(json['total_evaluable']),
        porcentaje: (json['porcentaje'] as num?)?.toDouble(),
      );
}

class PuntoAdherenciaTratamiento {
  const PuntoAdherenciaTratamiento({
    required this.periodoDesde,
    required this.periodoHasta,
    required this.totales,
  });
  final DateTime periodoDesde;
  final DateTime periodoHasta;
  final TotalesAdherenciaTratamiento totales;

  factory PuntoAdherenciaTratamiento.fromJson(Map<String, dynamic> json) =>
      PuntoAdherenciaTratamiento(
        periodoDesde: _fecha(json['periodo_desde']),
        periodoHasta: _fecha(json['periodo_hasta']),
        totales: TotalesAdherenciaTratamiento.fromJson(
          json['totales'] as Map<String, dynamic>,
        ),
      );
}

class AdherenciaTratamiento {
  const AdherenciaTratamiento({
    required this.seguimientoId,
    required this.fechaDesde,
    required this.fechaHasta,
    required this.zonaHoraria,
    required this.agrupacion,
    required this.totales,
    required this.serie,
  });
  final int seguimientoId;
  final DateTime fechaDesde;
  final DateTime fechaHasta;
  final String zonaHoraria;
  final String agrupacion;
  final TotalesAdherenciaTratamiento totales;
  final List<PuntoAdherenciaTratamiento> serie;

  factory AdherenciaTratamiento.fromJson(Map<String, dynamic> json) =>
      AdherenciaTratamiento(
        seguimientoId: _entero(json['seguimiento_id']),
        fechaDesde: _fecha(json['fecha_desde']),
        fechaHasta: _fecha(json['fecha_hasta']),
        zonaHoraria: _texto(json['zona_horaria']),
        agrupacion: _texto(json['agrupacion']),
        totales: TotalesAdherenciaTratamiento.fromJson(
          json['totales'] as Map<String, dynamic>,
        ),
        serie: _lista(json['serie'], PuntoAdherenciaTratamiento.fromJson),
      );
}

String fechaTratamiento(DateTime fecha) =>
    '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';

String horaTratamiento(String hora) =>
    hora.length >= 5 ? hora.substring(0, 5) : hora;

String etiquetaEstadoAplicacion(String estado) => switch (estado) {
  'PENDIENTE' => 'Pendiente',
  'REALIZADA' => 'Realizada',
  'OMITIDA' => 'Omitida',
  'ANULADA' => 'Anulada',
  'FUTURA' => 'Futura',
  'VENCIDA_SIN_CONFIRMACION' => 'Vencida sin confirmación',
  _ => estado,
};

String etiquetaDiaSemana(int dia) => switch (dia) {
  1 => 'Lunes',
  2 => 'Martes',
  3 => 'Miércoles',
  4 => 'Jueves',
  5 => 'Viernes',
  6 => 'Sábado',
  7 => 'Domingo',
  _ => 'Día no disponible',
};
