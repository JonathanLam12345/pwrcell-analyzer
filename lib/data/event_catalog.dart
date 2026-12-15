import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// One code from the Confluence "State and Event Diagnostics" pages.
class EventInfo {
  final String code;
  final String type; // 'event' or 'state'
  final String display; // display text, e.g. "battery not ready"
  final String severity; // e.g. "Normal", "Fault (Med)", "Error"
  final String description; // "Internal Description"
  final String diagnosticNotes; // "Internal Diagnostic Notes"

  const EventInfo({
    required this.code,
    required this.type,
    required this.display,
    required this.severity,
    required this.description,
    required this.diagnosticNotes,
  });
}

/// Event and state codes per device type ('battery', 'inverter', 'pv'),
/// loaded from assets/data/event_codes.json (extracted from the
/// Battery, Inverter and PV Link diagnostics PDFs).
class EventCatalog {
  final Map<String, Map<String, EventInfo>> _byDevice;

  const EventCatalog(this._byDevice);

  static const EventCatalog empty = EventCatalog({});

  /// The catalog the app uses. Set once at startup by [load].
  static EventCatalog current = empty;

  static Future<void> load() async {
    // Decode the bytes here rather than with rootBundle.loadString: for
    // files over 50 KB loadString decodes on a background isolate, which
    // never completes inside widget tests.
    try {
      final data = await rootBundle.load('assets/data/event_codes.json');
      final raw = utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      current = EventCatalog.fromJsonString(raw);
    } catch (_) {
      current = empty; // app still works, just without descriptions
    }
  }

  factory EventCatalog.fromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final out = <String, Map<String, EventInfo>>{};
    decoded.forEach((device, codes) {
      final m = <String, EventInfo>{};
      (codes as Map<String, dynamic>).forEach((code, v) {
        final j = v as Map<String, dynamic>;
        m[code.toUpperCase()] = EventInfo(
          code: code,
          type: (j['type'] ?? '').toString(),
          display: (j['display'] ?? '').toString(),
          severity: (j['severity'] ?? '').toString(),
          description: (j['description'] ?? '').toString(),
          diagnosticNotes: (j['diagnosticNotes'] ?? '').toString(),
        );
      });
      out[device] = m;
    });
    return EventCatalog(out);
  }

  /// Look up [code] for a device type. Handles wildcard codes such as
  /// "0x840*" (any last digit).
  EventInfo? lookup(String? deviceType, String code) {
    if (deviceType == null) return null;
    final m = _byDevice[deviceType];
    if (m == null) return null;
    final c = code.trim().toUpperCase();
    final exact = m[c];
    if (exact != null) return exact;
    for (final e in m.entries) {
      final k = e.key;
      if (k.endsWith('*') && c.startsWith(k.substring(0, k.length - 1))) return e.value;
    }
    return null;
  }
}
