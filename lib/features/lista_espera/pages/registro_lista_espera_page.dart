import 'package:flutter/material.dart';

import '../../citas/models/agenda_models.dart';
import '../../citas/models/cita_models.dart';
import '../controllers/lista_espera_controller.dart';
import '../models/lista_espera_models.dart';
import '../widgets/espera_ui.dart';
import 'mis_solicitudes_page.dart';

class RegistroListaEsperaPage extends StatefulWidget {
  const RegistroListaEsperaPage({
    super.key,
    this.controller,
    this.oftalmologo,
    this.fecha,
  });
  final ListaEsperaController? controller;
  final OftalmologoAgenda? oftalmologo;
  final DateTime? fecha;
  @override
  State<RegistroListaEsperaPage> createState() => _RegistroState();
}

class _RegistroState extends EstadoPaginaEspera<RegistroListaEsperaPage> {
  @override
  ListaEsperaController? get inyectado => widget.controller;
  final _form = GlobalKey<FormState>();
  final _motivo = TextEditingController();
  int? _medico;
  late DateTime _fecha;
  TimeOfDay? _inicio, _fin;
  bool _registrada = false;
  @override
  void initState() {
    super.initState();
    _medico = widget.oftalmologo?.id;
    final hoy = ahoraBolivia();
    _fecha = widget.fecha ?? DateTime(hoy.year, hoy.month, hoy.day + 1);
    controller.cargarMedicos();
  }

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _hora(bool inicial) async {
    final value = await showTimePicker(
      context: context,
      initialTime:
          (inicial ? _inicio : _fin) ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (value != null && mounted) {
      setState(() {
        if (inicial) {
          _inicio = value;
        } else {
          _fin = value;
        }
      });
    }
  }

  String _iso(TimeOfDay? time) =>
      time == null ? '' : horaDesdeMinutos(time.hour * 60 + time.minute);
  Future<void> _registrar() async {
    if (controller.operando || !_form.currentState!.validate()) return;
    final data = PreferenciaEspera(
      oftalmologoId: _medico ?? 0,
      fecha: _fecha,
      inicio: _iso(_inicio),
      fin: _iso(_fin),
      motivo: _motivo.text,
    );
    final fallo = data.validar(ahora: controller.reloj.ahora);
    if (fallo != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(fallo)));
      return;
    }
    final creada = await controller.registrar(data);
    if (mounted && creada != null) setState(() => _registrada = true);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => MarcoEspera(
      titulo: 'Ingresar a lista de espera',
      controller: controller,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(
              Icons.playlist_add_check_circle_outlined,
              size: 62,
              color: Color(0xFF1976D2),
            ),
            const SizedBox(height: 18),
            if (_registrada) ...[
              const Text(
                'Tu solicitud fue registrada correctamente. Te notificaremos cuando se libere una cita compatible',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MisSolicitudesPage(controller: widget.controller),
                  ),
                ),
                child: const Text('Consultar Mis solicitudes'),
              ),
            ] else ...[
              const Text(
                'Una oportunidad para tu próxima consulta',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Elige tus preferencias. Solo podrás ingresar cuando no haya un turno compatible disponible en esa franja.',
              ),
              const SizedBox(height: 20),
              if (widget.oftalmologo != null)
                TarjetaEspera(
                  child: Text(
                    widget.oftalmologo!.nombreCompleto,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                )
              else
                DropdownButtonFormField<int>(
                  initialValue: _medico,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Oftalmólogo',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final m in controller.medicos)
                      DropdownMenuItem(
                        value: m.id,
                        child: Text(
                          m.nombreCompleto,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  validator: (v) =>
                      v == null ? 'Selecciona un oftalmólogo.' : null,
                  onChanged: controller.operando
                      ? null
                      : (v) => setState(() => _medico = v),
                ),
              if (widget.oftalmologo == null && controller.medicos.isEmpty)
                TextButton(
                  onPressed: controller.cargarMedicos,
                  child: const Text('Volver a cargar profesionales'),
                ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month),
                label: Text('Fecha preferida: ${fechaCorta(_fecha)}'),
                onPressed: controller.operando
                    ? null
                    : () async {
                        final local = ahoraBolivia(controller.reloj.ahora),
                            hoy = DateTime(local.year, local.month, local.day);
                        final value = await showDatePicker(
                          context: context,
                          initialDate: _fecha.isBefore(hoy) ? hoy : _fecha,
                          firstDate: hoy,
                          lastDate: hoy.add(const Duration(days: 365)),
                        );
                        if (value != null && mounted) {
                          setState(() => _fecha = value);
                        }
                      },
              ),
              const SizedBox(height: 8),
              const Text('Horario de Bolivia · franja mínima de 30 minutos'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: controller.operando ? null : () => _hora(true),
                    child: Text(
                      'Hora inicial: ${_inicio == null ? 'Seleccionar' : horaCorta(_iso(_inicio))}',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: controller.operando ? null : () => _hora(false),
                    child: Text(
                      'Hora final: ${_fin == null ? 'Seleccionar' : horaCorta(_iso(_fin))}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _motivo,
                maxLength: 255,
                maxLines: 3,
                enabled: !controller.operando,
                decoration: const InputDecoration(
                  labelText: 'Motivo (opcional)',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v?.runes.length ?? 0) > 255
                    ? 'Máximo 255 caracteres.'
                    : null,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: controller.operando ? null : _registrar,
                icon: const Icon(Icons.playlist_add),
                label: Text(
                  controller.operando ? 'Registrando…' : 'Registrar solicitud',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'El servidor valida el horizonte de fechas habilitado por la clínica. No se garantiza una cita hasta aceptar una oferta.',
              ),
              TextButton(
                onPressed: controller.operando
                    ? null
                    : () => Navigator.maybePop(context),
                child: const Text('Volver al agendamiento'),
              ),
              if (controller.aviso != null)
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MisSolicitudesPage(controller: widget.controller),
                    ),
                  ),
                  child: const Text('Revisar Mis solicitudes'),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}
