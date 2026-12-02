import 'dart:convert';
import 'dart:ui' show Color, Offset;

import 'package:flutter/animation.dart' show Curve, Curves;

// ---------------------------------------------------------------------------
// Pomocnicze funkcje odporne na "brudny" JSON z modelu
// ---------------------------------------------------------------------------

double? asNum(Object? v) {
  if (v is num && v.isFinite) return v.toDouble();
  if (v is String) {
    final d = double.tryParse(v);
    if (d != null && d.isFinite) return d;
  }
  return null;
}

/// Obsługuje #RGB, #RRGGBB, #RRGGBBAA oraz kilka nazw. "none"/"transparent" → null.
Color? parseColor(Object? v) {
  if (v is! String) return null;
  final s = v.trim().toLowerCase();
  const names = <String, int>{
    'black': 0xFF212121,
    'white': 0xFFFFFFFF,
    'red': 0xFFE53935,
    'green': 0xFF43A047,
    'blue': 0xFF1E88E5,
    'orange': 0xFFFB8C00,
    'yellow': 0xFFFDD835,
    'purple': 0xFF8E24AA,
    'pink': 0xFFD81B60,
    'teal': 0xFF00897B,
    'brown': 0xFF6D4C41,
    'gray': 0xFF757575,
    'grey': 0xFF757575,
  };
  if (names.containsKey(s)) return Color(names[s]!);
  if (!s.startsWith('#')) return null;
  var h = s.substring(1);
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  final n = int.tryParse(h, radix: 16);
  if (n == null) return null;
  if (h.length == 6) return Color(0xFF000000 | n);
  if (h.length == 8) return Color(((n & 0xFF) << 24) | (n >> 8)); // RRGGBBAA → AARRGGBB
  return null;
}

// ---------------------------------------------------------------------------
// Element sceny – cienka otoczka na mapę JSON z typowanymi getterami
// ---------------------------------------------------------------------------

class SceneElement {
  SceneElement(this.type, this.id, this.data);
  final String type;
  final String id;
  final Map<String, dynamic> data;

  double number(String k, [double def = 0]) => asNum(data[k]) ?? def;
  String string(String k, [String def = '']) {
    final v = data[k];
    return v == null ? def : v.toString();
  }

  bool flag(String k, [bool def = false]) {
    final v = data[k];
    return v is bool ? v : def;
  }

  Color? color(String k) => parseColor(data[k]);

  List<Offset> points(String k) {
    final v = data[k];
    if (v is! List) return const [];
    final out = <Offset>[];
    for (final p in v) {
      if (p is List && p.length >= 2) {
        final x = asNum(p[0]), y = asNum(p[1]);
        if (x != null && y != null) out.add(Offset(x, y));
      }
    }
    return out;
  }

  List<Map<String, dynamic>> maps(String k) {
    final v = data[k];
    if (v is! List) return const [];
    return [
      for (final m in v)
        if (m is Map) m.cast<String, dynamic>()
    ];
  }
}

// ---------------------------------------------------------------------------
// Animacja: ścieżki (tracks) z klatkami kluczowymi
// ---------------------------------------------------------------------------

const _animProps = {'opacity', 'dx', 'dy', 'rotation', 'scale', 'scaleX', 'scaleY', 'draw', 'reveal'};

Curve _curveByName(String? n) {
  switch (n) {
    case 'easeIn':
      return Curves.easeIn;
    case 'easeOut':
      return Curves.easeOut;
    case 'easeInOut':
      return Curves.easeInOut;
    case 'bounce':
      return Curves.bounceOut;
    case 'elastic':
      return Curves.elasticOut;
    default:
      return Curves.linear;
  }
}

class Keyframe {
  Keyframe(this.t, this.v, this.curve);
  final double t;
  final double v;
  final Curve curve;
}

class Track {
  Track(this.target, this.property, this.keys);
  final String target;
  final String property;
  final List<Keyframe> keys; // posortowane po t, niepuste

