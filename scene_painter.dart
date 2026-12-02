import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'expr.dart';
import 'scene.dart';

/// Rysuje [Scene] na Canvasie. Dla obrazka statycznego [time] = 0 (i brak animacji),
/// dla animacji [time] to czas w sekundach.
class ScenePainter extends CustomPainter {
  ScenePainter(this.scene, {this.time = 0});

  final Scene scene;
  final double time;

  late final Map<String, SceneElement> _byId = {for (final e in scene.elements) e.id: e};

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.min(size.width / scene.width, size.height / scene.height);
    canvas.save();
    canvas.translate((size.width - scene.width * k) / 2, (size.height - scene.height * k) / 2);
    canvas.scale(k);
    final frame = Rect.fromLTWH(0, 0, scene.width, scene.height);
    canvas.clipRect(frame);
    canvas.drawRect(frame, Paint()..color = scene.background);

    for (final e in scene.elements) {
      final values = scene.animation?.valuesFor(e.id, time) ?? const <String, double>{};
      _drawElement(canvas, e, _Props(values));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) => old.scene != scene || old.time != time;

  // -------------------------------------------------------------------------

  void _drawElement(Canvas canvas, SceneElement e, _Props p) {
    // Łańcuch element → rodzic → dziadek (maks. 4 poziomy). Transformacje rodziców
    // są stosowane jako pierwsze (od najbardziej zewnętrznego).
    final nodes = <_Node>[_Node(e, p)];
    var cur = e;
    for (var i = 0; i < 4; i++) {
      final pid = cur.data['parent']?.toString();
      final parent = pid == null ? null : _byId[pid];
      if (parent == null) break;
      final values = scene.animation?.valuesFor(parent.id, time) ?? const <String, double>{};
      nodes.add(_Node(parent, _Props(values)));
      cur = parent;
    }
    var opacity = 1.0;
    for (final n in nodes) {
      opacity *= n.p.opacity;
    }
    if (opacity <= 0) return;

    final _Drawable? d;
    switch (e.type) {
      case 'text':
        d = _text(e, p);
        break;
      case 'graph':
        d = _graph(e, p);
        break;
      default:
        d = _shape(e, p);
    }
    if (d == null) return;

    canvas.save();
    for (final n in nodes.reversed) {
      final own = identical(n.e, e);
      // punkt obrotu/skali: pivotX/pivotY elementu, a w razie braku środek własnego kształtu
      final pivotX = asNum(n.e.data['pivotX']) ?? (own ? d.bounds.center.dx : 0.0);
      final pivotY = asNum(n.e.data['pivotY']) ?? (own ? d.bounds.center.dy : 0.0);
      final q = n.p;
      canvas.translate(q.dx, q.dy);
      if (q.rotation != 0 || q.scale != 1 || q.scaleX != 1 || q.scaleY != 1) {
        canvas.translate(pivotX, pivotY);
        canvas.rotate(q.rotation * math.pi / 180);
        canvas.scale(q.scale * q.scaleX, q.scale * q.scaleY);
        canvas.translate(-pivotX, -pivotY);
      }
    }
    final layer = opacity < 1;
    if (layer) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    d.draw(canvas);
    if (layer) canvas.restore();
    canvas.restore();
  }

  // ----------------------------- kształty ----------------------------------

