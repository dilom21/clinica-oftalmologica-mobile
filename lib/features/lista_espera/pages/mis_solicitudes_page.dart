import 'package:flutter/material.dart';

import '../../citas/models/cita_models.dart';
import '../controllers/lista_espera_controller.dart';
import '../models/lista_espera_models.dart';
import '../widgets/espera_ui.dart';
import 'oferta_cita_detalle_page.dart';
import 'registro_lista_espera_page.dart';

/// Solicitudes y ofertas propias; historial paginado sin filtros sobre una sola página.
class MisSolicitudesPage extends StatefulWidget {
  const MisSolicitudesPage({
    super.key,
    this.controller,
    this.mostrarOfertas = false,
  });
  final ListaEsperaController? controller;
  final bool mostrarOfertas;
  @override
  State<MisSolicitudesPage> createState() => _MisSolicitudesState();
}

class _MisSolicitudesState extends EstadoPaginaEspera<MisSolicitudesPage> {
  @override
  ListaEsperaController? get inyectado => widget.controller;
  late bool ofertas = widget.mostrarOfertas;
  @override
  void initState() {
    super.initState();
    controller.refrescar();
    controller.cargarMedicos();
  }

  Future<void> _detalle(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            OfertaCitaDetallePage(ofertaId: id, controller: controller),
      ),
    );
    if (mounted) {
      controller.oferta = null;
      controller.refrescar();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => MarcoEspera(
      titulo: 'Lista de espera',
      controller: controller,
      actualizar: controller.refrescar,
      child: RefreshIndicator(
        onRefresh: controller.refrescar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Tus oportunidades de atención',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Consulta tus preferencias y responde a las ofertas antes de su vencimiento.',
            ),
            const SizedBox(height: 18),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Solicitudes'),
                  icon: Icon(Icons.list_alt),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('Ofertas'),
                  icon: Icon(Icons.notifications_active_outlined),
                ),
              ],
              selected: {ofertas},
              onSelectionChanged: controller.operando
                  ? null
                  : (value) => setState(() => ofertas = value.single),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: ValueKey(ofertas),
              initialValue:
                  (ofertas
                      ? controller.estadoOferta
                      : controller.estadoSolicitud) ??
                  '',
              decoration: const InputDecoration(
                labelText: 'Estado',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Todos · historial completo'),
                ),
                for (final e
                    in ofertas
                        ? [
                            EstadoEspera.pendiente,
                            EstadoEspera.aceptada,
                            EstadoEspera.rechazada,
                            EstadoEspera.expirada,
                            EstadoEspera.cancelada,
                            EstadoEspera.invalidada,
                          ]
                        : [
                            EstadoEspera.activa,
                            EstadoEspera.cumplida,
                            EstadoEspera.cancelada,
                            EstadoEspera.expirada,
                          ])
                  DropdownMenuItem(value: e.valor, child: Text(e.etiqueta)),
              ],
              onChanged: controller.operando
                  ? null
                  : (value) {
                      final filtro = value == '' ? null : value;
                      if (ofertas) {
                        controller.cargarOfertas(
                          estado: filtro,
                          cambiarFiltro: true,
                        );
                      } else {
                        controller.cargarSolicitudes(
                          estado: filtro,
                          cambiarFiltro: true,
                        );
                      }
                    },
            ),
            const SizedBox(height: 16),
            if (ofertas) ..._ofertas() else ..._solicitudes(),
            if (controller.error != null)
              OutlinedButton.icon(
                onPressed: controller.refrescar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Nueva solicitud'),
              onPressed: controller.operando
                  ? null
                  : () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) =>
                              RegistroListaEsperaPage(controller: controller),
                        ),
                      );
                      if (mounted) controller.refrescar();
                    },
            ),
          ],
        ),
      ),
    ),
  );
  List<Widget> _solicitudes() => [
    if (controller.cargandoSolicitudes) const LinearProgressIndicator(),
    if (!controller.cargandoSolicitudes &&
        controller.solicitudes?.items.isEmpty == true)
      const Padding(
        padding: EdgeInsets.all(28),
        child: Text(
          'No tienes solicitudes para este filtro. Puedes consultar el historial completo.',
        ),
      ),
    for (final row in controller.solicitudes?.items ?? <SolicitudEspera>[])
      TarjetaEspera(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    controller.medico(row.oftalmologoId),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
                EstadoEsperaChip(estado: row.estado),
              ],
            ),
            Text(fechaLargaEspanol(row.fecha)),
            Text(
              row.franja,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text('Solicitud #${row.id} · ${mostrarInstante(row.registrada)}'),
            Text('Vigencia: ${mostrarInstante(row.expira)}'),
            if (row.motivo != null) Text(row.motivo!),
            if (row.estado == EstadoEspera.activa)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancelar solicitud'),
                  onPressed: controller.operando
                      ? null
                      : () async {
                          final confirmado = await confirmarEspera(
                            context,
                            'Cancelar solicitud #${row.id}',
                            'Si tienes una oferta pendiente asociada, también podrá cancelarse. Esta solicitud no podrá reactivarse.',
                          );
                          if (confirmado && mounted) {
                            await controller.cancelar(row);
                          }
                        },
                ),
              ),
          ],
        ),
      ),
    PaginadorEspera(
      page: controller.paginaSolicitud,
      total: controller.solicitudes?.totalPages ?? 1,
      cargando: controller.cargandoSolicitudes || controller.operando,
      cambiar: (p) => controller.cargarSolicitudes(pagina: p),
    ),
  ];
  List<Widget> _ofertas() => [
    const Text(
      'Mis ofertas de citas',
      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
    ),
    const SizedBox(height: 10),
    if (controller.cargandoOfertas) const LinearProgressIndicator(),
    if (!controller.cargandoOfertas &&
        controller.ofertas?.items.isEmpty == true)
      const Padding(
        padding: EdgeInsets.all(28),
        child: Text('Aún no tienes ofertas para este filtro.'),
      ),
    for (final row in controller.ofertas?.items ?? <OfertaEspera>[])
      TarjetaEspera(
        destacada: row.estado == EstadoEspera.pendiente,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    controller.medico(row.oftalmologoId),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                EstadoEsperaChip(estado: row.estado),
              ],
            ),
            Text(fechaLargaEspanol(row.fecha)),
            Text(row.franja),
            Text('Vence: ${mostrarInstante(row.expira)}'),
            if (row.estado == EstadoEspera.pendiente)
              ContadorOferta(oferta: row, reloj: controller.reloj),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: controller.operando ? null : () => _detalle(row.id),
                child: Text('Ver oferta #${row.id}'),
              ),
            ),
          ],
        ),
      ),
    PaginadorEspera(
      page: controller.paginaOferta,
      total: controller.ofertas?.totalPages ?? 1,
      cargando: controller.cargandoOfertas || controller.operando,
      cambiar: (p) => controller.cargarOfertas(pagina: p),
    ),
  ];
}
