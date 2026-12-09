import 'package:flutter/material.dart';

import '../models/turno_digital.dart';
import '../../citas/widgets/citas_ui.dart';

Color colorEstadoTurno(String estado) {
  switch (estado) {
    case EstadoTurnoDigital.llamado:
      return CitasColores.rojo;
    case EstadoTurnoDigital.enAtencion:
      return CitasColores.azulPrincipal;
    case EstadoTurnoDigital.enEspera:
      return CitasColores.ambar;
    case EstadoTurnoDigital.atendido:
      return CitasColores.verde;
    case EstadoTurnoDigital.cancelado:
      return CitasColores.grisTexto;
    default:
      return CitasColores.azulProfundo;
  }
}

class EstadoTurnoCard extends StatelessWidget {
  const EstadoTurnoCard({super.key, required this.estado});

  final String estado;

  @override
  Widget build(BuildContext context) {
    final Color color = colorEstadoTurno(estado);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.38)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            estado == EstadoTurnoDigital.llamado
                ? Icons.notifications_active_outlined
                : Icons.info_outline,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  EstadoTurnoDigital.etiqueta(estado),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  EstadoTurnoDigital.mensaje(estado),
                  style: const TextStyle(
                    color: CitasColores.azulProfundo,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
