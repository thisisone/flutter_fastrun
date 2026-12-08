// Microsoft Store 스크린샷 생성기 (1920x1080 PNG).
//
//   flutter test tool/store_screenshots_test.dart
//
// 결과: external/store_msix/screenshot_*.png
// 실제 PC 의 설정 대신 데모 명령어로 화면을 그린다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fastrun/app_controller.dart';
import 'package:fastrun/main.dart';
import 'package:fastrun/models.dart';
import 'package:fastrun/packaging.dart';
import 'package:fastrun/storage.dart';
import 'package:fastrun/ui/command_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _outDir = 'external/store_msix';
const _canvas = Size(1920, 1080);

Future<void> _loadFonts() async {
  final malgun = FontLoader('Malgun Gothic')
    ..addFont(_bytes(r'C:\Windows\Fonts\malgun.ttf'))
    ..addFont(_bytes(r'C:\Windows\Fonts\malgunbd.ttf'));
  await malgun.load();
  final mono = FontLoader('Consolas')..addFont(_bytes(r'C:\Windows\Fonts\consola.ttf'));
  await mono.load();
  final symbol = FontLoader('Segoe UI Symbol')..addFont(_bytes(r'C:\Windows\Fonts\seguisym.ttf'));
  await symbol.load();
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? r'C:\flutter';
  final icons = FontLoader('MaterialIcons')
    ..addFont(_bytes('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<ByteData> _bytes(String path) async {
  final b = File(path).readAsBytesSync();
  return ByteData.view(b.buffer);
}

List<Command> _demoCommands() => [
      Command(name: '메모장', type: CommandType.open, target: 'notepad', keywords: 'memo note', runCount: 42),
      Command(name: '다운로드 폴더', type: CommandType.open, target: r'%USERPROFILE%\Downloads', keywords: 'download', runCount: 38),
      Command(name: 'VS Code', type: CommandType.open, target: 'code', keywords: '코드 에디터', runCount: 33),
      Command(name: '구글', type: CommandType.open, target: 'https://www.google.com', keywords: 'google 검색', runCount: 30),
      Command(name: '프로젝트 폴더', type: CommandType.open, target: r'D:\Projects', keywords: 'project', runCount: 26),
      Command(name: '계산기', type: CommandType.open, target: 'calc', keywords: 'calculator', runCount: 21),
      Command(
          name: 'Git 상태 확인',
          type: CommandType.shell,
          target: 'cd /d D:\\Projects\\my-app\ngit status',
          keywords: 'git',
          runCount: 17),
      Command(name: '내 IP 확인', type: CommandType.shell, target: 'ipconfig', keywords: 'ip network', runCount: 12),
      Command(name: '디스플레이 설정', type: CommandType.open, target: 'ms-settings:display', keywords: '화면 모니터', runCount: 9),
      Command(name: 'DNS 캐시 비우기', type: CommandType.shellHidden, target: 'ipconfig /flushdns', keywords: 'dns', runCount: 6),
      Command(name: '유튜브', type: CommandType.open, target: 'https://www.youtube.com', keywords: 'youtube', runCount: 5),
      Command(name: '작업 관리자', type: CommandType.open, target: 'taskmgr', keywords: 'task', runCount: 4),
      Command(name: '데스크톱 폴더', type: CommandType.open, target: r'%USERPROFILE%\Desktop', keywords: 'desktop', runCount: 3),
    ];

/// 배경 + 제목 + 가운데 앱 창.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.title,
    required this.subtitle,
    required this.windowSize,
    required this.scale,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Size windowSize;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0E1124), Color(0xFF1E2357), Color(0xFF3A2F7A)],
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 56),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Malgun Gothic',
                fontSize: 54,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              subtitle,
              style: const TextStyle(
                fontFamily: 'Malgun Gothic',
                fontSize: 28,
                color: Color(0xFFB9C0F0),
              ),
            ),
            const Spacer(),
            Container(
              width: windowSize.width * scale,
              height: windowSize.height * scale,
              decoration: const BoxDecoration(
                boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 60, offset: Offset(0, 24))],
              ),
              child: FittedBox(
                child: SizedBox.fromSize(
                  size: windowSize,
                  child: MediaQuery(
                    data: MediaQueryData(size: windowSize),
                    child: child,
                  ),
                ),
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

const _bg = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E1124), Color(0xFF1E2357), Color(0xFF3A2F7A)],
  ),
);

TextStyle _t(double size, {FontWeight w = FontWeight.w400, Color color = Colors.white}) =>
    TextStyle(fontFamily: 'Malgun Gothic', fontSize: size, fontWeight: w, color: color, height: 1.2);

