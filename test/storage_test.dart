import 'dart:io';

import 'package:fastrun/storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory roaming;
  late Directory newDir;
  late Directory oldDir;

  setUp(() {
    roaming = Directory.systemTemp.createTempSync('fastrun_roaming');
    newDir = Directory('${roaming.path}\\com.sidnft\\fastrun')..createSync(recursive: true);
    oldDir = Directory('${roaming.path}\\com.minu\\fastrun');
  });

  tearDown(() => roaming.deleteSync(recursive: true));

  test('예전 폴더(com.minu)의 설정과 메모를 새 폴더로 복사한다', () async {
    oldDir.createSync(recursive: true);
    File('${oldDir.path}\\config.json').writeAsStringSync('{"commands":[]}');
    File('${oldDir.path}\\memo.txt').writeAsStringSync('메모');

    expect(await ConfigStore.migrateLegacy(newDir), isTrue);
    expect(File('${newDir.path}\\config.json').readAsStringSync(), '{"commands":[]}');
    expect(File('${newDir.path}\\memo.txt').readAsStringSync(), '메모');
    expect(File('${oldDir.path}\\config.json').existsSync(), isTrue, reason: '예전 파일은 남겨 둔다');
  });

  test('새 폴더에 이미 설정이 있으면 덮어쓰지 않는다', () async {
    oldDir.createSync(recursive: true);
    File('${oldDir.path}\\config.json').writeAsStringSync('old');
    File('${newDir.path}\\config.json').writeAsStringSync('new');

    expect(await ConfigStore.migrateLegacy(newDir), isFalse);
    expect(File('${newDir.path}\\config.json').readAsStringSync(), 'new');
  });

  test('예전 설정이 없으면 아무것도 하지 않는다', () async {
    expect(await ConfigStore.migrateLegacy(newDir), isFalse);
    expect(File('${newDir.path}\\config.json').existsSync(), isFalse);
  });
}
