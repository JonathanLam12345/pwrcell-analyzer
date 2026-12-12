import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';

/// Where PWRlens gets its customers from.
///
/// Today: the bundled demo file assets/data/customers.json.
/// Later: Jonathan's PWRtools scraper can call [loadFromJsonString]
/// with the JSON it produces (same format), so the data never leaves
/// the agent's machine.
class CustomerRepository {
  List<CustomerRecord> _customers = const [];

  List<CustomerRecord> get all => _customers;

  Future<void> loadDemo() async {
    final raw = await rootBundle.loadString('assets/data/customers.json');
    loadFromJsonString(raw);
  }

  /// Accepts either {"customers": [...]} or a single customer object.
  void loadFromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic> && decoded['customers'] is List) {
      _customers = (decoded['customers'] as List)
          .map((c) => CustomerRecord.fromJson(c as Map<String, dynamic>))
          .toList();
    } else if (decoded is Map<String, dynamic>) {
      _customers = [CustomerRecord.fromJson(decoded)];
    } else {
      throw const FormatException('Unrecognised PWRlens JSON');
    }
  }

  /// Case-insensitive partial match on email.
  List<CustomerRecord> searchByEmail(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _customers.where((c) => c.customer.email.toLowerCase().contains(q)).toList();
  }
}