  _Drawable? _shape(SceneElement e, _Props p) {
    final path = _pathFor(e);
    if (path == null) return null;
    final fill = e.color('fill');
    final stroke = e.color('stroke') ?? (fill == null ? const Color(0xFF212121) : null);
    final sw = e.number('strokeWidth', 2).clamp(0.1, 50.0).toDouble();
    final dashed = e.flag('dashed');
    final arrow = e.flag('arrow');

    return _Drawable(path.getBounds(), (canvas) {
      if (fill != null && p.draw > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.fill
            ..color = fill.withValues(alpha: fill.a * p.draw),
        );
      }
      if (stroke != null && p.draw > 0) {
        final visible = p.draw >= 1 ? path : _partial(path, p.draw);
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = stroke;
        canvas.drawPath(dashed ? _dash(visible, sw * 3, sw * 2) : visible, paint);
        if (arrow) _arrowHead(canvas, visible, stroke, sw);
      }
    });
  }

  Path? _pathFor(SceneElement e) {
    switch (e.type) {
      case 'line':
        return Path()
          ..moveTo(e.number('x1'), e.number('y1'))
          ..lineTo(e.number('x2'), e.number('y2'));
      case 'rect':
        {
          final r = Rect.fromLTWH(e.number('x'), e.number('y'), e.number('w', 50), e.number('h', 50));
          final rad = e.number('radius');
          return rad > 0
              ? (Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(rad))))
              : (Path()..addRect(r));
        }
      case 'circle':
        return Path()
          ..addOval(Rect.fromCircle(center: Offset(e.number('cx'), e.number('cy')), radius: e.number('r', 20)));
      case 'ellipse':
        return Path()
          ..addOval(Rect.fromCenter(
            center: Offset(e.number('cx'), e.number('cy')),
            width: e.number('rx', 30) * 2,
            height: e.number('ry', 20) * 2,
          ));
      case 'polygon':
      case 'polyline':
        {
          final pts = e.points('points');
          if (pts.length < 2) return null;
          final path = Path()..moveTo(pts.first.dx, pts.first.dy);
          for (final pt in pts.skip(1)) {
            path.lineTo(pt.dx, pt.dy);
          }
          if (e.type == 'polygon') path.close();
          return path;
        }
      case 'arc':
        {
          // kąty w stopniach; 0° = w prawo, wartości dodatnie = zgodnie z ruchem wskazówek zegara
          final c = Offset(e.number('cx'), e.number('cy'));
          final r = e.number('r', 30);
          final start = e.number('startAngle') * math.pi / 180;
          final sweep = e.number('sweepAngle', 90) * math.pi / 180;
          final path = Path();
          if (e.flag('sector')) {
            path.moveTo(c.dx, c.dy);
            path.arcTo(Rect.fromCircle(center: c, radius: r), start, sweep, false);
            path.close();
          } else {
            path.addArc(Rect.fromCircle(center: c, radius: r), start, sweep);
          }
          return path;
        }
      case 'path':
        return _parsePath(e.string('d'));
    }
    return null;
  }

  /// Minimalny parser ścieżek: tylko bezwzględne M, L, Q, C, Z (jak w SVG).
  Path? _parsePath(String d) {
    final t = RegExp(r'[MLQCZ]|-?\d+\.?\d*|-?\.\d+').allMatches(d.toUpperCase()).map((m) => m[0]!).toList();
    final path = Path();
    var i = 0;
    var cmd = '';
    double n() => double.parse(t[i++]);
    try {
      while (i < t.length) {
        if (RegExp(r'[A-Z]').hasMatch(t[i])) cmd = t[i++];
        switch (cmd) {
          case 'M':
            path.moveTo(n(), n());
            cmd = 'L';
            break;
          case 'L':
            path.lineTo(n(), n());
            break;
          case 'Q':
            path.quadraticBezierTo(n(), n(), n(), n());
            break;
          case 'C':
            path.cubicTo(n(), n(), n(), n(), n(), n());
            break;
          case 'Z':
            path.close();
            cmd = '';
            break;
          default:
            return null;
        }
      }
    } catch (_) {
      return null;
    }
    return path;
  }

  // ------------------------------- tekst ------------------------------------

  _Drawable? _text(SceneElement e, _Props p) {
    final txt = e.string('text');
    if (txt.isEmpty) return null;
    final tb = _textBox(
      txt,
      Offset(e.number('x'), e.number('y')),
      size: e.number('size', 16).clamp(4.0, 200.0).toDouble(),
      color: e.color('color') ?? const Color(0xFF212121),
      anchor: e.string('anchor', 'start'),
      bold: e.flag('bold'),
      italic: e.flag('italic'),
      reveal: p.reveal,
      maxWidth: e.data['maxWidth'] == null ? null : e.number('maxWidth', 300),
    );
    return _Drawable(tb.rect, tb.paint);
  }

  // ------------------------------- wykres -----------------------------------

  _Drawable? _graph(SceneElement e, _Props p) {
    final r = Rect.fromLTWH(e.number('x'), e.number('y'), e.number('w', 300), e.number('h', 200));
    final xMin = e.number('xMin', -10), xMax = e.number('xMax', 10);
    final yMin = e.number('yMin', -10), yMax = e.number('yMax', 10);
    if (xMax <= xMin || yMax <= yMin || r.width <= 0 || r.height <= 0) return null;

    double sx(double v) => r.left + (v - xMin) / (xMax - xMin) * r.width;
    double sy(double v) => r.bottom - (v - yMin) / (yMax - yMin) * r.height;

    var xs = e.number('xStep', _niceStep(xMax - xMin));
    var ys = e.number('yStep', _niceStep(yMax - yMin));
    if (xs <= 0 || (xMax - xMin) / xs > 100) xs = _niceStep(xMax - xMin);
    if (ys <= 0 || (yMax - yMin) / ys > 100) ys = _niceStep(yMax - yMin);

    final ls = e.number('fontSize', 11);
    const labelColor = Color(0xFF616161);
    final ax = sx(math.max(xMin, math.min(xMax, 0.0)));
    final ay = sy(math.max(yMin, math.min(yMax, 0.0)));

    return _Drawable(r.inflate(24), (canvas) {
      final bg = e.color('background');
      if (bg != null) canvas.drawRect(r, Paint()..color = bg);

      canvas.save();
      canvas.clipRect(r);

      if (e.flag('grid', true)) {
        final gp = Paint()
          ..color = const Color(0xFFE0E0E0)
          ..strokeWidth = 1;
        for (var i = (xMin / xs).ceil(); i * xs <= xMax + 1e-9; i++) {
          final x = sx(i * xs);
          canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), gp);
        }
        for (var i = (yMin / ys).ceil(); i * ys <= yMax + 1e-9; i++) {
          final y = sy(i * ys);
          canvas.drawLine(Offset(r.left, y), Offset(r.right, y), gp);
        }
      }
      final axp = Paint()
        ..color = const Color(0xFF424242)
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(r.left, ay), Offset(r.right, ay), axp);
      canvas.drawLine(Offset(ax, r.top), Offset(ax, r.bottom), axp);

      // odcinki w układzie współrzędnych wykresu (np. styczne, asymptoty)
      for (final l in e.maps('lines')) {
        final path = Path()
          ..moveTo(sx(asNum(l['x1']) ?? 0), sy(asNum(l['y1']) ?? 0))
          ..lineTo(sx(asNum(l['x2']) ?? 0), sy(asNum(l['y2']) ?? 0));
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = asNum(l['width']) ?? 2
          ..color = (parseColor(l['color']) ?? const Color(0xFFE53935)).withValues(alpha: p.draw);
        canvas.drawPath(l['dashed'] == true ? _dash(path, 6, 4) : path, paint);
      }

      // funkcje
      for (final f in e.maps('functions')) {
        final ex = Expr.tryParse(f['expr']?.toString() ?? '');
        if (ex == null) continue;
        final from = asNum(f['from']) ?? xMin;
        final to = asNum(f['to']) ?? xMax;
        final path = Path();
        var pen = false;
        double lastY = 0;
        const steps = 300;
        for (var i = 0; i <= steps; i++) {
          final x = from + (to - from) * i / steps;
          final y = ex.eval(x);
          if (!y.isFinite) {
            pen = false;
            continue;
          }
          final px = sx(x);
          final py = math.max(-1e5, math.min(1e5, sy(y)));
          if (pen && (py - lastY).abs() > r.height * 1.5) pen = false; // asymptota
          if (!pen) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
          pen = true;
          lastY = py;
        }
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = asNum(f['width']) ?? 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = parseColor(f['color']) ?? const Color(0xFF1E88E5);
        canvas.drawPath(p.draw >= 1 ? path : _partial(path, p.draw), paint);
      }
      canvas.restore();

      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFBDBDBD),
      );

      // opisy osi
      for (var i = (xMin / xs).ceil(); i * xs <= xMax + 1e-9; i++) {
        final v = i * xs;
        _textBox(_fmt(v), Offset(sx(v), ay + ls), size: ls, color: labelColor, anchor: 'middle').paint(canvas);
      }
      for (var i = (yMin / ys).ceil(); i * ys <= yMax + 1e-9; i++) {
        final v = i * ys;
        if (v.abs() < 1e-9) continue;
        _textBox(_fmt(v), Offset(ax - 5, sy(v)), size: ls, color: labelColor, anchor: 'end').paint(canvas);
      }
      final xl = e.string('xLabel');
      if (xl.isNotEmpty) {
        _textBox(xl, Offset(r.right, ay - ls - 2), size: ls + 1, color: labelColor, anchor: 'end', italic: true)
            .paint(canvas);
      }
      final yl = e.string('yLabel');
      if (yl.isNotEmpty) {
        _textBox(yl, Offset(ax + 6, r.top + ls), size: ls + 1, color: labelColor, italic: true).paint(canvas);
      }

      // punkty
      for (final pt in e.maps('points')) {
        final x = asNum(pt['x']), y = asNum(pt['y']);
        if (x == null || y == null) continue;
        final c = (parseColor(pt['color']) ?? const Color(0xFFE53935)).withValues(alpha: p.draw);
        final o = Offset(sx(x), sy(y));
        canvas.drawCircle(o, asNum(pt['r']) ?? 4.5, Paint()..color = c);
        final label = pt['label']?.toString() ?? '';
        if (label.isNotEmpty) {
          _textBox(label, o + const Offset(8, -10), size: ls + 1, color: c).paint(canvas);
        }
      }
    });
  }

  double _niceStep(double range) {
    final raw = range / 8;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final n = raw / mag;
    return (n < 1.5 ? 1 : n < 3.5 ? 2 : n < 7.5 ? 5 : 10) * mag;
  }

  String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  // ------------------------- narzędzia do ścieżek ---------------------------

  Path _partial(Path path, double fraction) {
    final out = Path();
    final metrics = path.computeMetrics().toList();
    final total = metrics.fold<double>(0, (a, m) => a + m.length);
    var remain = total * fraction;
    for (final m in metrics) {
      if (remain <= 0) break;
      final len = math.min(remain, m.length);
      out.addPath(m.extractPath(0, len), Offset.zero);
      remain -= len;
    }
    return out;
  }

  Path _dash(Path src, double dash, double gap) {
    final out = Path();
    for (final m in src.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        out.addPath(m.extractPath(d, math.min(d + dash, m.length)), Offset.zero);
        d += dash + gap;
      }
    }
    return out;
  }

  void _arrowHead(Canvas canvas, Path path, Color color, double sw) {
    final ms = path.computeMetrics().toList();
    if (ms.isEmpty) return;
    final m = ms.last;
    if (m.length < 1) return;
    final t = m.getTangentForOffset(m.length);
    if (t == null) return;
    final size = math.max(10.0, sw * 4);
    final a = math.atan2(t.vector.dy, t.vector.dx);
    final tip = t.position;
    final p1 = tip + Offset(math.cos(a + math.pi - 0.4), math.sin(a + math.pi - 0.4)) * size;
    final p2 = tip + Offset(math.cos(a + math.pi + 0.4), math.sin(a + math.pi + 0.4)) * size;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close(),
      Paint()
        ..style = PaintingStyle.fill
        ..color = color,
    );
  }
}

