import 'dart:math';

/// 등록된 명령어의 실행 방식.
enum CommandType {
  /// 프로그램 / 파일 / 폴더 / URL 열기.
  open,

  /// 명령 프롬프트 창을 띄워서 명령 실행 (결과를 볼 수 있음).
  shell;

  String get label => switch (this) {
        CommandType.open => '열기 (프로그램·파일·폴더·URL)',
        CommandType.shell => '명령 실행 (콘솔 창 표시)',
      };

  String get shortLabel => switch (this) {
        CommandType.open => '열기',
        CommandType.shell => '명령',
      };

  /// 예전 '백그라운드 실행'(shellHidden)은 없앴으므로 콘솔 창으로 실행한다.
  static CommandType parse(String? value) => value == 'shellHidden'
      ? CommandType.shell
      : CommandType.values.firstWhere(
          (e) => e.name == value,
          orElse: () => CommandType.open,
        );
}

int _idSeq = 0;
final _idRandom = Random();

/// 같은 순간에 여러 개를 만들어도 겹치지 않는 ID.
String newCommandId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_idSeq++}-${_idRandom.nextInt(1 << 32)}';

class Command {
  Command({
    String? id,
    required this.name,
    required this.type,
    required this.target,
    this.args = '',
    this.workingDir = '',
    this.keywords = '',
    this.runCount = 0,
    this.lastRun,
  }) : id = id ?? newCommandId();

  /// 실행 기록을 제외한 내용이 같은지 (중복 항목 정리용).
  bool sameContentAs(Command o) =>
      name == o.name &&
      type == o.type &&
      target == o.target &&
      args == o.args &&
      workingDir == o.workingDir &&
      keywords == o.keywords;

  Command withNewId() => Command(
        name: name,
        type: type,
        target: target,
        args: args,
        workingDir: workingDir,
        keywords: keywords,
        runCount: runCount,
        lastRun: lastRun,
      );

  final String id;
  final String name;
  final CommandType type;

  /// open: 경로나 URL. shell: 실행할 명령 하나 (여러 줄로 써도 실행할 때 한 줄로 잇는다).
  final String target;

  /// open 타입에서 .exe 실행 시 전달할 인수.
  final String args;
  final String workingDir;

  /// 검색용 별칭 (공백/쉼표로 구분).
  final String keywords;
  final int runCount;
  final DateTime? lastRun;

  Command copyWith({
    String? name,
    CommandType? type,
    String? target,
    String? args,
    String? workingDir,
    String? keywords,
    int? runCount,
    DateTime? lastRun,
  }) =>
      Command(
        id: id,
        name: name ?? this.name,
        type: type ?? this.type,
        target: target ?? this.target,
        args: args ?? this.args,
        workingDir: workingDir ?? this.workingDir,
        keywords: keywords ?? this.keywords,
        runCount: runCount ?? this.runCount,
        lastRun: lastRun ?? this.lastRun,
      );

  /// 직접 고친 파일에서는 숫자(123)나 true 처럼 문자열이 아닌 값이 올 수 있어 글자로 바꿔 읽는다.
  static String _text(Object? v) => v == null ? '' : v.toString();

  factory Command.fromJson(Map<String, dynamic> json) => Command(
        // 빈 ID 는 repairDuplicateIds 가 새로 채운다.
        id: json['id']?.toString().trim(),
        name: _text(json['name']),
        type: CommandType.parse(json['type']?.toString()),
        target: _text(json['target']),
        args: _text(json['args']),
        workingDir: _text(json['workingDir']),
        keywords: _text(json['keywords']),
        runCount: (json['runCount'] as num?)?.toInt() ?? 0,
        lastRun: DateTime.tryParse(_text(json['lastRun'])),
      );

  /// config.yaml 에 적을 내용. 사람이 읽기 쉽게 이름부터 쓰고, 빈 값은 뺀다.
  /// 실행 기록(runCount, lastRun)은 usage.json 에 따로 적는다 ([AppConfig.usageJson]).
  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type.name,
        'target': target,
        if (args.isNotEmpty) 'args': args,
        if (workingDir.isNotEmpty) 'workingDir': workingDir,
        if (keywords.isNotEmpty) 'keywords': keywords,
        'id': id,
      };
}

class AppConfig {
  AppConfig({
    List<Command>? commands,
    this.hotKeyJson,
    this.showWelcome = true,
  }) : commands = commands ?? [];

  final List<Command> commands;

  /// 시작 안내 창 표시 여부 ('다시 보지 않기' 체크 시 false).
  bool showWelcome;

  /// 검색할 때 이름·별칭 외에 경로·URL·명령도 찾는다. false 면 이름과 별칭만.
  bool searchTargets = true;

  /// ID 정리 (config.yaml 을 직접 고치면 생길 수 있음):
  /// - ID 가 비어 있으면 새 ID 를 준다.
  /// - ID 가 겹치면 내용까지 같은 것은 하나만 남기고, 다르면 새 ID 를 준다.
  /// 변경이 있었으면 true (불러올 때 바로 저장해서 파일에도 새 ID 가 적힌다).
  bool repairDuplicateIds() {
    final byId = <String, Command>{};
    final result = <Command>[];
    var changed = false;
    for (var c in commands) {
      if (c.id.isEmpty) {
        c = c.withNewId();
        changed = true;
      }
      final existing = byId[c.id];
      if (existing == null) {
        byId[c.id] = c;
        result.add(c);
      } else if (existing.sameContentAs(c)) {
        changed = true; // 완전 중복 -> 버림
      } else {
        final fixed = c.withNewId();
        byId[fixed.id] = fixed;
        result.add(fixed);
        changed = true;
      }
    }
    if (changed) {
      commands
        ..clear()
        ..addAll(result);
    }
    return changed;
  }

