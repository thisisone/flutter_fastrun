import 'package:fastrun/ui/welcome_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<bool?>> open(WidgetTester tester, {Size size = const Size(720, 480)}) async {
    final results = <bool?>[];
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => results.add(await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const WelcomeDialog(hotKey: 'Ctrl + Shift + Space'),
            )),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('Esc 로 닫힌다', (tester) async {
    final results = await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeDialog), findsNothing);
    expect(results, [false]);
  });

  testWidgets('다시 보지 않기 체크 후 Esc', (tester) async {
    final results = await open(tester);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('Enter 로 확인', (tester) async {
    final results = await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(results, [false]);
  });

  for (final size in [WelcomeDialog.windowSize, const Size(540, 440)]) {
    testWidgets('창 크기 ${size.width.toInt()}x${size.height.toInt()} 에서 넘치지 않는다', (tester) async {
      await open(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('확인'), findsOneWidget);
    });
  }
}
