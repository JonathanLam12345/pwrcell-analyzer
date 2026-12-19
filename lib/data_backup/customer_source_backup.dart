import 'dart:async';

import '../models/models.dart';
import '../data/repository.dart';

/// Reports what the data source is doing, shown under "Loading…".
typedef ProgressCallback = void Function(String message);

/// Thrown when no PWRcell system is found for an email.
class CustomerNotFound implements Exception {
  final String email;
  const CustomerNotFound(this.email);

  @override
  String toString() => 'No PWRcell system found for $email';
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

/// Where the PWRtools scraper plugs in. Fill in fetchByEmail, then in
/// main.dart change `DemoCustomerSource(_repo)` to `ScraperCustomerSource()`.
class ScraperCustomerSource implements CustomerSource {
  @override
  Future<CustomerRecord> fetchByEmail(String email, {ProgressCallback? onProgress}) async {
    onProgress?.call('Connecting to PWRtools…');

    // TODO(scraper): run the scraper for `email` and get its JSON output,
    // in the same format as assets/data/customers.json (one customer).
    // Call onProgress('…') between steps so the agent sees what's happening.
    //
    // Example once the scraper returns a JSON string:
    //   final json = await runScraper(email, onProgress);
    //   final repo = CustomerRepository()..loadFromJsonString(json);
    //   if (repo.all.isEmpty) throw CustomerNotFound(email);
    //   return repo.all.first;

    throw UnimplementedError('The PWRtools scraper is not connected yet.');
  }
}
