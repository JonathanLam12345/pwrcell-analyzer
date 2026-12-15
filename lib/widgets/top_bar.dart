import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../models/models.dart';
import '../theme.dart';
import 'check_table.dart';
import 'common.dart';
import 'lens_logo.dart';


class TopBar extends StatelessWidget {
  final CustomerRepository repo;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final VoidCallback onHome;
  final ValueChanged<CustomerRecord> onOpenCustomer;
  /// Search pressed for an email with no single demo match: the data
  /// source (demo or scraper) decides whether the customer exists.
  final ValueChanged<String> onSearchEmail;
  final CustomerRecord? current;
  final int errors;
  final int warnings;
  final String currentVersion;
  final String? latestVersion;
  final bool isOutdated;
  final VoidCallback onReloadApp;
  final bool isAdmin;
  final ValueChanged<bool> onSetAdmin;

  const TopBar({
    super.key,
    required this.repo,
    required this.searchController,
    required this.searchFocus,
    required this.onHome,
    required this.onOpenCustomer,
    required this.onSearchEmail,
    required this.current,
    required this.errors,
    required this.warnings,
    required this.currentVersion,
    required this.latestVersion,
    required this.isOutdated,
    required this.onReloadApp,
    required this.isAdmin,
    required this.onSetAdmin,
  });

  Widget _versionBadge() {
    final bool hasRemoteVersion =
        latestVersion != null && latestVersion!.isNotEmpty;
    final String label = !hasRemoteVersion
        ? 'Version $currentVersion'
        : isOutdated
        ? 'Version $currentVersion (Click to update)'
        : 'Version $currentVersion (latest)';

    final Color color = !hasRemoteVersion
        ? PwrColors.onNavyMuted
        : isOutdated
        ? const Color(0xFFFF5252)
        : const Color(0xFF4ADE80);

    return MouseRegion(
      cursor: isOutdated ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: isOutdated ? onReloadApp : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isOutdated
                ? const Color(0xFFFF5252).withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isOutdated
                ? Border.all(color: const Color(0xFFFF5252))
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: isOutdated ? FontWeight.w700 : FontWeight.w500,
              decoration:
              isOutdated ? TextDecoration.underline : TextDecoration.none,
              decorationColor: const Color(0xFFFF5252),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: PwrColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 20,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  button: true,
                  label: 'PWRlens home',
                  child: InkWell(
                    onTap: onHome,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        LensMark(size: 30, strokeScale: 1.2),
                        SizedBox(width: 10),
                        Wordmark(),
                      ]),
                    ),
                  ),
                ),


                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: SizedBox(
                    width: double.infinity,
                    child: _EmailSearch(
                      repo: repo,
                      controller: searchController,
                      focusNode: searchFocus,
                      onOpen: onOpenCustomer,
                      onSetAdmin: onSetAdmin,
                      onSearchEmail: onSearchEmail,
                    ),
                  ),
                ),

                if (isAdmin)
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: PwrColors.orange.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: PwrColors.orange),
                    ),
                    child: const Text(
                      'Admin Mode',
                      style: TextStyle(
                        color: Color(0xFFFF9A55),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (current != null)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (errors > 0)
                        CountBubble(errors, isError: true, suffix: 'error'),
                      if (warnings > 0)
                        CountBubble(warnings, isError: false, suffix: 'warning'),
                      _SerialChip(serial: current!.system.serial),
                      Text(
                        '${current!.customer.fullName} · ${current!.system.name} · Sample data',
                        style: const TextStyle(
                            color: Color(0xFFA9B6C6), fontSize: 13),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          const SizedBox(width: 12),
          _versionBadge(),
        ],
      ),
    );
  }

}


class _EmailSearch extends StatelessWidget {
  final CustomerRepository repo;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<CustomerRecord> onOpen;
  final ValueChanged<bool> onSetAdmin;
  final ValueChanged<String> onSearchEmail;

  const _EmailSearch({
    required this.repo,
    required this.controller,
    required this.focusNode,
    required this.onOpen,
    required this.onSetAdmin,
    required this.onSearchEmail,
  });


  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<CustomerRecord>(
      textEditingController: controller,
      focusNode: focusNode,
      displayStringForOption: (c) => c.customer.email,
      optionsBuilder: (value) {
        // Commented out customers.json autocomplete suggestions for now:
        // if (value.text.trim() == 'admin123') {
        //   return const Iterable<CustomerRecord>.empty();
        // }
        // return repo.searchByEmail(value.text);
        return const Iterable<CustomerRecord>.empty();
      },
      onSelected: onOpen,
      fieldViewBuilder: (context, ctrl, node, onSubmitted) {

        void submit() {
          final query = ctrl.text.trim();
          if (query == 'admin123') {
            onSetAdmin(true);
            ctrl.clear();
            node.unfocus();
            showToast(context, 'Admin mode enabled');
            return;
          }

          if (query.isEmpty) return;

          // Commented out customers.json lookup:
          // final hits = repo.searchByEmail(ctrl.text);
          // if (hits.length == 1) {
          //   onOpen(hits.first);
          //   node.unfocus();
          // } else if (hits.isEmpty && query.isNotEmpty) {
          //   showToast(context, 'No customer found for "$query"');
          // } else {
          //   onSubmitted();
          // }

          node.unfocus();
          onSearchEmail(query);
        }
        return Container(
          height: 44,
          padding: const EdgeInsets.only(left: 14, right: 6),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.search, size: 20, color: PwrColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: ctrl,
                focusNode: node,
                keyboardType: TextInputType.emailAddress,
                onSubmitted: (_) => submit(),
                style: const TextStyle(fontSize: 15, color: PwrColors.ink),
                decoration: const InputDecoration(
                  hintText: 'Search by customer email',
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
            FilledButton(
              onPressed: submit,
              style: FilledButton.styleFrom(
                backgroundColor: PwrColors.orange,
                foregroundColor: PwrColors.navy,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                textStyle: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 13),
              ),
              child: const Text('Search'),
            ),
          ]),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    maxWidth: 520, maxHeight: 320),
                child: ListView(
                  padding: const EdgeInsets.all(6),
                  shrinkWrap: true,
                  children: [
                    for (final c in options)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onSelected(c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: PwrColors.navy,
                              child: Text(c.customer.initials,
                                  style: const TextStyle(color: Colors.white,
                                      fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.customer.fullName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    Text('${c.customer.email} · ${c.customer
                                        .city}',
                                        style: const TextStyle(fontSize: 13,
                                            color: PwrColors.muted)),
                                  ]),
                            ),
                            Text('${c.system.name}\n${c.system.serial}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    fontSize: 12, color: PwrColors.muted)),
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The system's serial number with a copy button, shown once a customer is open.
class _SerialChip extends StatelessWidget {
  final String serial;

  const _SerialChip({required this.serial});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(color: PwrColors.navy2, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Text('Serial', style: TextStyle(color: Color(0xFFA9B6C6), fontSize: 12)),
        const SizedBox(width: 8),
        SelectableText(serial,
            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
        const SizedBox(width: 8),
        CopyButton(text: () => serial, tooltip: 'Copy serial number', onLight: false),
      ]),
    );
  }
}
