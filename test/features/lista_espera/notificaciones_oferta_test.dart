import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinica_oftalmologica_mobile/core/storage/token_storage.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/models/destino_oferta.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/models/notificacion_models.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/services/push_coordinator.dart';
import 'package:clinica_oftalmologica_mobile/features/notificaciones/services/push_transport.dart';

import '../notificaciones/push_coordinator_test.dart'
    show FakeBackend, FakeTransport, MemoryRegistrationStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final data = <String, dynamic>{
    'pantalla': 'oferta_cita',
    'seccion': 'lista_espera',
    'accion': 'ver',
    'oferta_id': '7',
  };
  late Map<String, String> values;
  late FakeTransport transport;
  late PushCoordinator coordinator;
  setUp(() async {
    values = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final key = call.arguments?['key'] as String?;
          if (call.method == 'read') return values[key];
          if (call.method == 'write') {
            values[key!] = call.arguments['value'] as String;
          }
          if (call.method == 'delete') values.remove(key);
          return null;
        });
    await TokenStorage().saveTenantSession(token: 'jwt-a', empresaCodigo: 'A');
    transport = FakeTransport();
    coordinator = PushCoordinator(
      transport: transport,
      backend: FakeBackend(),
      store: MemoryRegistrationStore(),
      platform: 'ANDROID',
    );
  });
  tearDown(() async {
    await transport.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('notificación CU39 reconoce oferta y conserva navegación de cita', () {
    final n = NotificacionPaciente(
      id: 1,
      tipo: 'ACTUALIZACION_OPERATIVA',
      titulo: 'Oferta',
      cuerpo: 'Consulta',
      datos: data,
      leida: false,
      fechaCreacion: DateTime.now(),
    );
    expect(n.ofertaId, 7);
    expect(n.citaIdNavegable, isNull);
    expect(const PushMessage(data: {'cita_id': '9'}).citaId, 9);
  });
  for (final raw in [
    null,
    0,
    -1,
    2.5,
    true,
    '0',
    '-7',
    '7x',
    <String, dynamic>{},
    <int>[],
  ]) {
    test(
      'payload malformado no navega: $raw',
      () => expect(ofertaIdNavegable({...data, 'oferta_id': raw}), isNull),
    );
  }
  test('exige pantalla, sección y acción de la allowlist real', () {
    for (final key in ['pantalla', 'seccion', 'accion']) {
      expect(ofertaIdNavegable({...data, key: 'otro'}), isNull);
    }
    expect(ofertaIdNavegable({'oferta_id': 7}), isNull);
  });
  test('push seleccionado abre oferta correcta y vincula sesión sin usar payload como autorización', () async {
    await coordinator.initialize();
    final destino = coordinator.openedOfertas.first;
    transport.opened.add(PushMessage(data: data, messageId: 'oferta-1'));
    final result = await destino;
    expect(result.id, 7);
    expect(await coordinator.destinoVigente(result), isTrue);
    await TokenStorage().saveTenantSession(token: 'jwt-b', empresaCodigo: 'B');
    expect(await coordinator.destinoVigente(result), isFalse);
  });
  test(
    'arranque en frío conserva oferta hasta que se restaure la sesión',
    () async {
      transport.initialMessage = PushMessage(data: data, messageId: 'cold');
      await coordinator.initialize();
      // La lectura segura es asíncrona; esperar su microtarea sin inventar recepción FCM.
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(coordinator.takePendingOferta()?.id, 7);
      expect(coordinator.takePendingOferta(), isNull);
    },
  );
  test(
    'sesión ausente y oferta genérica no producen destino pendiente',
    () async {
      await TokenStorage().deleteSession();
      transport.initialMessage = PushMessage(
        data: data,
        messageId: 'sin-sesion',
      );
      await coordinator.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(coordinator.takePendingOferta(), isNull);
      transport.opened.add(
        const PushMessage(data: {'pantalla': 'otra'}, messageId: 'generica'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(coordinator.takePendingOferta(), isNull);
    },
  );
  test('foreground sigue entregando mensaje y oferta navegable', () async {
    await coordinator.initialize();
    final recibido = coordinator.foregroundMessages.first;
    transport.foreground.add(PushMessage(data: data, messageId: 'foreground'));
    expect((await recibido).ofertaId, 7);
  });
}
