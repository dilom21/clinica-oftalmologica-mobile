import '../../citas/models/cita_models.dart';

enum EstadoEspera {
  activa('ACTIVA', 'Activa'),
  cumplida('CUMPLIDA', 'Cumplida'),
  cancelada('CANCELADA', 'Cancelada'),
  expirada('EXPIRADA', 'Expirada'),
  pendiente('PENDIENTE', 'Pendiente'),
  aceptada('ACEPTADA', 'Aceptada'),
  rechazada('RECHAZADA', 'Rechazada'),
  invalidada('INVALIDADA', 'Invalidada');

  const EstadoEspera(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;
  static EstadoEspera leer(Object? raw, {required bool oferta}) {
    final validos = oferta
        ? [pendiente, aceptada, rechazada, expirada, cancelada, invalidada]
        : [activa, cumplida, cancelada, expirada];
    return validos.firstWhere(
      (e) => e.valor == raw,
      orElse: () => throw const FormatException('Estado inesperado'),
    );
  }
}

Map<String, dynamic> objetoEspera(Object? raw) {
  if (raw is! Map<String, dynamic>) {
    throw const FormatException('Respuesta incompleta');
  }
  return raw;
}

int enteroEspera(Object? raw) {
  if (raw is! int || raw <= 0) {
    throw const FormatException('Identificador inválido');
  }
  return raw;
}

String textoEspera(Object? raw) {
  if (raw is! String || raw.isEmpty) {
    throw const FormatException('Dato requerido');
  }
  return raw;
}

DateTime instanteEspera(Object? raw) {
  final text = textoEspera(raw);
  if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(text)) {
    throw const FormatException('Instante sin zona');
  }
  return DateTime.parse(text).toUtc();
}

DateTime fechaEspera(Object? raw) {
  final text = textoEspera(raw);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
    throw const FormatException('Fecha inválida');
  }
  final date = DateTime.parse(text);
  if (fechaIso(date) != text) throw const FormatException('Fecha inválida');
  return date;
}

String horaEspera(Object? raw) {
  final text = textoEspera(raw);
  if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d:00$').hasMatch(text)) {
    throw const FormatException('Hora inválida');
  }
  return text;
}

// Bolivia: los instantes se presentan en UTC-4, sin depender de la zona del teléfono.
DateTime ahoraBolivia([DateTime? utc]) =>
    (utc ?? DateTime.now()).toUtc().subtract(const Duration(hours: 4));
