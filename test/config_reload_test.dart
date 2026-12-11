import 'dart:io';

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:fastrun/yaml_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late ConfigStore store;
  late AppController c;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('fastrun_reload');
    store = ConfigStore()
      ..file = File('${dir.path}/config.yaml')
      ..memoFile = File('${dir.path}/memo.md');
    final config = AppConfig(commands: [Command(name: '메모장', type: CommandType.open, target: 'notepad')]);
    await store.save(config);
    c = AppController(store, config)..hotKey = AppController.defaultHotKey;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  void writeByHand(Map<String, dynamic> json) => store.file.writeAsStringSync(toYaml(json));

  test('직접 고친 명령어가 반영된다', () async {
    final json = c.config.toJson();
    (json['commands'] as List).add(
        Command(name: '계산기', type: CommandType.open, target: 'calc').toJson());
    json['showWelcome'] = false;
    writeByHand(json);

    var notified = false;
    c.addListener(() => notified = true);
    final msg = await c.reloadConfig();

    expect(c.config.commands.map((x) => x.name), ['메모장', '계산기']);
    expect(c.config.showWelcome, isFalse);
    expect(msg, contains('2개'));
    expect(notified, isTrue);
  });

  test('형식이 틀리면 지금 설정을 그대로 두고 파일도 건드리지 않는다', () async {
    store.file.writeAsStringSync('{ "commands": [ ');
    final before = c.config;

    await expectLater(c.reloadConfig(), throwsA(isA<ConfigReloadException>()));
    expect(c.config, same(before));
    expect(store.file.readAsStringSync(), '{ "commands": [ ', reason: '고치던 파일을 기본값으로 덮어쓰지 않는다');
  });

  test('파일이 없으면 알려준다', () async {
    store.file.deleteSync();
    await expectLater(
      c.reloadConfig(),
      throwsA(isA<ConfigReloadException>().having((e) => e.message, 'message', contains('없습니다'))),
    );
  });

  test('창 연 횟수는 바로 쓰지 않고 모았다가 usage.json 에 쓴다. config.yaml 은 건드리지 않는다', () async {
    final yamlBefore = store.file.readAsStringSync();
    c.countOpen();
    c.countOpen();
    expect(c.config.openCount, 2);
    expect(store.usageFile.existsSync(), isFalse, reason: '아직 저장 전 (몇 초 모은다)');

    await c.flushUsage();
    expect(store.file.readAsStringSync(), yamlBefore);
    final back = await store.read();
    expect(back.openCount, 2);
    expect(back.openCountSince, isNotNull);
  });

  test('직접 고치는 중인 config.yaml 은 횟수 저장이 덮어쓰지 않고, 다시 불러와도 횟수가 이어진다', () async {
    c.countOpen();
    await c.flushUsage();
    store.file.writeAsStringSync('# 내 주석\n${toYaml(c.config.toJson()..['showWelcome'] = false)}');

    c.countOpen();
    await c.flushUsage();
    expect(store.file.readAsStringSync(), startsWith('# 내 주석'), reason: '편집 내용·주석 유지');

    c.countOpen(); // 저장 전에 다시 불러와도 잃지 않는다
    await c.reloadConfig();
    expect(c.config.showWelcome, isFalse);
    expect(c.config.openCount, 3);
  });

  test('예전 config.yaml 안의 실행 기록은 usage.json 으로 옮기고 config.yaml 에서 뺀다', () async {
    final json = c.config.toJson()
      ..['openCount'] = 7
      ..['windowPos'] = [5, 6];
    final cmd = (json['commands'] as List).single as Map<String, dynamic>;
    cmd['runCount'] = 4;
    cmd['lastRun'] = DateTime(2026, 12, 1).toIso8601String();
    writeByHand(json);

    final back = await store.read();
    expect(back.openCount, 7);
    expect(back.windowPos, (x: 5, y: 6));
    expect(back.commands.single.runCount, 4);
    expect(back.commands.single.lastRun, DateTime(2026, 12, 1));
    expect(store.usageFile.existsSync(), isTrue);
    final yaml = store.file.readAsStringSync();
    expect(yaml, isNot(contains('runCount')));
    expect(yaml, isNot(contains('openCount')));

    final again = await store.read();
    expect(again.commands.single.runCount, 4, reason: '다음부터는 usage.json 에서 읽는다');
  });

  test('직접 추가한 항목의 id 가 비었거나 겹치거나 숫자여도 겹치지 않는 새 id 를 받고 파일에도 저장된다', () async {
    final json = c.config.toJson();
    final existingId = c.config.commands.single.id;
    json['commands'] = <dynamic>[
      ...json['commands'] as List,
      {'id': '', 'name': 'output 폴더', 'type': 'open', 'target': r'C:\project\output', 'runCount': 0},
      {'id': existingId, 'name': '복사해서 고친 항목', 'type': 'open', 'target': 'calc'},
      {'name': 'id 없음', 'type': 'open', 'target': 'x'},
      {'id': 7, 'name': '숫자 id', 'type': 'open', 'target': 'y'},
    ];
    writeByHand(json);

    await c.reloadConfig();

    final ids = c.config.commands.map((x) => x.id).toList();
    expect(c.config.commands.map((x) => x.name),
        ['메모장', 'output 폴더', '복사해서 고친 항목', 'id 없음', '숫자 id']);
    expect(ids.every((id) => id.isNotEmpty), isTrue);
    expect(ids.toSet().length, ids.length, reason: 'id 가 겹치지 않는다');
    expect(ids.first, existingId, reason: '원래 항목의 id 는 그대로');
    expect(ids.last, '7');

    final saved = (parseYamlMap(store.file.readAsStringSync())['commands'] as List).map((e) => e['id']).toList();
    expect(saved, ids, reason: '고친 id 가 파일에도 적힌다');
  });
}