Widget _keyCap(String label, double size) => Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: size * 0.3),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2F5E),
        borderRadius: BorderRadius.circular(size * 0.35),
        border: Border.all(color: kWindowBorderColor, width: size * 0.08),
      ),
      child: Text(label, style: _t(size, w: FontWeight.w700)),
    );

Widget _hotKeyRow(double size) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _keyCap('Ctrl', size),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: size * 0.4),
          child: Text('+', style: _t(size, color: const Color(0xFFB9C0F0))),
        ),
        _keyCap('Shift', size),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: size * 0.4),
          child: Text('+', style: _t(size, color: const Color(0xFFB9C0F0))),
        ),
        _keyCap('Space', size),
      ],
    );

/// 9:16 포스터 아트 (720x1080 논리 크기).
Widget _poster(ui.Image logo) => Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: _bg,
        child: Column(
          children: [
            const Spacer(flex: 3),
            RawImage(image: logo, width: 300, height: 300),
            const SizedBox(height: 48),
            Text('빠른 명령어 실행', style: _t(66, w: FontWeight.w700)),
            const SizedBox(height: 12),
            Text('FastRun', style: _t(40, color: const Color(0xFFB9C0F0))),
            const Spacer(flex: 2),
            _hotKeyRow(34),
            const SizedBox(height: 28),
            Text('단축키 한 번으로 검색하고 바로 실행', style: _t(28, color: const Color(0xFFD5DAFF))),
            const Spacer(flex: 2),
          ],
        ),
      ),
    );

/// 1:1 박스 아트 (1080x1080 논리 크기).
Widget _boxArt(ui.Image logo) => Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: _bg,
        child: Column(
          children: [
            const Spacer(flex: 3),
            RawImage(image: logo, width: 440, height: 440),
            const SizedBox(height: 56),
            Text('빠른 명령어 실행', style: _t(84, w: FontWeight.w700)),
            const SizedBox(height: 14),
            Text('FastRun', style: _t(48, color: const Color(0xFFB9C0F0))),
            const Spacer(flex: 3),
          ],
        ),
      ),
    );

