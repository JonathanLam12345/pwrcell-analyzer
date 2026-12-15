import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/lens_logo.dart';

/// Shown while PWRlens pulls a customer's data (the scraper runs in the
/// background). Closes on its own when the data arrives.
class LoadingScreen extends StatelessWidget {
  final String email;
  final String message; // latest progress line from the data source
  final VoidCallback onCancel;

  const LoadingScreen({super.key, required this.email, required this.message, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Semantics(
            liveRegion: true,
            label: 'Loading data for $email. $message',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PulsingLens(),
                const SizedBox(height: 28),
                const Text('Loading…', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: PwrColors.ink)),
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: const SizedBox(
                    width: 300,
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      color: PwrColors.orange,
                      backgroundColor: PwrColors.line,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    message,
                    key: ValueKey(message),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, color: PwrColors.ink2),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  email,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: PwrColors.muted),
                ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: onCancel,
                  style: TextButton.styleFrom(foregroundColor: PwrColors.ink2, minimumSize: const Size(88, 44)),
                  child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The PWRlens mark on a navy tile, gently pulsing while work runs.
class _PulsingLens extends StatefulWidget {
  const _PulsingLens();

  @override
  State<_PulsingLens> createState() => _PulsingLensState();
}

class _PulsingLensState extends State<_PulsingLens> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  late final Animation<double> _scale = Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(color: PwrColors.navy, borderRadius: BorderRadius.circular(24)),
        alignment: Alignment.center,
        child: const LensMark(size: 64, strokeScale: 1.15),
      ),
    );
  }
}

/// Shown when a lookup fails (no system found, scraper error).
class LookupErrorScreen extends StatelessWidget {
  final String email;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onHome;

  const LookupErrorScreen({super.key, required this.email, required this.message, required this.onRetry, required this.onHome});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: PwrColors.redBg, borderRadius: BorderRadius.circular(18)),
                child: const Icon(Icons.error_outline, color: PwrColors.red, size: 34),
              ),
              const SizedBox(height: 20),
              const Text('Couldn’t load this customer', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: PwrColors.ink2, height: 1.5)),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton(
                    onPressed: onRetry,
                    style: FilledButton.styleFrom(
                      backgroundColor: PwrColors.orange,
                      foregroundColor: PwrColors.navy,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: const Text('Try again'),
                  ),
                  OutlinedButton(
                    onPressed: onHome,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: PwrColors.ink,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Back to home'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
