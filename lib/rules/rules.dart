import '../models/models.dart';

/// PWRlens checks: turn raw readings into table rows and flag problems.
/// Thresholds and wording live here; edit them in one place.

enum RowStatus { ok, warn, error }

class CheckRow {
  final String label;
  final String value; // may contain \n for multi-line values
  final String description;
  final RowStatus status;

  const CheckRow(this.label, this.value, this.description, [this.status = RowStatus.ok]);

  bool get isIssue => status != RowStatus.ok;

  /// Value on one line, for copying and for the Overview list.
  String get flatValue => value.replaceAll('\n', ' · ');
}

class Thresholds {
  static const double phaseMinV = 240; // PhVphA + PhVphB lower limit
  static const double phaseMaxV = 248; // PhVphA + PhVphB upper limit
  static const double legDeadV = 5; // a leg below this counts as ~0 V
  static const double staleHours = 24; // older data = warning
  static const double coldBatteryC = 5; // battery may stay in Standby below this
  static const double pvDeadV = 1; // PV Link input at/below this = no power
}

const String _todo = 'Description';

String _thousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return n < 0 ? '-$b' : b.toString();
}

String ago(double hours) {
  if (hours < 1) return 'Less than 1 hour ago';
  if (hours < 24) return '${hours.round()} hours ago';
  final d = (hours / 24).floor();
  return d == 1 ? '1 day ago' : '$d days ago';
}

CheckRow _staleRow(double hours) {
  final stale = hours > Thresholds.staleHours;
  return CheckRow(
    'Last status update',
    ago(hours),
    stale
        ? 'No update in over 24 hours. Data on this page may be out of date; ask the customer if the system is online.'
        : 'Data is current.',
    stale ? RowStatus.warn : RowStatus.ok,
  );
}

List<CheckRow> customerRows(CustomerInfo c) => [
      CheckRow('Full name', c.fullName, ''),
      CheckRow('Email', c.email, ''),
      CheckRow('Installed location', c.location, ''),
      CheckRow('Phone number', c.phone, ''),
    ];

List<CheckRow> beaconRows(Beacon b) => [
      _staleRow(b.lastUpdateHours),
      CheckRow('State', b.state, _todo),
      CheckRow(
        'TOU status',
        b.touStatus,
        b.touStatus.toLowerCase() == 'enabled'
            ? 'A time-of-use schedule is controlling when the battery charges and discharges.'
            : 'No time-of-use schedule is active.',
      ),
      CheckRow('Schedule name', b.scheduleName, '[Look up what this schedule does in the schedule document]'),
    ];

List<CheckRow> inverterRows(Inverter i) {
  final total = ((i.phVphA + i.phVphB) * 10).round() / 10;
  final legDead = i.phVphA < Thresholds.legDeadV || i.phVphB < Thresholds.legDeadV;
  final phaseBad = legDead || total < Thresholds.phaseMinV || total > Thresholds.phaseMaxV;
  final min = Thresholds.phaseMinV.toStringAsFixed(0);
  final max = Thresholds.phaseMaxV.toStringAsFixed(0);
  final phaseDesc = phaseBad
      ? '${legDead ? 'One leg reads near 0 V. A breaker may be tripped, or utility voltage is out of specification.' : 'Out of range: the total should be between $min V and $max V. Utility voltage is out of specification.'}'
          ' The customer should contact their electric utility to adjust line voltage to acceptable limits.'
      : 'Within range ($min–$max V).';

  return [
    CheckRow('Inverter model', i.model, _todo),
    _staleRow(i.lastUpdateHours),
    CheckRow('State', i.state, _todo),
    CheckRow('System mode', i.systemMode, _todo),
    CheckRow('Grid profile', i.gridProfile, "Grid settings for the customer's utility. [Confirm what L+M means]"),
    CheckRow('AC power (W)', _thousands(i.acPowerW), _todo),
    CheckRow('CT power (W)', _thousands(i.ctPowerW), _todo),
    CheckRow('DC power (W)', _thousands(i.dcPowerW), _todo),
    CheckRow('EnaIslanding', '${i.enaIslanding}',
        i.enaIslanding == 1 ? 'Islanding mode can be activated.' : 'Islanding is disabled.'),
    CheckRow(
      'Phase voltage',
      'Split-phase\nPhVphA: ${i.phVphA.toStringAsFixed(1)}\nPhVphB: ${i.phVphB.toStringAsFixed(1)}\nTotal: ${total.toStringAsFixed(1)} V',
      phaseDesc,
      phaseBad ? RowStatus.error : RowStatus.ok,
    ),
  ];
}