  /// 저장된 전역 단축키 (HotKey.toJson). null 이면 기본값 Ctrl+Shift+Space.
  Map<String, dynamic>? hotKeyJson;

  /// 마지막으로 닫힐 때의 창 위치 (화면 픽셀, 왼쪽 위). null 이면 주 모니터 가운데.
  ({int x, int y})? windowPos;

  /// 창을 연 횟수 (단축키·트레이로 숨겨진 창을 띄운 횟수).
  int openCount = 0;

  /// [openCount] 를 세기 시작한 시각.
  DateTime? openCountSince;

  /// 모든 명령어 실행 횟수 합계.
  int get totalRunCount => commands.fold(0, (sum, c) => sum + c.runCount);

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
        commands: (json['commands'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(Command.fromJson)
            .toList(),
        hotKeyJson: json['hotKey'] as Map<String, dynamic>?,
        showWelcome: json['showWelcome'] as bool? ?? true,
      )..windowPos = switch (json['windowPos']) {
          [final int x, final int y] => (x: x, y: y),
          _ => null,
        }
        ..searchTargets = json['searchTargets'] as bool? ?? true
        ..openCount = (json['openCount'] as num?)?.toInt() ?? 0
        ..openCountSince = DateTime.tryParse(json['openCountSince'] as String? ?? '');

  /// config.yaml 에 적을 설정. 실행 기록·창 위치처럼 자주 바뀌는 값은 [usageJson] 으로 따로 적는다.
  /// (예전 파일에 들어 있던 그 값들은 [AppConfig.fromJson] 이 그대로 읽어 옮긴다.)
  Map<String, dynamic> toJson() => {
        'version': 1,
        'hotKey': hotKeyJson,
        'showWelcome': showWelcome,
        'searchTargets': searchTargets,
        'commands': commands.map((c) => c.toJson()).toList(),
      };

  /// config.yaml 에 실행 기록·창 위치가 들어 있으면 true (예전 형식, usage.json 으로 옮길 대상).
  static bool hasUsageIn(Map<String, dynamic> json) =>
      json.containsKey('windowPos') ||
      json.containsKey('openCount') ||
      json.containsKey('openCountSince') ||
      switch (json['commands']) {
        final List list => list.any((e) => e is Map && (e.containsKey('runCount') || e.containsKey('lastRun'))),
        _ => false,
      };

  /// usage.json 에 적을 내용: 창 위치, 창 연 횟수, 명령어별 실행 기록 (id 로 찾는다).
  Map<String, dynamic> usageJson() => {
        'version': 1,
        if (windowPos case final p?) 'windowPos': [p.x, p.y],
        'openCount': openCount,
        if (openCountSince case final t?) 'openCountSince': t.toIso8601String(),
        'commands': {
          for (final c in commands)
            if (c.runCount != 0 || c.lastRun != null)
              c.id: {
                'runCount': c.runCount,
                if (c.lastRun case final t?) 'lastRun': t.toIso8601String(),
              },
        },
      };

  /// usage.json 내용을 적용한다. 기록이 없는 명령어는 실행한 적 없는 것으로 본다.
  void applyUsage(Map<String, dynamic> json) {
    windowPos = switch (json['windowPos']) {
      [final int x, final int y] => (x: x, y: y),
      _ => null,
    };
    openCount = (json['openCount'] as num?)?.toInt() ?? 0;
    openCountSince = DateTime.tryParse(json['openCountSince']?.toString() ?? '');
    final byId = json['commands'] is Map ? json['commands'] as Map : const {};
    for (var i = 0; i < commands.length; i++) {
      final c = commands[i];
      final u = byId[c.id];
      final runCount = u is Map ? (u['runCount'] as num?)?.toInt() ?? 0 : 0;
      final lastRun = u is Map ? DateTime.tryParse(u['lastRun']?.toString() ?? '') : null;
      commands[i] = Command(
        id: c.id,
        name: c.name,
        type: c.type,
        target: c.target,
        args: c.args,
        workingDir: c.workingDir,
        keywords: c.keywords,
        runCount: runCount,
        lastRun: lastRun,
      );
    }
  }

  /// 처음 실행할 때 보여줄 예시 명령어.
  static AppConfig defaults() => AppConfig(commands: [
        Command(name: '메모장', type: CommandType.open, target: 'notepad.exe', keywords: 'notepad memo'),
        Command(name: '계산기', type: CommandType.open, target: 'calc.exe', keywords: 'calc calculator'),
        Command(name: '다운로드 폴더', type: CommandType.open, target: r'%USERPROFILE%\Downloads', keywords: 'downloads'),
        Command(name: '구글', type: CommandType.open, target: 'https://www.google.com', keywords: 'google'),
        Command(name: 'IP 확인', type: CommandType.shell, target: 'ipconfig', keywords: 'ip network'),
      ]);
}
