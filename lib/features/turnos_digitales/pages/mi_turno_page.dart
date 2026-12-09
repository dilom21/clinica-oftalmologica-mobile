import 'dart:async';

import 'package:flutter/material.dart';

import '../../citas/models/cita_models.dart';
import '../../citas/widgets/citas_ui.dart';
import '../models/turno_digital.dart';
import '../services/turnos_digitales_service.dart';
import '../widgets/estado_turno_card.dart';

class MiTurnoPage extends StatefulWidget {
  const MiTurnoPage({
    super.key,
    required this.cita,
    required this.turnoInicial,
    required this.oftalmologoNombre,
    this.service,
    this.onSesionInvalida,
    this.intervaloSondeo = const Duration(seconds: 15),
  });

  final Cita cita;
  final TurnoPaciente turnoInicial;
  final String oftalmologoNombre;
  final TurnosDigitalesService? service;
  final Future<void> Function()? onSesionInvalida;
  final Duration intervaloSondeo;

  @override
  State<MiTurnoPage> createState() => _MiTurnoPageState();
}

class _MiTurnoPageState extends State<MiTurnoPage> with WidgetsBindingObserver {
  late final TurnosDigitalesService _service =
      widget.service ?? TurnosDigitalesService();
  late TurnoPaciente _turno = widget.turnoInicial;
  Timer? _sondeo;
  bool _solicitando = false;
  bool _enPrimerPlano = true;
  String? _error;
  DateTime? _ultimaActualizacion;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ultimaActualizacion = DateTime.now();
    _iniciarSondeo();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _enPrimerPlano = true;
      _iniciarSondeo();
      unawaited(_actualizar());
    } else {
      _enPrimerPlano = false;
      _sondeo?.cancel();
      _sondeo = null;
    }
  }

  void _iniciarSondeo() {
    if (!_enPrimerPlano || EstadoTurnoDigital.esTerminal(_turno.estado)) return;
    _sondeo ??= Timer.periodic(widget.intervaloSondeo, (_) {
      unawaited(_actualizar());
    });
  }

  Future<void> _actualizar() async {
    if (_solicitando ||
        !_enPrimerPlano ||
        EstadoTurnoDigital.esTerminal(_turno.estado)) {
      return;
    }
    _solicitando = true;
    final int revision = ++_revision;
    try {
      final List<TurnoPaciente> turnos = await _service.listarMios(
        widget.cita.fecha,
      );
      if (!mounted || revision != _revision) return;
      TurnoPaciente? actualizado;
      for (final TurnoPaciente item in turnos) {
        if (item.citaId == widget.cita.id) {
          actualizado = item;
          break;
        }
      }
      if (actualizado == null) {
        setState(() {
          _ultimaActualizacion = DateTime.now();
          _error = null;
        });
        return;
      }
      setState(() {
        _turno = actualizado!;
        _ultimaActualizacion = DateTime.now();
        _error = null;
      });
      if (EstadoTurnoDigital.esTerminal(_turno.estado)) {
        _sondeo?.cancel();
        _sondeo = null;
      }
    } on TurnosDigitalesException catch (error) {
      if (!mounted || revision != _revision) return;
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
        return;
      }
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() => _error = 'No se pudo actualizar el turno.');
    } finally {
      _solicitando = false;
    }
  }

  String _hora(DateTime? fecha) {
    if (fecha == null) return 'Aún no registrada';
    final DateTime local = fecha.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  String _actualizadoTexto() {
    final DateTime? fecha = _ultimaActualizacion;
    if (fecha == null) return 'Aún no actualizado';
    return 'Última actualización exitosa: ${_hora(fecha)}';
  }

  @override
  void dispose() {
    _revision++;
    _sondeo?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String medico = _turno.oftalmologoNombre.isNotEmpty
        ? _turno.oftalmologoNombre
        : widget.oftalmologoNombre;
    return Scaffold(
      backgroundColor: CitasColores.fondoSuave,
      appBar: AppBar(
        title: const Text('Mi turno'),
        backgroundColor: CitasColores.azulProfundo,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(child: FondoCitas()),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _actualizar,
              color: CitasColores.azulProfundo,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
                children: <Widget>[
                  TarjetaCitas(
                    child: Column(
                      children: <Widget>[
                        const Text(
                          'Número de turno',
                          style: TextStyle(
                            color: CitasColores.grisTexto,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _turno.numero?.toString() ?? '—',
                          style: const TextStyle(
                            color: CitasColores.azulProfundo,
                            fontSize: 64,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 18),
                        EstadoTurnoCard(estado: _turno.estado),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TarjetaCitas(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Detalles de atención',
                          style: TextStyle(
                            color: CitasColores.azulProfundo,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _dato(Icons.person_outline, 'Oftalmólogo', medico),
                        _dato(
                          Icons.event_outlined,
                          'Fecha',
                          fechaLargaEspanol(widget.cita.fecha),
                        ),
                        _dato(
                          Icons.schedule_outlined,
                          'Hora de llegada',
                          _hora(_turno.llegadaAt),
                        ),
                        if (_turno.numero != null)
                          _dato(
                            Icons.people_outline,
                            'Pacientes por delante',
                            '${_turno.pacientesDelante}',
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _actualizadoTexto(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CitasColores.grisTexto,
                      fontSize: 12,
                    ),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    _avisoError(_error!),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _solicitando ? null : _actualizar,
                      icon: _solicitando
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: const Text('Actualizar turno'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dato(IconData icono, String titulo, String valor) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icono, size: 19, color: CitasColores.azulPrincipal),
        const SizedBox(width: 10),
        SizedBox(
          width: 145,
          child: Text(
            titulo,
            style: const TextStyle(color: CitasColores.grisTexto, fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            valor,
            style: const TextStyle(
              color: CitasColores.azulProfundo,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _avisoError(String mensaje) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF4E5),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: <Widget>[
        const Icon(Icons.cloud_off_outlined, color: CitasColores.ambar),
        const SizedBox(width: 9),
        Expanded(child: Text(mensaje)),
      ],
    ),
  );
}
