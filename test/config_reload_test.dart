import 'dart:convert';
import 'dart:io';

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late ConfigStore store;
  late AppController c;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('fastrun_reload');
    store = ConfigStore()
      ..file = File('${dir.path}/config.json')
      ..memoFile = File('${dir.path}/memo.txt');
    final config = AppConfig(commands: [Command(name: '메모장', type: CommandType.open, target: 'notepad')]);
    await store.save(config);
    c = AppController(store, config)..hotKey = AppController.defaultHotKey;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  void writeByHand(Map<String, dynamic> json) => store.file.writeAsStringSync(jsonEncode(json));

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

  test('창 연 횟수는 닫을 때 저장된다', () async {
    c.countOpen();
    c.countOpen();
    expect(c.config.openCount, 2);
    await c.saveCounts();
    expect((await store.read()).openCount, 2);
    expect((await store.read()).openCountSince, isNotNull);
  });

  test('직접 고치는 중인 파일은 횟수 저장으로 덮어쓰지 않고, 다시 불러올 때 이어서 더한다', () async {
    c.countOpen();
    await c.saveCounts(); // 1회 저장됨
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final edited = c.config.toJson()..['showWelcome'] = false;
    writeByHand(edited);
    store.file.setLastModifiedSync(DateTime.now().add(const Duration(seconds: 2)));

    c.countOpen();
    await c.saveCounts();
    expect(jsonDecode(store.file.readAsStringSync())['showWelcome'], isFalse, reason: '편집 내용 유지');
    expect(jsonDecode(store.file.readAsStringSync())['openCount'], 1);

    await c.reloadConfig();
    expect(c.config.showWelcome, isFalse);
    expect(c.config.openCount, 2, reason: '저장 못 한 1회를 더한다');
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

    final saved = (jsonDecode(store.file.readAsStringSync())['commands'] as List).map((e) => e['id']).toList();
    expect(saved, ids, reason: '고친 id 가 파일에도 적힌다');
  });
}
