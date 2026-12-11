import 'dart:io';

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late ConfigStore store;
  late AppController c;
  late String defaultDir;
  late String myDir;

  ConfigStore newStore() => ConfigStore()
    ..defaultDir = Directory(defaultDir)
    ..location = File('${tmp.path}\\home\\.fastrun\\config_dir.txt')
    ..file = File('$defaultDir\\config.yaml')
    ..memoFile = File('$defaultDir\\memo.md');

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('fastrun_dir');
    defaultDir = '${tmp.path}\\default';
    myDir = '${tmp.path}\\my settings';
    Directory(defaultDir).createSync(recursive: true);
    store = newStore();
    final config = AppConfig(commands: [Command(name: '메모장', type: CommandType.open, target: 'notepad')]);
    await store.save(config);
    c = AppController(store, config)
      ..hotKey = AppController.defaultHotKey
      ..memo = '내 메모';
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('빈 폴더로 바꾸면 지금 설정과 메모를 그 폴더에 저장하고 기록한다', () async {
    await c.changeConfigDir(myDir, useExisting: false);

    expect(store.file.path, '$myDir\\config.yaml');
    expect((await store.read()).commands.single.name, '메모장');
    expect(File('$myDir\\memo.md').readAsStringSync(), '내 메모');
    expect(store.location.readAsStringSync(), myDir);
    expect(File('$defaultDir\\config.yaml').existsSync(), isTrue, reason: '원래 파일은 남겨 둔다');
  });

  test('폴더를 바꾸면 이름 붙인 메모(memo_*.md)도 함께 옮긴다', () async {
    File('$defaultDir\\memo_work.md').writeAsStringSync('일');
    File('$defaultDir\\notes.txt').writeAsStringSync('다른 파일');
    await c.changeConfigDir(myDir, useExisting: false);

    expect(File('$myDir\\memo_work.md').readAsStringSync(), '일');
    expect(File('$myDir\\notes.txt').existsSync(), isFalse);
    expect(store.listMemoNames(), ['work']);
  });

  test('이미 설정이 있는 폴더는 그 파일을 불러올 수 있다', () async {
    Directory(myDir).createSync();
    File('$myDir\\memo.md').writeAsStringSync('다른 메모');
    final other = ConfigStore()..file = File('$myDir\\config.yaml');
    await other.save(AppConfig(commands: [Command(name: '계산기', type: CommandType.open, target: 'calc')]));

    await c.changeConfigDir(myDir, useExisting: true);

    expect(c.config.commands.single.name, '계산기');
    expect(c.memo, '다른 메모');
  });

  test('불러올 파일이 깨져 있으면 원래 폴더로 되돌린다', () async {
    Directory(myDir).createSync();
    File('$myDir\\config.yaml').writeAsStringSync('{ broken');

    await expectLater(c.changeConfigDir(myDir, useExisting: true), throwsA(isA<ConfigReloadException>()));
    expect(store.file.path, '$defaultDir\\config.yaml');
    expect(store.location.existsSync(), isFalse);
    expect(c.config.commands.single.name, '메모장');
  });

  test('기본 위치로 되돌리면 기록을 지운다', () async {
    await c.changeConfigDir(myDir, useExisting: false);
    await c.changeConfigDir(null, useExisting: false);
    expect(store.customDir, isNull);
    expect(store.file.path, '$defaultDir\\config.yaml');
    expect(store.location.existsSync(), isFalse);
  });

  test('상대 경로는 받지 않는다', () async {
    await expectLater(c.changeConfigDir('settings', useExisting: false), throwsA(isA<ConfigReloadException>()));
    expect(store.customDir, isNull);
  });

  test('다시 시작하면 기록한 폴더를 쓰고, 폴더가 없으면 기본 위치로 시작한다', () async {
    await c.changeConfigDir(myDir, useExisting: false);

    final restarted = newStore();
    await restarted.applyLocation();
    expect(restarted.file.path, '$myDir\\config.yaml');

    Directory(myDir).deleteSync(recursive: true);
    final missing = newStore();
    await missing.applyLocation();
    expect(missing.file.path, '$defaultDir\\config.yaml');
    expect(missing.locationWarning, contains(myDir));
    expect(missing.location.existsSync(), isTrue, reason: '드라이브를 다시 꽂으면 쓰도록 기록은 남긴다');
  });
}
