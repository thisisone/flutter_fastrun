import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../models.dart';
import 'command_dialog.dart';

/// 설정 화면과 런처 우클릭 메뉴에서 같이 쓰는 명령어 편집 동작.

/// 새로 추가하거나([command] == null) 기존 명령어를 편집한다.
Future<void> editCommand(BuildContext context, AppController c, [Command? command]) async {
  final result = await _showCommandDialog(context, c, CommandDialog(initial: command));
  if (result != null) await c.upsertCommand(result);
}

/// 명령어 창은 스크롤 없이 다 보이도록 창을 키워서 띄운다.
Future<Command?> _showCommandDialog(BuildContext context, AppController c, CommandDialog dialog) =>
    _withoutAutoHide(
      c,
      () => c.withWindowSize(
        CommandDialog.windowSize,
        () => showDialog<Command>(context: context, builder: (_) => dialog),
      ),
    );

/// [template] 과 같은 설정으로 새 명령어를 만든다.
Future<void> duplicateCommand(BuildContext context, AppController c, Command template) async {
  final result = await _showCommandDialog(context, c, CommandDialog(template: template));
  if (result != null) await c.upsertCommand(result);
}

/// 확인 후 삭제.
Future<void> confirmDeleteCommand(BuildContext context, AppController c, Command command) async {
  final ok = await _withoutAutoHide(
    c,
    () => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('명령어 삭제'),
        content: Text('"${command.name}" 을(를) 삭제할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    ),
  );
  if (ok == true) await c.deleteCommand(command);
}

/// 다이얼로그를 띄운 동안에는 창이 포커스를 잃어도(탐색기에서 경로 복사 등) 숨기지 않는다.
Future<T?> _withoutAutoHide<T>(AppController c, Future<T?> Function() body) async {
  final prev = c.suppressAutoHide;
  c.suppressAutoHide = true;
  try {
    return await body();
  } finally {
    c.suppressAutoHide = prev;
  }
}