// ---------------------------------------------------------------------------

class _Props {
  _Props(Map<String, double> m)
      : opacity = (m['opacity'] ?? 1.0).clamp(0.0, 1.0).toDouble(),
        dx = m['dx'] ?? 0.0,
        dy = m['dy'] ?? 0.0,
        rotation = m['rotation'] ?? 0.0,
        scale = (m['scale'] ?? 1.0).clamp(0.001, 20.0).toDouble(),
        scaleX = (m['scaleX'] ?? 1.0).clamp(0.001, 20.0).toDouble(),
        scaleY = (m['scaleY'] ?? 1.0).clamp(0.001, 20.0).toDouble(),
        draw = (m['draw'] ?? 1.0).clamp(0.0, 1.0).toDouble(),
        reveal = (m['reveal'] ?? 1.0).clamp(0.0, 1.0).toDouble();

  final double opacity, dx, dy, rotation, scale, scaleX, scaleY, draw, reveal;
}

class _Node {
  _Node(this.e, this.p);
  final SceneElement e;
  final _Props p;
}

class _Drawable {
  _Drawable(this.bounds, this.draw);
  final Rect bounds;
  final void Function(Canvas) draw;
}

class _TextBox {
  _TextBox(this.rect, this.tp, this.off);
  final Rect rect;
  final TextPainter tp;
  final Offset off;
  void paint(Canvas c) => tp.paint(c, off);
}

