import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';

import '../models.dart';

/// 끌어다 놓은 항목에서 경로(또는 URL)를 꺼낸다. 여러 개면 첫 번째.
String? droppedPath(Iterable<DropItem> items) => pickDroppedPath(items.map((item) => switch (item) {
      DropFileItem(:final localPath) => (localPath: localPath, text: null),
      DropDirectoryItem(:final localPath) => (localPath: localPath, text: null),
      DropStringItem(:final value) => (localPath: null, text: value),
    }));

/// [droppedPath] 의 판단 규칙 (XFile 없이 테스트할 수 있게 분리).
/// 파일/폴더는 로컬 경로, 문자열은 URL 처럼 생긴 경우만 사용.
String? pickDroppedPath(Iterable<({String? localPath, String? text})> items) {
  for (final item in items) {
    if (item.localPath case final p? when p.isNotEmpty) return p;
    final text = item.text?.trim();
    if (text != null && RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]+:').hasMatch(text)) {
      return text.split(RegExp(r'\r?\n')).first; // 브라우저 주소창/링크에서 끌어온 URL
    }
  }
  return null;
}

/// 경로 칸에 놓은 경로 반영.
/// 열기 유형은 칸 전체를 바꾸고, 명령 유형은 커서 위치에 (공백 있으면 따옴표로 감싸서) 넣는다.
TextEditingValue applyDroppedPath(CommandType type, TextEditingValue current, String path) {
  if (type == CommandType.open) {
    return TextEditingValue(text: path, selection: TextSelection.collapsed(offset: path.length));
  }
  final quoted = path.contains(' ') ? '"$path"' : path;
  final text = current.text;
  final sel = current.selection;
  final start = sel.isValid ? sel.start : text.length;
  final end = sel.isValid ? sel.end : text.length;
  return TextEditingValue(
    text: text.replaceRange(start, end, quoted),
    selection: TextSelection.collapsed(offset: start + quoted.length),
  );
}

/// 이름 자동 채우기용: 'C:\...\Code.exe' -> 'Code', 'D:\work\' -> 'work'. URL 이면 null.
String? nameFromPath(String path) {
  if (path.contains('://')) return null;
  final base = path.replaceAll(RegExp(r'[\\/]+$'), '').split(RegExp(r'[\\/]')).last;
  final name = base.replaceFirst(RegExp(r'\.(exe|lnk|url|bat|cmd)$', caseSensitive: false), '');
  return name.isEmpty ? null : name;
}
