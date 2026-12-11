import 'package:flutter/material.dart';
import 'package:window_manager/legacy.dart';

import 'app_controller.dart';
import 'storage.dart';
import 'ui/launcher_page.dart';
import 'ui/settings_page.dart';

const kWindowBorderWidth = 4.0;
const kWindowBorderColor = Color(0xFF7B8BFF);

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  final store = ConfigStore();
  await store.init();
  final config = await store.load();
  final controller = AppController(store, config);

  // 창 크기(720x480)와 테두리 없는 스타일은 네이티브(windows/runner)에서 정한다.
  // 숨긴 상태에서 크기/프레임을 바꾸면 렌더 영역이 어긋나므로 여기서는 바꾸지 않는다.
  const options = WindowOptions(
    center: true,
    alwaysOnTop: true,
    skipTaskbar: true,
    title: 'FastRun',
  );
  await windowManager.waitUntilReadyToShow(options);
  await windowManager.setResizable(false);
  await windowManager.setPreventClose(true);

  await controller.init();
  runApp(FastRunApp(controller: controller));

  // 시작할 때는 창을 띄우지 않고 트레이에만 둔다 (자동 실행 때 방해되지 않게).
  // 이미 실행 중인데 또 실행했거나(--replaced, 네이티브 instance_handoff.cpp),
  // 시작 안내를 보여줄 차례라면 창을 띄운다.
  if (args.contains('--replaced') || controller.welcomePending) {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.show());
  }
}

class FastRunApp extends StatelessWidget {
  const FastRunApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FastRun',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B6CFF),
          brightness: Brightness.dark,
        ),
        fontFamily: 'Malgun Gothic',
        // ↵ 같은 기호는 맑은 고딕에 없어서 기호 글꼴로 대신 그린다.
        fontFamilyFallback: const ['Segoe UI Symbol'],
        useMaterial3: true,
      ),
      // 창이 떠 있는 게 한눈에 보이도록 창 가장자리에 두꺼운 테두리를 그린다.
      // foregroundDecoration 이라 다이얼로그 위에도 테두리가 보인다.
      builder: (context, child) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: kWindowBorderColor, width: kWindowBorderWidth),
        ),
        child: Padding(
          padding: const EdgeInsets.all(kWindowBorderWidth),
          child: child,
        ),
      ),
      home: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => switch (controller.view) {
          AppView.launcher => LauncherPage(controller: controller),
          AppView.settings => SettingsPage(controller: controller),
        },
      ),
    );
  }
}
