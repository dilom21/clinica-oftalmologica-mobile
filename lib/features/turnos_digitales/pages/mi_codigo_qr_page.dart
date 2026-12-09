import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../citas/models/cita_models.dart';
import '../../citas/widgets/citas_ui.dart';
import '../../../core/session/sesion_clinica.dart';
import '../models/turno_digital.dart';
import '../services/turnos_digitales_service.dart';
import '../widgets/estado_turno_card.dart';
import 'mi_turno_page.dart';

class MiCodigoQrPage extends StatefulWidget {
  const MiCodigoQrPage({
    super.key,
    required this.cita,
    required this.oftalmologoNombre,
    required this.codigoInicial,
    this.clinica,
    this.service,
    this.onSesionInvalida,
    this.intervaloSondeo = const Duration(seconds: 15),
  });

  final Cita cita;
  final String oftalmologoNombre;
  final CodigoQrTurno codigoInicial;
  final ClinicaSesion? clinica;
  final TurnosDigitalesService? service;
  final Future<void> Function()? onSesionInvalida;
  final Duration intervaloSondeo;

  @override
  State<MiCodigoQrPage> createState() => _MiCodigoQrPageState();
}

class _MiCodigoQrPageState extends State<MiCodigoQrPage>
    with WidgetsBindingObserver {
  late final TurnosDigitalesService _service =
      widget.service ?? TurnosDigitalesService();
  CodigoQrTurno? _codigo;
  Timer? _reloj;
  Timer? _sondeo;
  Timer? _limpiezaPortapapeles;
  Duration _restante = Duration.zero;
  bool _renovando = false;
  bool _consultando = false;
  bool _enPrimerPlano = true;
  bool _abriendoTurno = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _aplicarCodigo(widget.codigoInicial);
    _iniciarTemporizadores();
    unawaited(_consultarTurno());
  }

  void _aplicarCodigo(CodigoQrTurno codigo) {
    _codigo = codigo;
    _actualizarContador();
  }

  void _iniciarTemporizadores() {
    if (!_enPrimerPlano) return;
    _reloj ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_actualizarContador);
    });
    _sondeo ??= Timer.periodic(widget.intervaloSondeo, (_) {
      unawaited(_consultarTurno());
    });
  }

  void _actualizarContador() {
    final CodigoQrTurno? codigo = _codigo;
    if (codigo == null) {
      _restante = Duration.zero;
      return;
    }
    final Duration restante = codigo.expiraEn.difference(DateTime.now());
    if (restante <= Duration.zero) {
      _codigo = null;
      _restante = Duration.zero;
    } else {
      _restante = restante;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _enPrimerPlano = true;
      _iniciarTemporizadores();
      if (mounted) setState(_actualizarContador);
      unawaited(_consultarTurno());
    } else {
      _enPrimerPlano = false;
      _reloj?.cancel();
      _reloj = null;
      _sondeo?.cancel();
      _sondeo = null;
    }
  }

  Future<void> _consultarTurno() async {
    if (_consultando || !_enPrimerPlano || _abriendoTurno) return;
    _consultando = true;
    try {
      final List<TurnoPaciente> turnos = await _service.listarMios(
        widget.cita.fecha,
      );
      if (!mounted) return;
      TurnoPaciente? encontrado;
      for (final TurnoPaciente turno in turnos) {
        if (turno.citaId == widget.cita.id) {
          encontrado = turno;
          break;
        }
      }
      if (encontrado == null) {
        setState(() => _error = null);
        return;
      }
      if (encontrado.numero != null ||
          encontrado.estado != EstadoTurnoDigital.pendienteCheckin) {
        await _abrirSeguimiento(encontrado);
        return;
      }
      setState(() => _error = null);
    } on TurnosDigitalesException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
        return;
      }
      setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo actualizar el turno.');
    } finally {
      _consultando = false;
    }
  }

  Future<void> _abrirSeguimiento(TurnoPaciente turno) async {
    if (_abriendoTurno || !mounted) return;
    _abriendoTurno = true;
    _sondeo?.cancel();
    _sondeo = null;
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => MiTurnoPage(
          cita: widget.cita,
          turnoInicial: turno,
          oftalmologoNombre: widget.oftalmologoNombre,
          service: _service,
          onSesionInvalida: widget.onSesionInvalida,
          intervaloSondeo: widget.intervaloSondeo,
        ),
      ),
    );
  }

  Future<void> _renovar() async {
    if (_renovando || !mounted) return;
    setState(() {
      _renovando = true;
      _error = null;
    });
    try {
      final CodigoQrTurno codigo = await _service.generarQr(widget.cita.id);
      if (!mounted) return;
      if (codigo.citaId != widget.cita.id ||
          codigo.estado != EstadoTurnoDigital.pendienteCheckin) {
        setState(() {
          _codigo = null;
          _error = 'La cita ya no admite un código QR de check-in.';
        });
        await _consultarTurno();
        return;
      }
      setState(() => _aplicarCodigo(codigo));
      await _consultarTurno();
    } on TurnosDigitalesException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401) {
        await widget.onSesionInvalida?.call();
        return;
      }
      setState(() => _error = error.message);
      if (error.statusCode == 404 ||
          error.statusCode == 409 ||
          error.statusCode == 410) {
        await _consultarTurno();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo renovar el código QR.');
      }
    } finally {
      _renovando = false;
      if (mounted) setState(() {});
    }
  }

  String _cuentaRegresiva() {
    final int segundos = _restante.inSeconds;
    final String minutos = (segundos ~/ 60).toString().padLeft(2, '0');
    final String resto = (segundos % 60).toString().padLeft(2, '0');
    return '$minutos:$resto';
  }

  String _horaCita() {
    final List<String> partes = widget.cita.horaInicio.split(':');
    if (partes.length < 2) return widget.cita.horaInicio;
    return '${partes[0].padLeft(2, '0')}:${partes[1].padLeft(2, '0')}';
  }

  Future<void> _mostrarPayloadManual(CodigoQrTurno codigo) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Ingreso manual en recepción'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Este código es temporal y solo debe usarse para registrar tu '
              'llegada. No lo compartas.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              codigo.qrPayload,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: codigo.qrPayload));
              _limpiezaPortapapeles?.cancel();
              _limpiezaPortapapeles = Timer(const Duration(seconds: 30), () {
                unawaited(_limpiarPortapapelesSiCoincide(codigo.qrPayload));
              });
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Código copiado temporalmente.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copiar por 30 segundos'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _limpiarPortapapelesSiCoincide(String payload) async {
    try {
      final ClipboardData? actual = await Clipboard.getData('text/plain');
      if (actual?.text == payload) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {
      // La pantalla nunca depende del permiso de lectura del portapapeles.
    }
  }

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

  @override
  void dispose() {
    _reloj?.cancel();
    _sondeo?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final CodigoQrTurno? codigo = _codigo;
    return Scaffold(
      backgroundColor: CitasColores.fondoSuave,
      appBar: AppBar(
        title: const Text('Mi código QR'),
        backgroundColor: CitasColores.azulProfundo,
        foregroundColor: Colors.white,
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(child: FondoCitas()),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _consultarTurno,
              color: CitasColores.azulProfundo,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: <Widget>[
                  TarjetaCitas(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.clinica?.etiqueta ?? 'Tu cita',
                          style: const TextStyle(
                            color: CitasColores.azulProfundo,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _dato(
                          Icons.event_outlined,
                          'Fecha',
                          fechaLargaEspanol(widget.cita.fecha),
                        ),
                        _dato(Icons.schedule_outlined, 'Hora', _horaCita()),
                        _dato(
                          Icons.person_outline,
                          'Oftalmólogo',
                          widget.oftalmologoNombre,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TarjetaCitas(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                    child: Column(
                      children: <Widget>[
                        if (codigo != null) ...<Widget>[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: CitasColores.borde),
                            ),
                            child: QrImageView(
                              key: const Key('turno-qr'),
                              data: codigo.qrPayload,
                              version: QrVersions.auto,
                              size: 240,
                              padding: const EdgeInsets.all(10),
                              backgroundColor: Colors.white,
                              errorCorrectionLevel: QrErrorCorrectLevel.M,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Válido por ${_cuentaRegresiva()}',
                            style: const TextStyle(
                              color: CitasColores.azulProfundo,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Presenta este código en recepción para registrar '
                            'tu llegada.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: CitasColores.grisTexto,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const EstadoTurnoCard(
                            estado: EstadoTurnoDigital.pendienteCheckin,
                          ),
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () => _mostrarPayloadManual(codigo),
                            icon: const Icon(Icons.keyboard_alt_outlined),
                            label: const Text('Ingreso manual controlado'),
                          ),
                        ] else ...<Widget>[
                          const Icon(
                            Icons.timer_off_outlined,
                            color: CitasColores.ambar,
                            size: 42,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'El código QR expiró',
                            style: TextStyle(
                              color: CitasColores.azulProfundo,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Solicita otro código si la cita sigue dentro de '
                            'la ventana de check-in.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: CitasColores.grisTexto),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    _avisoError(_error!),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _renovando ? null : _renovar,
                      icon: _renovando
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(
                        codigo == null
                            ? 'Renovar código QR'
                            : 'Solicitar nuevo QR',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: CitasColores.azulProfundo,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _consultando ? 'Actualizando estado de llegada…' : 'El estado se actualiza automáticamente cada 15 segundos.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CitasColores.grisTexto,
                      fontSize: 11.5,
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

  Widget _dato(IconData icono, String etiqueta, String valor) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      children: <Widget>[
        Icon(icono, color: CitasColores.azulPrincipal, size: 18),
        const SizedBox(width: 9),
        SizedBox(
          width: 80,
          child: Text(
            etiqueta,
            style: const TextStyle(
              color: CitasColores.grisTexto,
              fontSize: 12.5,
            ),
          ),
        ),
        Expanded(
          child: Text(
            valor,
            style: const TextStyle(
              color: CitasColores.azulProfundo,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
