import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'core/config/stripe_config.dart';
import 'core/session/auth_gate.dart';
import 'core/storage/token_storage.dart';
import 'features/citas/pages/cita_detalle_page.dart';
import 'features/notificaciones/services/push_runtime.dart';
import 'features/notificaciones/services/push_transport.dart';
import 'features/notificaciones/services/local_push_notifications.dart';
import 'features/notificaciones/models/destino_oferta.dart';
import 'features/lista_espera/controllers/lista_espera_controller.dart';
import 'features/lista_espera/pages/oferta_cita_detalle_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializa Stripe solo si existe una clave publicable configurada.
  if (StripeConfig.estaConfigurada) {
    try {
      Stripe.publishableKey = StripeConfig.publishableKey.trim();
      await Stripe.instance.applySettings();
    } on Exception {
      // Pagos informará al paciente si Stripe no está disponible.
    }
  }

  // Inicialización de Firebase y transporte de notificaciones.
  await PushRuntime.initialize();

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  StreamSubscription<int>? _openSubscription;
  StreamSubscription<DestinoOferta>? _ofertaSubscription;
  DestinoOferta? _pendingOferta;
  StreamSubscription<PushMessage>? _foregroundSubscription;

  // Evita abrir una cita antes de terminar la restauración de sesión.
  bool _sessionResolved = false;

  // Conserva temporalmente una notificación pendiente.
  int? _pendingCitaId;

  @override
  void initState() {
    super.initState();

    LocalPushNotifications.onSelected = (message, huella) {
      if (message.ofertaId != null && huella != null) {
        _openOferta(DestinoOferta(message.ofertaId!, huella));
      } else if (message.citaId != null) {
        _openCita(message.citaId!);
      }
    };

    LocalPushNotifications.initialize().catchError((Object error) {
      debugPrint('Error inicializando notificaciones locales: $error');
    });

    _openSubscription = PushRuntime.coordinator.openedCitaIds.listen(_openCita);
    _ofertaSubscription = PushRuntime.coordinator.openedOfertas.listen(
      _openOferta,
    );
    _pendingOferta = PushRuntime.coordinator.takePendingOferta();

    _foregroundSubscription = PushRuntime.coordinator.foregroundMessages.listen(
      _showForegroundMessage,
    );

    // No abrir todavía: AuthGate debe validar primero la sesión.
    _pendingCitaId = PushRuntime.coordinator.takePendingCitaId();
  }

  @override
  void dispose() {
    _openSubscription?.cancel();
    _ofertaSubscription?.cancel();
    LocalPushNotifications.onSelected = null;
    _foregroundSubscription?.cancel();
    super.dispose();
  }

  void _onSessionResolved(bool autenticada) {
    if (!mounted) return;

    setState(() {
      _sessionResolved = true;
    });

    if (!autenticada) {
      _pendingCitaId = null;
      _pendingOferta = null;
      return;
    }

    final pending = _pendingCitaId;
    _pendingCitaId = null;
    final oferta = _pendingOferta;
    _pendingOferta = null;
    if (oferta != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openOferta(oferta);
      });
    }

    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openCita(pending);
        }
      });
    }
  }

  Future<void> _openCita(int citaId) async {
    if (citaId <= 0) return;

    // Esperar a que AuthGate termine la validación.
    if (!_sessionResolved) {
      _pendingCitaId = citaId;
      return;
    }

    if (!await TokenStorage().hasToken()) return;

    _navigatorKey.currentState?.push<void>(
      MaterialPageRoute(builder: (_) => CitaDetallePage(citaId: citaId)),
    );
  }

  Future<void> _openOferta(DestinoOferta destino) async {
    if (!_sessionResolved) {
      _pendingOferta = destino;
      return;
    }
    if (!await PushRuntime.coordinator.destinoVigente(destino) || !mounted) {
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    final controller = ListaEsperaController(
      sesionEsperada: destino.huellaSesion,
      onSesionInvalida: () async {
        await TokenStorage().deleteSession();
        if (!mounted) return;
        _pendingOferta = null;
        _navigatorKey.currentState?.pushAndRemoveUntil<void>(
          MaterialPageRoute(
            builder: (_) => AuthGate(onSessionResolved: _onSessionResolved),
          ),
          (_) => false,
        );
      },
    );
    try {
      // GET protegido comprueba identidad, tenant, pertenencia y estado reales.
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => OfertaCitaDetallePage(
            ofertaId: destino.id,
            controller: controller,
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  void _showForegroundMessage(PushMessage message) async {
    final huella = message.ofertaId == null
        ? null
        : await PushRuntime.coordinator.huellaSesion();
    if (!mounted) return;
    LocalPushNotifications.show(message, huellaSesion: huella).catchError((
      Object error,
    ) {
      debugPrint('Error mostrando notificación local: $error');
    });

    final citaId = message.citaId;

    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Tienes una nueva notificación.'),
          action: message.ofertaId != null && huella != null
              ? SnackBarAction(
                  label: 'Ver oferta',
                  onPressed: () =>
                      _openOferta(DestinoOferta(message.ofertaId!, huella)),
                )
              : citaId == null
              ? null
              : SnackBarAction(
                  label: 'Ver cita',
                  onPressed: () => _openCita(citaId),
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Clínica Oftalmológica',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),

      // Recuperación automática de la sesión del paciente.
      home: AuthGate(onSessionResolved: _onSessionResolved),
    );
  }
}
