/// Contrato de `POST /turnos/citas/{cita_id}/qr`.
/// El payload solo vive en memoria para representar el QR y nunca se persiste.
class CodigoQrTurno {
  const CodigoQrTurno({
    required this.citaId,
    required this.qrPayload,
    required this.expiraEn,
    required this.estado,
  });

  final int citaId;
  final String qrPayload;
  final DateTime expiraEn;
  final String estado;

  factory CodigoQrTurno.fromJson(Map<String, dynamic> json) {
    final Object? cita = json['cita_id'];
    final Object? payload = json['qr_payload'];
    final Object? expiracion = json['expira_en'];
    final Object? estado = json['estado'];
    if (cita is! int ||
        payload is! String ||
        payload.isEmpty ||
        expiracion is! String ||
        estado is! String) {
      throw const FormatException('Respuesta QR incompleta');
    }
    return CodigoQrTurno(
      citaId: cita,
      qrPayload: payload,
      expiraEn: DateTime.parse(expiracion),
      estado: estado,
    );
  }
}

/// Estados devueltos por FastAPI para el turno digital.
abstract final class EstadoTurnoDigital {
  static const pendienteCheckin = 'PENDIENTE_CHECKIN';
  static const enEspera = 'EN_ESPERA';
  static const llamado = 'LLAMADO';
  static const enAtencion = 'EN_ATENCION';
  static const atendido = 'ATENDIDO';
  static const cancelado = 'CANCELADO';

  static bool esTerminal(String estado) =>
      estado == atendido || estado == cancelado;

  static String etiqueta(String estado) {
    switch (estado) {
      case pendienteCheckin:
        return 'Pendiente de registro';
      case enEspera:
        return 'En espera';
      case llamado:
        return 'Es tu turno';
      case enAtencion:
        return 'En atención';
      case atendido:
        return 'Atendido';
      case cancelado:
        return 'Cancelado';
      default:
        return estado;
    }
  }

  static String mensaje(String estado) {
    switch (estado) {
      case pendienteCheckin:
        return 'Presenta tu código QR en recepción.';
      case enEspera:
        return 'Tu llegada fue registrada. Espera a que llamen tu turno.';
      case llamado:
        return 'Es tu turno. Acércate al área de atención.';
      case enAtencion:
        return 'Tu consulta está en curso.';
      case atendido:
        return 'Tu atención ha finalizado.';
      case cancelado:
        return 'Tu turno ha sido cancelado.';
      default:
        return 'Consulta el estado de tu turno en recepción.';
    }
  }
}

/// Contrato de `GET /turnos/mios?fecha=YYYY-MM-DD`.
class TurnoPaciente {
  const TurnoPaciente({
    required this.id,
    required this.citaId,
    required this.oftalmologoId,
    required this.oftalmologoNombre,
    required this.numero,
    required this.estado,
    required this.fecha,
    required this.llegadaAt,
    required this.pacientesDelante,
  });

  final int id;
  final int citaId;
  final int oftalmologoId;
  final String oftalmologoNombre;
  final int? numero;
  final String estado;
  final DateTime fecha;
  final DateTime? llegadaAt;
  final int pacientesDelante;

  factory TurnoPaciente.fromJson(Map<String, dynamic> json) {
    int enteroRequerido(String clave) {
      final Object? valor = json[clave];
      if (valor is int) return valor;
      if (valor is num) return valor.toInt();
      throw FormatException('Campo $clave inválido');
    }

    String textoRequerido(String clave) {
      final Object? valor = json[clave];
      if (valor is String) return valor;
      throw FormatException('Campo $clave inválido');
    }

    final Object? numero = json['numero'];
    final Object? llegada = json['llegada_at'];
    if (numero != null && numero is! int && numero is! num) {
      throw const FormatException('Campo numero inválido');
    }
    if (llegada != null && llegada is! String) {
      throw const FormatException('Campo llegada_at inválido');
    }

    return TurnoPaciente(
      id: enteroRequerido('id'),
      citaId: enteroRequerido('cita_id'),
      oftalmologoId: enteroRequerido('oftalmologo_id'),
      oftalmologoNombre: textoRequerido('oftalmologo_nombre'),
      numero: numero == null ? null : (numero as num).toInt(),
      estado: textoRequerido('estado'),
      fecha: DateTime.parse(textoRequerido('fecha')),
      llegadaAt: llegada == null ? null : DateTime.parse(llegada as String),
      pacientesDelante: enteroRequerido('pacientes_delante'),
    );
  }
}
