import 'dart:convert';

import 'package:yaml/yaml.dart';

/// config.yaml 읽기·쓰기.
///
/// 읽기는 package:yaml 로 하고 (JSON 도 YAML 이라 예전 config.json 내용도 읽힌다),
/// 쓰기는 사람이 고치기 쉬운 블록 형식으로 직접 만든다. 문자열은 그대로 써도 같은 값으로
/// 읽히는지 확인하고, 아니면 따옴표로 감싼다.

/// YAML 문서를 읽어 최상위 맵을 돌려준다 (YamlMap → Map, YamlList → List).
Map<String, dynamic> parseYamlMap(String text) {
  final doc = loadYaml(text);
  final plain = _plain(doc);
  if (plain is! Map<String, dynamic>) {
    throw const FormatException('최상위가 "키: 값" 형식이 아닙니다');
  }
  return plain;
}

Object? _plain(Object? v) {
  if (v is YamlMap || v is Map) {
    final m = v as Map;
    return <String, dynamic>{for (final e in m.entries) e.key.toString(): _plain(e.value)};
  }
  if (v is YamlList || v is List) return [for (final e in v as List) _plain(e)];
  return v;
}

/// [map] 을 YAML 문서로. [header] 는 맨 위에 그대로 붙인다 (주석 등).
String toYaml(Map<String, dynamic> map, {String header = ''}) {
  final b = StringBuffer(header);
  _writeMap(b, map, 0);
  return b.toString();
}

void _writeMap(StringBuffer b, Map<String, dynamic> map, int indent) {
  final pad = ' ' * indent;
  for (final e in map.entries) {
    b.write('$pad${e.key}:');
    _writeValue(b, e.value, indent);
  }
}

/// 'key:' 뒤에 값을 쓴다 (같은 줄 또는 다음 줄부터).
void _writeValue(StringBuffer b, Object? v, int indent) {
  if (v is Map<String, dynamic>) {
    if (v.isEmpty) {
      b.writeln(' {}');
    } else {
      b.writeln();
      _writeMap(b, v, indent + 2);
    }
  } else if (v is List) {
    if (v.isEmpty) {
      b.writeln(' []');
    } else if (v.every((e) => e is! Map && e is! List)) {
      // [1, 2] 처럼 한 줄로. 문자열은 쉼표 등이 섞여도 안전하게 따옴표로.
      b.writeln(' [${v.map((e) => e is String ? jsonEncode(e) : _scalar(e, indent + 2)).join(', ')}]');
    } else {
      b.writeln();
      _writeList(b, v, indent + 2);
    }
  } else {
    b.writeln(' ${_scalar(v, indent + 2)}');
  }
}

void _writeList(StringBuffer b, List list, int indent) {
  final pad = ' ' * indent;
  for (final item in list) {
    if (item is Map<String, dynamic> && item.isNotEmpty) {
      // '- 첫키: 값' 다음 키들은 '- ' 만큼 들여 쓴다.
      var first = true;
      for (final e in item.entries) {
        b.write(first ? '$pad- ${e.key}:' : '$pad  ${e.key}:');
        _writeValue(b, e.value, indent + 2);
        first = false;
      }
    } else if (item is Map || item is List) {
      b.writeln('$pad- ${jsonEncode(item)}');
    } else {
      b.writeln('$pad- ${_scalar(item, indent + 2)}');
    }
  }
}

/// 값 하나. 문자열은 가능하면 따옴표 없이, 여러 줄이면 '|' 블록으로.
String _scalar(Object? v, int indent) {
  if (v == null) return 'null';
  if (v is bool || v is num) return v.toString();
  final s = v.toString();
  if (s.isEmpty) return "''";
  if (s.contains('\n')) {
    final block = '|-\n${s.split('\n').map((l) => l.isEmpty ? '' : '${' ' * indent}$l').join('\n')}';
    if (_readsBack(block, s, indent)) return block;
    return jsonEncode(s);
  }
  if (_readsBack(s, s, indent)) return s;
  // '...' 는 \ 를 그대로 둬서 경로를 읽기 쉽다 ('%USERPROFILE%\Downloads').
  final single = "'${s.replaceAll("'", "''")}'";
  if (_readsBack(single, s, indent)) return single;
  return jsonEncode(s);
}

/// 'k: [text]' 를 읽었을 때 [expected] 문자열이 되는지.
bool _readsBack(String text, String expected, int indent) {
  try {
    final doc = loadYaml('k: $text');
    return doc is YamlMap && doc['k'] == expected;
  } catch (_) {
    return false;
  }
}
