import 'package:fastrun/models.dart';
import 'package:fastrun/runner.dart';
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

  test('경로·URL 검색은 옵션으로 끌 수 있다 (이름·별칭만)', () {
    expect(names('daum'), ['다음 웹사이트']); // 기본: URL 에서 찾음
    expect(searchCommands(commands, 'daum', includeTargets: false), isEmpty);
    // 이름·별칭은 그대로 찾는다
    expect(searchCommands(commands, 'calc', includeTargets: false).map((c) => c.name), ['계산기']);
    expect(searchCommands(commands, '다음', includeTargets: false).map((c) => c.name), ['다음 웹사이트']);
  });

  test('설정 기본값은 켜짐, 저장·불러오기 유지', () {
    expect(AppConfig().searchTargets, isTrue);
    expect(AppConfig.fromJson({}).searchTargets, isTrue);
    final off = AppConfig()..searchTargets = false;
    expect(AppConfig.fromJson(off.toJson()).searchTargets, isFalse);
  });

  test('없앤 백그라운드 실행(shellHidden)은 콘솔 창 실행으로 읽는다', () {
    expect(CommandType.parse('shellHidden'), CommandType.shell);
    expect(CommandType.parse('shell'), CommandType.shell);
    expect(CommandType.parse('모름'), CommandType.open);
  });

  test('여러 줄로 쓴 명령은 공백 하나로 이어 한 줄로 실행한다', () {
    expect(CommandRunner.joinCommandLines('npm run build\n  --prefix D:\\app  \r\n\n'), r'npm run build --prefix D:\app');
    expect(CommandRunner.joinCommandLines('ipconfig'), 'ipconfig');
    expect(CommandRunner.joinCommandLines(' \n '), '');
  });
}
