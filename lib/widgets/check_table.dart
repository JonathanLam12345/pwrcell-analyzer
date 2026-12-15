import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../rules/rules.dart';
import '../theme.dart';
import 'common.dart';

/// One component page: title bar with "Copy all", then
/// Field | Value (+copy) | What it means (+copy). Error rows red, warnings amber.
class CheckTableCard extends StatelessWidget {
  final SystemPage page;

  const CheckTableCard({super.key, required this.page});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(title: page.title, subtitle: page.subtitle, copyAll: () => copyAllText(page.title, page.rows)),
          const Divider(height: 1, color: PwrColors.line2),
          CheckRowsTable(rows: page.rows),
        ],
      ),
    );
  }
}

/// Text for a table's "Copy all" button.
String copyAllText(String title, List<CheckRow> rows) =>
    '$title\n${rows.map((r) => '${r.label}: ${r.value.replaceAll('\n', ' ')}').join('\n')}';

/// Title, subtitle and an optional "Copy all" button.
class CardHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String Function()? copyAll;

  const CardHeader({super.key, required this.title, required this.subtitle, this.copyAll});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: kH3),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: PwrColors.muted)),
                ],
              ],
            ),
          ),
          if (copyAll != null) CopyButton(text: copyAll!, label: 'Copy all'),
        ],
      ),
    );
  }
}

/// The rows of a check table, without the card around them.
class CheckRowsTable extends StatelessWidget {
  final List<CheckRow> rows;

  const CheckRowsTable({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 640;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: PwrColors.line2),
            _RowView(row: rows[i], narrow: narrow),
          ],
        ],
      );
    });
  }
}

class _RowView extends StatelessWidget {
  final CheckRow row;
  final bool narrow;

  const _RowView({required this.row, required this.narrow});

  @override
  Widget build(BuildContext context) {
    final err = row.status == RowStatus.error;
    final warn = row.status == RowStatus.warn;
    final bg = err ? PwrColors.redBg : (warn ? PwrColors.amberBg : Colors.white);
    final edge = err ? PwrColors.red : (warn ? PwrColors.amberEdge : Colors.transparent);
    final valueStyle = TextStyle(
      fontSize: 14,
      height: 1.45,
      fontWeight: row.isIssue ? FontWeight.w800 : FontWeight.w400,
      color: err ? PwrColors.redInk : (warn ? PwrColors.amberInk : PwrColors.ink),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final descStyle = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: err ? PwrColors.redDesc : (warn ? PwrColors.amberDesc : PwrColors.ink2),
    );

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        if (row.isIssue) ...[const SizedBox(height: 6), StatusBadge(row.status)],
      ],
    );
    final value = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: SelectableText(row.value, style: valueStyle)),
        const SizedBox(width: 8),
        CopyButton(text: () => row.value.replaceAll('\n', ' '), tooltip: 'Copy ${row.label}'),
      ],
    );
    Widget copyable(String text, TextStyle style, String what) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: SelectableText(text, style: style)),
            const SizedBox(width: 8),
            CopyButton(text: () => text, tooltip: 'Copy $what'),
          ],
        );
    final desc = row.description.isEmpty && row.notes.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (row.description.isNotEmpty) copyable(row.description, descStyle, 'description'),
              if (row.notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Diagnostic notes', style: descStyle.copyWith(fontWeight: FontWeight.w800, fontSize: 12.5)),
                const SizedBox(height: 2),
                copyable(row.notes, descStyle, 'diagnostic notes'),
              ],
            ],
          );

    final content = narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            label,
            const SizedBox(height: 8),
            value,
            if (row.description.isNotEmpty || row.notes.isNotEmpty) ...[const SizedBox(height: 8), desc],
          ])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 24, child: label),
            const SizedBox(width: 16),
            Expanded(flex: 30, child: value),
            const SizedBox(width: 16),
            Expanded(flex: 46, child: desc),
          ]);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(left: BorderSide(color: edge, width: 4)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
      child: content,
    );
  }
}

/// Copy-to-clipboard button. Icon only, or with a label ("Copy all").
/// Shows "Copied" for 1.4 s after a click.
class CopyButton extends StatefulWidget {
  final String Function() text;
  final String? label;
  final String? tooltip;

  /// Light outline for white backgrounds; set false on navy.
  final bool onLight;

  const CopyButton({super.key, required this.text, this.label, this.tooltip, this.onLight = true});

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _done = false;
  Timer? _timer;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text()));
    if (!mounted) return;
    setState(() => _done = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _done = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.onLight ? PwrColors.ink2 : Colors.white;
    final color = _done ? (widget.onLight ? PwrColors.green : const Color(0xFF7BE495)) : base;
    final child = widget.label != null
        ? Text(_done ? 'Copied' : widget.label!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color))
        : (_done
            ? Text('Copied', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color))
            : Icon(Icons.copy_rounded, size: 14, color: color));
    final btn = OutlinedButton(
      onPressed: _copy,
      style: OutlinedButton.styleFrom(
        minimumSize: widget.label != null ? const Size(0, 34) : const Size(30, 28),
        padding: EdgeInsets.symmetric(horizontal: widget.label != null ? 12 : 8),
        side: BorderSide(color: _done ? color : (widget.onLight ? const Color(0xFFC5CFDA) : const Color(0xFF4A5C70))),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.label != null ? 8 : 6)),
        backgroundColor: widget.onLight ? Colors.white : PwrColors.navy2,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: child,
    );
    final tip = widget.tooltip ?? (widget.label == null ? 'Copy to clipboard' : null);
    return tip == null ? btn : Tooltip(message: tip, child: btn);
  }
}
