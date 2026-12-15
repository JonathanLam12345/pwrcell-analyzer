import 'package:flutter/material.dart';

import '../models/models.dart';
import '../rules/rules.dart';
import '../theme.dart';
import 'check_table.dart';
import 'common.dart';

/// A device's latest updates and events, 5 at a time, with problem rows
/// highlighted red (error) or amber (warning).
class ActivityPanel extends StatelessWidget {
  final DeviceActivity activity;

  /// Device name, used to look up event codes in the diagnostics pages.
  final String deviceName;

  /// Draw its own card (true) or sit inside another card (false).
  final bool framed;

  const ActivityPanel({super.key, required this.activity, required this.deviceName, this.framed = true});

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _UpdatesSection(updates: activity.updates),
        const Divider(height: 1, color: PwrColors.line2),
        _EventsSection(
          events: [
            for (final e in activity.events)
              e.device.isNotEmpty
                  ? e
                  : EventEntry(code: e.code, name: e.name, device: deviceName, time: e.time, daysAgo: e.daysAgo),
          ],
        ),
      ],
    );
    if (!framed) return body;
    return Container(decoration: cardDecoration(), clipBehavior: Clip.antiAlias, child: body);
  }
}

/// Shows the first [initial] rows, with a button to show the rest.
class _Expandable extends StatefulWidget {
  final String title;
  final int total;
  final List<RowStatus> statuses;
  final Widget Function(List<int> shown) table;
  final String emptyText;
  final String Function(List<int> shown) copyText;

  const _Expandable({
    required this.title,
    required this.total,
    required this.statuses,
    required this.table,
    required this.emptyText,
    required this.copyText,
  });

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable> {
  static const int initial = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    // The latest 5, plus any older row that is flagged, so problems never hide.
    final shown = <int>[
      for (var i = 0; i < widget.total; i++)
        if (_all || i < initial || widget.statuses[i] != RowStatus.ok) i,
    ];
    final issues = widget.statuses.where((s) => s != RowStatus.ok).length;
    final hidden = widget.total - shown.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(width: 10),
            if (issues > 0)
              Text('$issues flagged', style: const TextStyle(fontSize: 12, color: PwrColors.redInk, fontWeight: FontWeight.w700)),
            const Spacer(),
            if (widget.total > 0) CopyButton(text: () => widget.copyText(shown), tooltip: 'Copy ${widget.title.toLowerCase()}'),
          ]),
          const SizedBox(height: 10),
          if (widget.total == 0)
            Text(widget.emptyText, style: const TextStyle(color: PwrColors.muted, fontSize: 14))
          else
            Container(
              decoration: BoxDecoration(border: Border.all(color: PwrColors.line2), borderRadius: BorderRadius.circular(10)),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: widget.table(shown)),
            ),
          if (hidden > 0 || (_all && widget.total > initial))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                style: TextButton.styleFrom(foregroundColor: PwrColors.orangeInk, minimumSize: const Size(0, 40)),
                child: Text(_all ? 'Show latest $initial' : 'Show all ${widget.total} ($hidden more)',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}

const TextStyle _head = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: PwrColors.ink);
const TextStyle _cell = TextStyle(fontSize: 12.5, color: PwrColors.ink, fontFeatures: [FontFeature.tabularFigures()]);

WidgetStateProperty<Color?> _rowColor(RowStatus s) => WidgetStateProperty.all(
      s == RowStatus.error ? PwrColors.redBg : (s == RowStatus.warn ? PwrColors.amberBg : null),
    );

DataCell _statusCell(RowStatus s) =>
    DataCell(s == RowStatus.ok ? const Text('OK', style: TextStyle(fontSize: 12, color: PwrColors.muted)) : StatusBadge(s));

class _UpdatesSection extends StatelessWidget {
  final List<DeviceUpdate> updates;

  const _UpdatesSection({required this.updates});