List<CheckRow> batteryRows(Battery b) {
  final cold = b.tempC < Thresholds.coldBatteryC;
  return [
    CheckRow('Battery state', b.state, _todo),
    CheckRow('DC power (W)', _thousands(b.dcPowerW),
        b.dcPowerW == 0 ? 'Battery is not charging or discharging.' : _todo),
    CheckRow('State of charge (%)', b.socPct.toStringAsFixed(0), _todo),
    CheckRow('Battery module count', '${b.moduleCount}', _todo),
    CheckRow('Absolute Minimum SoC (%)', b.absMinSocPct.toStringAsFixed(0),
        'Lowest charge level (default 2%) where the battery shuts down during an outage. Lowering it gives more usable energy but less reserve for power search; raising it increases reserve but causes earlier shutdown.'),
    CheckRow('Max Reserve SoC (%)', b.maxReserveSocPct.toStringAsFixed(0),
        'Minimum charge reserved for backup power during a utility outage, especially in Self-Supply mode. At this level the battery stops discharging. Default is 30%.'),
    CheckRow(
      'Battery temp',
      '${b.tempC.toStringAsFixed(0)} °C',
      cold
          ? 'Below 41 °F (5 °C): the batteries may stay in Standby and not charge or discharge as the homeowner expects.'
          : 'Below 41 °F (5 °C) the batteries may stay in Standby and not charge or discharge as the homeowner expects.',
      cold ? RowStatus.warn : RowStatus.ok,
    ),
  ];
}

List<CheckRow> pvRows(List<PvLink> list) {
  final anyProducing = list.any((p) => p.inputV > Thresholds.pvDeadV);
  return list.map((p) {
    final dead = p.inputV <= Thresholds.pvDeadV && anyProducing;
    return CheckRow(
      p.name,
      '${p.state}\n${p.inputV.toStringAsFixed(0)} V · ${_thousands(p.powerW)} W',
      dead
          ? 'No power coming in from this solar string${p.since != null ? ' since ${p.since}' : ''}. Check the PV disconnect for this string, then SnapRS devices and wiring.'
          : 'Producing normally.',
      dead ? RowStatus.error : RowStatus.ok,
    );
  }).toList();
}

/// One page in the left menu.
class SystemPage {
  final String id;
  final String title;
  final String subtitle;
  final List<CheckRow> rows;
  final List<BeaconUpdate>? updates;

  const SystemPage({required this.id, required this.title, required this.subtitle, required this.rows, this.updates});

  int count(RowStatus s) => rows.where((r) => r.status == s).length;
}

List<SystemPage> buildPages(CustomerRecord rec) {
  final s = rec.system;
  return [
    SystemPage(id: 'customer', title: 'Customer info', subtitle: 'From SF Pika', rows: customerRows(rec.customer)),
    SystemPage(id: 'beacon', title: 'REbus Beacon', subtitle: '${s.name} · ${s.serial}', rows: beaconRows(s.beacon), updates: s.beacon.updates),
    SystemPage(id: 'inverter', title: 'Inverter', subtitle: s.inverter.model, rows: inverterRows(s.inverter)),
    SystemPage(id: 'battery', title: 'Battery', subtitle: '${s.battery.moduleCount} modules', rows: batteryRows(s.battery)),
    SystemPage(id: 'pv', title: 'PV Links', subtitle: '${s.pvLinks.length} detected', rows: pvRows(s.pvLinks)),
  ];
}
