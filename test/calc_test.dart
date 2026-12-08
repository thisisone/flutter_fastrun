import 'package:fastrun/calc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String calc(String s) => formatPlain(evaluate(s));

  test('사칙연산과 우선순위', () {
    expect(calc('1+2*3'), '7');
    expect(calc('10-4/2'), '8');
    expect(calc('7/2'), '3.5');
    expect(calc('2*3-4*5'), '-14');
  });

  test('괄호와 단항 부호', () {
    expect(calc('(1+2)*3'), '9');
    expect(calc('-(2+3)*2'), '-10');
    expect(calc('((2))'), '2');
    expect(calc('3*-2'), '-6');
  });

  test('공백, 콤마, ×÷ 허용', () {
    expect(calc(' 1,000 × 3 ÷ 2 '), '1500');
  });

  test('부동소수 오차 정리', () {
    expect(calc('0.1+0.2'), '0.3');
    expect(calc('1/3'), '0.3333333333');
  });

  test('잘못된 수식', () {
    expect(() => evaluate(''), throwsA(isA<CalcException>()));
    expect(() => evaluate('1+'), throwsA(isA<CalcException>()));
    expect(() => evaluate('(1+2'), throwsA(isA<CalcException>()));
    expect(() => evaluate('1/0'), throwsA(isA<CalcException>()));
    expect(() => evaluate('2a'), throwsA(isA<CalcException>()));
  });

  test('콤마 표기', () {
    expect(formatWithCommas(1234567), '1,234,567');
    expect(formatWithCommas(1234567.5), '1,234,567.5');
    expect(formatWithCommas(-1234.25), '-1,234.25');
    expect(formatWithCommas(999), '999');
    expect(formatWithCommas(0), '0');
  });
}
