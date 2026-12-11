import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// 명령어 실행과 윈도우 시작 프로그램 등록을 담당한다.
class CommandRunner {
  static const _runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _runValue = 'FastRun';

  static Future<void> run(Command c) async {
    final wd = _resolveWorkingDir(c.workingDir);
    switch (c.type) {
      case CommandType.open:
        await _open(expandEnv(c.target.trim()), splitArgs(expandEnv(c.args)), wd);
      case CommandType.shell:
        final bat = await _writeBatch(c);
        // 바깥 cmd 는 창 없이 실행되고, start 가 새 콘솔 창에서 cmd /k 를 띄운다
        // (창은 결과를 볼 수 있게 열린 채로 남는다. 닫으려면 사용자가 명령에 & exit 등을 붙인다).
        await Process.start(
          'cmd.exe',
          ['/c', 'start', 'cmd.exe', '/k', bat],
          workingDirectory: wd,
          mode: ProcessStartMode.detached,
        );
    }
  }

  static String? _resolveWorkingDir(String raw) {
    final missing = missingWorkingDir(raw);
    if (missing != null) throw FileSystemException('작업 폴더를 찾을 수 없습니다', missing);
    final dir = expandEnv(raw.trim());
    return dir.isEmpty ? null : dir;
  }

  /// 작업 폴더가 지정됐는데 없는 폴더면 (환경변수를 펼친) 그 경로, 아니면 null.
  /// 빈칸은 "지정 안 함" 이라 문제없다.
  static String? missingWorkingDir(String raw) {
    final dir = expandEnv(raw.trim());
    if (dir.isEmpty || Directory(dir).existsSync()) return null;
    return dir;
  }

  static Future<void> _open(String target, List<String> args, String? wd) async {
    if (target.isEmpty) throw const FormatException('실행할 대상이 비어 있습니다');

    // URL / URI 스킴 (https:, mailto:, ms-settings: ...). 드라이브 문자(C:)는 제외.
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]+:').hasMatch(target)) {
      await _shellOpen(target, null);
      return;
    }

    final lower = target.toLowerCase();
    final isExe = lower.endsWith('.exe');

    if (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound) {
      if (isExe) {
        await Process.start(
          target,
          args,
          workingDirectory: wd ?? File(target).parent.path,
          mode: ProcessStartMode.detached,
        );
      } else if (args.isEmpty) {
        // 폴더, 문서, 바로가기(.lnk), .bat 등은 연결된 프로그램으로 연다.
        await _shellOpen(target, wd);
      } else {
        await _shellStart(target, args, wd);
      }
      return;
    }

    // 경로가 아니면 PATH 에 있는 프로그램 이름 (notepad, calc ...) 으로 시도.
    try {
      await Process.start(target, args, workingDirectory: wd, mode: ProcessStartMode.detached);
    } on ProcessException {
      // code(.cmd), wt 처럼 CreateProcess 로 못 찾는 경우 셸에 맡긴다.
      await _shellStart(target, args, wd);
    }
  }

  /// URL·파일·폴더를 연결된 프로그램으로 연다 (Windows ShellExecute 를 별도 프로세스로).
  ///
  /// explorer.exe 에 넘기면 인수의 `=` `,` 를 자기 옵션 구분자로 해석해서
  /// `https://...?hl=ko` 가 현재 폴더의 `ko` 를 여는 문제가 있었다.
  /// cmd 의 start 는 `&` 를 명령 구분자로 본다. rundll32 는 문자열을 그대로 넘긴다.
  /// (shell32 ShellExec_RunDLL 은 앱에서 띄우면 아무것도 열리지 않는 경우가 있어 url.dll 을 쓴다.)
  static Future<void> _shellOpen(String target, String? wd) async {
    await Process.start(
      'rundll32.exe',
      ['url.dll,FileProtocolHandler', target],
      workingDirectory: wd,
      mode: ProcessStartMode.detached,
    );
  }

  static Future<void> _shellStart(String target, List<String> args, String? wd) async {
    // start "" "target" args...  (빈 문자열은 창 제목)
    await Process.start(
      'cmd.exe',
      ['/c', 'start', '', target, ...args],
      workingDirectory: wd,
      mode: ProcessStartMode.detached,
    );
  }

  /// 여러 줄로 나눠 쓴 명령을 한 줄로 잇는다 (줄마다 앞뒤 공백을 지우고 빈 줄은 건너뜀).
  /// 명령은 하나만 실행한다. 여러 명령을 차례로 실행하려면 사용자가 & 나 && 로 직접 잇는다.
  static String joinCommandLines(String text) => const LineSplitter()
      .convert(text)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .join(' ');

  /// 명령을 임시 배치 파일로 만들어 따옴표/특수문자 문제를 피한다.
  static Future<String> _writeBatch(Command c) async {
    final command = joinCommandLines(c.target);
    if (command.isEmpty) throw const FormatException('실행할 명령이 비어 있습니다');
    final dir = Directory('${Directory.systemTemp.path}\\fastrun');
    await dir.create(recursive: true);
    final file = File('${dir.path}\\cmd_${c.id}.bat');
    final body = StringBuffer()
      ..write('@echo off\r\n')
      ..write('chcp 65001 > nul\r\n'); // 이후 줄을 UTF-8 로 읽게 한다 (한글 경로 지원)
    if (c.type == CommandType.shell) {
      body.write('title ${c.name.replaceAll(RegExp(r'[&|<>^]'), '')}\r\n');
    }
    body.write('$command\r\n');
    await file.writeAsBytes(utf8.encode(body.toString()), flush: true);
    return file.path;
  }

  /// %VAR% 형태의 환경변수를 펼친다.
  static String expandEnv(String input) {
    final env = Platform.environment;
    return input.replaceAllMapped(RegExp(r'%([^%]+)%'), (m) {
      final key = m.group(1)!;
      final match = env.entries.where((e) => e.key.toLowerCase() == key.toLowerCase());
      return match.isEmpty ? m.group(0)! : match.first.value;
    });
  }

  /// 큰따옴표를 고려해 인수 문자열을 나눈다.
  static List<String> splitArgs(String input) {
    final result = <String>[];
    final current = StringBuffer();
    var inQuotes = false;
    var hasToken = false;
    for (final ch in input.trim().split('')) {
      if (ch == '"') {
        inQuotes = !inQuotes;
        hasToken = true;
      } else if (!inQuotes && (ch == ' ' || ch == '\t')) {
        if (hasToken) {
          result.add(current.toString());
          current.clear();
          hasToken = false;
        }
      } else {
        current.write(ch);
        hasToken = true;
      }
    }
    if (hasToken) result.add(current.toString());
    return result;
  }

  // ---------------- 윈도우 시작 시 자동 실행 ----------------

  static Future<bool> isLaunchAtStartup() async {
    final r = await Process.run('reg', ['query', _runKey, '/v', _runValue]);
    return r.exitCode == 0;
  }

  static Future<void> setLaunchAtStartup(bool enable) async {
    final ProcessResult r;
    if (enable) {
      final exe = Platform.resolvedExecutable;
      r = await Process.run('reg', [
        'add', _runKey, '/v', _runValue, '/t', 'REG_SZ',
        '/d', '"$exe" --hidden', '/f',
      ]);
    } else {
      r = await Process.run('reg', ['delete', _runKey, '/v', _runValue, '/f']);
    }
    if (r.exitCode != 0) {
      throw ProcessException('reg', const [], '${r.stderr}'.trim(), r.exitCode);
    }
  }
}
