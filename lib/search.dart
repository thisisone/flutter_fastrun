import 'models.dart';

/// 검색어로 명령어를 걸러내고 관련도 순으로 정렬한다.
/// 검색어가 비어 있으면 최근/자주 사용한 순서로 보여준다.
/// [includeTargets] 가 false 면 경로·URL·명령은 보지 않고 이름과 별칭으로만 찾는다.
List<Command> searchCommands(List<Command> commands, String query, {bool includeTargets = true}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    final list = [...commands];
    list.sort(_byUsage);
    return list;
  }

  // 공백으로 나눈 단어가 모두 포함된 항목만 (AND). 예: '다 폴' -> '다운로드 폴더'
  final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  final scored = <(Command, int)>[];
  for (final c in commands) {
    var total = 0;
    for (final term in terms) {
      final s = _score(c, term, includeTargets);
      if (s == 0) {
        total = 0;
        break;
      }
      total += s;
    }
    if (total > 0) scored.add((c, total));
  }
  scored.sort((a, b) {
    final byScore = b.$2.compareTo(a.$2);
    return byScore != 0 ? byScore : _byUsage(a.$1, b.$1);
  });
  return scored.map((e) => e.$1).toList();
}

int _byUsage(Command a, Command b) {
  final byCount = b.runCount.compareTo(a.runCount);
  if (byCount != 0) return byCount;
  final at = a.lastRun?.millisecondsSinceEpoch ?? 0;
  final bt = b.lastRun?.millisecondsSinceEpoch ?? 0;
  final byTime = bt.compareTo(at);
  return byTime != 0 ? byTime : a.name.compareTo(b.name);
}

int _score(Command c, String q, bool includeTargets) {
  final name = c.name.toLowerCase();
  final keywords = c.keywords.toLowerCase().split(RegExp(r'[\s,]+')).where((k) => k.isNotEmpty);

  if (name == q) return 1000;
  if (keywords.contains(q)) return 900;
  if (name.startsWith(q)) return 800;
  if (name.split(RegExp(r'[\s\-_.]+')).any((w) => w.startsWith(q))) return 700;
  if (keywords.any((k) => k.startsWith(q))) return 650;
  if (name.contains(q)) return 600;
  if (keywords.any((k) => k.contains(q))) return 500;
  if (includeTargets && c.target.toLowerCase().contains(q)) return 300;
  if (_isSubsequence(q, name)) return 200;
  return 0;
}

/// 'vsc' -> 'visual studio code' 처럼 글자 순서대로 포함되면 매칭.
bool _isSubsequence(String q, String text) {
  var i = 0;
  for (final ch in text.split('')) {
    if (i < q.length && ch == q[i]) i++;
  }
  return i == q.length;
}
