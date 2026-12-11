import 'package:fastrun/memo_query.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('/memo 입력 판별', () {
    expect(isMemoQuery('/memo'), isTrue);
    expect(isMemoQuery('  /MEMO work'), isTrue);
    expect(isMemoQuery('/memo '), isTrue);
    expect(isMemoQuery('/memos'), isFalse);
    expect(isMemoQuery('/mem'), isFalse);
  });

  test('검색어 나누기', () {
    expect(memoQueryWords('/memo'), isEmpty);
    expect(memoQueryWords('/memo   work  list '), ['work', 'list']);
  });

  test('모든 단어가 들어간 이름만, 대소문자 무시', () {
    final names = ['Work_A', 'work_b', 'home'];
    expect(filterMemoNames(names, ['work']), ['Work_A', 'work_b']);
    expect(filterMemoNames(names, ['B', 'work']), ['work_b']);
    expect(filterMemoNames(names, ['zzz']), isEmpty);
  });

  test('한 단어가 이름과 같으면 그 메모', () {
    expect(exactMemoName(['Work', 'work2'], ['work']), 'Work');
    expect(exactMemoName(['work'], ['work', 'x']), isNull);
    expect(exactMemoName(['work2'], ['work']), isNull);
  });

  test('메모 이름 검사', () {
    expect(memoNameError('work'), isNull);
    expect(memoNameError('회의록_12'), isNull);
    expect(memoNameError(''), isNotNull);
    expect(memoNameError('a b'), isNotNull);
    expect(memoNameError('a/b'), isNotNull);
    expect(memoNameError('a?'), isNotNull);
    expect(memoNameError('abc.'), isNotNull);
  });
}
