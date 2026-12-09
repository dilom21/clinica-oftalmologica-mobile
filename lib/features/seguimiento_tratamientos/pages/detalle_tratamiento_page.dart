import 'package:flutter/material.dart';

import '../models/seguimiento_tratamiento_models.dart';
import '../services/seguimiento_tratamientos_service.dart';

class DetalleTratamientoPage extends StatefulWidget {
  const DetalleTratamientoPage({
    super.key,
    required this.seguimiento,
    required this.service,
    this.onSesionInvalida,
    this.ahora,
  });

  final SeguimientoTratamiento seguimiento;
  final SeguimientoTratamientosService service;
  final Future<void> Function()? onSesionInvalida;
  final DateTime Function()? ahora;

  @override
  State<DetalleTratamientoPage> createState() => _DetalleTratamientoPageState();
}

class _DetalleTratamientoPageState extends State<DetalleTratamientoPage> {
  late DateTime _fecha = _soloFecha((widget.ahora ?? DateTime.now)());
  SeguimientoTratamiento? _tratamiento;
  PaginaAplicacionesTratamiento? _paginaAplicaciones;
  AdherenciaTratamiento? _adherencia;
  bool _semanal = false;
  int _seccion = 0;
  bool _cargando = true;
  int _generacionCarga = 0;
  String? _error;
  final Set<int> _operando = <int>{};

  SeguimientoTratamiento get _actual => _tratamiento ?? widget.seguimiento;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  static DateTime _soloFecha(DateTime valor) =>
      DateTime(valor.year, valor.month, valor.day);

  DateTime get _desde {
    if (!_semanal) return _fecha;
    return _fecha.subtract(Duration(days: _fecha.weekday - 1));
  }

  DateTime get _hasta =>
      _semanal ? _desde.add(const Duration(days: 6)) : _fecha;

