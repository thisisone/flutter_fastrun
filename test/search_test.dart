import 'package:fastrun/models.dart';
import 'package:fastrun/search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final commands = [
    Command(name: '다운로드 폴더', type: CommandType.open, target: r'%USERPROFILE%\Downloads'),
    Command(name: '문서 폴더', type: CommandType.open, target: r'%USERPROFILE%\Documents'),
    Command(name: '다음 웹사이트', type: CommandType.open, target: 'https://daum.net'),
    Command(name: '계산기', type: CommandType.open, target: 'calc.exe', keywords: 'calc'),
  ];

  List<String> names(String q) => searchCommands(commands, q).map((c) => c.name).toList();

  test('단어 하나는 기존처럼 검색', () {
    expect(names('다'), containsAll(['다운로드 폴더', '다음 웹사이트']));
    expect(names('폴'), containsAll(['다운로드 폴더', '문서 폴더']));
  });

  test('공백으로 나눈 단어는 모두 포함된 항목만 (AND)', () {
    expect(names('다 폴'), ['다운로드 폴더']);
    expect(names('폴 다'), ['다운로드 폴더']);
    expect(names('  다   폴  '), ['다운로드 폴더']);
  });

  test('하나라도 안 맞으면 제외', () {
    expect(names('다 계'), isEmpty);
  });

  test('별칭과 섞어서 검색', () {
    expect(names('계산 calc'), ['계산기']);
  });
}
