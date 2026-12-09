import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/mediciones_models.dart';

class GeometriaSerie {
  GeometriaSerie(this.serie);
  final SerieVisual serie;
  List<Offset> posiciones(Size size) {
    if (serie.puntos.isEmpty) return [];
    final fechas = serie.puntos
        .map((p) => p.fecha.millisecondsSinceEpoch)
        .toList();
    final valores = serie.puntos.map((p) => double.parse(p.valor)).toList();
    final inicio = fechas.reduce(math.min), fin = fechas.reduce(math.max);
    var min = valores.reduce(math.min), max = valores.reduce(math.max);
    if (min == max) {
      min -= 1;
      max += 1;
    }
    return List.generate(
      fechas.length,
      (i) => Offset(
        inicio == fin
            ? size.width / 2
            : 45 + (size.width - 65) * (fechas[i] - inicio) / (fin - inicio),
        size.height -
            35 -
            (size.height - 60) * (valores[i] - min) / (max - min),
      ),
    );
  }
}

class GraficoEvolucion extends StatefulWidget {
  const GraficoEvolucion({super.key, required this.serie});
  final SerieVisual serie;
  @override
  State<GraficoEvolucion> createState() => _GraficoEvolucionState();
}

class _GraficoEvolucionState extends State<GraficoEvolucion> {
  int? seleccionado;
  @override
  void didUpdateWidget(covariant GraficoEvolucion oldWidget) {
    super.didUpdateWidget(oldWidget);
    seleccionado = null;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.serie;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${s.ojo == 'OD' ? 'Ojo derecho (OD)' : 'Ojo izquierdo (OI)'} · ${s.unidad}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(s.descripcion),
        const SizedBox(height: 8),
        if (s.puntos.isNotEmpty)
          LayoutBuilder(
            builder: (context, c) => Semantics(
              label:
                  'Gráfica ${s.ojo}, ${s.puntos.length} registros. Los valores están disponibles debajo.',
              child: GestureDetector(
                onTapDown: (details) {
                  final posiciones = GeometriaSerie(s)
                      .posiciones(Size(c.maxWidth, 220));
                  final distancias = posiciones
                      .map((p) => (p - details.localPosition).distance)
                      .toList();
                  setState(
                    () => seleccionado = distancias.indexOf(
                      distancias.reduce(math.min),
                    ),
                  );
                },
                child: CustomPaint(
                  size: Size(c.maxWidth, 220),
                  painter: _Pintor(s),
                ),
              ),
            ),
          ),
        if (seleccionado != null)
          Text(
            'Seleccionado: ${s.puntos[seleccionado!].fecha.toLocal()} · ${s.puntos[seleccionado!].valor} ${s.unidad}',
          ),
        Text(
          'Último: ${s.ultimo.valor} ${s.unidad} · Anterior: ${s.anterior?.valor ?? '—'}',
        ),
        for (final p in s.puntos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${p.valorOriginal} · ${p.valor} ${s.unidad}'),
            subtitle: Text('${p.fecha.toLocal()} · Consulta #${p.consultaId}'),
            onTap: () => setState(() => seleccionado = s.puntos.indexOf(p)),
          ),
      ],
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.serie);
  final SerieVisual serie;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF607080)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(40, 15), Offset(40, size.height - 30), paint);
    canvas.drawLine(
      Offset(40, size.height - 30),
      Offset(size.width - 10, size.height - 30),
      paint,
    );
    final puntos = GeometriaSerie(serie).posiciones(size);
    paint.color = serie.ojo == 'OD'
        ? const Color(0xFF1976D2)
        : const Color(0xFF7955A6);
    for (final p in puntos) {
      canvas.drawCircle(p, 5, paint);
    }
    if (serie.puntos.isEmpty) return;
    void texto(String valor, Offset pos) {
      final tp = TextPainter(
        text: TextSpan(
          text: valor,
          style: const TextStyle(
            color: Color(0xFF435366),
            fontSize: 10,
            fontFamily: 'Roboto',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width / 2);
      tp.paint(canvas, pos);
    }

    texto(serie.unidad, const Offset(0, 0));
    final valores = serie.puntos.map((p) => double.parse(p.valor));
    texto('${valores.reduce(math.max)}', const Offset(0, 20));
    texto('${valores.reduce(math.min)}', Offset(0, size.height - 48));
    texto(
      serie.puntos.first.fecha.toLocal().toString().split(' ').first,
      Offset(40, size.height - 20),
    );
    texto(
      serie.puntos.last.fecha.toLocal().toString().split(' ').first,
      Offset(size.width - 90, size.height - 20),
    );
  }

  @override
  bool shouldRepaint(covariant _Pintor oldDelegate) =>
      oldDelegate.serie != serie;
}
