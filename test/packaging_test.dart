import 'dart:io';

import 'package:fastrun/packaging.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const msixExe = r'C:\Program Files\WindowsApps\12345Minu.FastRun_1.0.0.0_x64__abcd1234efgh5\fastrun.exe';
  const plainExe = r'C:\tools\FastRun\fastrun.exe';
  const env = {
    'APPDATA': r'C:\Users\me\AppData\Roaming',
    'LOCALAPPDATA': r'C:\Users\me\AppData\Local',
  };

  test('MSIX 설치 경로 판별', () {
    expect(Packaging.isMsixPath(msixExe), isTrue);
    expect(Packaging.isMsixPath(plainExe), isFalse);
  });

  test('패키지 패밀리 이름', () {
    expect(Packaging.familyNameFromExe(msixExe), '12345Minu.FastRun_abcd1234efgh5');
  });

  test('MSIX 에서는 AppData 경로를 패키지 폴더로 바꾼다', () {
    expect(
      Packaging.realPath(r'C:\Users\me\AppData\Roaming\com.sidnft\fastrun\config.json', exePath: msixExe, env: env),
      r'C:\Users\me\AppData\Local\Packages\12345Minu.FastRun_abcd1234efgh5\LocalCache\Roaming\com.sidnft\fastrun\config.json',
    );
  });

  group('실제로 있는 설정 파일 위치를 고른다', () {
    late Directory tmp;
    late Map<String, String> env;
    late String original;
    late String mapped;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('fastrun_pkg');
      env = {'APPDATA': '${tmp.path}\\Roaming', 'LOCALAPPDATA': '${tmp.path}\\Local'};
      original = '${tmp.path}\\Roaming\\com.sidnft\\fastrun\\config.json';
      mapped = Packaging.realPath(original, exePath: msixExe, env: env);
    });

    tearDown(() => tmp.deleteSync(recursive: true));

    void create(String p) => File(p)
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');

    test('패키지 설치 전부터 있던 파일은 원래 자리 (내 문서가 열리던 버그)', () {
      create(original);
      expect(Packaging.existingRealPath(original, exePath: msixExe, env: env), original);
    });

    test('새로 만든 파일은 패키지 폴더', () {
      create(mapped);
      expect(Packaging.existingRealPath(original, exePath: msixExe, env: env), mapped);
    });

    test('둘 다 없으면 패키지 폴더 쪽', () {
      expect(Packaging.existingRealPath(original, exePath: msixExe, env: env), mapped);
    });
  });

  test('일반 설치본은 그대로', () {
    const p = r'C:\Users\me\AppData\Roaming\com.sidnft\fastrun\config.json';
    expect(Packaging.realPath(p, exePath: plainExe, env: env), p);
  });
}
