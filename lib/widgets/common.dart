import 'package:flutter/material.dart';

import '../rules/rules.dart';
import '../theme.dart';

/// Renders text with **bold** segments.
class RichLine extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const RichLine(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    final parts = text.split('**');
    return Text.rich(
      TextSpan(
        children: [
          for (var i = 0; i < parts.length; i++)
            TextSpan(text: parts[i], style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w800) : null),
        ],
      ),
      style: style,
    );
  }
}

/// Bulleted list.
class Bullets extends StatelessWidget {
  final List<String> items;

  const Bullets(this.items, {super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 8, right: 10),
                    child: CircleAvatar(radius: 2.5, backgroundColor: PwrColors.ink2),
                  ),
                  Expanded(child: RichLine(t, style: const TextStyle(color: PwrColors.ink2, height: 1.5, fontSize: 14))),
                ],
              ),
            ),
        ],
      );
}

/// Red "Error" / amber "Warning" pill.
class StatusBadge extends StatelessWidget {
  final RowStatus status;

  const StatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final isErr = status == RowStatus.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isErr ? PwrColors.red : PwrColors.amber,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isErr ? 'Error' : 'Warning',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isErr ? Colors.white : PwrColors.navy),
      ),
    );
  }
}

/// Small count bubble for the left menu and header.
class CountBubble extends StatelessWidget {
  final int count;
  final bool isError;
  final String? suffix; // e.g. "errors" for header chips

  const CountBubble(this.count, {super.key, required this.isError, this.suffix});

  @override
  Widget build(BuildContext context) {
    final label = suffix == null ? '$count' : '$count $suffix${count == 1 ? '' : 's'}';
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: EdgeInsets.symmetric(horizontal: suffix == null ? 6 : 12, vertical: suffix == null ? 2 : 6),
      decoration: BoxDecoration(
        color: isError ? PwrColors.red : PwrColors.amber,
        borderRadius: BorderRadius.circular(999),
      ),
      // Center with factors sizes to the text instead of filling the row.
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          label,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: isError ? Colors.white : PwrColors.navy),
        ),
      ),
    );
  }
}

/// Brief snackbar message.
void showToast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
      backgroundColor: PwrColors.navy,
      behavior: SnackBarBehavior.floating,
      width: 320,
      duration: const Duration(milliseconds: 1600),
    ));
}