  @override
  Widget build(BuildContext context) {
    final statuses = updates.map(updateStatus).toList();
    final hasTemp = updates.any((u) => u.temp != null);
    String fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    String stateText(DeviceUpdate u) => u.name.isEmpty ? u.state : '${u.state} · ${u.name}';

    return _Expandable(
      title: 'Latest updates',
      total: updates.length,
      statuses: statuses,
      emptyText: 'No updates returned for this device.',
      copyText: (shown) => shown
          .map((i) => updates[i])
          .map((u) => '${u.time}  ${stateText(u)}  ${fmt(u.power)} W  ${fmt(u.voltage)} V${u.temp == null ? '' : '  ${fmt(u.temp!)} °C'}')
          .join('\n'),
      table: (shown) => DataTable(
        headingRowColor: WidgetStateProperty.all(PwrColors.bg),
        headingRowHeight: 36,
        dataRowMinHeight: 34,
        dataRowMaxHeight: 38,
        columnSpacing: 26,
        columns: [
          const DataColumn(label: Text('Status', style: _head)),
          const DataColumn(label: Text('Time', style: _head)),
          const DataColumn(label: Text('State', style: _head)),
          const DataColumn(label: Text('Power (W)', style: _head), numeric: true),
          const DataColumn(label: Text('Voltage (V)', style: _head), numeric: true),
          if (hasTemp) const DataColumn(label: Text('Temp (°C)', style: _head), numeric: true),
        ],
        rows: [
          for (final i in shown)
            DataRow(color: _rowColor(statuses[i]), cells: [
              _statusCell(statuses[i]),
              DataCell(Text(updates[i].time, style: _cell)),
              DataCell(Text(stateText(updates[i]), style: _cell)),
              DataCell(Text(fmt(updates[i].power), style: _cell)),
              DataCell(Text(fmt(updates[i].voltage), style: _cell)),
              if (hasTemp) DataCell(Text(updates[i].temp == null ? '—' : fmt(updates[i].temp!), style: _cell)),
            ]),
        ],
      ),
    );
  }
}

class _EventsSection extends StatelessWidget {
  final List<EventEntry> events;

  const _EventsSection({required this.events});

  @override
  Widget build(BuildContext context) {
    final statuses = eventStatuses(events);
    return _Expandable(
      title: 'Latest events',
      total: events.length,
      statuses: statuses,
      emptyText: 'No events returned for this device.',
      copyText: (shown) => shown.map((i) => events[i]).map((e) {
        final notes = eventNotes(e);
        return '${e.time}  ${e.code} ${e.name}\nDescription: ${eventDescription(e)}${notes.isEmpty ? '' : '\nDiagnostic notes: $notes'}';
      }).join('\n\n'),
      table: (shown) => DataTable(
        headingRowColor: WidgetStateProperty.all(PwrColors.bg),
        headingRowHeight: 36,
        dataRowMinHeight: 34,
        dataRowMaxHeight: double.infinity,
        columnSpacing: 22,
        columns: const [
          DataColumn(label: Text('Status', style: _head)),
          DataColumn(label: Text('Time', style: _head)),
          DataColumn(label: Text('Code', style: _head)),
          DataColumn(label: Text('Name in PWRtools', style: _head)),
          DataColumn(label: Text('Description', style: _head)),
          DataColumn(label: Text('Diagnostic notes', style: _head)),
        ],
        rows: [
          for (final i in shown)
            DataRow(color: _rowColor(statuses[i]), cells: [
              _statusCell(statuses[i]),
              DataCell(Text(events[i].time, style: _cell)),
              DataCell(Text(events[i].code, style: _cell.copyWith(fontWeight: FontWeight.w700))),
              DataCell(_NameCell(event: events[i])),
              DataCell(_CopyText(text: eventDescription(events[i]), what: 'description')),
              DataCell(_CopyText(text: eventNotes(events[i]), what: 'diagnostic notes')),
            ]),
        ],
      ),
    );
  }
}

/// Name in PWRtools plus the severity from the diagnostics pages.
class _NameCell extends StatelessWidget {
  final EventEntry event;

  const _NameCell({required this.event});

  @override
  Widget build(BuildContext context) {
    final info = eventInfo(event);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(event.name, style: _cell),
          if (info != null && info.severity.isNotEmpty)
            Text(info.severity, style: const TextStyle(fontSize: 11.5, color: PwrColors.muted)),
        ],
      ),
    );
  }
}

/// Wrapping text with its own copy button ("—" when empty).
class _CopyText extends StatelessWidget {
  final String text;
  final String what;

  const _CopyText({required this.text, required this.what});

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const Text('—', style: TextStyle(fontSize: 12.5, color: PwrColors.muted));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(text, style: _cell.copyWith(height: 1.4))),
            const SizedBox(width: 6),
            CopyButton(text: () => text, tooltip: 'Copy $what'),
          ],
        ),
      ),
    );
  }
}
