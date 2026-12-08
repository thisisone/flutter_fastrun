import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 처음 실행했을 때 사용법(단축키, 트레이 아이콘)을 알려주는 창.
/// 닫을 때 '다시 보지 않기' 체크 여부를 반환한다.
class WelcomeDialog extends StatefulWidget {
  const WelcomeDialog({super.key, required this.hotKey, this.hotKeyError});

  final String hotKey;
  final String? hotKeyError;

  /// 안내 창이 스크롤 없이 다 보이는 창 크기 (논리 픽셀).
  static const windowSize = Size(640, 600);

  @override
  State<WelcomeDialog> createState() => _WelcomeDialogState();
}

class _WelcomeDialogState extends State<WelcomeDialog> {
  bool _dontShowAgain = false;

  void _close() => Navigator.pop(context, _dontShowAgain);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget row(IconData icon, Widget content) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(width: 14),
              Expanded(child: content),
            ],
          ),
        );

    // barrierDismissible: false 인 다이얼로그는 Esc 를 무시하므로 직접 처리한다.
    // (Esc 로 닫아도 '다시 보지 않기' 체크 상태를 반영)
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: AlertDialog(
        // 창이 그래도 작으면(작은 화면 등) 넘치지 않고 스크롤된다.
        scrollable: true,
        title: const Row(
          children: [
            Icon(Icons.bolt, size: 28),
            SizedBox(width: 8),
            Flexible(child: Text('FastRun 이 실행되었습니다')),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row(
                Icons.keyboard,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(TextSpan(children: [
                      _keyCap(widget.hotKey, scheme),
                      const TextSpan(text: '  를 누르면 언제든 이 창이 열립니다.'),
                    ])),
                    const SizedBox(height: 4),
                    Text(
                      '한 번 더 누르거나 Esc 를 누르면 숨겨집니다. 단축키는 설정에서 바꿀 수 있습니다.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (widget.hotKeyError != null) ...[
                      const SizedBox(height: 4),
                      Text(widget.hotKeyError!,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                    ],
                  ],
                ),
              ),
              row(
                Icons.notifications_none,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(TextSpan(children: [
                      const TextSpan(text: '작업 표시줄 오른쪽 트레이에 '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Image.asset('assets/tray_icon.png', width: 18, height: 18),
                      ),
                      const TextSpan(text: ' 아이콘이 있습니다.'),
                    ])),
                    const SizedBox(height: 4),
                    Text(
                      '클릭하면 창이 열리고, 우클릭하면 설정·종료 메뉴가 나옵니다.\n'
                      '아이콘이 안 보이면 트레이의 ^ (숨겨진 아이콘) 를 눌러 보세요.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              row(
                Icons.search,
                const Text('검색어를 입력하고 ↑↓ 로 고른 뒤 Enter 로 실행하세요.'),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _dontShowAgain = !_dontShowAgain),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: _dontShowAgain,
                  onChanged: (v) => setState(() => _dontShowAgain = v ?? false),
                ),
                const Text('다시 보지 않기'),
                const SizedBox(width: 8),
              ],
            ),
          ),
          FilledButton(
            autofocus: true,
            onPressed: _close,
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  InlineSpan _keyCap(String label, ColorScheme scheme) => WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      );
}
