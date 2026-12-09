import 'package:flutter/material.dart';

import '../../citas/models/cita_models.dart';
import '../../citas/pages/cita_detalle_page.dart';
import '../controllers/lista_espera_controller.dart';
import '../models/lista_espera_models.dart';
import '../widgets/espera_ui.dart';

class OfertaCitaDetallePage extends StatefulWidget {
  const OfertaCitaDetallePage({
    super.key,
    required this.ofertaId,
    this.controller,
  });
  final int ofertaId;
  final ListaEsperaController? controller;
  @override
  State<OfertaCitaDetallePage> createState() => _OfertaState();
}

class _OfertaState extends EstadoPaginaEspera<OfertaCitaDetallePage> {
  @override
  ListaEsperaController? get inyectado => widget.controller;
  @override
  void initState() {
    super.initState();
    controller.oferta = null;
    controller.cita = null;
    controller.aviso = null;
    controller.cargarDetalle(widget.ofertaId);
    controller.cargarMedicos();
  }

  Future<void> _responder(bool aceptar) async {
    final confirmado = await confirmarEspera(
      context,
      aceptar ? 'Aceptar cita' : 'Rechazar oferta',
      aceptar
          ? '¿Confirmas que deseas reservar esta cita? El servidor comprobará que la oferta sigue vigente.'
          : 'El horario dejará de estar reservado para ti. Tu solicitud podrá continuar activa según determine el servidor.',
    );
    if (confirmado && mounted) {
      await controller.responder(widget.ofertaId, aceptar: aceptar);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final row = controller.oferta;
      final pendiente = row?.estado == EstadoEspera.pendiente;
      return MarcoEspera(
        titulo: 'Oferta de cita',
        controller: controller,
        actualizar: () => controller.cargarDetalle(widget.ofertaId),
        child: RefreshIndicator(
          onRefresh: () => controller.cargarDetalle(widget.ofertaId),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              if (controller.cargandoDetalle) const LinearProgressIndicator(),
              if (row == null && !controller.cargandoDetalle)
                Center(
                  child: OutlinedButton(
                    onPressed: () => controller.cargarDetalle(widget.ofertaId),
                    child: const Text('Reintentar'),
                  ),
                ),
              if (row != null) ...[
                Icon(
                  pendiente ? Icons.event_available : Icons.event_note,
                  size: 64,
                  color: const Color(0xFF1976D2),
                ),
                const SizedBox(height: 16),
                Text(
                  pendiente
                      ? '¡Tenemos una cita para ti!'
                      : row.estado == EstadoEspera.aceptada
                      ? '¡Cita asignada correctamente!'
                      : 'Estado de tu oferta',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TarjetaEspera(
                  destacada: pendiente,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EstadoEsperaChip(estado: row.estado),
                      const SizedBox(height: 14),
                      Text(
                        controller.medico(row.oftalmologoId),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 21,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(fechaLargaEspanol(row.fecha)),
                      Text(
                        row.franja,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 21,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('Vence: ${mostrarInstante(row.expira)}'),
                      if (pendiente) ...[
                        const SizedBox(height: 10),
                        ContadorOferta(oferta: row, reloj: controller.reloj),
                      ],
                      const Divider(height: 30),
                      Text('Oferta #${row.id} · Solicitud #${row.solicitudId}'),
                      if (row.respuesta != null)
                        Text('Respuesta: ${mostrarInstante(row.respuesta!)}'),
                      if (controller.cita != null)
                        Text(
                          'Estado de la cita: ${etiquetaEstadoCita(controller.cita!.estado)}',
                        ),
                    ],
                  ),
                ),
                if (pendiente) ...[
                  FilledButton.icon(
                    onPressed:
                        controller.operando ||
                            controller.cargandoDetalle ||
                            controller.reloj.segundos(row.expira) == 0
                        ? null
                        : () => _responder(true),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Aceptar cita'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed:
                        controller.operando ||
                            controller.cargandoDetalle ||
                            controller.reloj.segundos(row.expira) == 0
                        ? null
                        : () => _responder(false),
                    child: const Text('Rechazar oferta'),
                  ),
                ],
                if (row.estado == EstadoEspera.aceptada && row.citaId != null)
                  FilledButton.icon(
                    icon: const Icon(Icons.calendar_month),
                    label: const Text('Consultar cita asignada'),
                    onPressed: controller.operando
                        ? null
                        : () async {
                            if (!await controller.verificarSesion() ||
                                !context.mounted) {
                              return;
                            }
                            await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => CitaDetallePage(
                                  citaId: row.citaId!,
                                  citaInicial: controller.cita,
                                  oftalmologo: controller.profesional(
                                    row.oftalmologoId,
                                  ),
                                  agendaService: controller.agenda,
                                  onSesionInvalida: controller.onSesionInvalida,
                                ),
                              ),
                            );
                            if (mounted) controller.onCitasCambiadas?.call();
                          },
                  ),
                const SizedBox(height: 16),
                const Text(
                  'El servidor confirma la disponibilidad y el estado final. No es necesario volver a agendar después de aceptar.',
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
