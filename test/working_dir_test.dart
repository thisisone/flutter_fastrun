import 'dart:io';

import 'package:fastrun/models.dart';
import 'package:fastrun/runner.dart';
import 'package:fastrun/ui/command_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 작업 폴더: 빈칸은 허용, 입력했으면 존재하는 폴더여야 한다.
void main() {
  late Directory tmp;
  setUp(() {
    CommandDialog.dropEnabled = false;
    tmp = Directory.systemTemp.createTempSync('fastrun_wd_');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('missingWorkingDir', () {
    test('빈칸·공백은 문제없음', () {
      expect(CommandRunner.missingWorkingDir(''), isNull);
      expect(CommandRunner.missingWorkingDir('   '), isNull);
    });
    test('있는 폴더는 문제없음 (환경변수 포함)', () {
      expect(CommandRunner.missingWorkingDir(tmp.path), isNull);
      expect(CommandRunner.missingWorkingDir('%USERPROFILE%'), isNull);
    });
    test('없는 폴더는 펼친 경로를 돌려준다', () {
      final gone = '${tmp.path}\\없는폴더';
      expect(CommandRunner.missingWorkingDir(' $gone '), gone);
    });
    test('파일 경로는 폴더가 아니다', () {
      final f = File('${tmp.path}\\a.txt')..writeAsStringSync('x');
      expect(CommandRunner.missingWorkingDir(f.path), f.path);
    });
    test('없는 폴더로 실행하면 실행하지 않고 오류', () async {
      final c = Command(name: 'n', type: CommandType.open, target: 'notepad', workingDir: '${tmp.path}\\없음');
      await expectLater(CommandRunner.run(c), throwsA(isA<FileSystemException>()));
    });
  });

  group('편집 창', () {
    Future<Command?> saveWith(WidgetTester tester, String workingDir) async {
      Command? saved;
      var closed = false;
      await tester.binding.setSurfaceSize(CommandDialog.windowSize);
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showDialog<Command>(
                  context: context,
                  builder: (_) => CommandDialog(
                    initial: Command(name: 'n', type: CommandType.open, target: 'x', workingDir: workingDir),
                  ),
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      return closed ? saved : null;
    }

    testWidgets('빈칸이면 저장된다', (tester) async {
      final r = await saveWith(tester, '');
      expect(r?.workingDir, '');
    });

    testWidgets('있는 폴더면 저장된다', (tester) async {
      final saved = await saveWith(tester, tmp.path);
      expect(saved?.workingDir, tmp.path);
    });

    testWidgets('없는 폴더면 열자마자 오류를 보이고 저장되지 않는다', (tester) async {
      final r = await saveWith(tester, '${tmp.path}\\없는폴더');
      expect(r, isNull);
      expect(find.text('존재하지 않는 폴더입니다'), findsOneWidget);
      expect(find.byType(CommandDialog), findsOneWidget);
    });
  });
}
