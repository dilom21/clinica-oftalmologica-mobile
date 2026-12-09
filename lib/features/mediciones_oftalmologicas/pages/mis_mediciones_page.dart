import 'dart:async';

import 'package:flutter/material.dart';

import '../models/mediciones_models.dart';
import '../services/mediciones_service.dart';
import '../widgets/grafico_evolucion.dart';
import '../../informacion_clinica/services/informacion_clinica_service.dart';
import '../../informacion_clinica/pages/consulta_clinica_detalle_page.dart';

class MisMedicionesPage extends StatefulWidget {
  const MisMedicionesPage({
    super.key,
    this.consultaId,
    this.evolucion = false,
    this.servicio,
  });
  final int? consultaId;
  final bool evolucion;
  final MedicionesService? servicio;
  @override
  State<MisMedicionesPage> createState() => _MisMedicionesPageState();
}

class _MisMedicionesPageState extends State<MisMedicionesPage>
    with WidgetsBindingObserver {
  late final MedicionesService api = widget.servicio ?? MedicionesService();
  PaginaMediciones? pagina;
  EvolucionVisual? evolucion;
  String? error, tokenPropietario;
  bool cargando = false,
      verificando = false,
      sesionCambio = false,
      primerPlano = true;
  int generacion = 0, page = 1, ticks = 0;
  Timer? reloj;
  String? tipo, ojo, metodo, condicion;
  DateTime? desde, hasta;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tipo = widget.evolucion ? 'AGUDEZA_VISUAL' : null;
    _iniciar();
    reloj = Timer.periodic(const Duration(seconds: 2), (_) => _vigilar());
  }

  Future<void> _iniciar() async {
    tokenPropietario = await api.identidad();
    if (!mounted) return;
    await cargar();
  }

  void _limpiar() {
    pagina = null;
    evolucion = null;
  }

  Future<void> _vigilar() async {
    if (verificando || !mounted) return;
    verificando = true;
    try {
      final actual = await api.identidad();
      if (!mounted) return;
      if (actual != tokenPropietario) {
        generacion++;
        setState(() {
          _limpiar();
          tipo = null;
          ojo = null;
          metodo = null;
          condicion = null;
          desde = null;
          hasta = null;
          error = 'La sesión cambió. Vuelve a abrir tus mediciones.';
          sesionCambio = true;
          cargando = false;
        });
      }
      if (primerPlano &&
          !sesionCambio &&
          ModalRoute.of(context)?.isCurrent == true &&
          ++ticks >= 15) {
        ticks = 0;
        await cargar();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _limpiar();
          error = 'No se pudo verificar la sesión.';
        });
      }
    } finally {
      verificando = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    primerPlano = state == AppLifecycleState.resumed;
    if (primerPlano) {
      cargar();
    } else {
      generacion++;
      if (mounted) {
        setState(() {
          _limpiar();
          cargando = false;
        });
      }
    }
  }

  Future<void> cargar() async {
    if (cargando || sesionCambio) return;
    final gen = ++generacion;
    setState(() {
      _limpiar();
      cargando = true;
      error = null;
    });
    try {
      final actual = await api.identidad();
      if (actual != tokenPropietario) {
        throw const MedicionesException(
          'La sesión cambió. Abre de nuevo tus mediciones.',
          statusCode: 401,
        );
      }
      final filtros = FiltrosMediciones(
        tipo: tipo,
        ojo: ojo,
        metodo: metodo,
        condicion: condicion,
        desde: desde,
        hasta: hasta,
      );
      final Object dato = widget.evolucion
          ? await api.evolucion(filtros)
          : await api.consultar(
              consultaId: widget.consultaId,
              filtros: filtros,
              pagina: page,
            );
      if (!mounted || gen != generacion) return;
      if (await api.identidad() != tokenPropietario) {
        throw const MedicionesException('La sesión cambió.', statusCode: 401);
      }
      if (!mounted || gen != generacion) return;
      setState(() {
        if (dato is PaginaMediciones) {
          pagina = dato;
        } else {
          evolucion = dato as EvolucionVisual;
        }
        cargando = false;
      });
    } catch (e) {
      if (!mounted || gen != generacion) return;
      setState(() {
        _limpiar();
        cargando = false;
        error = e is MedicionesException
            ? e.message
            : 'No se pudo consultar la información autorizada.';
      });
    }
  }

  @override
  void dispose() {
    generacion++;
    reloj?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (widget.servicio == null) api.cerrar();
    super.dispose();
  }

  Future<void> origen(int id) async {
    setState(_limpiar);
    try {
      final data = await InformacionClinicaService().consultar();
      if (!mounted || await api.identidad() != tokenPropietario) return;
      final consulta = data.consultas.where((c) => c.id == id).firstOrNull;
      if (consulta == null) {
        if (mounted) {
          setState(() => error = 'Consulta de origen no disponible.');
        }
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ConsultaClinicaDetallePage(consulta: consulta),
        ),
      );
      if (mounted) await cargar();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudo revalidar la consulta de origen.');
      }
    }
  }

  Future<void> fecha(bool inicial) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );
    if (elegida == null || !mounted) return;
    setState(() {
      if (inicial) {
        desde = elegida;
      } else {
        hasta = DateTime(elegida.year, elegida.month, elegida.day, 23, 59, 59);
      }
      page = 1;
    });
    await cargar();
  }

  Widget selector(
    String titulo,
    String? value,
    List<String> opciones,
    void Function(String?) cambio, {
    bool todos = true,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: titulo),
      isExpanded: true,
      items: [
        if (todos) const DropdownMenuItem(value: '', child: Text('Todos')),
        for (final o in opciones)
          DropdownMenuItem(
            value: o,
            child: Text(etiquetas[o] ?? o, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: sesionCambio
          ? null
          : (v) {
              setState(() {
                cambio(v == '' ? null : v);
                page = 1;
              });
              cargar();
            },
    );
  }

  Widget tarjeta(MedicionAutorizada m) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${etiquetas[m.tipo] ?? m.tipo} · ${m.ojo}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${m.valor} ${m.unidad == 'SNELLEN' || m.unidad == 'CUALITATIVO' || m.tipo == 'REFRACCION' ? '' : m.unidad}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          Text('${m.fecha.toLocal()}'),
          Text('${m.metodo} · ${etiquetas[m.condicion] ?? m.condicion}'),
          if (m.convencion != null) Text('Convención ${m.convencion}'),
          if (m.observaciones != null) Text(m.observaciones!),
          TextButton(
            onPressed: () => origen(m.consultaId),
            child: Text('Consulta de origen #${m.consultaId}'),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final titulo = widget.evolucion
        ? 'Mi evolución visual'
        : widget.consultaId != null
        ? 'Mediciones oftalmológicas'
        : 'Mis mediciones';
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8FB),
      appBar: AppBar(
        title: Text(titulo),
        actions: [
          IconButton(
            onPressed: cargando ? null : cargar,
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: cargar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const Text('OD: ojo derecho · OI: ojo izquierdo · D: dioptrías'),
              if (widget.consultaId != null)
                Text('Consulta #${widget.consultaId}'),
              selector(
                'Tipo de medición',
                tipo,
                widget.evolucion
                    ? [
                        'AGUDEZA_VISUAL',
                        'PRESION_INTRAOCULAR',
                        'ESFERA',
                        'CILINDRO',
                        'EJE',
                      ]
                    : ['AGUDEZA_VISUAL', 'PRESION_INTRAOCULAR', 'REFRACCION'],
                (v) => tipo = v,
                todos: !widget.evolucion,
              ),
              selector('Ojo', ojo, ['OD', 'OI'], (v) => ojo = v),
              selector('Método', metodo, [
                'CARTILLA_SNELLEN',
                'CARTILLA_LOGMAR',
                'CUALITATIVO',
                'GOLDMANN',
                'AIRE',
                'REBOTE',
                'APLANACION_OTRA',
                'SUBJETIVA',
                'AUTOREFRACCION',
                'RETINOSCOPIA',
                'DESCONOCIDO',
              ], (v) => metodo = v),
              selector('Condición', condicion, [
                'SIN_CORRECCION',
                'CON_CORRECCION',
                'NO_APLICA',
              ], (v) => condicion = v),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () => fecha(true),
                    child: Text(
                      'Desde ${desde?.toLocal().toString().split(' ').first ?? 'cualquier fecha'}',
                    ),
                  ),
                  TextButton(
                    onPressed: () => fecha(false),
                    child: Text(
                      'Hasta ${hasta?.toLocal().toString().split(' ').first ?? 'hoy'}',
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        desde = hasta = null;
                        page = 1;
                      });
                      cargar();
                    },
                    child: const Text('Limpiar fechas'),
                  ),
                ],
              ),
              if (cargando) const Center(child: CircularProgressIndicator()),
              if (error != null)
                Column(
                  children: [
                    Text(error!, key: const Key('mediciones-error')),
                    TextButton(
                      onPressed: sesionCambio ? null : cargar,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              if (pagina case final p?) ...[
                if (p.items.isEmpty)
                  const Text(
                    'Sin resultados autorizados para estos filtros.',
                    key: Key('mediciones-vacias'),
                  ),
                if (p.items.isNotEmpty)
                  Text(
                    'Resultados disponibles · página ${p.pagina}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                for (final m in p.items) tarjeta(m),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: p.pagina > 1
                          ? () {
                              page--;
                              cargar();
                            }
                          : null,
                      child: const Text('Anterior'),
                    ),
                    Text('${p.total} registros'),
                    TextButton(
                      onPressed: p.pagina * p.tamano < p.total
                          ? () {
                              page++;
                              cargar();
                            }
                          : null,
                      child: const Text('Siguiente'),
                    ),
                  ],
                ),
              ],
              if (evolucion case final e?) ...[
                const Text(
                  'Gráficas informativas. Interprétalas junto con tu oftalmólogo.',
                ),
                if (e.truncado)
                  Text(
                    'Se muestran hasta ${e.limite} registros recientes. Selecciona un rango menor.',
                    key: const Key('evolucion-truncada'),
                  ),
                if (e.series.isEmpty && e.noGraficables.isEmpty)
                  const Text('Sin datos para el rango seleccionado.'),
                for (final s in e.series)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: GraficoEvolucion(serie: s),
                    ),
                  ),
                if (e.noGraficables.isNotEmpty)
                  const Text('Historial sin punto gráfico'),
                for (final n in e.noGraficables) ...[
                  tarjeta(n.medicion),
                  Text(n.motivo.replaceAll('_', ' ').toLowerCase()),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
