import 'package:flutter/material.dart';

import '../models/models.dart';
import '../rules/rules.dart';
import '../theme.dart';
import '../widgets/activity_panel.dart';
import '../widgets/check_table.dart';
import '../widgets/common.dart';
import '../widgets/device_card.dart';

/// Left menu (Overview + one page per component) and the selected page.
class CustomerView extends StatelessWidget {
  final CustomerRecord record;
  final List<SystemPage> pages;
  final String pageId; // 'overview' or a SystemPage.id
  final ValueChanged<String> onSelectPage;

  const CustomerView({
    super.key,
    required this.record,
    required this.pages,
    required this.pageId,
    required this.onSelectPage,
  });

  int _total(RowStatus s) => pages.fold(0, (a, p) => a + p.count(s));

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      final content = _content();
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 0, 24),
              child: SizedBox(width: 250, child: _sideNav()),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: PageStorageKey('page-$pageId'),
                padding: const EdgeInsets.fromLTRB(24, 24, 28, 32),
                child: content,
              ),
            ),
          ],
        );
      }
      return SingleChildScrollView(
        key: PageStorageKey('page-$pageId'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_sideNav(), const SizedBox(height: 16), content],
        ),
      );
    });
  }

  Widget _sideNav() {
    final items = <({String id, String label, int e, int w})>[
      (id: 'overview', label: 'Overview', e: _total(RowStatus.error), w: _total(RowStatus.warn)),
      for (final p in pages) (id: p.id, label: p.title, e: p.count(RowStatus.error), w: p.count(RowStatus.warn)),
    ];
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final n in items)
            _NavItem(
              label: n.label,
              errors: n.e,
              warnings: n.w,
              selected: n.id == pageId,
              onTap: () => onSelectPage(n.id),
            ),
        ],
      ),
    );
  }

  Widget _content() {
    if (pageId == 'overview') return _overview();
    final page = pages.firstWhere((p) => p.id == pageId, orElse: () => pages.first);

    // Devices and PV Links: one expandable card per device.
    final cards = page.cards;
    if (cards != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: cardDecoration(),
            child: CardHeader(
              title: page.title,
              subtitle: '${page.subtitle} · click one to see its statuses, updates and events',
              copyAll: () => copyAllText(page.title, page.rows),
            ),
          ),
          for (final v in cards) ...[const SizedBox(height: 14), DeviceCard(key: ValueKey('${page.id}-${v.title}'), view: v)],
        ],
      );
    }

    final activity = page.activity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckTableCard(page: page),
        if (activity != null) ...[const SizedBox(height: 20), ActivityPanel(activity: activity, deviceName: page.title)],
      ],
    );
  }

  Widget _overview() {
    final issues = <({SystemPage page, CheckRow row})>[
      for (final p in pages)
        for (final r in p.rows)
          if (r.isIssue) (page: p, row: r),
    ]..sort((a, b) => (a.row.status == RowStatus.error ? 0 : 1).compareTo(b.row.status == RowStatus.error ? 0 : 1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          decoration: cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Issues found', style: kH3),
              const SizedBox(height: 12),
              if (issues.isEmpty)
                const Text('No issues found. Everything checks out.',
                    style: TextStyle(color: PwrColors.green, fontWeight: FontWeight.w700))
              else
                for (final i in issues)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _IssueTile(page: i.page, row: i.row, onTap: () => onSelectPage(i.page.id)),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          decoration: cardDecoration(),
          child: LayoutBuilder(builder: (context, c) {
            final now = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Right now, in plain words', style: kH3),
              const SizedBox(height: 8),
              Bullets(record.system.summary),
            ]);
            final events = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Recent events', style: kH3),
              const SizedBox(height: 8),
              Bullets(record.system.events),
            ]);
            return c.maxWidth >= 700
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: now),
                    const SizedBox(width: 24),
                    Expanded(child: events),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [now, const SizedBox(height: 16), events]);
          }),
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final int errors;
  final int warnings;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({required this.label, required this.errors, required this.warnings, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? PwrColors.orangeSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              // Non-uniform borders can't have a borderRadius; the Material above rounds the corners.
              border: Border(left: BorderSide(color: selected ? PwrColors.orange : Colors.transparent, width: 3)),
            ),
            child: Row(children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: 14, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
              ),
              if (errors > 0) ...[CountBubble(errors, isError: true), const SizedBox(width: 6)],
              if (warnings > 0) CountBubble(warnings, isError: false),
            ]),
          ),
        ),
      ),
    );
  }
}

class _IssueTile extends StatelessWidget {
  final SystemPage page;
  final CheckRow row;
  final VoidCallback onTap;

  const _IssueTile({required this.page, required this.row, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final err = row.status == RowStatus.error;
    return Material(
      color: err ? PwrColors.redBg : PwrColors.amberBg,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: err ? PwrColors.red : PwrColors.amberEdge, width: 4)),
          ),
          child: Row(children: [
            StatusBadge(row.status),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: row.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: ' · ${row.flatValue}'),
              ]), style: const TextStyle(fontSize: 14)),
            ),
            const SizedBox(width: 12),
            Text('${page.title} →', style: const TextStyle(fontSize: 13, color: PwrColors.muted)),
          ]),
        ),
      ),
    );
  }
}
