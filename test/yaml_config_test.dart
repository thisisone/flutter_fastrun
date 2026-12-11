import 'dart:convert';
import 'dart:io';

import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:fastrun/yaml_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late ConfigStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fastrun_yaml');
    store = ConfigStore()
      ..file = File('${dir.path}\\config.yaml')
      ..memoFile = File('${dir.path}\\memo.md');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('까다로운 문자열도 저장한 그대로 다시 읽힌다', () {
    const tricky = [
      'yes', 'no', 'true', 'null', '~', '123', '1.0', '0x10', '- a', '# 주석 아님', 'a: b', 'a #b', ' 앞 공백', '뒤 공백 ',
      "'따옴표'", '"큰따옴표"', '[1, 2]', '{a}', '%USERPROFILE%\\Downloads', '@at', '`back`', '*star', '&amp', '!tag', '|', '>',
      'https://gemini.google.com/app?hl=ko', 'C:\\Program Files\\x.exe', 'cd /d D:\\x\ngit status', '첫 줄\n\n셋째 줄',
      '  들여쓴\n  여러 줄', '끝에 줄바꿈\n', '\t탭', '',
    ];
    final data = <String, dynamic>{
      'commands': [
        for (final s in tricky) {'name': s, 'target': s},
      ],
      'list': ['a,b', 'control'],
      'pos': [10, -20],
    };
    final back = parseYamlMap(toYaml(data));
    expect(back, data);
  });

  test('저장하면 주석이 붙은 읽기 쉬운 YAML, 다시 읽으면 같은 설정', () async {
    final config = AppConfig(commands: [
      Command(name: '메모장', type: CommandType.open, target: 'notepad.exe', keywords: 'memo'),
      Command(name: 'Git', type: CommandType.shell, target: 'cd /d D:\\x\ngit status', runCount: 3),
    ])
      ..windowPos = (x: 10, y: 20);
    await store.save(config);
    final text = store.file.readAsStringSync();
    expect(text, startsWith('# FastRun 설정 파일'));
    expect(text, contains('  - name: 메모장\n    type: open\n    target: notepad.exe\n'));
    expect(text, contains('    target: |-\n      cd /d D:\\x\n      git status\n'));
    expect(text, isNot(contains('windowPos')), reason: '창 위치·실행 횟수는 usage.json 에');
    expect(text, isNot(contains('runCount')));

    final back = await store.read();
    expect(back.commands.map((c) => c.toJson()), config.commands.map((c) => c.toJson()));
  });

  test('직접 쓴 짧은 YAML 도 읽고, 빠진 id 를 채워 저장한다', () async {
    store.file.writeAsStringSync('''
commands:
  - name: 메모장
    target: notepad.exe
  - name: IP 확인
    type: shell
    target: |
      ipconfig
      pause
  - name: 숫자
    target: 123
''');
    final config = await store.read();
    expect(config.commands.map((c) => c.name), ['메모장', 'IP 확인', '숫자']);
    expect(config.commands[0].type, CommandType.open);
    expect(config.commands[1].target, 'ipconfig\npause\n');
    expect(config.commands[2].target, '123');
    expect(config.commands.every((c) => c.id.isNotEmpty), isTrue);
    expect(store.file.readAsStringSync(), contains('id: '), reason: '새 id 를 파일에도 적는다');
  });

  test('config.yaml 이 없고 예전 config.json 이 있으면 옮겨 온다 (json 은 남김)', () async {
    final old = AppConfig(commands: [Command(name: '계산기', type: CommandType.open, target: 'calc')])..showWelcome = false;
    // 예전 config.json 에는 실행 기록·창 위치도 함께 들어 있었다.
    final oldJson = old.toJson()
      ..['openCount'] = 12
      ..['windowPos'] = [7, 8];
    ((oldJson['commands'] as List).single as Map<String, dynamic>)['runCount'] = 5;
    final json = File('${dir.path}\\config.json')..writeAsStringSync(jsonEncode(oldJson));

    final config = await store.load();
    expect(config.commands.single.name, '계산기');
    expect(config.showWelcome, isFalse);
    expect(config.commands.single.runCount, 5, reason: '실행 기록은 usage.json 으로 옮겨진다');
    expect(config.openCount, 12);
    expect(config.windowPos, (x: 7, y: 8));
    expect(store.usageFile.existsSync(), isTrue);
    expect(store.file.existsSync(), isTrue);
    expect(json.existsSync(), isTrue);
  });

  test('형식이 틀리면 알 수 있는 예외', () async {
    store.file.writeAsStringSync('- 목록만\n');
    await expectLater(store.read(), throwsA(isA<FormatException>()));
  });
}
