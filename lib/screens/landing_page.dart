import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/lens_logo.dart';

/// First screen: shown on launch and when the PWRlens logo is clicked.
class LandingPage extends StatefulWidget {
  final VoidCallback onTryDemo;

  const LandingPage({super.key, required this.onTryDemo});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  bool _egg = false;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 48),
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 760;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _hero(wide),
                  if (_egg) ...[const SizedBox(height: 28), _eggCard()],
                  const SizedBox(height: 28),
                  _twoUp(wide, _howTo(), _whatsNew()),
                  const SizedBox(height: 28),
                  _about(wide),
                  const SizedBox(height: 28),
                  _makers(wide),
                  const SizedBox(height: 28),
                  _footer(),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _hero(bool wide) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('HACK THE HIVE · HARNESS THE FUTURE',
            style: TextStyle(color: Color(0xFFFF9A55), fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.8)),
        const SizedBox(height: 16),
        Text('See what PWRtools\nis really saying.',
            style: kH1.copyWith(color: Colors.white, fontSize: wide ? 46 : 34)),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: const Text(
            'PWRlens turns raw PWRcell data into plain-language findings, flags what’s wrong in red, and tells you what to try next.',
            style: TextStyle(color: PwrColors.onNavyMuted, fontSize: 17, height: 1.55),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Start by searching a customer’s email above, or',
                style: TextStyle(color: PwrColors.onNavyMuted)),
            FilledButton(
              onPressed: widget.onTryDemo,
              style: FilledButton.styleFrom(
                backgroundColor: PwrColors.orange,
                foregroundColor: PwrColors.navy,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              child: const Text('Try the demo customer'),
            ),
          ],
        ),
      ],
    );

    final eggButton = Tooltip(
      message: _egg ? 'Hide the secret' : 'Something hidden here',
      child: Material(
        color: PwrColors.navy2,
        borderRadius: BorderRadius.circular(40),
        child: InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: () => setState(() => _egg = !_egg),
          child: const SizedBox(
            width: 168,
            height: 168,
            child: Center(child: LensMark(size: 120)),
          ),
        ),
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: PwrColors.navy, borderRadius: BorderRadius.circular(24)),
      child: Stack(
        children: [
          // Watermark
          const Positioned(
            right: -90,
            top: -110,
            child: Opacity(
              opacity: 0.07,
              child: LensMark(size: 520, pulseColor: Colors.white),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 48 : 24, vertical: wide ? 56 : 36),
            child: wide
                ? Row(children: [Expanded(child: text), const SizedBox(width: 32), eggButton])
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: 24), eggButton]),
          ),
        ],
      ),
    );
  }

  Widget _eggCard() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        decoration: BoxDecoration(
          color: PwrColors.orangeSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PwrColors.orange, width: 2),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('YOU FOUND THE EASTER EGG',
                style: TextStyle(color: PwrColors.orangeInk, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.6)),
            SizedBox(height: 8),
            Text('Your thermostat and your battery are family.', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            SizedBox(height: 8),
            Text(
              'ecobee, founded in Toronto in 2007, joined Generac on December 1, 2021. PWRcell’s roots go back to Pika Energy, which Generac bought in 2019. Ever wondered where the “Pika” in SF Pika comes from? Now you know.',
              style: TextStyle(color: PwrColors.ink2, height: 1.6, fontSize: 15),
            ),
          ],
        ),
      );

  Widget _twoUp(bool wide, Widget a, Widget b) => wide
      ? IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: a),
            const SizedBox(width: 24),
            Expanded(child: b),
          ]),
        )
      : Column(children: [a, const SizedBox(height: 24), b]);

  Widget _panel(String title, List<Widget> children) => Container(
        padding: const EdgeInsets.all(28),
        decoration: cardDecoration(radius: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(title, style: kH2.copyWith(fontSize: 22)), const SizedBox(height: 16), ...children],
        ),
      );

  Widget _step(int n, String bold, String rest) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: PwrColors.navy,
            child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: rest),
              ]), style: const TextStyle(height: 1.5, fontSize: 14)),
            ),
          ),
        ]),
      );

  Widget _howTo() => _panel('How to use it', [
        _step(1, 'Search the customer’s email', ' in the bar at the top.'),
        _step(2, 'Start on Overview.', ' Every error and warning is listed there, worst first.'),
        _step(3, 'Open a component', ' from the left menu. Red rows are errors; each one explains what to do.'),
        _step(4, 'Copy what you need', ' into Salesforce with one click.'),
      ]);

  Widget _news(String ver, bool isNew, String bold, String rest) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isNew ? PwrColors.orangeSoft : const Color(0xFFEEF1F5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(ver,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: isNew ? PwrColors.orangeInk : PwrColors.muted)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: rest),
            ]), style: const TextStyle(height: 1.5, fontSize: 14)),
          ),
        ]),
      );

  Widget _whatsNew() => _panel('What’s new', [
        _news('v0.4', true, 'Search by customer email', ' and jump straight to their system.'),
        _news('v0.3', false, 'One page per component', ', with error counts in the menu.'),
        _news('v0.2', false, 'Copy to clipboard', ' on every value, plus Copy all.'),
        _news('v0.1', false, 'Automatic checks', ', like phase voltage outside 240–248 V.'),
      ]);

  Widget _about(bool wide) {
    const style = TextStyle(color: PwrColors.ink2, height: 1.6, fontSize: 15);
    const a = Text(
        'Reviewing a PWRcell system means jumping between PWRtools, PWRfleet and SF Pika. The data is raw, scattered, and error codes are explained only in a Confluence article.',
        style: style);
    const b = Text(
        'PWRlens puts it on one screen, checks the readings for you and explains them in plain language, so every agent can work PWRcell cases with confidence.',
        style: style);
    return _panel('About the concept', [
      wide
          ? const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: a),
              SizedBox(width: 32),
              Expanded(child: b),
            ])
          : const Column(children: [a, SizedBox(height: 12), b]),
    ]);
  }

  Widget _maker(String initial, String name, String role, {bool highlight = false}) => Container(
        padding: const EdgeInsets.all(24),
        decoration: cardDecoration(radius: 20),
        child: Row(children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: highlight ? PwrColors.orange : PwrColors.navy,
            child: Text(initial,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: highlight ? PwrColors.navy : Colors.white)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 2),
              Text(role, style: const TextStyle(color: PwrColors.muted)),
            ]),
          ),
        ]),
      );

  Widget _makers(bool wide) {
    final cards = [
      _maker('J', 'Jonathan', 'Team Leader'),
      _maker('A', 'Anmol', 'Developer'),
      _maker('A', 'Ambuj', 'UI, logo & presentation', highlight: true),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Meet the makers', style: kH2.copyWith(fontSize: 22)),
        const SizedBox(height: 16),
        wide
            ? Row(children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 20),
                Expanded(child: cards[1]),
                const SizedBox(width: 20),
                Expanded(child: cards[2]),
              ])
            : Column(children: [cards[0], const SizedBox(height: 12), cards[1], const SizedBox(height: 12), cards[2]]),
      ],
    );
  }

  Widget _footer() => const Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 8,
        spacing: 24,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            LensMark(size: 20, lensColor: PwrColors.muted, pulseColor: PwrColors.muted, strokeScale: 1.3),
            SizedBox(width: 8),
            Text('PWRlens · Built for Hack the Hive', style: TextStyle(color: PwrColors.muted, fontSize: 13)),
          ]),
          Text('Psst… try clicking the lens.', style: TextStyle(color: PwrColors.muted, fontSize: 13)),
        ],
      );
}
