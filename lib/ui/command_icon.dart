import 'package:flutter/material.dart';

import '../models.dart';

class CommandIcon extends StatelessWidget {
  const CommandIcon({super.key, required this.command, this.color});

  final Command command;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(iconFor(command), color: color, size: 24);

  static IconData iconFor(Command c) {
    switch (c.type) {
      case CommandType.shell:
        return Icons.terminal;
      case CommandType.shellHidden:
        return Icons.play_circle_outline;
      case CommandType.open:
        final t = c.target.trim().toLowerCase();
        if (RegExp(r'^https?:').hasMatch(t)) return Icons.public;
        if (RegExp(r'^[a-z][a-z0-9+.\-]+:').hasMatch(t)) return Icons.link;
        if (t.endsWith('.exe') || t.endsWith('.lnk') || !t.contains(r'\')) return Icons.apps;
        if (RegExp(r'\.[a-z0-9]{1,5}$').hasMatch(t)) return Icons.description_outlined;
        return Icons.folder_outlined;
    }
  }
}
