import 'package:fastrun/main.dart' show kWindowBorderWidth;
import 'package:fastrun/models.dart';
import 'package:fastrun/ui/command_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 명령어 추가/편집 창이 [CommandDialog.windowSize] 크기 창에서 스크롤 없이 다 보이는지.
void main() {
  setUp(() => CommandDialog.dropEnabled = false);

  Future<double> overflow(WidgetTester tester, Size window, CommandType type) async {
    await tester.binding.setSurfaceSize(window);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Malgun Gothic'),
      // 실제 앱처럼 창 테두리만큼 안쪽 여백
      builder: (context, child) => Padding(padding: const EdgeInsets.all(kWindowBorderWidth), child: child),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CommandDialog(
                  initial: Command(name: '긴 이름', type: type, target: 'x', args: 'a', workingDir: 'C:/w', keywords: 'k'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: find.byType(CommandDialog), matching: find.byType(Scrollable)).first,
    );
    return scrollable.position.maxScrollExtent;
  }

  for (final type in CommandType.values) {
    testWidgets('${type.name}: 스크롤 없음', (tester) async {
      expect(await overflow(tester, CommandDialog.windowSize, type), 0);
    });
  }

  testWidgets('(참고) 기존 480 높이에서는 스크롤이 생겼다', (tester) async {
    final o = await overflow(tester, const Size(720, 480), CommandType.open);
    // ignore: avoid_print
    print('480 높이 넘치는 양: $o');
    expect(o, greaterThan(0));
  });
}
