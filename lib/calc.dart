/// '=' 뒤 수식 계산기: 사칙연산(+ - * /), 괄호, 단항 부호, 소수.
/// 숫자 안의 콤마(1,234)와 ×, ÷ 기호도 받아준다.
library;

class CalcException implements Exception {
  const CalcException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 수식을 계산한다. 잘못된 수식이면 [CalcException].
double evaluate(String input) => _Parser(input).parse();

class _Parser {
  _Parser(String input)
      : _s = input
            .replaceAll(',', '')
            .replaceAll('×', '*')
            .replaceAll('÷', '/')
            .replaceAll(RegExp(r'\s+'), '');

  final String _s;
  int _i = 0;

  double parse() {
    if (_s.isEmpty) throw const CalcException('수식을 입력하세요');
    final v = _expr();
    if (_i < _s.length) throw CalcException("'${_s[_i]}' 를 해석할 수 없습니다");
    if (v.isNaN || v.isInfinite) throw const CalcException('계산할 수 없는 값입니다');
    return v;
  }

  bool _eat(String ch) {
    if (_i < _s.length && _s[_i] == ch) {
      _i++;
      return true;
    }
    return false;
  }

  // expr := term (('+' | '-') term)*
  double _expr() {
    var v = _term();
    while (true) {
      if (_eat('+')) {
        v += _term();
      } else if (_eat('-')) {
        v -= _term();
      } else {
        return v;
      }
    }
  }

  // term := factor (('*' | '/') factor)*
  double _term() {
    var v = _factor();
    while (true) {
      if (_eat('*')) {
        v *= _factor();
      } else if (_eat('/')) {
        final d = _factor();
        if (d == 0) throw const CalcException('0으로 나눌 수 없습니다');
        v /= d;
      } else {
        return v;
      }
    }
  }

  // factor := ('+' | '-') factor | '(' expr ')' | number
  double _factor() {
    if (_eat('+')) return _factor();
    if (_eat('-')) return -_factor();
    if (_eat('(')) {
      final v = _expr();
      if (!_eat(')')) throw const CalcException("닫는 괄호 ')' 가 없습니다");
      return v;
    }
    final start = _i;
    while (_i < _s.length && RegExp(r'[0-9.]').hasMatch(_s[_i])) {
      _i++;
    }
    if (start == _i) {
      throw CalcException(_i >= _s.length ? '수식이 끝나지 않았습니다' : "'${_s[_i]}' 를 해석할 수 없습니다");
    }
    final v = double.tryParse(_s.substring(start, _i));
    if (v == null) throw CalcException("'${_s.substring(start, _i)}' 는 숫자가 아닙니다");
    return v;
  }
}

/// 계산 결과를 일반 숫자 문자열로. 부동소수 오차(0.1+0.2)는 소수 10자리에서 정리.
String formatPlain(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toStringAsFixed(0).replaceFirst(RegExp(r'^-0$'), '0');
  if (v.abs() >= 1e15) return v.toString();
  var s = v.toStringAsFixed(10);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s == '-0' ? '0' : s;
}

/// 세 자리마다 콤마: 1234567.5 -> 1,234,567.5
String formatWithCommas(double v) {
  final plain = formatPlain(v);
  if (plain.contains('e')) return plain;
  final negative = plain.startsWith('-');
  final body = negative ? plain.substring(1) : plain;
  final dot = body.indexOf('.');
  final intPart = dot < 0 ? body : body.substring(0, dot);
  final frac = dot < 0 ? '' : body.substring(dot);
  final grouped = intPart.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${negative ? '-' : ''}$grouped$frac';
}
