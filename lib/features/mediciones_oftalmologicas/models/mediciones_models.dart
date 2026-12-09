import 'dart:convert';

Map<String, dynamic> objeto(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Objeto clínico inválido');
  }
  return value;
}

String texto(Object? value) {
  if (value is! String) throw const FormatException('Texto clínico inválido');
  return value;
}

String? decimal(Object? value) {
  if (value == null) return null;
  final s = texto(value);
  if (!RegExp(r'^[+-]?\d+(?:\.\d+)?$').hasMatch(s)) {
    throw const FormatException('Decimal inválido');
  }
  return s;
}

int entero(Object? value) {
  if (value is! int) throw const FormatException('Identificador inválido');
  return value;
}

List<T> lista<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) throw const FormatException('Lista inválida');
  return value.map((e) => parse(objeto(e))).toList(growable: false);
}

class MedicionAutorizada {
  MedicionAutorizada.fromJson(Map<String, dynamic> j)
    : id = entero(j['id']),
      consultaId = entero(j['consulta_clinica_id']),
      tipo = texto(j['tipo_medicion']),
      ojo = texto(j['ojo']),
      fecha = DateTime.parse(texto(j['fecha_medicion'])),
      original = Map.unmodifiable(objeto(j['valor_original'])),
      unidad = texto(j['unidad']),
      metodo = texto(j['metodo']),
      condicion = texto(j['condicion_medicion']),
      formato = texto(j['formato']),
      valorNumerico = decimal(j['valor_numerico']),
      esfera = decimal(j['esfera']),
      cilindro = decimal(j['cilindro']),
      eje = j['eje'] == null ? null : entero(j['eje']),
      distancia = decimal(j['distancia_cm']),
      convencion = j['convencion_cilindro'] as String?,
      observaciones = j['observaciones_paciente'] as String?;
  final int id, consultaId;
  final String tipo, ojo, unidad, metodo, condicion, formato;
  final DateTime fecha;
  final Map<String, dynamic> original;
  final String? valorNumerico,
      esfera,
      cilindro,
      distancia,
      convencion,
      observaciones;
  final int? eje;
  String get valor {
    if (tipo == 'REFRACCION') {
      return 'Esfera ${esfera ?? '—'} D · Cilindro ${cilindro ?? '—'} D · Eje ${eje ?? '—'}°';
    }
    return original['snellen'] as String? ??
        original['valor'] as String? ??
        etiquetas[original['cualitativo']] ??
        original['cualitativo'] as String? ??
        '—';
  }
}

const etiquetas = {
  'AGUDEZA_VISUAL': 'Agudeza visual',
  'PRESION_INTRAOCULAR': 'Presión intraocular',
  'REFRACCION': 'Refracción',
  'ESFERA': 'Esfera',
  'CILINDRO': 'Cilindro',
  'EJE': 'Eje',
  'CONTAR_DEDOS': 'Contar dedos',
  'MOVIMIENTO_MANOS': 'Movimiento de manos',
  'PERCEPCION_LUMINOSA': 'Percepción luminosa',
  'SIN_PERCEPCION_LUMINOSA': 'Sin percepción luminosa',
  'SIN_CORRECCION': 'Sin corrección',
  'CON_CORRECCION': 'Con corrección',
  'NO_APLICA': 'No aplica',
};

class PaginaMediciones {
  PaginaMediciones.fromJson(Map<String, dynamic> j)
    : items = lista(j['items'], MedicionAutorizada.fromJson),
      total = entero(j['total']),
      pagina = entero(j['page']),
      tamano = entero(j['page_size']);
  final List<MedicionAutorizada> items;
  final int total, pagina, tamano;
}

class PuntoMedicion {
  PuntoMedicion.fromJson(Map<String, dynamic> j)
    : id = entero(j['medicion_id']),
      consultaId = entero(j['consulta_clinica_id']),
      fecha = DateTime.parse(texto(j['fecha'])),
      original = Map.unmodifiable(objeto(j['valor_original'])),
      valor =
          decimal(j['valor_grafica']) ??
          (throw const FormatException('Punto sin valor'));
  final int id, consultaId;
  final DateTime fecha;
  final Map<String, dynamic> original;
  final String valor;
  String get valorOriginal => original.values.whereType<String>().join(' · ');
}

class SerieVisual {
  SerieVisual.fromJson(Map<String, dynamic> j)
    : ojo = texto(j['ojo']),
      tipo = texto(j['tipo']),
      unidad = texto(j['unidad_grafica']),
      contexto = Map.unmodifiable(objeto(j['contexto'])),
      puntos = lista(j['puntos'], PuntoMedicion.fromJson),
      ultimo = PuntoMedicion.fromJson(objeto(j['ultimo'])),
      anterior = j['anterior'] == null
          ? null
          : PuntoMedicion.fromJson(objeto(j['anterior']));
  final String ojo, tipo, unidad;
  final Map<String, dynamic> contexto;
  final List<PuntoMedicion> puntos;
  final PuntoMedicion ultimo;
  final PuntoMedicion? anterior;
  String get descripcion => contexto.entries
      .where((e) => e.value != null)
      .map((e) => '${e.key}: ${e.value}')
      .join(' · ');
}

class NoGraficable {
  NoGraficable.fromJson(Map<String, dynamic> j)
    : medicion = MedicionAutorizada.fromJson(objeto(j['medicion'])),
      motivo = texto(j['motivo']);
  final MedicionAutorizada medicion;
  final String motivo;
}

class EvolucionVisual {
  EvolucionVisual.fromJson(Map<String, dynamic> j)
    : tipo = texto(j['tipo']),
      series = lista(j['series'], SerieVisual.fromJson),
      noGraficables = lista(
        j['registros_no_graficables'],
        NoGraficable.fromJson,
      ),
      truncado = j['truncado'] as bool,
      limite = entero(j['limite']);
  final String tipo;
  final List<SerieVisual> series;
  final List<NoGraficable> noGraficables;
  final bool truncado;
  final int limite;
}

class FiltrosMediciones {
  const FiltrosMediciones({
    this.tipo,
    this.ojo,
    this.desde,
    this.hasta,
    this.metodo,
    this.condicion,
    this.formato,
    this.distancia,
    this.convencion,
  });
  final String? tipo, ojo, metodo, condicion, formato, distancia, convencion;
  final DateTime? desde, hasta;
  Map<String, String> get parametros {
    final values = <String, String?>{
      'tipo': tipo,
      'ojo': ojo,
      'metodo': metodo,
      'condicion': condicion,
      'formato': formato,
      'distancia_cm': distancia,
      'convencion': convencion,
      'desde': desde?.toUtc().toIso8601String(),
      'hasta': hasta?.toUtc().toIso8601String(),
    };
    return {
      for (final e in values.entries)
        if (e.value case final String value) e.key: value,
    };
  }
}

Map<String, dynamic> decodificar(String body) => objeto(jsonDecode(body));