void main() {
  late Directory tmp;
  late ui.Image logo;

  setUpAll(() async {
    final codec = await ui.instantiateImageCodec(File('assets/app_logo.png').readAsBytesSync());
    logo = (await codec.getNextFrame()).image;
  });

  Future<void> capture(WidgetTester tester, Widget w, Size size, double ratio, String file) async {
    await tester.binding.setSurfaceSize(size);
    tester.view.devicePixelRatio = 1;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: w));
    await tester.pump();
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: ratio);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_outDir/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('포스터 아트 9:16', (tester) async {
    await capture(tester, _poster(logo), const Size(720, 1080), 2, 'poster_art_1440x2160.png');
  });

  for (final s in [300, 150, 71]) {
    testWidgets('앱 타일 아이콘 $s', (tester) async {
      final size = Size.square(s.toDouble());
      await capture(
        tester,
        RawImage(image: logo, width: size.width, height: size.height, filterQuality: FilterQuality.high),
        size,
        1,
        'tile_icon_${s}x$s.png',
      );
    });
  }

  testWidgets('박스 아트 1:1', (tester) async {
    await capture(tester, _boxArt(logo), const Size(1080, 1080), 2, 'box_art_2160x2160.png');
  });
  late AppController c;

  setUpAll(() async {
    await _loadFonts();
    Directory(_outDir).createSync(recursive: true);
    // ignore: invalid_use_of_visible_for_testing_member
    CommandDialog.dropEnabled = false;
    Packaging.debugIsMsix = true; // 스토어 설치본 화면으로
  });

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('fastrun_shots');
    final store = ConfigStore()
      ..file = File(r'C:\Users\user\AppData\Roaming\com.sidnft\fastrun\config.json')
      ..memoFile = File('${tmp.path}/memo.txt');
    final config = AppConfig(commands: _demoCommands())..showWelcome = false;
    c = AppController(store, config)..hotKey = AppController.defaultHotKey;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    // 자동 실행 스위치: 켜진 상태로 보여준다 (네이티브 채널 대신).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('fastrun/startup'), (call) async => 'enabled');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> shoot(
    WidgetTester tester,
    String file, {
    required String title,
    required String subtitle,
    Size windowSize = const Size(720, 480),
    double scale = 1.6,
    double pixelRatio = 1,
    Future<void> Function()? prepare,
    Widget Function(Widget app)? stage,
  }) async {
    debugDisableShadows = false;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows; // 모바일 선택 핸들 대신 데스크톱 모양
    await tester.binding.setSurfaceSize(_canvas);
    tester.view.devicePixelRatio = 1;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: stage?.call(FastRunApp(controller: c)) ??
          _Stage(
            title: title,
            subtitle: subtitle,
            windowSize: windowSize,
            scale: scale,
            child: FastRunApp(controller: c),
          ),
    ));
    await tester.pump();
    if (prepare != null) await prepare();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_outDir/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
    debugDisableShadows = true;
    debugDefaultTargetPlatformOverride = null;
  }

  Finder search() => find.byType(TextField).first;

  testWidgets('1 런처', (tester) async {
    await shoot(tester, 'screenshot_1_launcher.png',
        title: 'Ctrl + Shift + Space 한 번으로 바로 실행',
        subtitle: '트레이에 숨어 있다가 단축키를 누르면 화면 가운데에 나타납니다');
  });

  testWidgets('2 검색', (tester) async {
    await shoot(tester, 'screenshot_2_search.png',
        title: '몇 글자만 입력하면 찾아 줍니다',
        subtitle: '이름 · 별칭 · 경로로 검색 · 공백으로 나눠 여러 단어 동시 검색',
        prepare: () async {
      await tester.enterText(search(), '폴');
      await tester.pump();
    });
  });

  testWidgets('3 계산기', (tester) async {
    await shoot(tester, 'screenshot_3_calc.png',
        title: '= 으로 시작하면 즉석 계산기',
        subtitle: '사칙연산과 괄호 지원 · 결과를 클릭하면 복사',
        prepare: () async {
      await tester.enterText(search(), '=1234567*3+(10-4)/4');
      await tester.pump();
    });
  });

  testWidgets('4 메모', (tester) async {
    c.memo = '회의 메모\n- 배포 일정: 다음 주 화요일\n- 서버 주소: 10.0.0.12\n\n자주 쓰는 문구\n감사합니다. 확인 후 회신드리겠습니다.';
    await shoot(tester, 'screenshot_4_memo.png',
        title: '/memo 로 꺼내 쓰는 빠른 메모',
        subtitle: '자동 저장 · 창 밖을 클릭해도 닫히지 않아 복사·붙여넣기가 편리합니다',
        prepare: () async {
      await tester.enterText(search(), '/memo');
      await tester.pump();
    });
  });

  testWidgets('5 명령어 편집', (tester) async {
    await shoot(tester, 'screenshot_5_edit.png',
        title: '프로그램 · 폴더 · URL · 명령어를 자유롭게 등록',
        subtitle: '여러 줄 명령, 환경 변수, 파일 끌어다 놓기 지원',
        windowSize: CommandDialog.windowSize,
        scale: 1.05,
        prepare: () async {
      final ctx = tester.element(search());
      showDialog<void>(
        context: ctx,
        builder: (_) => CommandDialog(initial: c.config.commands.firstWhere((x) => x.name == 'Git 상태 확인')),
      );
      await tester.pump();
    });
  });

  // 16:9 수퍼 히어로 아트: 글자 없이, 아래 1/3 은 스토어가 제목·버튼을 얹으므로 비워 둔다.
  testWidgets('수퍼 히어로 아트 16:9', (tester) async {
    await shoot(tester, 'super_hero_art_3840x2160.png',
        title: '',
        subtitle: '',
        pixelRatio: 2,
        prepare: () async {
      await tester.enterText(search(), '폴');
      await tester.pump();
    },
        stage: (app) => Directionality(
              textDirection: TextDirection.ltr,
              child: DecoratedBox(
                decoration: _bg,
                child: Stack(
                  children: [
                    Positioned(
                      left: 230,
                      top: 170,
                      child: RawImage(image: logo, width: 380, height: 380, filterQuality: FilterQuality.high),
                    ),
                    Positioned(
                      left: 800,
                      top: 90,
                      child: Container(
                        width: 900,
                        height: 600,
                        decoration: const BoxDecoration(
                          boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 60, offset: Offset(0, 24))],
                        ),
                        child: FittedBox(
                          child: SizedBox(
                            width: 720,
                            height: 480,
                            child: MediaQuery(data: const MediaQueryData(size: Size(720, 480)), child: app),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ));
  });

  testWidgets('6 설정', (tester) async {
    c.openSettings();
    await shoot(tester, 'screenshot_6_settings.png',
        title: '단축키 변경부터 자동 실행까지',
        subtitle: '원하는 키 조합으로 바꾸고, Windows 시작 시 트레이에서 자동 실행');
  });
}