  Future<void> _cargar({bool silencioso = false}) async {
    if (_cargando && silencioso) return;
    final generacion = ++_generacionCarga;
    if (mounted) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    try {
      final resultados = await Future.wait<Object>([
        widget.service.miTratamiento(widget.seguimiento.id),
        widget.service.aplicaciones(
          seguimientoId: widget.seguimiento.id,
          fechaDesde: _desde,
          fechaHasta: _hasta,
        ),
        widget.service.adherencia(
          seguimientoId: widget.seguimiento.id,
          fechaDesde: _desde,
          fechaHasta: _hasta,
          agrupacion: _semanal ? 'SEMANA' : 'DIA',
        ),
      ]);
      if (!mounted || generacion != _generacionCarga) return;
      setState(() {
        _tratamiento = resultados[0] as SeguimientoTratamiento;
        _paginaAplicaciones = resultados[1] as PaginaAplicacionesTratamiento;
        _adherencia = resultados[2] as AdherenciaTratamiento;
        _cargando = false;
        _error = null;
      });
    } on SeguimientoTratamientosException catch (error) {
      if (!mounted || generacion != _generacionCarga) return;
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
      } else if (mounted) {
        setState(() {
          _error = error.message;
          _cargando = false;
        });
      }
    } catch (_) {
      if (mounted && generacion == _generacionCarga) {
        setState(() {
          _error = 'No se pudo actualizar el seguimiento. Se conserva la última información cargada.';
          _cargando = false;
        });
      }
    }
  }

  Future<void> _elegirFecha() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Selecciona el período a consultar',
    );
    if (date == null || !mounted) return;
    setState(() => _fecha = _soloFecha(date));
    await _cargar();
  }

  void _desplazarPeriodo(int dias) {
    setState(
      () => _fecha = _fecha.add(Duration(days: _semanal ? dias * 7 : dias)),
    );
    _cargar();
  }

  bool _puedeRegistrar(AplicacionTratamiento item) {
    if (item.estado == 'ANULADA' || item.estado == 'FUTURA') return false;
    if (!{
      'PENDIENTE',
      'VENCIDA_SIN_CONFIRMACION',
      'REALIZADA',
      'OMITIDA',
    }.contains(item.estado)) {
      return false;
    }
    final ahora = (widget.ahora ?? DateTime.now)().toUtc();
    final instante = item.instanteProgramado.toUtc();
    final transcurrido = ahora.difference(instante);
    return !transcurrido.isNegative &&
        transcurrido <= const Duration(hours: 48);
  }

  Future<void> _registrar(AplicacionTratamiento item, String estado) async {
    if (_operando.contains(item.id) || !_puedeRegistrar(item)) return;
    final aceptado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          estado == 'REALIZADA'
              ? 'Registrar aplicación realizada'
              : 'Registrar aplicación omitida',
        ),
        content: Text(
          estado == 'REALIZADA'
              ? '¿Confirmas que registras esta aplicación como realizada? El cumplimiento corresponde a tu registro personal del tratamiento.'
              : '¿Confirmas que registras esta aplicación como omitida? El cumplimiento corresponde a tu registro personal del tratamiento.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (aceptado != true || !mounted) return;
    setState(() => _operando.add(item.id));
    try {
      final actualizado = await widget.service.actualizarAplicacion(
        aplicacionId: item.id,
        estado: estado,
        version: item.version,
      );
      if (!mounted) return;
      setState(() {
        final actual = _paginaAplicaciones;
        if (actual != null) {
          _paginaAplicaciones = PaginaAplicacionesTratamiento(
            items: [
              for (final existente in actual.items)
                if (existente.id == actualizado.id) actualizado else existente,
            ],
            fechaDesde: actual.fechaDesde,
            fechaHasta: actual.fechaHasta,
            total: actual.total,
            pagina: actual.pagina,
            tamanoPagina: actual.tamanoPagina,
          );
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tu registro fue guardado.')),
      );
      await _cargar();
    } on SeguimientoTratamientosException catch (error) {
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
        if (error.statusCode == 409) await _cargar(silencioso: true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo guardar el registro. Intenta nuevamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _operando.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del tratamiento'),
        actions: [
          IconButton(
            tooltip: 'Actualizar información',
            onPressed: _cargando ? null : _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _cargando && _tratamiento == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                children: [
                  if (_error != null)
                    _ErrorNotice(message: _error!, onRetry: _cargar),
                  _PrescriptionCard(tratamiento: _actual),
                  const SizedBox(height: 12),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Aplicaciones')),
                      ButtonSegment(value: 1, label: Text('Mi adherencia')),
                    ],
                    selected: {_seccion},
                    onSelectionChanged: (value) =>
                        setState(() => _seccion = value.first),
                  ),
                  const SizedBox(height: 10),
                  _PeriodSelector(
                    fecha: _fecha,
                    semanal: _semanal,
                    desde: _desde,
                    hasta: _hasta,
                    onElegir: _elegirFecha,
                    onAnterior: () => _desplazarPeriodo(-1),
                    onSiguiente: () => _desplazarPeriodo(1),
                    onSemanal: (value) {
                      setState(() => _semanal = value);
                      _cargar();
                    },
                  ),
                  if (_cargando && _tratamiento != null)
                    const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 8),
                  if (_seccion == 0)
                    _AplicacionesView(
                      aplicaciones: _paginaAplicaciones?.items ?? const [],
                      semanal: _semanal,
                      desde: _desde,
                      onRegistrar: _registrar,
                      puedeRegistrar: _puedeRegistrar,
                      operando: _operando,
                    )
                  else
                    _AdherenciaView(adherencia: _adherencia),
                  const SizedBox(height: 18),
                  const Text(
                    'El cumplimiento corresponde a tu registro personal del tratamiento.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF647A89),
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _PrescriptionCard extends StatelessWidget {
  const _PrescriptionCard({required this.tratamiento});
  final SeguimientoTratamiento tratamiento;
  @override
  Widget build(BuildContext context) {
    final item = tratamiento.detalle;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                  child: Text(
                    item.medicamento,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                _EstadoChip(estado: tratamiento.estado),
              ],
            ),
            if (item.presentacion?.isNotEmpty == true)
              _DatoReceta(etiqueta: 'Presentación', valor: item.presentacion!),
            _DatoReceta(
              etiqueta: 'Dosis prescrita',
              valor: item.dosis ?? 'No especificada',
            ),
            _DatoReceta(
              etiqueta: 'Frecuencia',
              valor: item.frecuencia ?? 'No especificada',
            ),
            _DatoReceta(
              etiqueta: 'Duración',
              valor: item.duracion ?? 'No especificada',
            ),
            if (item.indicaciones?.isNotEmpty == true)
              _DatoReceta(etiqueta: 'Indicaciones', valor: item.indicaciones!),
            _DatoReceta(
              etiqueta: 'Período',
              valor:
                  '${_fechaVisible(tratamiento.fechaInicio)} – ${_fechaVisible(tratamiento.fechaFin)}',
            ),
            const Divider(height: 22),
            Text(
              'Horarios indicados por tu oftalmólogo',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (tratamiento.horarios.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No hay horarios disponibles.'),
              )
            else
              for (final horario in tratamiento.horarios)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 18,
                        color: Color(0xFF167C91),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${etiquetaDiaSemana(horario.diaSemana)} · ${horaTratamiento(horario.horaLocal)}',
                        ),
                      ),
                      Text(
                        '${_fechaVisible(horario.vigenciaDesde)} – ${_fechaVisible(horario.vigenciaHasta)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 8),
            Text(
              'La prescripción es de solo lectura en esta pantalla.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: const Color(0xFF647A89)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DatoReceta extends StatelessWidget {
  const _DatoReceta({required this.etiqueta, required this.valor});
  final String etiqueta;
  final String valor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            etiqueta,
            style: const TextStyle(
              color: Color(0xFF667D8D),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(child: Text(valor, style: const TextStyle(fontSize: 13.5))),
      ],
    ),
  );
}

class _EstadoChip extends StatelessWidget {
  const _EstadoChip({required this.estado});
  final String estado;
  @override
  Widget build(BuildContext context) {
    final color = switch (estado) {
      'ACTIVO' => const Color(0xFF16845B),
      'SUSPENDIDO' => const Color(0xFF9A6715),
      _ => const Color(0xFF64748B),
    };
    return Chip(
      label: Text(
        estado == 'ACTIVO'
            ? 'Activo'
            : estado == 'SUSPENDIDO'
            ? 'Suspendido'
            : 'Finalizado',
      ),
      backgroundColor: color.withValues(alpha: .1),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.fecha,
    required this.semanal,
    required this.desde,
    required this.hasta,
    required this.onElegir,
    required this.onAnterior,
    required this.onSiguiente,
    required this.onSemanal,
  });
  final DateTime fecha;
  final bool semanal;
  final DateTime desde;
  final DateTime hasta;
  final VoidCallback onElegir;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;
  final ValueChanged<bool> onSemanal;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Período de consulta',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Día')),
                  ButtonSegment(value: true, label: Text('Semana')),
                ],
                selected: {semanal},
                onSelectionChanged: (value) => onSemanal(value.first),
                showSelectedIcon: false,
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: onAnterior,
                tooltip: 'Período anterior',
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  semanal
                      ? '${_fechaVisible(desde)} – ${_fechaVisible(hasta)}'
                      : _fechaVisible(fecha),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                onPressed: onSiguiente,
                tooltip: 'Período siguiente',
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                onPressed: onElegir,
                tooltip: 'Elegir fecha',
                icon: const Icon(Icons.calendar_today_outlined, size: 19),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _AplicacionesView extends StatelessWidget {
  const _AplicacionesView({
    required this.aplicaciones,
    required this.semanal,
    required this.desde,
    required this.onRegistrar,
    required this.puedeRegistrar,
    required this.operando,
  });
  final List<AplicacionTratamiento> aplicaciones;
  final bool semanal;
  final DateTime desde;
  final Future<void> Function(AplicacionTratamiento, String) onRegistrar;
  final bool Function(AplicacionTratamiento) puedeRegistrar;
  final Set<int> operando;

  @override
  Widget build(BuildContext context) {
    final ordenadas = [...aplicaciones]
      ..sort((a, b) => a.instanteProgramado.compareTo(b.instanteProgramado));
    if (ordenadas.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(
            child: Text('No hay aplicaciones programadas para este período.'),
          ),
        ),
      );
    }
    return Column(
      children: [
        for (var indice = 0; indice < ordenadas.length; indice++) ...[
          if (semanal &&
              (indice == 0 ||
                  ordenadas[indice - 1].fechaLocal !=
                      ordenadas[indice].fechaLocal))
            _DiaHeading(fecha: ordenadas[indice].fechaLocal),
          _AplicacionCard(
            item: ordenadas[indice],
            habilitada: puedeRegistrar(ordenadas[indice]),
            operando: operando.contains(ordenadas[indice].id),
            onRealizada: () => onRegistrar(ordenadas[indice], 'REALIZADA'),
            onOmitida: () => onRegistrar(ordenadas[indice], 'OMITIDA'),
          ),
        ],
      ],
    );
  }
}

class _DiaHeading extends StatelessWidget {
  const _DiaHeading({required this.fecha});
  final DateTime fecha;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 5),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        '${etiquetaDiaSemana(fecha.weekday)} · ${_fechaVisible(fecha)}',
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: Color(0xFF36556A),
        ),
      ),
    ),
  );
}