String mostrarInstante(DateTime utc) {
  final local = ahoraBolivia(utc);
  return '${fechaCorta(local)} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

class PreferenciaEspera {
  const PreferenciaEspera({
    required this.oftalmologoId,
    required this.fecha,
    required this.inicio,
    required this.fin,
    this.motivo,
  });
  final int oftalmologoId;
  final DateTime fecha;
  final String inicio, fin;
  final String? motivo;
  // El horizonte es configurable en backend y no tiene endpoint de configuración.
  // El máximo absoluto del backend es 365; el servidor aplica su valor efectivo.
  String? validar({DateTime? ahora}) {
    final local = ahoraBolivia(ahora),
        dia = DateTime(fecha.year, fecha.month, fecha.day);
    final hoy = DateTime(local.year, local.month, local.day);
    if (oftalmologoId <= 0) return 'Selecciona un oftalmólogo.';
    if (dia.isBefore(hoy) || dia.difference(hoy).inDays > 365) {
      return 'Selecciona una fecha válida dentro del próximo año. El servidor comprobará el horizonte habilitado.';
    }
    try {
      horaEspera(inicio);
      horaEspera(fin);
    } on FormatException {
      return 'Selecciona ambas horas con precisión de minutos.';
    }
    if (minutosDe(fin) - minutosDe(inicio) < duracionCitaMinutos) {
      return 'La franja debe ser ordenada y durar al menos 30 minutos.';
    }
    final comienzo = DateTime.utc(
      fecha.year,
      fecha.month,
      fecha.day,
      minutosDe(inicio) ~/ 60 + 4,
      minutosDe(inicio) % 60,
    );
    if (!comienzo.isAfter((ahora ?? DateTime.now()).toUtc())) {
      return 'La franja debe comenzar en el futuro.';
    }
    if ((motivo?.runes.length ?? 0) > 255) {
      return 'El motivo admite hasta 255 caracteres.';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'oftalmologo_id': oftalmologoId,
    'fecha_preferida': fechaIso(fecha),
    'hora_inicio_preferida': inicio,
    'hora_fin_preferida': fin,
    if (motivo?.trim().isNotEmpty ?? false) 'motivo': motivo!.trim(),
  };
}

class SolicitudEspera {
  SolicitudEspera.fromJson(Map<String, dynamic> j)
    : id = enteroEspera(j['id']),
      oftalmologoId = enteroEspera(j['oftalmologo_id']),
      fecha = fechaEspera(j['fecha_preferida']),
      inicio = horaEspera(j['hora_inicio_preferida']),
      fin = horaEspera(j['hora_fin_preferida']),
      motivo = j['motivo'] as String?,
      registrada = instanteEspera(j['fecha_solicitud']),
      expira = instanteEspera(j['fecha_expiracion']),
      actualizada = instanteEspera(j['fecha_actualizacion']),
      estado = EstadoEspera.leer(j['estado'], oferta: false);
  final int id, oftalmologoId;
  final DateTime fecha, registrada, expira, actualizada;
  final String inicio, fin;
  final String? motivo;
  final EstadoEspera estado;
  String get franja => '${horaCorta(inicio)} – ${horaCorta(fin)}';
}

class OfertaEspera {
  OfertaEspera.fromJson(Map<String, dynamic> j)
    : id = enteroEspera(j['id']),
      solicitudId = enteroEspera(j['lista_espera_id']),
      oftalmologoId = enteroEspera(j['oftalmologo_id']),
      fecha = fechaEspera(j['fecha']),
      inicio = horaEspera(j['hora_inicio']),
      fin = horaEspera(j['hora_fin']),
      generada = instanteEspera(j['fecha_generacion']),
      expira = instanteEspera(j['fecha_expiracion']),
      respuesta = j['fecha_respuesta'] == null
          ? null
          : instanteEspera(j['fecha_respuesta']),
      cierre = j['fecha_cierre'] == null
          ? null
          : instanteEspera(j['fecha_cierre']),
      citaId = j['cita_generada_id'] == null
          ? null
          : enteroEspera(j['cita_generada_id']),
      estado = EstadoEspera.leer(j['estado'], oferta: true);
  final int id, solicitudId, oftalmologoId;
  final int? citaId;
  final DateTime fecha, generada, expira;
  final DateTime? respuesta, cierre;
  final String inicio, fin;
  final EstadoEspera estado;
  String get franja => '${horaCorta(inicio)} – ${horaCorta(fin)}';
}

class PaginaEspera<T> {
  PaginaEspera.fromJson(
    Map<String, dynamic> j,
    T Function(Map<String, dynamic>) parse,
  ) : items = List.unmodifiable(
        (j['items'] as List).map((v) => parse(objetoEspera(v))),
      ),
      total = j['total'] as int,
      page = enteroEspera(j['page']),
      pageSize = enteroEspera(j['page_size']),
      totalPages = j['total_pages'] as int,
      servidorAhora = instanteEspera(j['servidor_ahora']) {
    if (total < 0 || totalPages < 0 || pageSize > 100) {
      throw const FormatException('Paginación inválida');
    }
  }
  final List<T> items;
  final int total, page, pageSize, totalPages;
  final DateTime servidorAhora;
}

class SolicitudOperacion {
  SolicitudOperacion.fromJson(Map<String, dynamic> j)
    : solicitud = SolicitudEspera.fromJson(objetoEspera(j['solicitud'])),
      servidorAhora = instanteEspera(j['servidor_ahora']);
  final SolicitudEspera solicitud;
  final DateTime servidorAhora;
}

Cita? _citaGenerada(Object? raw) {
  if (raw == null) return null;
  final json = objetoEspera(raw);
  enteroEspera(json['id']);
  enteroEspera(json['paciente_id']);
  enteroEspera(json['oftalmologo_id']);
  fechaEspera(json['fecha']);
  horaEspera(json['hora_inicio']);
  horaEspera(json['hora_fin']);
  if (![
    'PROGRAMADA',
    'CONFIRMADA',
    'EN_ESPERA',
    'ATENDIDA',
    'CANCELADA',
    'NO_ASISTIO',
  ].contains(json['estado'])) {
    throw const FormatException('Estado de cita inválido');
  }
  return Cita.fromJson(json);
}

class OfertaOperacion {
  OfertaOperacion.fromJson(Map<String, dynamic> j)
    : oferta = OfertaEspera.fromJson(objetoEspera(j['oferta'])),
      servidorAhora = instanteEspera(j['servidor_ahora']),
      cita = _citaGenerada(j['cita']) {
    if (cita != null &&
        (cita!.id != oferta.citaId ||
            cita!.oftalmologoId != oferta.oftalmologoId ||
            fechaIso(cita!.fecha) != fechaIso(oferta.fecha) ||
            cita!.horaInicio != oferta.inicio ||
            cita!.horaFin != oferta.fin)) {
      throw const FormatException('Cita inconsistente');
    }
  }
  final OfertaEspera oferta;
  final DateTime servidorAhora;
  final Cita? cita;
}

/// Ancla del servidor + Stopwatch monotónico, nunca reloj civil del dispositivo.
class RelojOferta {
  RelojOferta({this._transcurrido});
  final Duration Function()? _transcurrido;
  final Stopwatch _reloj = Stopwatch();
  DateTime? _base;
  void sincronizar(DateTime servidor, [Duration latencia = Duration.zero]) {
    final media = latencia.inMilliseconds ~/ 2;
    _base = servidor.toUtc().add(Duration(milliseconds: media.clamp(0, 5000)));
    _reloj
      ..reset()
      ..start();
  }

  DateTime? get ahora => _base?.add(_transcurrido?.call() ?? _reloj.elapsed);
  int segundos(DateTime expira) {
    final base = ahora;
    if (base == null) return 0;
    final ms = expira.difference(base).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  void dispose() => _reloj.stop();
}
