import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../citas/models/agenda_models.dart';
import '../../citas/models/cita_models.dart';
import '../../citas/services/agenda_service.dart';
import '../models/lista_espera_models.dart';
import '../services/lista_espera_service.dart';

class ListaEsperaController extends ChangeNotifier {
  /// Solo invalida vistas existentes; no contiene citas, identidad ni tokens.
  static final ValueNotifier<int> revisionCitas = ValueNotifier(0);
  int? _citaNotificada;
  ListaEsperaController({
    ListaEsperaService? service,
    AgendaService? agenda,
    this.onSesionInvalida,
    this.onCitasCambiadas,
    String? sesionEsperada,
    RelojOferta? reloj,
  }) : api = service ?? ListaEsperaService(),
       _propio = service == null,
       agenda = agenda ?? AgendaService(),
       _huella = sesionEsperada,
       reloj = reloj ?? RelojOferta();
  final ListaEsperaService api;
  final AgendaService agenda;
  final bool _propio;
  final Future<void> Function()? onSesionInvalida;
  final VoidCallback? onCitasCambiadas;
  final RelojOferta reloj;
  PaginaEspera<SolicitudEspera>? solicitudes;
  PaginaEspera<OfertaEspera>? ofertas;
  OfertaEspera? oferta;
  Cita? cita;
  List<OftalmologoAgenda> medicos = [];
  String? estadoSolicitud = 'ACTIVA', estadoOferta, error, aviso;
  int paginaSolicitud = 1, paginaOferta = 1;
  bool cargandoSolicitudes = false,
      cargandoOfertas = false,
      cargandoDetalle = false,
      operando = false;
  bool sesionValida = true,
      visible = true,
      _desechado = false,
      _comprobando = false;
  int _generacion = 0, _versionSolicitudes = 0, _versionOfertas = 0;
  int _versionDetalle = 0;
  int? _idDetalle;
  String? _huella;
  Timer? _timer;
  int _usuarios = 0;
  int _ticks = 0;
  final Set<String> _vencimientos = {};
  void iniciar() {
    _usuarios++;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void detener() {
    if (_usuarios > 0) _usuarios--;
    if (_usuarios == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _notificar() {
    if (!_desechado) notifyListeners();
  }

  void _borrar() {
    _generacion++;
    solicitudes = null;
    ofertas = null;
    oferta = null;
    cita = null;
    medicos = [];
    aviso = null;
    cargandoSolicitudes = false;
    cargandoOfertas = false;
    cargandoDetalle = false;
    operando = false;
  }

  Future<bool> verificarSesion() async {
    if (_desechado || !sesionValida) return false;
    final actual = await api.huellaSesion();
    if (_desechado) return false;
    if (actual == null || (_huella != null && actual != _huella)) {
      sesionValida = false;
      _borrar();
      error = 'La sesión cambió o expiró. Vuelve a ingresar desde tu clínica.';
      _notificar();
      if (actual == null) await onSesionInvalida?.call();
      return false;
    }
    _huella = actual;
    return true;
  }

  Future<void> _fallo(ListaEsperaException e) async {
    if (_desechado) return;
    error = e.mensaje;
    if (e.sesionCambiada || e.status == 401 || e.status == 403) {
      sesionValida = false;
      _borrar();
      if (e.status == 401 && !e.sesionCambiada) await onSesionInvalida?.call();
    }
    _notificar();
  }

  Future<void> cargarMedicos() async {
    if (!await verificarSesion()) return;
    final generacion = _generacion;
    try {
      final rows = await agenda.listarOftalmologos();
      if (!await verificarSesion() || generacion != _generacion) return;
      medicos = rows;
      _notificar();
    } on AgendaException {
      /* Complementario: IDs reales si falla el catálogo. */
    }
  }

  String medico(int id) {
    for (final m in medicos) {
      if (m.id == id) return m.nombreCompleto;
    }
    return 'Oftalmólogo #$id';
  }

  OftalmologoAgenda? profesional(int id) {
    for (final m in medicos) {
      if (m.id == id) return m;
    }
    return null;
  }

  void _avisarCitas() {
    final id = oferta?.citaId;
    if (id == null ||
        id == _citaNotificada ||
        oferta?.estado != EstadoEspera.aceptada) {
      return;
    }
    _citaNotificada = id;
    final callback = onCitasCambiadas;
    if (callback != null) {
      callback();
    } else {
      revisionCitas.value++;
    }
  }

  Future<void> cargarSolicitudes({
    int? pagina,
    String? estado,
    bool cambiarFiltro = false,
  }) async {
    if (operando || !await verificarSesion()) return;
    if (cambiarFiltro) {
      estadoSolicitud = estado;
      paginaSolicitud = 1;
      solicitudes = null;
    }
    if (pagina != null) paginaSolicitud = pagina;
    if (cargandoSolicitudes && !cambiarFiltro && pagina == null) return;
    final version = ++_versionSolicitudes, generacion = _generacion;
    cargandoSolicitudes = true;
    error = null;
    _notificar();
    final t = Stopwatch()..start();
    try {
      final data = await api.solicitudes(
        estado: estadoSolicitud,
        page: paginaSolicitud,
      );
      if (!await verificarSesion() ||
          generacion != _generacion ||
          version != _versionSolicitudes) {
        return;
      }
      solicitudes = data;
      reloj.sincronizar(data.servidorAhora, t.elapsed);
      if (paginaSolicitud > data.totalPages && paginaSolicitud > 1) {
        cargandoSolicitudes = false;
        return await cargarSolicitudes(
          pagina: data.totalPages.clamp(1, paginaSolicitud),
        );
      }
    } on ListaEsperaException catch (e) {
      if (version == _versionSolicitudes && generacion == _generacion) {
        await _fallo(e);
      }
    } finally {
      if (!_desechado &&
          version == _versionSolicitudes &&
          generacion == _generacion) {
        cargandoSolicitudes = false;
        _notificar();
      }
    }
  }

  Future<void> cargarOfertas({
    int? pagina,
    String? estado,
    bool cambiarFiltro = false,
  }) async {
    if (operando || !await verificarSesion()) return;
    if (cambiarFiltro) {
      estadoOferta = estado;
      paginaOferta = 1;
      ofertas = null;
    }
    if (pagina != null) paginaOferta = pagina;
    if (cargandoOfertas && !cambiarFiltro && pagina == null) return;
    final version = ++_versionOfertas, generacion = _generacion;
    cargandoOfertas = true;
    error = null;
    _notificar();
    final t = Stopwatch()..start();
    try {
      final data = await api.ofertas(estado: estadoOferta, page: paginaOferta);
      if (!await verificarSesion() ||
          generacion != _generacion ||
          version != _versionOfertas) {
        return;
      }
      ofertas = data;
      reloj.sincronizar(data.servidorAhora, t.elapsed);
      if (paginaOferta > data.totalPages && paginaOferta > 1) {
        cargandoOfertas = false;
        return await cargarOfertas(
          pagina: data.totalPages.clamp(1, paginaOferta),
        );
      }
    } on ListaEsperaException catch (e) {
      if (version == _versionOfertas && generacion == _generacion) {
        await _fallo(e);
      }
    } finally {
      if (!_desechado &&
          version == _versionOfertas &&
          generacion == _generacion) {
        cargandoOfertas = false;
        _notificar();
      }
    }
  }

  Future<void> refrescar() async {
    await Future.wait([cargarSolicitudes(), cargarOfertas()]);
  }

  Future<void> cargarDetalle(int id) async {
    if ((cargandoDetalle && _idDetalle == id) ||
        operando ||
        !await verificarSesion()) {
      return;
    }
    _idDetalle = id;
    final version = ++_versionDetalle;
    cargandoDetalle = true;
    error = null;
    _notificar();
    final generacion = _generacion, t = Stopwatch()..start();
    try {
      final data = await api.detalle(id);
      if (!await verificarSesion() ||
          generacion != _generacion ||
          version != _versionDetalle) {
        return;
      }
      oferta = data.oferta;
      reloj.sincronizar(data.servidorAhora, t.elapsed);
    } on ListaEsperaException catch (e) {
      if (generacion == _generacion && version == _versionDetalle) {
        oferta = null;
        await _fallo(e);
      }
    } finally {
      if (!_desechado &&
          generacion == _generacion &&
          version == _versionDetalle) {
        cargandoDetalle = false;
        _notificar();
      }
    }
  }

  Future<SolicitudEspera?> registrar(PreferenciaEspera datos) async {
    if (operando) return null;
    operando = true;
    if (!await verificarSesion()) {
      operando = false;
      return null;
    }
    final fallo = datos.validar(ahora: reloj.ahora);
    if (fallo != null) {
      operando = false;
      error = fallo;
      _notificar();
      return null;
    }
    operando = true;
    error = null;
    aviso = null;
    _notificar();
    final generacion = _generacion;
    SolicitudEspera? creada;
    try {
      final data = await api.registrar(datos);
      if (!await verificarSesion() || generacion != _generacion) return null;
      creada = data.solicitud;
      reloj.sincronizar(data.servidorAhora);
      aviso = 'Tu solicitud fue registrada correctamente. Te notificaremos cuando se libere una cita compatible';
    } on ListaEsperaException catch (e) {
      if (generacion == _generacion) {
        await _fallo(e);
        if (e.incierto || e.status == 409) aviso = 'Comprueba Mis solicitudes y la disponibilidad antes de volver a registrar. Puede existir una solicitud activa o un horario convencional disponible.';
      }
    } finally {
      if (!_desechado && generacion == _generacion) {
        operando = false;
        _notificar();
      }
    }
    if (sesionValida) {
      final previo = error;
      await refrescar();
      if (sesionValida) {
        error = previo ?? error;
        _notificar();
      }
    }
    return creada;
  }

  Future<void> cancelar(SolicitudEspera row) => _operar(() async {
    await api.cancelar(row.id);
  }, 'Solicitud cancelada correctamente.');
  Future<void> responder(int id, {required bool aceptar}) async {
    if (aceptar &&
        oferta?.estado == EstadoEspera.pendiente &&
        reloj.segundos(oferta!.expira) == 0) {
      aviso = 'El plazo terminó. Estamos consultando el estado real.';
      await cargarDetalle(id);
      return;
    }
    await _operar(
      () async {
        final data = aceptar ? await api.aceptar(id) : await api.rechazar(id);
        oferta = data.oferta;
        cita = data.cita;
        reloj.sincronizar(data.servidorAhora);
      },
      aceptar
          ? '¡Cita asignada correctamente!'
          : 'Oferta rechazada. Consulta el estado de tu solicitud.',
      ofertaId: id,
    );
  }

  Future<void> _operar(
    Future<void> Function() accion,
    String exito, {
    int? ofertaId,
  }) async {
    if (operando) return;
    operando = true;
    if (!await verificarSesion()) {
      operando = false;
      return;
    }
    operando = true;
    error = null;
    aviso = null;
    _notificar();
    final generacion = _generacion;
    try {
      await accion();
      if (!await verificarSesion() || generacion != _generacion) return;
      aviso = exito;
      if (ofertaId != null) _avisarCitas();
    } on ListaEsperaException catch (e) {
      if (generacion == _generacion) {
        await _fallo(e);
        if (e.incierto) aviso = 'La respuesta se perdió. Consultaremos el resultado antes de que vuelvas a intentarlo.';
      }
    } finally {
      if (!_desechado && generacion == _generacion) {
        operando = false;
        _notificar();
      }
    }
    if (sesionValida && !_desechado) {
      final previo = error;
      await refrescar();
      if (ofertaId != null) {
        await cargarDetalle(ofertaId);
        if (oferta?.estado == EstadoEspera.aceptada) {
          aviso = '¡Cita asignada correctamente!';
          _avisarCitas();
          _notificar();
        }
      }
      if (sesionValida) {
        error = previo ?? error;
        _notificar();
      }
    }
  }

  void reanudar() {
    visible = true;
    _ticks = 0;
    refrescar();
    if (oferta != null) cargarDetalle(oferta!.id);
  }

  Future<void> _tick() async {
    if (_comprobando || _desechado) return;
    _comprobando = true;
    try {
      if (!await verificarSesion() || !visible) return;
      _ticks++;
      _notificar();
      final pendientes = [?oferta, ...?ofertas?.items];
      final vencida = pendientes.any((o) {
        final key = '${o.id}:${o.expira.toIso8601String()}';
        if (o.estado == EstadoEspera.pendiente &&
            reloj.segundos(o.expira) == 0 &&
            !_vencimientos.contains(key)) {
          _vencimientos.add(key);
          return true;
        }
        return false;
      });
      if ((_ticks >= 30 || vencida) && !operando) {
        _ticks = 0;
        await refrescar();
        if (oferta != null) await cargarDetalle(oferta!.id);
      }
    } on Exception {
      /* Un fallo del almacenamiento no publica datos de otra sesión. */
      sesionValida = false;
      _borrar();
      error = 'No se pudo verificar la sesión.';
      _notificar();
    } finally {
      _comprobando = false;
    }
  }

  @override
  void dispose() {
    if (_desechado) return;
    _desechado = true;
    _generacion++;
    _timer?.cancel();
    reloj.dispose();
    if (_propio) api.dispose();
    super.dispose();
  }
}
