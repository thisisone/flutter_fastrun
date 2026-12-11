import 'dart:io';

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/build_info.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/storage.dart';
import 'package:fastrun/ui/settings_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('경과 시간', () {
    test('단위별 표기', () {
      expect(formatAge(const Duration(seconds: 20)), '방금 전');
      expect(formatAge(const Duration(minutes: 5)), '5분 전');
      expect(formatAge(const Duration(hours: 3, minutes: 59)), '3시간 전');
      expect(formatAge(const Duration(days: 2)), '2일 전');
      expect(formatAge(const Duration(days: 65)), '2개월 전');
      expect(formatAge(const Duration(days: 800)), '2년 전');
      expect(formatAge(const Duration(minutes: -3)), '방금 전'); // 시계가 어긋난 경우
    });

    test('버전과 빌드 시각을 builddate.dart 에서 읽는다', () {
      final t = buildTime;
      expect(t, isNotNull);
      final text = buildInfoText(now: t!.add(const Duration(hours: 5)));
      expect(text, '버전 $appVersion · 빌드 5시간 전');
    });
  });

  group('설정 화면', () {
    late Directory dir;
    late AppController c;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('fastrun_settings');
      final store = ConfigStore()
        ..file = File('${dir.path}/config.yaml')
        ..memoFile = File('${dir.path}/memo.md');
      c = AppController(
        store,
        AppConfig(commands: [Command(name: '다운로드 폴더', type: CommandType.open, target: 'C:/x')])..showWelcome = false,
      )
        ..hotKey = AppController.defaultHotKey
        ..view = AppView.settings;
    });

    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('명령어 목록은 명령어 관리 메뉴를 거쳐서 본다', (tester) async {
      await tester.binding.setSurfaceSize(const Size(720, 480));
      await tester.pumpWidget(MaterialApp(home: SettingsPage(controller: c)));
      await tester.pump();

      expect(find.text('다운로드 폴더'), findsNothing, reason: '첫 화면에는 목록이 없다');
      // 설정 항목이 늘어 720x480 창에서는 조금 내려야 보인다
      await tester.scrollUntilVisible(find.text('명령어 관리'), 100);
      expect(find.text('명령어 관리'), findsOneWidget);
      expect(find.text('등록된 명령어 1개 · 추가, 편집, 삭제'), findsOneWidget);
      // 버전 표기는 목록 맨 아래 (스크롤해야 보임)
      await tester.scrollUntilVisible(find.textContaining('버전 $appVersion'), 100);
      expect(find.textContaining('버전 $appVersion'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('명령어 관리'), -100);
      await tester.tap(find.text('명령어 관리'));
      await tester.pump();
      expect(find.text('다운로드 폴더'), findsOneWidget);
      expect(find.text('설정 › 명령어 관리'), findsOneWidget);

      // Esc: 명령어 관리 → 설정 첫 화면 (런처로 가지 않음)
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('다운로드 폴더'), findsNothing);
      await tester.scrollUntilVisible(find.text('명령어 관리'), 100);
      expect(find.text('명령어 관리'), findsOneWidget);
      expect(c.view, AppView.settings);

      // 한 번 더 Esc: 런처로
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(c.view, AppView.launcher);
    });

    testWidgets('명령어 목록에는 오른쪽 아이콘이 없고, 우클릭 메뉴로 실행·편집·복사·삭제', (tester) async {
      await tester.binding.setSurfaceSize(const Size(720, 480));
      await tester.pumpWidget(MaterialApp(home: SettingsPage(controller: c)));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('명령어 관리'), 100);
      await tester.ensureVisible(find.text('명령어 관리'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('명령어 관리'));
      await tester.pump();
      expect(find.text('다운로드 폴더'), findsOneWidget);

      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.byIcon(Icons.play_arrow), findsNothing);

      await tester.tap(find.text('다운로드 폴더'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      for (final label in ['실행', '편집', '이 설정으로 명령어 만들기', '삭제']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      await tester.tap(find.text('삭제'));
      await tester.pumpAndSettle();
      expect(find.text('명령어 삭제'), findsOneWidget, reason: '삭제 확인 창');
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();

      // 그냥 클릭해도 같은 메뉴
      await tester.tap(find.text('다운로드 폴더'));
      await tester.pumpAndSettle();
      for (final label in ['실행', '편집', '이 설정으로 명령어 만들기', '삭제']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });
  });
}