  double at(double t) {
    if (t <= keys.first.t) return keys.first.v;
    if (t >= keys.last.t) return keys.last.v;
    for (var i = 0; i < keys.length - 1; i++) {
      final a = keys[i], b = keys[i + 1];
      if (t >= a.t && t <= b.t) {
        final span = b.t - a.t;
        final l = span <= 0 ? 1.0 : ((t - a.t) / span).clamp(0.0, 1.0).toDouble();
        return a.v + (b.v - a.v) * b.curve.transform(l);
      }
    }
    return keys.last.v;
  }
}

class SceneAnimation {
  SceneAnimation(this.duration, this.loop, this.tracks) : _byTarget = _group(tracks);

  final double duration; // sekundy
  final bool loop;
  final List<Track> tracks;
  final Map<String, List<Track>> _byTarget;

  static Map<String, List<Track>> _group(List<Track> tracks) {
    final m = <String, List<Track>>{};
    for (final t in tracks) {
      (m[t.target] ??= []).add(t);
    }
    return m;
  }

  factory SceneAnimation.fromJson(Map<String, dynamic> j) {
    final duration = (asNum(j['duration']) ?? 5).clamp(0.5, 120.0).toDouble();
    final tracks = <Track>[];
    final raw = j['tracks'];
    if (raw is List) {
      for (final t in raw) {
        if (t is! Map) continue;
        final target = t['target']?.toString();
        final prop = t['property']?.toString();
        final kfs = t['keyframes'];
        if (target == null || prop == null || !_animProps.contains(prop) || kfs is! List) {
          continue;
        }
        final keys = <Keyframe>[];
        for (final k in kfs) {
          if (k is! Map) continue;
          final tt = asNum(k['t']), vv = asNum(k['v']);
          if (tt == null || vv == null) continue;
          keys.add(Keyframe(tt, vv, _curveByName(k['curve']?.toString())));
        }
        if (keys.isEmpty) continue;
        keys.sort((a, b) => a.t.compareTo(b.t));
        tracks.add(Track(target, prop, keys));
      }
    }
    return SceneAnimation(duration, j['loop'] == true, tracks);
  }

  /// Wartości animowanych właściwości elementu [id] w czasie [t] (sekundy).
  Map<String, double> valuesFor(String id, double t) {
    final out = <String, double>{};
    for (final tr in _byTarget[id] ?? const <Track>[]) {
      out[tr.property] = tr.at(t);
    }
    return out;
  }
}

// ---------------------------------------------------------------------------
// Scena
// ---------------------------------------------------------------------------

class Scene {
  Scene({
    required this.width,
    required this.height,
    required this.background,
    required this.elements,
    this.animation,
  });

  final double width;
  final double height;
  final Color background;
  final List<SceneElement> elements;
  final SceneAnimation? animation;

  /// Przyjmuje Map albo String z JSON-em (także owinięty w ```json ... ```).
  /// Zwraca null, jeśli JSON jest nie do użycia – wtedy warto poprosić model o poprawkę.
  static Scene? tryParse(Object? json) {
    if (json is Scene) return json; // gotowy obiekt (np. z DonutLogo.toScene) przechodzi bez zmian
    try {
      var v = json;
      if (v is String) {
        var s = v.trim();
        if (s.startsWith('```')) {
          s = s.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '').replaceFirst(RegExp(r'```\s*$'), '');
        }
        v = jsonDecode(s);
      }
      if (v is! Map) return null;
      final j = v.cast<String, dynamic>();
      final raw = j['elements'];
      if (raw is! List) return null;

      final els = <SceneElement>[];
      for (var i = 0; i < raw.length && els.length < 500; i++) {
        final m = raw[i];
        if (m is! Map) continue;
        final d = m.cast<String, dynamic>();
        final type = d['type'];
        if (type is! String) continue;
        els.add(SceneElement(type, d['id']?.toString() ?? '_$i', d));
      }

      final a = j['animation'];
      return Scene(
        width: (asNum(j['width']) ?? 400).clamp(1.0, 4000.0).toDouble(),
        height: (asNum(j['height']) ?? 300).clamp(1.0, 4000.0).toDouble(),
        background: parseColor(j['background']) ?? const Color(0xFFFFFFFF),
        elements: els,
        animation: a is Map ? SceneAnimation.fromJson(a.cast<String, dynamic>()) : null,
      );
    } catch (_) {
      return null;
    }
  }
}
