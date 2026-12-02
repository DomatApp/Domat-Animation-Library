import 'dart:math' as math;

/// Bezpieczny parser wyrażeń matematycznych zmiennej `x`, np. "2x^2 - 3x + 1",
/// "sin(x)/x", "sqrt(x)", "abs(x-2)". Nie używa eval – buduje domknięcia.
class Expr {
  Expr._(this._fn);
  final double Function(double) _fn;

  double eval(double x) => _fn(x);

  /// Zwraca null, jeśli wyrażenie jest niepoprawne.
  static Expr? tryParse(String src) {
    try {
      return Expr._(_Parser(src).parse());
    } catch (_) {
      return null;
    }
  }
}

typedef _F = double Function(double);

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  _F parse() {
    final f = _expr();
    _ws();
    if (i < s.length) throw const FormatException('unexpected character');
    return f;
  }

  void _ws() {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
  }

  bool _eat(String c) {
    _ws();
    if (i < s.length && s[i] == c) {
      i++;
      return true;
    }
    return false;
  }

  bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
  bool _isAlpha(String c) {
    final u = c.toLowerCase().codeUnitAt(0);
    return u >= 97 && u <= 122;
  }

  _F _expr() {
    var l = _term();
    while (true) {
      if (_eat('+')) {
        final a = l, b = _term();
        l = (x) => a(x) + b(x);
      } else if (_eat('-')) {
        final a = l, b = _term();
        l = (x) => a(x) - b(x);
      } else {
        return l;
      }
    }
  }

  _F _term() {
    var l = _unary();
    while (true) {
      _ws();
      if (_eat('*')) {
        final a = l, b = _unary();
        l = (x) => a(x) * b(x);
      } else if (_eat('/')) {
        final a = l, b = _unary();
        l = (x) => a(x) / b(x);
      } else if (i < s.length &&
          (s[i] == '(' || s[i] == '.' || _isDigit(s[i]) || _isAlpha(s[i]))) {
        // mnożenie domyślne: 2x, 3(x+1), x sin(x)
        final a = l, b = _unary();
        l = (x) => a(x) * b(x);
      } else {
        return l;
      }
    }
  }

  _F _unary() {
    if (_eat('-')) {
      final f = _unary();
      return (x) => -f(x);
    }
    if (_eat('+')) return _unary();
    return _power();
  }

  _F _power() {
    final b = _primary();
    if (_eat('^')) {
      final e = _unary();
      return (x) => math.pow(b(x), e(x)).toDouble();
    }
    return b;
  }

  _F _primary() {
    _ws();
    if (i >= s.length) throw const FormatException('unexpected end');
    if (_eat('(')) {
      final f = _expr();
      if (!_eat(')')) throw const FormatException('missing )');
      return f;
    }
    final c = s[i];
    if (_isDigit(c) || c == '.') {
      final start = i;
      while (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
        i++;
      }
      final v = double.parse(s.substring(start, i));
      return (_) => v;
    }
    if (_isAlpha(c)) {
      final start = i;
      while (i < s.length && _isAlpha(s[i])) {
        i++;
      }
      final name = s.substring(start, i).toLowerCase();
      if (_eat('(')) {
        final arg = _expr();
        if (!_eat(')')) throw const FormatException('missing )');
        final fn = _functions[name];
        if (fn == null) throw FormatException('unknown function $name');
        return (x) => fn(arg(x));
      }
      switch (name) {
        case 'x':
          return (x) => x;
        case 'pi':
          return (_) => math.pi;
        case 'e':
          return (_) => math.e;
      }
      throw FormatException('unknown identifier $name');
    }
    throw FormatException('unexpected "$c"');
  }

  static final Map<String, double Function(double)> _functions = {
    'sin': math.sin,
    'cos': math.cos,
    'tan': math.tan,
    'asin': math.asin,
    'acos': math.acos,
    'atan': math.atan,
    'sqrt': math.sqrt,
    'abs': (v) => v.abs(),
    'ln': math.log,
    'log': (v) => math.log(v) / math.ln10,
    'exp': math.exp,
    'floor': (v) => v.floorToDouble(),
    'ceil': (v) => v.ceilToDouble(),
  };
}