class _AplicacionCard extends StatelessWidget {
  const _AplicacionCard({
    required this.item,
    required this.habilitada,
    required this.operando,
    required this.onRealizada,
    required this.onOmitida,
  });
  final AplicacionTratamiento item;
  final bool habilitada;
  final bool operando;
  final VoidCallback onRealizada;
  final VoidCallback onOmitida;

  @override
  Widget build(BuildContext context) {
    final color = switch (item.estado) {
      'REALIZADA' => const Color(0xFF16845B),
      'OMITIDA' => const Color(0xFF9A6715),
      'ANULADA' => const Color(0xFF64748B),
      'VENCIDA_SIN_CONFIRMACION' => const Color(0xFFB13F43),
      'FUTURA' => const Color(0xFF6253A4),
      _ => const Color(0xFF246B8A),
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.schedule, size: 18, color: Color(0xFF657D8D)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    horaTratamiento(item.horaLocal),
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  child: Text(
                    etiquetaEstadoAplicacion(item.estado),
                    style: TextStyle(
                      color: color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (item.registradoEn != null)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  'Registrada ${_fechaHoraVisible(item.registradoEn!)}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: const Color(0xFF657D8D)),
                ),
              ),
            if (item.estado == 'VENCIDA_SIN_CONFIRMACION')
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Text(
                  'No se recibió confirmación para esta aplicación.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8E3639)),
                ),
              ),
            if (habilitada || operando) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    key: Key('registrar-realizada-${item.id}'),
                    onPressed: operando ? null : onRealizada,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(
                      item.estado == 'REALIZADA'
                          ? 'Mantener realizada'
                          : 'Realizada',
                    ),
                  ),
                  TextButton.icon(
                    key: Key('registrar-omitida-${item.id}'),
                    onPressed: operando ? null : onOmitida,
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    label: Text(
                      item.estado == 'OMITIDA' ? 'Mantener omitida' : 'Omitida',
                    ),
                  ),
                  if (operando)
                    const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const Text(
                'El registro puede corregirse dentro del plazo permitido por el sistema.',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF657D8D)),
              ),
            ] else if (item.estado == 'FUTURA')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Podrás registrar esta aplicación en su horario programado.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF657D8D)),
                ),
              )
            else if (item.estado == 'ANULADA')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Esta aplicación ya no está programada.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF657D8D)),
                ),
              )
            else if ({
              'PENDIENTE',
              'VENCIDA_SIN_CONFIRMACION',
              'REALIZADA',
              'OMITIDA',
            }.contains(item.estado))
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'El plazo de registro o corrección terminó.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF657D8D)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AdherenciaView extends StatelessWidget {
  const _AdherenciaView({required this.adherencia});
  final AdherenciaTratamiento? adherencia;
  @override
  Widget build(BuildContext context) {
    final datos = adherencia;
    if (datos == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text('Aún no hay resultados de adherencia para mostrar.'),
          ),
        ),
      );
    }
    final t = datos.totales;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: const Color(0xFFF1F9FB),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Adherencia del período',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF3F6175),
                  ),
                ),
                const SizedBox(height: 7),
                if (t.porcentaje == null)
                  const Text(
                    'Sin aplicaciones evaluables.',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF667D8D),
                    ),
                  )
                else ...[
                  Text(
                    '${t.porcentaje!.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF087A8E),
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (t.porcentaje!.clamp(0, 100)) / 100,
                    minHeight: 9,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
                const SizedBox(height: 9),
                Text(
                  '${t.totalEvaluable} aplicaciones evaluables · indicador informativo, no es una evaluación clínica.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF627B8D),
                  ),
                ),
              ],
            ),
          ),
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.8,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            _Metric(
              label: 'Realizadas',
              value: t.realizadas,
              color: const Color(0xFF16845B),
            ),
            _Metric(
              label: 'Omitidas declaradas',
              value: t.omitidas,
              color: const Color(0xFF9A6715),
            ),
            _Metric(
              label: 'Vencidas sin confirmación',
              value: t.vencidasSinConfirmacion,
              color: const Color(0xFFB13F43),
            ),
            _Metric(
              label: 'Pendientes',
              value: t.pendientes,
              color: const Color(0xFF246B8A),
            ),
            _Metric(
              label: 'Futuras',
              value: t.futuras,
              color: const Color(0xFF6253A4),
            ),
            _Metric(
              label: 'Anuladas',
              value: t.anuladas,
              color: const Color(0xFF64748B),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Evolución ${datos.agrupacion == 'DIA' ? 'diaria' : 'semanal'}',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (datos.serie.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No hay períodos disponibles.'),
                  )
                else
                  for (final punto in datos.serie)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  datos.agrupacion == 'DIA'
                                      ? _fechaVisible(punto.periodoDesde)
                                      : '${_fechaVisible(punto.periodoDesde)} – ${_fechaVisible(punto.periodoHasta)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                punto.totales.porcentaje == null
                                    ? '—'
                                    : '${punto.totales.porcentaje!.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (punto.totales.porcentaje != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: LinearProgressIndicator(
                                value:
                                    (punto.totales.porcentaje!.clamp(0, 100)) /
                                    100,
                                minHeight: 7,
                                borderRadius: BorderRadius.circular(7),
                              ),
                            ),
                          const SizedBox(height: 5),
                          Text(
                            'Realizadas ${punto.totales.realizadas} · Omitidas ${punto.totales.omitidas} · Sin confirmación ${punto.totales.vencidasSinConfirmacion}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: const Color(0xFF627B8D)),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Color(0xFF667D8D)),
          ),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFF3F1),
    child: ListTile(
      leading: const Icon(Icons.cloud_off_outlined, color: Color(0xFF9D3E3B)),
      title: Text(message),
      trailing: IconButton(
        onPressed: onRetry,
        tooltip: 'Reintentar',
        icon: const Icon(Icons.refresh),
      ),
    ),
  );
}

String _fechaVisible(DateTime fecha) =>
    '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';

String _fechaHoraVisible(DateTime fecha) {
  final local = fecha.toLocal();
  return '${_fechaVisible(local)} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