/// [at] to punkt zakotwiczenia: x zależnie od [anchor] (start/middle/end), y = środek linii.
_TextBox _textBox(
  String text,
  Offset at, {
  double size = 16,
  Color color = const Color(0xFF212121),
  String anchor = 'start',
  bool bold = false,
  bool italic = false,
  double reveal = 1,
  double? maxWidth,
}) {
  final style = TextStyle(
    color: color,
    fontSize: size,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    height: 1.25,
  );
  final align = anchor == 'middle'
      ? TextAlign.center
      : anchor == 'end'
          ? TextAlign.right
          : TextAlign.left;
  final full = TextPainter(
    text: TextSpan(text: text, style: style),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth ?? double.infinity);
  final w = full.width, h = full.height;
  final dx = anchor == 'middle'
      ? -w / 2
      : anchor == 'end'
          ? -w
          : 0.0;
  final off = Offset(at.dx + dx, at.dy - h / 2);
  var tp = full;
  if (reveal < 1) {
    final n = math.max(0, math.min(text.length, (text.length * reveal).floor()));
    tp = TextPainter(
      text: TextSpan(text: text.substring(0, n), style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: w, maxWidth: w);
  }
  return _TextBox(Rect.fromLTWH(off.dx, off.dy, w, h), tp, off);
}
