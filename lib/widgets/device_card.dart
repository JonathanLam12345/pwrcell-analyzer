import 'package:flutter/material.dart';

import '../rules/rules.dart';
import '../theme.dart';
import 'activity_panel.dart';
import 'check_table.dart';
import 'common.dart';

/// One device (a PV Link, the ICM, the battery…): a summary line that
/// expands to its separate statuses, latest updates and latest events.
/// Starts open when it has a problem.
class DeviceCard extends StatefulWidget {
  final ExpandableView view;

  const DeviceCard({super.key, required this.view});

  @override
  State<DeviceCard> createState() => _DeviceCardState();
}

IconData _iconFor(String kind) {
  switch (kind) {
    case 'pv':
      return Icons.solar_power_outlined;
    case 'battery':
      return Icons.battery_charging_full;
    case 'inverter':
      return Icons.electrical_services;
    case 'beacon':
      return Icons.router_outlined;
    case 'icm':
      return Icons.developer_board;
    default:
      return Icons.help_outline;
  }
}

class _DeviceCardState extends State<DeviceCard> {
  late bool _open = widget.view.summary.isIssue;

  @override
  Widget build(BuildContext context) {
    final v = widget.view;
    final s = v.summary.status;
    final err = s == RowStatus.error;
    final warn = s == RowStatus.warn;
    final edge = err ? PwrColors.red : (warn ? PwrColors.amberEdge : PwrColors.line);
    final headerBg = err ? PwrColors.redBg : (warn ? PwrColors.amberBg : Colors.white);
    final flagged = eventStatuses(v.activity.events).where((x) => x != RowStatus.ok).length +
        v.activity.updates.map(updateStatus).where((x) => x != RowStatus.ok).length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: v.summary.isIssue ? edge : PwrColors.line, width: v.summary.isIssue ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: headerBg,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Semantics(
                button: true,
                expanded: _open,
                label: '${v.title}. ${_open ? 'Collapse' : 'Expand'} details',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: const Color(0xFFFFE9D6), borderRadius: BorderRadius.circular(20)),
                      child: Icon(_iconFor(v.kind), color: PwrColors.orangeInk, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(v.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          if (v.summary.isIssue) StatusBadge(s),
                          if (flagged > 0 && !_open)
                            Text('$flagged flagged in updates/events',
                                style: const TextStyle(fontSize: 12, color: PwrColors.redInk, fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 2),
                        Text(
                          v.line,
                          style: TextStyle(
                            fontSize: 13,
                            color: err ? PwrColors.redInk : (warn ? PwrColors.amberInk : PwrColors.muted),
                            fontWeight: v.summary.isIssue ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ]),
                    ),
                    Text(_open ? 'Hide details' : 'Show details',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PwrColors.ink2)),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.expand_more, color: PwrColors.ink2),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          if (_open) ...[
            const Divider(height: 1, color: PwrColors.line2),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Row(children: [
                const Text('Statuses', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const Spacer(),
                CopyButton(text: () => copyAllText(v.title, v.details), label: 'Copy all'),
              ]),
            ),
            CheckRowsTable(rows: v.details),
            const Divider(height: 1, color: PwrColors.line2),
            ActivityPanel(activity: v.activity, deviceName: v.title, framed: false),
          ],
        ],
      ),
    );
  }
}
