/// Solo indicios de navegación. Ninguno concede autorización; el detalle se lee por API.
int? ofertaIdNavegable(Map<String, dynamic>? datos) {
  if (datos?['pantalla'] != 'oferta_cita' ||
      datos?['seccion'] != 'lista_espera' ||
      datos?['accion'] != 'ver') {
    return null;
  }
  final raw = datos?['oferta_id'];
  if (raw is int) return raw > 0 ? raw : null;
  if (raw is String && RegExp(r'^[1-9]\d*$').hasMatch(raw)) {
    return int.tryParse(raw);
  }
  return null;
}

class DestinoOferta {
  const DestinoOferta(this.id, this.huellaSesion);
  final int id;
  // Digest opaco, nunca el JWT ni información clínica.
  final String huellaSesion;
}
