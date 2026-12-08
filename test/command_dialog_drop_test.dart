import 'package:desktop_drop/desktop_drop.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/ui/drop_path.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// DropTarget 위젯은 네이티브 DLL 이 필요해 테스트 환경에서 띄울 수 없으므로,
// 명령어 창이 드롭 시 사용하는 함수들을 직접 검증한다.
// 파일/폴더 항목(XFile)은 테스트 환경에서 만들 수 없어 판단 규칙(pickDroppedPath)으로 검증.
({String? localPath, String? text}) fileItem(String path) => (localPath: path, text: null);

void main() {
  group('pickDroppedPath', () {
    test('파일/폴더', () {
      expect(pickDroppedPath([fileItem(r'C:\Program Files\App\app.exe')]), r'C:\Program Files\App\app.exe');
      expect(pickDroppedPath([fileItem(r'D:\work')]), r'D:\work');
    });

    test('여러 개면 첫 번째', () {
      expect(pickDroppedPath([fileItem(r'C:\a.txt'), fileItem(r'C:\b.txt')]), r'C:\a.txt');
    });

    test('일반 텍스트는 건너뛰고 다음 항목', () {
      expect(pickDroppedPath([(localPath: null, text: '그냥 글자'), fileItem(r'C:\a.txt')]), r'C:\a.txt');
    });
  });

  group('droppedPath (문자열 항목)', () {

    test('브라우저에서 끌어온 URL', () {
      expect(droppedPath([const DropStringItem(mimeType: 'text/uri-list', value: 'https://example.com/a?b=1\r\n')]),
          'https://example.com/a?b=1');
    });

    test('일반 텍스트는 무시', () {
      expect(droppedPath([const DropStringItem(mimeType: 'text/plain', value: '그냥 글자')]), isNull);
    });
  });

  group('applyDroppedPath', () {
    test('열기 유형은 전체 교체', () {
      final v = applyDroppedPath(CommandType.open, const TextEditingValue(text: 'old.exe'), r'D:\new.exe');
      expect(v.text, r'D:\new.exe');
    });

    test('명령 유형은 커서 위치에 삽입, 공백 있으면 따옴표', () {
      const current = TextEditingValue(text: 'code ', selection: TextSelection.collapsed(offset: 5));
      final v = applyDroppedPath(CommandType.shell, current, r'C:\my project\a.txt');
      expect(v.text, r'code "C:\my project\a.txt"');
      expect(v.selection.baseOffset, v.text.length);
    });

    test('명령 유형, 커서 없으면 끝에 추가', () {
      final v = applyDroppedPath(CommandType.shellHidden, const TextEditingValue(text: 'type '), r'C:\a.txt');
      expect(v.text, r'type C:\a.txt');
    });
  });

  group('nameFromPath', () {
    test('실행 파일/바로가기 확장자 제거', () {
      expect(nameFromPath(r'C:\Program Files\Microsoft VS Code\Code.exe'), 'Code');
      expect(nameFromPath(r'C:\Users\me\Desktop\메모장.lnk'), '메모장');
    });
    test('문서는 확장자 유지, 폴더는 폴더명', () {
      expect(nameFromPath(r'D:\work\report.xlsx'), 'report.xlsx');
      expect(nameFromPath(r'D:\work\프로젝트\'), '프로젝트');
    });
    test('URL 은 null', () {
      expect(nameFromPath('https://example.com'), isNull);
    });
  });
}
