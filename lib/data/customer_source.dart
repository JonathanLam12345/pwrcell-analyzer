import 'dart:async';

import '../models/models.dart';
import 'extension_bridge.dart';
import 'repository.dart';

/// Reports what the data source is doing, shown under "Loading…".
typedef ProgressCallback = void Function(String message);

/// Thrown when no PWRcell system is found for an email.
class CustomerNotFound implements Exception {
  final String email;
  const CustomerNotFound(this.email);

  @override
  String toString() => 'No PWRcell system found for $email';
}

/// Any other failure while reading PWRtools; the message is shown to the agent.
class ScrapeFailed implements Exception {
  final String message;
  const ScrapeFailed(this.message);

  @override
  String toString() => message;
}

/// Where PWRlens gets a customer's system data after a search.
///
/// The loading screen shows while [fetchByEmail] runs and closes when it
/// returns. To connect the PWRtools scraper, write a class that implements
/// this (see [ScraperCustomerSource] below) and swap it in, in main.dart.
abstract class CustomerSource {
  /// Pull everything PWRlens needs for the customer with this email.
  ///
  /// - Call [onProgress] with short status lines as work happens
  ///   (e.g. "Reading the battery…"); they show on the loading screen.
  /// - Return the record when done; the app then opens the customer view.
  /// - Throw [CustomerNotFound] if there is no system for this email.
  /// - Throw anything else for other failures; the message is shown to the agent.
  Future<CustomerRecord> fetchByEmail(String email, {ProgressCallback? onProgress});
}

/// Demo source: reads assets/data/customers.json and waits a moment
/// so the loading screen can be seen. Used until the scraper is connected.
class DemoCustomerSource implements CustomerSource {
  final CustomerRepository repo;

  /// Pretend work time per step; set to Duration.zero to skip the wait.
  final Duration stepDelay;

  DemoCustomerSource(this.repo, {this.stepDelay = const Duration(milliseconds: 600)});

  @override
  Future<CustomerRecord> fetchByEmail(String email, {ProgressCallback? onProgress}) async {
    const steps = [
      'Connecting to PWRtools…',
      'Reading the inverter and REbus Beacon…',
      'Reading the battery and PV Links…',
      'Running the checks…',
    ];
    for (final step in steps) {
      onProgress?.call(step);
      await Future<void>.delayed(stepDelay);
    }

    final q = email.trim().toLowerCase();
    for (final c in repo.all) {
      if (c.customer.email.toLowerCase() == q) return c;
    }
    final partial = repo.searchByEmail(email);
    if (partial.length == 1) return partial.first;
    throw CustomerNotFound(email.trim());
  }
}

/// Real data: asks the PWRlens Chrome extension to read PWRtools for this
/// email. The extension runs its six scrapers in small corner windows and
/// replies with one customer in the same format as assets/data/customers.json.
/// The data goes straight from PWRtools to this page; nothing is stored.
class ScraperCustomerSource implements CustomerSource {
  /// The extension to talk to (changes with Admin Mode in main.dart).
  final String Function() extensionId;

  /// How long to wait for all six scrapers.
  final Duration timeout;

  /// Lets tests fake the extension.
  final Future<Map<String, dynamic>?> Function(String id, Map<String, Object?> message, Duration timeout)? send;

  ScraperCustomerSource({
    required this.extensionId,
    this.timeout = const Duration(minutes: 4),
    this.send,
  });

  static const _steps = [
    'Finding the system in PWRtools…',
    'Reading the customer’s contact details…',
    'Reading the REbus Beacon and inverter…',
    'Reading the battery…',
    'Reading the PV Links…',
    'Still reading PWRtools, nearly there…',
  ];

  @override
  Future<CustomerRecord> fetchByEmail(String email, {ProgressCallback? onProgress}) async {
    final query = email.trim();
    // The extension replies once, at the end, so show the steps on a timer.
    var step = 0;
    onProgress?.call(_steps.first);
    final ticker = Timer.periodic(const Duration(seconds: 6), (_) {
      if (step < _steps.length - 1) step++;
      onProgress?.call(_steps[step]);
    });

    final Map<String, dynamic>? reply;
    try {
      final message = <String, Object?>{'action': 'scrapeCustomer', 'email': query};
      reply = send != null
          ? await send!(extensionId(), message, timeout)
          : await sendToExtension(extensionId(), message, timeout: timeout);
    } finally {
      ticker.cancel();
    }

    if (reply == null) {
      throw ScrapeFailed('The PWRlens Chrome extension didn’t answer. Check it’s installed and turned on, '
          'and that you’re using Chrome.');
    }
    if (reply['success'] == true && reply['record'] is Map<String, dynamic>) {
      onProgress?.call('Running the checks…');
      return CustomerRecord.fromJson(reply['record'] as Map<String, dynamic>);
    }
    if (reply['notFound'] == true) throw CustomerNotFound(query);
    throw ScrapeFailed((reply['error'] ?? 'PWRtools could not be read').toString());
  }
}

/// Sends the demo customer's email to the demo data and every other email
/// to the scraper, so the demo keeps working next to real searches.
class RoutedCustomerSource implements CustomerSource {
  final DemoCustomerSource demo;
  final CustomerSource live;

  RoutedCustomerSource({required this.demo, required this.live});

  bool isDemoEmail(String email) {
    final q = email.trim().toLowerCase();
    return demo.repo.all.any((c) => c.customer.email.toLowerCase() == q);
  }

  @override
  Future<CustomerRecord> fetchByEmail(String email, {ProgressCallback? onProgress}) =>
      isDemoEmail(email)
          ? demo.fetchByEmail(email, onProgress: onProgress)
          : live.fetchByEmail(email, onProgress: onProgress);
}
