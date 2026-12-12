import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../rules/rules.dart';
import '../theme.dart';
import 'common.dart';

/// One component page: title bar with "Copy all", then
/// Field | Value (+copy) | What it means. Error rows red, warnings amber.
class CheckTableCard extends StatelessWidget {
  final SystemPage page;

  const CheckTableCard({super.key, required this.page});

  String _allText() =>
      '${page.title}\n${page.rows.map((r) => '${r.label}: ${r.value.replaceAll('\n', ' ')}').join('\n')}';

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(page.title, style: kH3),
                      const SizedBox(height: 2),
                      Text(page.subtitle, style: const TextStyle(fontSize: 12, color: PwrColors.muted)),
                    ],
                  ),
                ),
                CopyButton(text: _allText, label: 'Copy all'),
              ],
            ),
          ),
          const Divider(height: 1, color: PwrColors.line2),
          LayoutBuilder(builder: (context, c) {
            final narrow = c.maxWidth < 640;
            return Column(
              children: [
                for (var i = 0; i < page.rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: PwrColors.line2),
                  _RowView(row: page.rows[i], narrow: narrow),
                ],
              ],
            );
          }),
          if (page.updates != null && page.updates!.isNotEmpty) _UpdatesLog(updates: page.updates!),
        ],
      ),
    );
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
    final desc = row.description.isEmpty ? const SizedBox.shrink() : Text(row.description, style: descStyle);

    final content = narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            label,
            const SizedBox(height: 8),
            value,
            if (row.description.isNotEmpty) ...[const SizedBox(height: 8), desc],
          ])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 26, child: label),
            const SizedBox(width: 16),
            Expanded(flex: 30, child: value),
            const SizedBox(width: 16),
            Expanded(flex: 44, child: desc),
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

  const CopyButton({super.key, required this.text, this.label, this.tooltip});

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
    final color = _done ? PwrColors.green : PwrColors.ink2;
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
        side: BorderSide(color: _done ? PwrColors.green : const Color(0xFFC5CFDA)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.label != null ? 8 : 6)),
        backgroundColor: Colors.white,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: child,
    );
    final tip = widget.tooltip ?? (widget.label == null ? 'Copy to clipboard' : null);
    return tip == null ? btn : Tooltip(message: tip, child: btn);
  }
}

class _UpdatesLog extends StatelessWidget {
  final List<BeaconUpdate> updates;

  const _UpdatesLog({required this.updates});

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(fontSize: 12, fontWeight: FontWeight.w800);
    const cell = TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Updates (last ${updates.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(border: Border.all(color: PwrColors.line2), borderRadius: BorderRadius.circular(10)),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(PwrColors.bg),
                headingRowHeight: 36,
                dataRowMinHeight: 30,
                dataRowMaxHeight: 32,
                columnSpacing: 28,
                columns: const [
                  DataColumn(label: Text('Time (UTC−05:00)', style: head)),
                  DataColumn(label: Text('State', style: head)),
                  DataColumn(label: Text('Name', style: head)),
                  DataColumn(label: Text('Power (W)', style: head), numeric: true),
                  DataColumn(label: Text('Voltage (V)', style: head), numeric: true),
                  DataColumn(label: Text('Temp (°C)', style: head), numeric: true),
                ],
                rows: [
                  for (final u in updates)
                    DataRow(cells: [
                      DataCell(Text(u.time, style: cell)),
                      DataCell(Text(u.state, style: cell)),
                      DataCell(Text(u.name, style: cell)),
                      DataCell(Text(u.power.toStringAsFixed(0), style: cell)),
                      DataCell(Text(u.voltage.toStringAsFixed(1), style: cell)),
                      DataCell(Text(u.temp.toStringAsFixed(1), style: cell)),
                    ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
