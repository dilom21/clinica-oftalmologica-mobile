import 'package:flutter/material.dart';

import '../models/seguimiento_tratamiento_models.dart';
import '../services/seguimiento_tratamientos_service.dart';
import 'detalle_tratamiento_page.dart';

class MisTratamientosPage extends StatefulWidget {
  const MisTratamientosPage({
    super.key,
    this.service,
    this.onSesionInvalida,
    this.ahora,
  });

  final SeguimientoTratamientosService? service;
  final Future<void> Function()? onSesionInvalida;
  final DateTime Function()? ahora;

  @override
  State<MisTratamientosPage> createState() => _MisTratamientosPageState();
}

class _MisTratamientosPageState extends State<MisTratamientosPage> {
  late final SeguimientoTratamientosService _service =
      widget.service ?? SeguimientoTratamientosService();
  final List<SeguimientoTratamiento> _items = <SeguimientoTratamiento>[];
  bool _cargando = true;
  bool _cargandoMas = false;
  String? _error;
  int _pagina = 0;
  int _total = 0;
  String _filtro = 'TODOS';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar({bool mas = false}) async {
    if (_cargandoMas || (mas && _cargando)) return;
    if (!mas) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    } else {
      setState(() => _cargandoMas = true);
    }
    final paginaSolicitada = mas ? _pagina + 1 : 1;
    try {
      final respuesta = await _service.misTratamientos(
        pagina: paginaSolicitada,
        tamanoPagina: 20,
      );
      if (!mounted) return;
      setState(() {
        if (!mas) _items.clear();
        _items.addAll(respuesta.items);
        _pagina = respuesta.pagina;
        _total = respuesta.total;
        _cargando = false;
        _cargandoMas = false;
        _error = null;
      });
    } on SeguimientoTratamientosException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
      } else if (mounted) {
        setState(() {
          _error = error.message;
          _cargando = false;
          _cargandoMas = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo cargar la información de tus tratamientos.';
          _cargando = false;
          _cargandoMas = false;
        });
      }
    }
  }

  List<SeguimientoTratamiento> get _visibles => _items
      .where((item) {
        return switch (_filtro) {
          'ACTIVOS' => item.estado == 'ACTIVO',
          'ANTERIORES' => item.estado != 'ACTIVO',
          _ => true,
        };
      })
      .toList(growable: false);

  Future<void> _abrir(SeguimientoTratamiento tratamiento) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DetalleTratamientoPage(
          seguimiento: tratamiento,
          service: _service,
          onSesionInvalida: widget.onSesionInvalida,
          ahora: widget.ahora,
        ),
      ),
    );
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis tratamientos'),
      actions: [
        IconButton(
          tooltip: 'Actualizar tratamientos',
          onPressed: _cargando ? null : _cargar,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: _cargando && _items.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  'Aquí puedes consultar los medicamentos y horarios de seguimiento indicados para ti.',
                  style: TextStyle(fontSize: 15, height: 1.45),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _ErrorCard(message: _error!, onRetry: _cargar),
                ],
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'TODOS', label: Text('Todos')),
                    ButtonSegment(value: 'ACTIVOS', label: Text('Activos')),
                    ButtonSegment(
                      value: 'ANTERIORES',
                      label: Text('Anteriores'),
                    ),
                  ],
                  selected: {_filtro},
                  onSelectionChanged: (value) =>
                      setState(() => _filtro = value.first),
                ),
                const SizedBox(height: 12),
                if (_visibles.isEmpty)
                  _EmptyState(
                    cargando: _cargando,
                    hayRegistros: _items.isNotEmpty,
                  )
                else
                  for (final item in _visibles)
                    _TreatmentCard(
                      tratamiento: item,
                      onTap: () => _abrir(item),
                    ),
                if (_items.length < _total) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _cargandoMas ? null : () => _cargar(mas: true),
                    icon: _cargandoMas
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: Text(
                      _cargandoMas ? 'Cargando…' : 'Cargar más tratamientos',
                    ),
                  ),
                ],
              ],
            ),
          ),
  );
}

class _TreatmentCard extends StatelessWidget {
  const _TreatmentCard({required this.tratamiento, required this.onTap});
  final SeguimientoTratamiento tratamiento;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detalle = tratamiento.detalle;
    final color = switch (tratamiento.estado) {
      'ACTIVO' => const Color(0xFF16845B),
      'SUSPENDIDO' => const Color(0xFF9A6715),
      _ => const Color(0xFF64748B),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('tratamiento-${tratamiento.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFFEAF4FB),
                    child: Icon(
                      Icons.medication_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detalle.medicamento,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (detalle.presentacion?.isNotEmpty == true)
                          Text(
                            detalle.presentacion!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      _estadoTratamiento(tratamiento.estado),
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DatoTratamiento(
                icono: Icons.medical_information_outlined,
                texto: 'Dosis: ${detalle.dosis ?? 'No especificada'}',
              ),
              _DatoTratamiento(
                icono: Icons.repeat,
                texto: 'Frecuencia: ${detalle.frecuencia ?? 'No especificada'}',
              ),
              _DatoTratamiento(
                icono: Icons.date_range_outlined,
                texto: 'Duración: ${detalle.duracion ?? 'No especificada'}',
              ),
              const SizedBox(height: 10),
              Text(
                '${_fechaVisible(tratamiento.fechaInicio)} – ${_fechaVisible(tratamiento.fechaFin)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: const Color(0xFF5C7080)),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Ver detalle  ›',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DatoTratamiento extends StatelessWidget {
  const _DatoTratamiento({required this.icono, required this.texto});
  final IconData icono;
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      children: [
        Icon(icono, size: 16, color: const Color(0xFF6A8292)),
        const SizedBox(width: 7),
        Expanded(child: Text(texto, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.cargando, required this.hayRegistros});
  final bool cargando;
  final bool hayRegistros;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 54),
    child: Column(
      children: [
        Icon(
          hayRegistros
              ? Icons.filter_alt_off_outlined
              : Icons.medication_liquid_outlined,
          size: 42,
          color: const Color(0xFF7790A0),
        ),
        const SizedBox(height: 12),
        Text(
          hayRegistros
              ? 'No hay tratamientos en este filtro.'
              : 'No tienes tratamientos para mostrar.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (cargando)
          const Padding(
            padding: EdgeInsets.all(12),
            child: CircularProgressIndicator(),
          ),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFF3F1),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, color: Color(0xFF9D3E3B)),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
          IconButton(
            onPressed: onRetry,
            tooltip: 'Reintentar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    ),
  );
}

String _estadoTratamiento(String estado) => switch (estado) {
  'ACTIVO' => 'Activo',
  'SUSPENDIDO' => 'Suspendido',
  'FINALIZADO' => 'Finalizado',
  _ => estado,
};

String _fechaVisible(DateTime fecha) =>
    '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
