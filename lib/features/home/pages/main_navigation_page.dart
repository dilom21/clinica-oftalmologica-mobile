import 'package:flutter/material.dart';

import '../../../core/session/sesion_clinica.dart';
import '../../../core/storage/token_storage.dart';
import 'inicio_page.dart';
import '../../catalogo/pages/catalogo_page.dart';
import '../../chatbot/controllers/chatbot_controller.dart';
import '../../chatbot/pages/chatbot_page.dart';
import '../../authentication_security/pages/login/login_page.dart';
import '../../citas/pages/citas_page.dart';
import '../../informacion_clinica/pages/informacion_clinica_page.dart';
import '../../pagos/pages/pagos_page.dart';
import '../../pagos/services/pagos_service.dart';
import '../../pagos/services/stripe_payment_service.dart';
import '../../perfil_paciente/pages/perfil_page.dart';
import '../../notificaciones/pages/notificaciones_page.dart';
import '../../notificaciones/services/push_runtime.dart';
import '../../lista_espera/controllers/lista_espera_controller.dart';

/// Contenedor principal del área autenticada (pacientes).
///
/// Responsabilidades:
/// - mantener UNA sola NavigationBar inferior (Material 3)
/// - manejar el índice seleccionado
/// - alternar entre Inicio, Citas, Pagos y Perfil sin recrear las páginas
///   (IndexedStack conserva su estado y evita peticiones innecesarias).
/// - pedir a la pestaña Pagos que actualice sus datos al volver a mostrarse:
///   un pago registrado en recepción debe verse sin reiniciar la app.
/// - exponer la clínica de la sesión ([SesionClinica]) a Inicio y Perfil, para
///   que la identidad mostrada sea la de la clínica autenticada y no una fija.
class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({
    super.key,
    this.pagosService,
    this.stripeService,
    this.sesionClinica,
  });

  /// Servicio de pagos; inyectable en pruebas.
  final PagosService? pagosService;

  /// Servicio de Stripe; inyectable en pruebas.
  final StripePaymentService? stripeService;

  /// Clínica de la sesión activa; inyectable en pruebas.
  ///
  /// Si no se provee, la página crea una y la carga desde el almacenamiento
  /// seguro, donde el login guardó el código y el nombre reales de la clínica.
  final SesionClinica? sesionClinica;

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;

  /// Permite pedir a Inicio que refresque su próxima cita al volver a su
  /// pestaña o cuando una cita cambia.
  final GlobalKey<InicioPageState> _inicioKey = GlobalKey<InicioPageState>();

  /// Permite pedir a Citas que refresque la vista visible y abrir directamente
  /// el agendamiento o el listado desde Inicio.
  final GlobalKey<CitasPageState> _citasKey = GlobalKey<CitasPageState>();

  /// Permite pedir a Pagos que refresque sus datos al volver a su pestaña.
  ///
  /// `IndexedStack` conserva el estado de cada pestaña y no vuelve a ejecutar
  /// `initState`, por eso el refresco se pide explícitamente desde aquí.
  final GlobalKey<PagosPageState> _pagosKey = GlobalKey<PagosPageState>();
  final GlobalKey<NotificacionesPageState> _notificacionesKey =
      GlobalKey<NotificacionesPageState>();

  /// Clínica de la sesión activa (solo lectura para la interfaz).
  late final SesionClinica _sesionClinica =
      widget.sesionClinica ?? SesionClinica();

  /// Única conversación temporal del área autenticada (texto y voz).
  ///
  /// Vive únicamente en memoria y se invalida al cerrar sesión o ante un JWT
  /// rechazado. No se persiste en disco.
  late final ChatbotController _chatbot = ChatbotController(
    alSesionInvalida: _sesionInvalida,
  );

  @override
  void initState() {
    super.initState();
    // La sesión se lee UNA vez, fuera de `build()`, y solo si aún no se cargó.
    if (!_sesionClinica.cargada) {
      _sesionClinica.cargar();
    }
    // Al volver del segundo plano se refresca la pestaña visible: una cita o un
    // pago registrados en recepción deben verse sin reiniciar la app.
    WidgetsBinding.instance.addObserver(this);
    ListaEsperaController.revisionCitas.addListener(_cambioListaEspera);
    PushRuntime.coordinator.activateAuthenticatedPatient();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ListaEsperaController.revisionCitas.removeListener(_cambioListaEspera);
    _chatbot.dispose();
    if (widget.sesionClinica == null) {
      _sesionClinica.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _alMostrarPestana(_selectedIndex);
  }

  /// Cambia de pestaña y pide a la nueva pestaña que refresque sus datos.
  void _seleccionar(int index) {
    if (index == _selectedIndex) return;

    setState(() {
      _selectedIndex = index;
    });

    _alMostrarPestana(index);
  }

  /// Refresco silencioso de la pestaña que se está mostrando.
  void _alMostrarPestana(int index) {
    if (index == 0) {
      _inicioKey.currentState?.alMostrarPestana();
      return;
    }
    if (index == 1) {
      _citasKey.currentState?.alMostrarPestana();
      return;
    }
    if (index == 2) {
      // Solo lectura (consultas/historial): nunca crea una intención de pago.
      _pagosKey.currentState?.alMostrarPestana();
      return;
    }
    if (index == 3) {
      _notificacionesKey.currentState?.refrescar();
    }
  }

  /// Lleva al paciente a Citas, en la vista que pidió desde Inicio.
  void _abrirCitas({required bool agendar}) {
    if (_selectedIndex != 1) {
      setState(() {
        _selectedIndex = 1;
      });
    }

    final CitasPageState? citas = _citasKey.currentState;
    if (agendar) {
      citas?.abrirAgendarCita();
      return;
    }
    citas?.abrirMisCitas();
  }

  /// Abre la información clínica de la clínica autenticada.
  void _abrirInformacionClinica() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InformacionClinicaPage(alCerrarSesion: _sesionInvalida),
      ),
    );
  }

  /// Abre el asistente compartiendo el mismo controlador de conversación.
  void _abrirChatbot({bool voz = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatbotPage(
          controller: _chatbot,
          clinica: _sesionClinica.clinica,
          onSesionInvalida: _sesionInvalida,
          onCitasCambiadas: _alCambiarCitas,
          abrirEnVoz: voz,
        ),
      ),
    );
  }

  /// Una cita creada, reprogramada o cancelada obliga a refrescar Inicio.
  void _alCambiarCitas() {
    // También puede venir del CU10 fuera del chat: una propuesta en memoria
    // no debe sobrevivir al cambio real de la agenda del paciente.
    _chatbot.invalidarTarjetas();
    _inicioKey.currentState?.alMostrarPestana();
  }

  void _cambioListaEspera() {
    if (!mounted) return;
    _citasKey.currentState?.alMostrarPestana();
    _alCambiarCitas();
  }

  /// 401 en Citas: se borra el JWT, se olvida la clínica y se vuelve al login.
  Future<void> _sesionInvalida() async {
    _chatbot.cerrarSesion();
    await TokenStorage().deleteToken();
    _sesionClinica.limpiar();

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Se reconstruye solo cuando cambia la clínica de la sesión; el estado de
      // cada pestaña se conserva porque los tipos y las claves no cambian.
      body: AnimatedBuilder(
        animation: _sesionClinica,
        builder: (context, _) => IndexedStack(
          index: _selectedIndex,
          children: <Widget>[
            InicioPage(
              key: _inicioKey,
              clinica: _sesionClinica.clinica,
              onAgendarCita: () => _abrirCitas(agendar: true),
              onVerMisCitas: () => _abrirCitas(agendar: false),
              onVerPagos: () => _seleccionar(2),
              onVerInformacionClinica: _abrirInformacionClinica,
              onVerCatalogo: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CatalogoPage(
                    clinica: _sesionClinica.clinica,
                    onSesionInvalida: _sesionInvalida,
                  ),
                ),
              ),
              onAbrirChatbot: () => _abrirChatbot(),
              onAbrirChatVoz: () => _abrirChatbot(voz: true),
            ),
            CitasPage(
              key: _citasKey,
              clinica: _sesionClinica.clinica,
              onSesionInvalida: _sesionInvalida,
              onCitasCambiadas: _alCambiarCitas,
            ),
            PagosPage(
              key: _pagosKey,
              pagosService: widget.pagosService,
              stripeService: widget.stripeService,
            ),
            NotificacionesPage(
              key: _notificacionesKey,
              onSesionInvalida: _sesionInvalida,
            ),
            PerfilPage(
              clinica: _sesionClinica.clinica,
              alCerrarSesion: () {
                _chatbot.cerrarSesion();
                _sesionClinica.limpiar();
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0D47A1).withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.white,
            indicatorColor: const Color(0xFFD8ECFA),
            elevation: 0,
            iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((
              states,
            ) {
              final seleccionado = states.contains(WidgetState.selected);
              return IconThemeData(
                color: seleccionado
                    ? const Color(0xFF1976D2)
                    : const Color(0xFF8A9BA9),
              );
            }),
            labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((
              states,
            ) {
              final seleccionado = states.contains(WidgetState.selected);
              return TextStyle(
                fontSize: 12,
                fontWeight: seleccionado ? FontWeight.w600 : FontWeight.w500,
                color: seleccionado
                    ? const Color(0xFF0D47A1)
                    : const Color(0xFF6B7C8C),
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _seleccionar,
            height: 68,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Citas',
              ),
              NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: 'Pagos',
              ),
              NavigationDestination(
                icon: Icon(Icons.notifications_none),
                selectedIcon: Icon(Icons.notifications),
                label: 'Avisos',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Perfil',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
