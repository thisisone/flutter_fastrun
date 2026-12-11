/// 검색창의 '/memo …' 입력 해석.
///
/// - '/memo'            : 기본 메모 (memo.md)
/// - '/memo 단어 …'     : 이름에 단어가 모두 들어간 메모 (memo_이름.md) 찾기.
///                        한 단어가 메모 이름과 똑같으면 그 메모를 연다.
library;

/// '/memo' 로 시작하는 입력이면 true ('/memos' 처럼 붙여 쓴 것은 아님).
bool isMemoQuery(String text) {
  final t = text.trimLeft().toLowerCase();
  return t == '/memo' || (t.startsWith('/memo') && t.length > 5 && _isSpace(t[5]));
}

bool _isSpace(String ch) => ch.trim().isEmpty;

/// '/memo' 뒤의 검색어들.
List<String> memoQueryWords(String text) {
  final rest = text.trimLeft().substring(5);
  return rest.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
}

/// [words] 가 모두 이름에 들어 있는 메모 (대소문자 무시).
List<String> filterMemoNames(List<String> names, List<String> words) => names.where((n) {
      final lower = n.toLowerCase();
      return words.every((w) => lower.contains(w.toLowerCase()));
    }).toList();

/// 한 단어이고 그 단어와 이름이 같은 메모 (대소문자 무시, 실제 파일 이름으로 돌려줌).
String? exactMemoName(List<String> names, List<String> words) {
  if (words.length != 1) return null;
  final w = words.single.toLowerCase();
  for (final n in names) {
    if (n.toLowerCase() == w) return n;
  }
  return null;
}

/// 메모 이름으로 쓸 수 없으면 그 이유, 쓸 수 있으면 null.
String? memoNameError(String name) {
  if (name.trim().isEmpty) return '메모 이름을 입력하세요';
  if (RegExp(r'\s').hasMatch(name)) return '메모 이름에는 띄어쓰기를 쓸 수 없습니다';
  if (RegExp(r'[\\/:*?"<>|]').hasMatch(name)) return r'메모 이름에는 \ / : * ? " < > | 를 쓸 수 없습니다';
  if (name.endsWith('.')) return '메모 이름은 . 으로 끝날 수 없습니다';
  return null;
}
