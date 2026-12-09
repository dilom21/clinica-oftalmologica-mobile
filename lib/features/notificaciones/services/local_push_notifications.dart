import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'push_transport.dart';

class LocalPushNotifications {
  LocalPushNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void>? _initialization;
  static void Function(PushMessage message, String? huella)? onSelected;

  static void _selected(String? payload) {
    if (payload == null) return;
    final cita = int.tryParse(payload);
    if (cita != null && cita > 0) {
      onSelected?.call(PushMessage(data: {'cita_id': cita}), null);
      return;
    }
    try {
      final data = jsonDecode(payload);
      if (data is! Map<String, dynamic>) return;
      final huella = data.remove('sesion');
      final message = PushMessage(data: data);
      if (message.ofertaId != null &&
          huella is String &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(huella)) {
        onSelected?.call(message, huella);
      }
    } on FormatException {
      /* Payload local inválido: no se navega. */
    }
  }

  static Future<void> initialize() {
    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_clinica'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) =>
          _selected(response.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _selected(launch?.notificationResponse?.payload);
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      const channel = AndroidNotificationChannel(
        'clinica_push_channel',
        'Notificaciones de la clínica',
        description: 'Avisos de citas y actividad de la clínica.',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      await android?.createNotificationChannel(channel);
    }
  }

  static Future<void> show(PushMessage message, {String? huellaSesion}) async {
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    await initialize();

    final title = _nonEmpty(message.title) ?? 'Clínica Oftalmológica';

    final body = _nonEmpty(message.body) ?? 'Tienes una nueva notificación.';

    final notificationId =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
        0x7fffffff;

    await _plugin.show(
      id: notificationId,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'clinica_push_channel',
          'Notificaciones de la clínica',
          channelDescription: 'Avisos de citas y actividad de la clínica.',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          icon: 'ic_stat_clinica',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: message.ofertaId != null && huellaSesion != null
          ? jsonEncode({
              'pantalla': 'oferta_cita',
              'seccion': 'lista_espera',
              'accion': 'ver',
              'oferta_id': message.ofertaId,
              'sesion': huellaSesion,
            })
          : message.citaId?.toString(),
    );
  }

  static String? _nonEmpty(String? value) {
    final result = value?.trim();

    if (result == null || result.isEmpty) {
      return null;
    }

    return result;
  }
}
