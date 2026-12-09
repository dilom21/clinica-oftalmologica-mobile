// Entrada de prueba local para el dispositivo; no inicializa login SaaS ni FCM.
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:clinica_oftalmologica_mobile/core/config/api_config.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/models/mediciones_models.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/services/mediciones_service.dart';
import 'package:clinica_oftalmologica_mobile/features/mediciones_oftalmologicas/pages/mis_mediciones_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (ApiConfig.baseUrl != 'http://127.0.0.1:8000') {
    throw StateError('Solo backend temporal local');
  }
  final r = await http.get(
    Uri.parse('${ApiConfig.baseUrl}/__mediciones/session?user=10&rol=3'),
  );
  if (r.statusCode != 200) throw StateError('Entorno temporal no disponible');
  final token = decodificar(r.body)['token'] as String;
  final api = MedicionesService(leerToken: () async => token);
  runApp(
    MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1976D2)),
      home: Scaffold(
        appBar: AppBar(title: const Text('Validación sintética local')),
        body: Builder(
          builder: (context) => Column(
            children: [
              ListTile(
                title: const Text('Mis mediciones'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MisMedicionesPage(servicio: api),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Mi evolución visual'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MisMedicionesPage(servicio: api, evolucion: true),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
