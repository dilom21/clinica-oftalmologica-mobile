import 'package:flutter/material.dart';

import '../../../core/storage/token_storage.dart';
import '../../authentication_security/pages/login/login_page.dart';
import '../../citas/widgets/citas_ui.dart';
import '../controllers/lista_espera_controller.dart';
import '../models/lista_espera_models.dart';

abstract class EstadoPaginaEspera<T extends StatefulWidget> extends State<T>
    with WidgetsBindingObserver {
  ListaEsperaController? get inyectado;
  late final ListaEsperaController controller;
  @override
  void initState() {
    super.initState();
    controller =
        inyectado ??
        ListaEsperaController(
          onSesionInvalida: () async {
            await TokenStorage().deleteSession();
            if (!mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const LoginPage()),
              (_) => false,
            );
          },
        );
    controller.iniciar();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      controller.reanudar();
    } else {
      controller.visible = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.detener();
    if (inyectado == null) controller.dispose();
    super.dispose();
  }
}

class MarcoEspera extends StatelessWidget {
  const MarcoEspera({
    super.key,
    required this.titulo,
    required this.controller,
    required this.child,
    this.actualizar,
  });
  final String titulo;
  final ListaEsperaController controller;
  final Widget child;
  final VoidCallback? actualizar;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => Scaffold(
      backgroundColor: CitasColores.fondoSuave,
      appBar: AppBar(
        title: Text(titulo),
        backgroundColor: Colors.white,
        actions: [
          if (actualizar != null)
            IconButton(
              tooltip: 'Actualizar',
              onPressed: controller.operando ? null : actualizar,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        child: !controller.sesionValida
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    controller.error ?? 'La sesión ya no está disponible.',
                  ),
                ),
              )
            : Column(
                children: [
                  if (controller.operando) const LinearProgressIndicator(),
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        controller.error!,
                        style: const TextStyle(color: CitasColores.rojo),
                        semanticsLabel: controller.error,
                      ),
                    ),
                  if (controller.aviso != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          controller.aviso!,
                          style: const TextStyle(
                            color: CitasColores.azulProfundo,
                          ),
                        ),
                      ),
                    ),
                  Expanded(child: child),
                ],
              ),
      ),
    ),
  );
}

class TarjetaEspera extends StatelessWidget {
  const TarjetaEspera({super.key, required this.child, this.destacada = false});
  final Widget child;
  final bool destacada;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: destacada ? CitasColores.azulPrincipal : const Color(0xFFDCE9F5),
      ),
      boxShadow: [
        BoxShadow(
          color: CitasColores.azulProfundo.withValues(alpha: .04),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

class EstadoEsperaChip extends StatelessWidget {
  const EstadoEsperaChip({super.key, required this.estado});
  final EstadoEspera estado;
  @override
  Widget build(BuildContext context) => Chip(
    visualDensity: VisualDensity.compact,
    avatar: Icon(
      estado == EstadoEspera.aceptada || estado == EstadoEspera.cumplida
          ? Icons.check_circle_outline
          : Icons.schedule,
      size: 17,
    ),
    label: Text(estado.etiqueta),
    backgroundColor:
        estado == EstadoEspera.pendiente || estado == EstadoEspera.activa
        ? const Color(0xFFE4F2FF)
        : const Color(0xFFF2F5F8),
  );
}

class ContadorOferta extends StatelessWidget {
  const ContadorOferta({super.key, required this.oferta, required this.reloj});
  final OfertaEspera oferta;
  final RelojOferta reloj;
  @override
  Widget build(BuildContext context) {
    final segundos = reloj.segundos(oferta.expira);
    final texto = segundos == 0
        ? 'Plazo cumplido · actualiza el estado'
        : '${segundos ~/ 60}:${(segundos % 60).toString().padLeft(2, '0')} restantes';
    return Semantics(
      label: 'Tiempo restante de oferta',
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: segundos < 120 ? CitasColores.rojo : CitasColores.azulProfundo,
        ),
      ),
    );
  }
}

Future<bool> confirmarEspera(
  BuildContext context,
  String titulo,
  String texto,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    ) ??
    false;

class PaginadorEspera extends StatelessWidget {
  const PaginadorEspera({
    super.key,
    required this.page,
    required this.total,
    required this.cargando,
    required this.cambiar,
  });
  final int page, total;
  final bool cargando;
  final void Function(int) cambiar;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 10,
    children: [
      IconButton(
        tooltip: 'Página anterior',
        onPressed: cargando || page <= 1 ? null : () => cambiar(page - 1),
        icon: const Icon(Icons.chevron_left),
      ),
      Text('Página $page de ${total < 1 ? 1 : total}'),
      IconButton(
        tooltip: 'Página siguiente',
        onPressed: cargando || page >= total ? null : () => cambiar(page + 1),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}
