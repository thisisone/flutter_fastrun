import 'dart:io';

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:fastrun/ui/launcher_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 임시 폴더에 저장하는 ConfigStore (path_provider 없이).
ConfigStore tempStore(Directory dir) => ConfigStore()
  ..file = File('${dir.path}/config.json')
  ..memoFile = File('${dir.path}/memo.txt');

void main() {
  late Directory dir;
  late AppController c;
  String? clipboard;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fastrun_test');
    final config = AppConfig(commands: [
      Command(name: '다운로드 폴더', type: CommandType.open, target: 'C:/x'),
    ])
      ..showWelcome = false;
    c = AppController(tempStore(dir), config)..hotKey = AppController.defaultHotKey;

    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(720, 480));
    await tester.pumpWidget(MaterialApp(home: LauncherPage(controller: c)));
    await tester.pump();
  }

  Finder searchField() => find.byType(TextField).first;

  testWidgets('/memo 입력 시 메모 입력칸이 나오고 저장된다', (tester) async {
    await pump(tester);
    expect(find.text('다운로드 폴더'), findsOneWidget);

    await tester.enterText(searchField(), '/memo');
    await tester.pump();
    expect(c.memoMode, isTrue, reason: '메모 모드에서는 창 밖 클릭으로 숨기지 않는다');
    expect(find.text('다운로드 폴더'), findsNothing, reason: '검색 결과 대신 메모가 보여야 함');
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.enterText(find.byType(TextField).last, '첫 줄\n둘째 줄');
    await tester.runAsync(() async {
      await c.flushMemo();
    });
    expect(c.memo, '첫 줄\n둘째 줄');
    expect(dir.listSync().map((e) => e.uri.pathSegments.last), contains('memo.txt'));
    expect(File('${dir.path}/memo.txt').readAsStringSync(), '첫 줄\n둘째 줄');

    // 검색어를 지우면 다시 목록, 메모 모드 해제
    await tester.enterText(searchField(), '');
    await tester.pump();
    expect(c.memoMode, isFalse);
    expect(find.text('다운로드 폴더'), findsOneWidget);
  });

  testWidgets('저장된 메모를 다시 불러온다', (tester) async {
    c.memo = '이전 메모';
    await pump(tester);
    await tester.enterText(searchField(), '/memo');
    await tester.pump();
    expect(find.text('이전 메모'), findsOneWidget);
  });

  testWidgets('= 수식 결과를 두 가지로 보여주고 클릭하면 복사', (tester) async {
    await pump(tester);
    await tester.enterText(searchField(), '=1234567*3+(10-4)/4');
    await tester.pump();
    expect(find.text('3703702.5'), findsOneWidget);
    expect(find.text('3,703,702.5'), findsOneWidget);

    await tester.tap(find.text('3,703,702.5'));
    await tester.pump();
    expect(clipboard, '3,703,702.5');
    expect(find.text('복사됨'), findsOneWidget);

    await tester.tap(find.text('3703702.5'));
    await tester.pump();
    expect(clipboard, '3703702.5');
    await tester.pump(const Duration(seconds: 2)); // '복사됨' 타이머 정리
  });

  testWidgets('Enter 는 선택된 결과를 복사, ↓ 로 콤마 표기 선택', (tester) async {
    await pump(tester);
    await tester.enterText(searchField(), '=1000*2');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(clipboard, '2000');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(clipboard, '2,000');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('잘못된 수식은 안내 문구', (tester) async {
    await pump(tester);
    await tester.enterText(searchField(), '=1/0');
    await tester.pump();
    expect(find.text('0으로 나눌 수 없습니다'), findsOneWidget);
  });
}
