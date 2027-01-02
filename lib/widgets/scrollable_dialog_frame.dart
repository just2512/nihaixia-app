import 'package:flutter/material.dart';

/// Dialog frame whose whole body scrolls inside the space left above the IME.
///
/// `AlertDialog` lays out its title, content and actions inside a Column with
/// fixed minimum heights. Forms that auto-focus a text field therefore throw
/// `RenderFlex overflowed` at 200% text scale when the keyboard opens on a
/// short/landscape window. This frame keeps a single scroll view so the form
/// stays reachable at any remaining height and matches Material dialog styling.
class ScrollableDialogFrame extends StatelessWidget {
  const ScrollableDialogFrame({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              ...children,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
