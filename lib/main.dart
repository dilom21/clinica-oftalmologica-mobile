import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'core/config/stripe_config.dart';
import 'core/session/auth_gate.dart';
import 'core/storage/token_storage.dart';
import 'features/authentication_security/pages/login/login_page.dart';
import 'features/citas/pages/cita_detalle_page.dart';
import 'features/notificaciones/services/push_runtime.dart';
import 'features/notificaciones/services/push_transport.dart';
import 'features/notificaciones/services/local_push_notifications.dart';
import 'features/seguimiento_tratamientos/pages/mis_tratamientos_page.dart';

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
  StreamSubscription<bool>? _treatmentOpenSubscription;
  StreamSubscription<String>? _localOpenSubscription;
  StreamSubscription<PushMessage>? _foregroundSubscription;

  // Evita abrir una cita antes de terminar la restauración de sesión.
  bool _sessionResolved = false;

  // Conserva temporalmente una notificación pendiente.
  int? _pendingCitaId;
  bool _pendingTreatmentReminder = false;

  @override
  void initState() {
    super.initState();

    LocalPushNotifications.initialize().catchError((Object error) {
      debugPrint('Error inicializando notificaciones locales: $error');
    });

    _openSubscription = PushRuntime.coordinator.openedCitaIds.listen(_openCita);
    _treatmentOpenSubscription = PushRuntime
        .coordinator
        .openedTreatmentReminders
        .listen((_) => _openMisTratamientos());
    _localOpenSubscription = LocalPushNotifications.openedPayloads.listen(
      _abrirPayloadLocal,
    );

    _foregroundSubscription = PushRuntime.coordinator.foregroundMessages.listen(
      _showForegroundMessage,
    );

    // No abrir todavía: AuthGate debe validar primero la sesión.
    _pendingCitaId = PushRuntime.coordinator.takePendingCitaId();
    _pendingTreatmentReminder = PushRuntime.coordinator
        .takePendingTreatmentReminder();
  }

  @override
  void dispose() {
    _openSubscription?.cancel();
    _treatmentOpenSubscription?.cancel();
    _localOpenSubscription?.cancel();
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
      _pendingTreatmentReminder = false;
      return;
    }

    final pending = _pendingCitaId;
    _pendingCitaId = null;

    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openCita(pending);
        }
      });
    }
    if (_pendingTreatmentReminder) {
      _pendingTreatmentReminder = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openMisTratamientos();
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

  Future<void> _openMisTratamientos() async {
    if (!_sessionResolved) {
      _pendingTreatmentReminder = true;
      return;
    }
    if (!await TokenStorage().hasToken()) return;
    _navigatorKey.currentState?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MisTratamientosPage(onSesionInvalida: _sesionInvalida),
      ),
    );
  }

  void _abrirPayloadLocal(String payload) {
    if (payload == LocalPushNotifications.treatmentPayload) {
      _openMisTratamientos();
      return;
    }
    final citaId = int.tryParse(payload);
    if (citaId != null && citaId > 0) _openCita(citaId);
  }

  Future<void> _sesionInvalida() async {
    await TokenStorage().deleteToken();
    if (!mounted) return;
    _sessionResolved = false;
    _navigatorKey.currentState?.pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  void _showForegroundMessage(PushMessage message) {
    LocalPushNotifications.show(message).catchError((Object error) {
      debugPrint('Error mostrando notificación local: $error');
    });

    final citaId = message.citaId;
    final esTratamiento = message.esRecordatorioMedicamento;

    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Tienes una nueva notificación.'),
          action: esTratamiento
              ? SnackBarAction(
                  label: 'Ver tratamiento',
                  onPressed: _openMisTratamientos,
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
