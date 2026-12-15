import '../data/event_catalog.dart';
import '../models/models.dart';

/// PWRlens checks: turn raw readings into table rows and flag problems.
/// Follows the team's "PWRlens — What to analyze" doc. Thresholds and wording
/// live here; edit them in one place. [Confirm] marks a rule still to be
/// checked with a senior agent or Confluence.

enum RowStatus { ok, warn, error }

class CheckRow {
  final String label;
  final String value; // may contain \n for multi-line values
  final String description;
  final RowStatus status;

  /// Extra "Diagnostic notes" shown under the description (events).
  final String notes;

  const CheckRow(this.label, this.value, this.description, [this.status = RowStatus.ok, this.notes = '']);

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
  static const double batteryStuckHours = 24; // Charge In/Out unchanged this long = stuck
  static const int dayStartHour = 7; // [Confirm] solar checks run from 7 AM…
  static const int dayEndHour = 18; // …until 6 PM, customer's local time
  static const int eventRepeatCount = 3; // [Confirm] same code this many times…
  static const double eventWindowDays = 7; // …within this many days = warning
}

/// Grid profile keyword → time zones where that utility operates.
/// A profile containing the keyword on a system in another zone is flagged.
const Map<String, List<String>> kGridProfileZones = {
  'HECO': ['Pacific/Honolulu'],
  'PREPA': ['America/Puerto_Rico'],
};

/// The 4 digits after "0001" in an RCPn → device type. [Confirm]
const Map<String, String> kRcpnTypes = {
  '0007': 'inverter',
  '0008': 'battery',
  '0012': 'REbus Beacon',
  '0013': 'PV Link',
  '0000': 'ICM',
};

/// Routine codes that are never flagged for repeating (e.g. the daily check-in).
const Set<String> kRoutineEvents = {'0X8030'};

/// Event codes seen so far → plain meaning. Replace with the Confluence list.
const Map<String, String> kEventMeanings = {
  '0X8030': 'Routine daily check-in.',
  '0X8102': 'The device was switched on. [Confirm]',
  '0XB821': 'The battery isn’t ready to charge or discharge. [Confirm causes in Confluence]',
  '0XB901': 'A general fault from the battery management system. [Confirm what to do in Confluence]',
};

// ---------- formatting helpers ----------

String _thousands(num n) {
  final neg = n < 0;
  final s = n.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return neg ? '-$b' : b.toString();
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String ago(double? hours) {
  if (hours == null) return 'Never';
  if (hours < 1 / 60) return 'A few seconds ago';
  if (hours < 1) return (hours * 60).round() == 1 ? '1 minute ago' : '${(hours * 60).round()} minutes ago';
  if (hours < 24) return hours.round() == 1 ? '1 hour ago' : '${hours.round()} hours ago';
  final d = (hours / 24).floor();
  return d == 1 ? '1 day ago' : '$d days ago';
}

String fmtTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Short name of the agent's own time zone ("EST"; "Eastern Standard Time" → "EST").
String agentZoneAbbrev([DateTime? now]) {
  final n = (now ?? DateTime.now()).timeZoneName;
  if (n.length <= 5) return n;
  return n.split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).join().toUpperCase();
}

// ---------- the customer's clock ----------

/// The customer's wall-clock time now, held in a UTC DateTime's fields.
DateTime customerClock(CustomerInfo c, {DateTime? nowUtc}) {
  final utc = nowUtc ?? DateTime.now().toUtc();
  final demo = c.demoLocalTime;
  if (demo != null && demo.contains(':')) {
    final parts = demo.split(':');
    final h = int.tryParse(parts[0].trim()) ?? 12;
    final m = int.tryParse(parts[1].trim()) ?? 0;
    return DateTime.utc(utc.year, utc.month, utc.day, h, m);
  }
  return utc.add(Duration(minutes: (c.utcOffsetHours * 60).round()));
}

/// The same moment on the agent's clock.
DateTime agentClock(CustomerInfo c, DateTime customerWall, {Duration? agentOffset}) {
  final offset = agentOffset ?? DateTime.now().timeZoneOffset;
  return customerWall.subtract(Duration(minutes: (c.utcOffsetHours * 60).round())).add(offset);
}

bool isDaylight(DateTime customerWall) =>
    customerWall.hour >= Thresholds.dayStartHour && customerWall.hour < Thresholds.dayEndHour;

CheckRow _staleRow(double hours, {String what = 'Readings'}) {
  final stale = hours > Thresholds.staleHours;
  return CheckRow(
    'Last status update',
    ago(hours),
    stale
        ? 'No update in over 24 hours. $what on this page may be out of date; ask the customer if the system is online.'
        : 'Data is current.',
    stale ? RowStatus.warn : RowStatus.ok,
  );
}

CheckRow _softwareRow(String version, String what) => CheckRow(
      'Software version',
      version.isEmpty ? 'Not read' : version,
      '$what firmware. [Confirm the current version] Flag when older than current.',
    );

// ---------- customer ----------

List<CheckRow> customerRows(CustomerInfo c, {required DateTime customerWall, DateTime? agentWall, String? agentZone}) {
  final rows = [
    CheckRow('Full name', c.fullName, ''),
    CheckRow('Email', c.email, 'Used to search for the customer in PWRlens.'),
    CheckRow('Installed location', c.location, ''),
    CheckRow('Phone number', c.phone, ''),
  ];
  if (c.timeZone.isNotEmpty || c.demoLocalTime != null) {
    final zone = c.timeZoneAbbrev.isEmpty ? '' : ' ${c.timeZoneAbbrev}';
    final agent = agentWall == null ? '' : ' (${fmtTime(agentWall)} ${agentZone ?? agentZoneAbbrev()})';
    rows.add(CheckRow(
      'Customer’s local time',
      '${fmtTime(customerWall)}$zone$agent',
      'Worked out from the time zone PWRtools shows (“System reporting in ${c.timeZone.isEmpty ? '…' : c.timeZone}”). '
          'Low or zero solar at night is normal, so PWRlens uses this before flagging PV Links.',
    ));
  }
  return rows;
}

// ---------- devices ----------

/// Likely device type from an RCPn like 00010008C993 → "battery".
String? guessDeviceType(String rcpn) {
  final r = rcpn.trim().toUpperCase();
  if (r.length < 8 || !r.startsWith('0001')) return null;
  return kRcpnTypes[r.substring(4, 8)];
}

List<CheckRow> deviceRows(List<Device> devices) {
  return devices.map((d) {
    final state = d.state.trim();
    final upper = state.toUpperCase();
    final unknown = d.name.trim().toLowerCase() == 'unknown';
    final guess = guessDeviceType(d.rcpn);
    final bad = upper == 'ERROR' || upper == 'DEVICE OFFLINE';

    final parts = <String>[];
    if (bad) {
      parts.add(upper == 'ERROR' ? 'This device reports an error.' : 'This device isn’t talking to the system.');
    }
    if (unknown) {
      parts.add(guess == null
          ? 'PWRtools doesn’t know what this device is.'
          : 'PWRtools lists it as “unknown”. Its RCPn suggests a $guess. [Confirm]');
    }
    final status = bad ? RowStatus.error : (unknown ? RowStatus.warn : RowStatus.ok);

    final update = d.lastUpdateHours == null ? '' : '\nUpdated ${ago(d.lastUpdateHours).toLowerCase()}';
    return CheckRow(
      unknown && guess != null ? 'Unknown ($guess?)' : d.name,
      '$state\nRCPn ${d.rcpn}$update',
      parts.join(' '),
      status,
    );
  }).toList();
}

String _deviceKind(Device d) {
  final n = d.name.toLowerCase();
  if (n.contains('pv link')) return 'pv';
  if (n.contains('battery')) return 'battery';
  if (n.contains('inverter')) return 'inverter';
  if (n.contains('beacon')) return 'beacon';
  if (n.contains('icm')) return 'icm';
  final guess = guessDeviceType(d.rcpn);
  if (guess == 'PV Link') return 'pv';
  if (guess == 'REbus Beacon') return 'beacon';
  return guess ?? 'unknown';
}

/// Devices page: one expandable card per device, with that device's
/// updates and events (taken from its own page where it has one).
List<ExpandableView> deviceViews(PwrSystem s) {
  final rows = deviceRows(s.devices);
  DeviceActivity activityFor(Device d) {
    if (!d.activity.isEmpty) return d.activity;
    switch (_deviceKind(d)) {
      case 'beacon':
        return s.beacon.activity;
      case 'inverter':
        return s.inverter.activity;
      case 'battery':
        return d.name.toLowerCase() == 'unknown' ? const DeviceActivity() : s.battery.activity;
      case 'pv':
        for (final p in s.pvLinks) {
          if (p.name.toLowerCase() == d.name.toLowerCase()) return p.activity;
        }
    }
    return const DeviceActivity();
  }

  return [
    for (var i = 0; i < s.devices.length; i++)
      () {
        final d = s.devices[i];
        final r = rows[i];
        final details = <CheckRow>[
          CheckRow('State', d.state, r.description.isEmpty ? 'As shown in the Device List.' : r.description, r.status),
          CheckRow('RCPn', d.rcpn, 'The device’s serial number.'),
          if (d.lastUpdateHours != null) _staleRow(d.lastUpdateHours!),
          if (d.name.toLowerCase() == 'unknown' && guessDeviceType(d.rcpn) != null)
            CheckRow('Likely type', guessDeviceType(d.rcpn)!, 'Guessed from the RCPn prefix. [Confirm]'),
        ];
        final update = d.lastUpdateHours == null ? '' : ' · updated ${ago(d.lastUpdateHours).toLowerCase()}';
        return ExpandableView(
          title: r.label,
          line: '${d.state} · RCPn ${d.rcpn}$update',
          kind: _deviceKind(d),
          summary: r,
          details: details,
          activity: activityFor(d),
        );
      }(),
  ];
}

// ---------- REbus Beacon ----------

List<CheckRow> beaconRows(Beacon b) {
  final touOn = b.touStatus.toLowerCase() == 'enabled';
  final invalidNext = b.nextChangeAt.toLowerCase().contains('invalid');
  return [
    _staleRow(b.lastUpdateHours, what: 'Data'),
    CheckRow('State', b.state,
        'The Beacon’s current state. PWRtools also shows states as codes, e.g. 0x0010 DISABLED, 0x0820 GRID CONNECTED. [Confirm what each state means]'),
    CheckRow('TOU status', b.touStatus,
        touOn ? 'A time-of-use schedule controls when the battery charges and discharges.' : 'No time-of-use schedule is active.'),
    CheckRow('Schedule name', b.scheduleName.isEmpty ? 'None' : b.scheduleName,
        '[Look up what this schedule does in the schedule document.]'),
    if (b.nextChangeAt.isNotEmpty)
      CheckRow(
        'Next change at',
        b.nextChangeAt,
        touOn && invalidNext
            ? 'TOU is enabled but PWRtools has no valid next change time. The schedule may not be running. [Confirm]'
            : 'When the TOU schedule next switches. Shows “Invalid date” when TOU is disabled.',
        touOn && invalidNext ? RowStatus.warn : RowStatus.ok,
      ),
    if (b.firstUpdate.isNotEmpty)
      CheckRow('First update', b.firstUpdate, 'When the system first reported; roughly its install date. Useful for warranty questions.'),
    if (b.softwareVersion.isNotEmpty) _softwareRow(b.softwareVersion, 'Beacon'),
  ];
}

// ---------- inverter ----------

List<CheckRow> inverterRows(Inverter i, {String timeZone = ''}) {
  final total = ((i.phVphA + i.phVphB) * 10).round() / 10;
  final legDead = i.phVphA < Thresholds.legDeadV || i.phVphB < Thresholds.legDeadV;
  final phaseBad = legDead || total < Thresholds.phaseMinV || total > Thresholds.phaseMaxV;
  final min = Thresholds.phaseMinV.toStringAsFixed(0);
  final max = Thresholds.phaseMaxV.toStringAsFixed(0);
  final phaseDesc = phaseBad
      ? '${legDead ? 'One leg reads near 0 V: a breaker may be tripped, or utility voltage is out of specification.' : 'Out of range: the total should be between $min V and $max V. Utility voltage is out of specification or a breaker is tripped.'}'
          ' The customer should contact their electric utility to adjust line voltage to acceptable limits.'
      : 'The two legs added together. Normal is $min–$max V.';

  // Grid profile vs time zone.
  String? profileMismatch;
  final profile = i.gridProfile.toUpperCase();
  if (timeZone.isNotEmpty) {
    kGridProfileZones.forEach((key, zones) {
      if (profile.contains(key) && !zones.contains(timeZone)) {
        profileMismatch = 'The $key profile is for ${zones.join(' or ')}, but this system reports in $timeZone. Check the grid profile matches the customer’s utility.';
      }
    });
  }

  final changed = i.setpoints.where((s) => !s.isDefault && !s.name.toUpperCase().startsWith('CRC')).toList();
  final rated = i.ratedPowerW > 0 ? ' PWRtools lists it as rated ${_thousands(i.ratedPowerW)} W.' : '';

  return [
    CheckRow('Inverter model', i.model, 'The inverter model.$rated'),
    _staleRow(i.lastUpdateHours),
    CheckRow(
      'State',
      i.state,
      'Anything other than Grid connected while the utility is up is a problem. [Confirm the list of states]',
      i.state.toUpperCase() == 'ERROR' ? RowStatus.error : RowStatus.ok,
    ),
    CheckRow('System mode', i.systemMode,
        'How the system uses the battery. Self Supply is another mode seen in PWRtools. [Confirm: what each mode does]'),
    CheckRow(
      'Grid profile',
      i.gridProfile,
      profileMismatch ??
          'The utility’s grid rules the inverter follows. HECO is Hawaiian Electric; SRD V1.1 is likely its Source Requirements Document, version 1.1. [Confirm SRD and what L+M means]',
      profileMismatch == null ? RowStatus.ok : RowStatus.warn,
    ),
    CheckRow('AC power (W)', _thousands(i.acPowerW),
        'Power on the inverter’s AC side, to the home and grid. A negative value likely means power flowing in. [Confirm]'),
    CheckRow('CT power (W)', _thousands(i.ctPowerW),
        'Power measured by the current sensors (CTs) at the utility connection. The sign shows importing or exporting. [Confirm which sign is export]'),
    CheckRow('DC power (W)', _thousands(i.dcPowerW), 'Power on the DC side (REbus): solar plus battery.'),
    CheckRow('EnaIslanding', '${i.enaIslanding}',
        i.enaIslanding == 1 ? 'Islanding can activate, so the home gets backup power in an outage.' : 'Islanding is disabled: no backup power in an outage.'),
    CheckRow(
      'Phase voltage',
      'Split-phase\nPhVphA: ${i.phVphA.toStringAsFixed(1)}\nPhVphB: ${i.phVphB.toStringAsFixed(1)}\nTotal: ${total.toStringAsFixed(1)} V',
      phaseDesc,
      phaseBad ? RowStatus.error : RowStatus.ok,
    ),
    if (i.softwareVersion.isNotEmpty) _softwareRow(i.softwareVersion, 'Inverter'),
    if (i.setpoints.isNotEmpty)
      CheckRow(
        'Changed setpoints',
        changed.isEmpty ? 'None' : changed.map((s) => '${s.name} = ${_num(s.value)} (default ${_num(s.defaultValue)})').join('\n'),
        changed.isEmpty
            ? 'Every setpoint is at its default.'
            : 'Settings not at their default, from the Setpoints tab. Worth asking if an installer changed them. [Confirm what each setpoint means]',
        changed.isEmpty ? RowStatus.ok : RowStatus.warn,
      ),
  ];
}

// ---------- battery ----------

/// SoC setpoints are shown ×10 in PWRtools (200 = 20%). [Confirm]
CheckRow _socSetpointRow(Battery b, String key, String label, String desc) {
  final s = b.setpoint(key);
  if (s == null) return CheckRow(label, 'Not read', 'PWRtools didn’t show this setpoint.');
  final changed = !s.isDefault;
  return CheckRow(
    label,
    _num(s.value / 10),
    changed ? '$desc Changed from the default of ${_num(s.defaultValue / 10)}%.' : '$desc Default ${_num(s.defaultValue / 10)}%.',
    changed ? RowStatus.warn : RowStatus.ok,
  );
}

List<CheckRow> batteryRows(Battery b) {
  final cold = b.tempC < Thresholds.coldBatteryC;
  final isError = b.state.toUpperCase() == 'ERROR';
  final reserve = b.setpoint('MinSoCRsrv');
  final reservePct = reserve == null ? null : reserve.value / 10;
  final belowReserve = reservePct != null && b.socPct < reservePct;
  final missingModules = b.modulesInstalled != null && b.moduleCount < b.modulesInstalled!;
  final stuck = b.chargeUnchangedHours >= Thresholds.batteryStuckHours;
  final chg = b.setpoint('ChgCurLim');

  return [
    if (b.rcpn.isNotEmpty) CheckRow('RCPn', b.rcpn, 'The battery’s serial number.'),
    _staleRow(b.lastUpdateHours),
    CheckRow(
      'Battery state',
      b.state,
      isError
          ? 'The battery reports an error. Check the Events page for the code and the Devices page for offline modules.'
          : 'Standby = not charging or discharging.',
      isError ? RowStatus.error : RowStatus.ok,
    ),
    CheckRow('DC power (W)', _thousands(b.dcPowerW),
        b.dcPowerW == 0 ? 'Battery is not charging or discharging.' : 'Power into or out of the battery. [Confirm which sign is charging]'),
    CheckRow(
      'State of charge (%)',
      _num(b.socPct),
      belowReserve
          ? 'Below the reserve minimum of ${_num(reservePct ?? 0)}%: the battery is holding less backup than it should.'
          : 'How full the battery is.',
      belowReserve ? RowStatus.warn : RowStatus.ok,
    ),
    CheckRow(
      'Battery module count',
      '${b.moduleCount}',
      missingModules
          ? 'Only ${b.moduleCount} of ${b.modulesInstalled} installed modules are reporting.'
          : 'Modules in the cabinet.',
      missingModules ? RowStatus.error : RowStatus.ok,
    ),
    if (b.ratedEnergyWh > 0) CheckRow('Rated energy capacity (Wh)', _thousands(b.ratedEnergyWh), 'How much energy the cabinet can store.'),
    _socSetpointRow(b, 'MinSoCAbs', 'Absolute Minimum SoC (%)',
        'The lowest charge level, where the battery shuts down during an outage. Lowering it gives more usable energy but less reserve for power search; raising it increases reserve but causes earlier shutdown.'),
    _socSetpointRow(b, 'MaxSoCAbs', 'Absolute Maximum SoC (%)',
        'The highest charge the battery is allowed to reach. Below 100%, the battery can’t fully charge.'),
    _socSetpointRow(b, 'MinSoCRsrv', 'Reserve Minimum SoC (%)',
        'The minimum charge reserved to guarantee backup power for local loads in a utility outage, especially in Self Supply mode. At this level the battery stops discharging. Lowering it gives more daily capacity but less backup; raising it does the opposite. [Confirm the default: PWRtools says 20%, our notes say 30%]'),
    _socSetpointRow(b, 'MaxSoCRsrv', 'Reserve Maximum SoC (%)', '[Confirm what this setting does]'),
    if (chg != null)
      CheckRow(
        'Charge current limit',
        _num(chg.value),
        chg.value < chg.defaultValue
            ? 'Below the default of ${_num(chg.defaultValue)}: the battery charges more slowly. [Confirm the unit]'
            : 'The most current the battery may charge at. Default ${_num(chg.defaultValue)}. [Confirm the unit]',
        chg.isDefault ? RowStatus.ok : RowStatus.warn,
      ),
    CheckRow(
      'Battery temp (°C)',
      _num(b.tempC),
      'Below 41 °F (5 °C), the batteries may remain in Standby and won’t charge or discharge as the homeowner expects.',
      cold ? RowStatus.warn : RowStatus.ok,
    ),
    if (b.stackVoltageV > 0) CheckRow('Stack voltage (V)', _num(b.stackVoltageV), 'Voltage across the battery stack. [Needs a normal range]'),
    if (b.chargeInAh > 0 || b.chargeOutAh > 0)
      CheckRow(
        'Charge In / Charge Out (Ah)',
        '${_thousands(b.chargeInAh)} / ${_thousands(b.chargeOutAh)}',
        stuck
            ? 'Both totals unchanged for ${ago(b.chargeUnchangedHours).replaceAll(' ago', '')}: the battery is stuck and not cycling.'
            : 'Lifetime totals of charge in and out. They rise whenever the battery works.',
        stuck ? RowStatus.error : RowStatus.ok,
      ),
    if (b.softwareVersion.isNotEmpty) _softwareRow(b.softwareVersion, 'Battery'),
  ];
}

// ---------- PV Links ----------

/// Status of one PV Link, shared by its summary row and its detail rows.
({RowStatus status, String why}) _pvVerdict(PvLink p, {required bool daylight, required bool anyMaking}) {
  if (!daylight) return (status: RowStatus.ok, why: 'It’s night where the customer is, so low or no solar is normal.');
  final dead = p.inputV <= Thresholds.pvDeadV && p.powerW <= 0 && anyMaking;
  if (dead) {
    return (
      status: RowStatus.error,
      why: 'No power from this solar string${p.since != null ? ' since ${p.since}' : ''}, while the others produce. '
          'Check the PV disconnect for this string, then SnapRS devices and wiring.',
    );
  }
  if (p.state.toLowerCase().contains('low sun') && anyMaking) {
    return (status: RowStatus.warn, why: 'LOW SUN in daylight while the other PV Links are making power. Check for shading or a string fault.');
  }
  final pct = p.ratedPowerW > 0 ? (p.powerW / p.ratedPowerW * 100).round() : null;
  return (status: RowStatus.ok, why: 'Producing normally${pct == null ? '' : ' ($pct% of its ${_thousands(p.ratedPowerW)} W rating)'}.');
}

bool _anyMaking(List<PvLink> list) => list.any((p) => p.inputV > Thresholds.pvDeadV || p.powerW > 0);

/// One summary row per PV Link (these count towards the Overview).
List<CheckRow> pvRows(List<PvLink> list, {bool daylight = true}) {
  final anyMaking = _anyMaking(list);
  return list.map((p) {
    final v = _pvVerdict(p, daylight: daylight, anyMaking: anyMaking);
    return CheckRow(p.name, '${p.state}\n${_num(p.inputV)} V · ${_thousands(p.powerW)} W', v.why, v.status);
  }).toList();
}

/// A PV Link's separate statuses, shown when its card is expanded.
List<CheckRow> pvDetailRows(PvLink p, {bool daylight = true, bool anyMaking = true}) {
  final v = _pvVerdict(p, daylight: daylight, anyMaking: anyMaking);
  final zeroInput = v.status == RowStatus.error;
  final pct = p.ratedPowerW > 0 ? (p.powerW / p.ratedPowerW * 100).round() : null;
  return [
    CheckRow('State', p.state, v.why, v.status),
    CheckRow(
      'Input voltage (V)',
      _num(p.inputV),
      zeroInput ? 'No voltage from the solar string: nothing is reaching this PV Link.' : 'Voltage coming in from the solar string.',
      zeroInput ? RowStatus.error : RowStatus.ok,
    ),
    CheckRow('DC power (W)', _thousands(p.powerW), 'Power this PV Link is producing right now.'),
    if (p.ratedPowerW > 0) CheckRow('Rated power (W)', _thousands(p.ratedPowerW), 'The most this PV Link can produce.'),
    if (pct != null)
      CheckRow('Share of rating', '$pct%', 'Output as a share of its rating. [Needs a number: below what share is it weak?]'),
    if (p.since != null) CheckRow('Problem started', p.since!, 'When this PV Link stopped producing normally.', v.status == RowStatus.ok ? RowStatus.ok : RowStatus.warn),
    if (p.lastUpdateHours != null) _staleRow(p.lastUpdateHours!),
    if (p.rcpn.isNotEmpty) CheckRow('RCPn', p.rcpn, 'The PV Link’s serial number.'),
    if (p.softwareVersion.isNotEmpty) _softwareRow(p.softwareVersion, 'PV Link'),
  ];
}

/// One expandable device card: a summary line that opens to its
/// separate statuses and its latest updates and events.
class ExpandableView {
  final String title;
  final String line; // one-line summary under the title
  final String kind; // 'pv', 'battery', 'inverter', 'beacon', 'icm', 'unknown'
  final CheckRow summary; // its status drives the card's colour
  final List<CheckRow> details;
  final DeviceActivity activity;

  const ExpandableView({
    required this.title,
    required this.line,
    required this.kind,
    required this.summary,
    required this.details,
    this.activity = const DeviceActivity(),
  });
}

List<ExpandableView> pvViews(List<PvLink> list, {bool daylight = true}) {
  final anyMaking = _anyMaking(list);
  final summaries = pvRows(list, daylight: daylight);
  return [
    for (var i = 0; i < list.length; i++)
      ExpandableView(
        title: list[i].name,
        line: '${list[i].state} · ${_num(list[i].inputV)} V · ${_thousands(list[i].powerW)} W'
            '${list[i].ratedPowerW > 0 ? ' · ${(list[i].powerW / list[i].ratedPowerW * 100).round()}% of rating' : ''}',
        kind: 'pv',
        summary: summaries[i],
        details: pvDetailRows(list[i], daylight: daylight, anyMaking: anyMaking),
        activity: list[i].activity,
      ),
  ];
}

// ---------- device updates ----------

/// Highlight an update row whose state reads as a problem.
RowStatus updateStatus(DeviceUpdate u) {
  final t = '${u.state} ${u.name}'.toUpperCase();
  if (t.contains('ERROR') || t.contains('OFFLINE') || t.contains('FAULT')) return RowStatus.error;
  if (t.contains('LOW VOLTAGE') || t.contains('NOT READY')) return RowStatus.warn; // [Confirm]
  return RowStatus.ok;
}

// ---------- events ----------

/// Status for each event in [events] (same order): fault codes in the window
/// are errors; a code repeated too often in the window is a warning.
List<RowStatus> eventStatuses(List<EventEntry> events) {
  final counts = <String, int>{};
  for (final e in events) {
    if (e.daysAgo <= Thresholds.eventWindowDays) counts[e.code.toUpperCase()] = (counts[e.code.toUpperCase()] ?? 0) + 1;
  }
  return events.map((e) {
    final code = e.code.toUpperCase();
    final inWindow = e.daysAgo <= Thresholds.eventWindowDays;
    final bySeverity = _severityStatus(eventInfo(e)?.severity ?? '');
    if (bySeverity != null) {
      if (!inWindow) return RowStatus.ok;
      if (bySeverity != RowStatus.ok) return bySeverity;
    } else if (code.startsWith('0XB') && inWindow) {
      return RowStatus.error; // no severity known: fault-code pattern [Confirm]
    }
    if (inWindow && !kRoutineEvents.contains(code) && (counts[code] ?? 0) >= Thresholds.eventRepeatCount) return RowStatus.warn;
    return RowStatus.ok;
  }).toList();
}

/// Which diagnostics page applies to a device name.
String? deviceTypeOf(String device) {
  final d = device.toLowerCase();
  if (d.contains('battery') || d.contains('bmu')) return 'battery';
  if (d.contains('inverter')) return 'inverter';
  if (d.contains('pv link') || d.contains('pvlink')) return 'pv';
  return null;
}

/// The code's entry from the diagnostics PDFs, if there is one.
EventInfo? eventInfo(EventEntry e) => EventCatalog.current.lookup(deviceTypeOf(e.device), e.code);

/// "Description": the code's Internal Description, else a short fallback.
String eventDescription(EventEntry e) {
  final info = eventInfo(e);
  if (info != null && info.description.isNotEmpty) return info.description;
  return kEventMeanings[e.code.toUpperCase()] ?? '[Not in the diagnostics pages for this device. Check Confluence.]';
}

/// "Diagnostic notes": the code's Internal Diagnostic Notes ('' if none).
String eventNotes(EventEntry e) {
  final n = eventInfo(e)?.diagnosticNotes ?? '';
  return n == 'N/A' ? '' : n;
}

/// Kept for older callers: the description for a code with no device.
String eventMeaning(String code) =>
    kEventMeanings[code.toUpperCase()] ?? '[Look up this code in the Confluence error-code article.]';

/// Severity from the diagnostics pages → row status.
RowStatus? _severityStatus(String severity) {
  final s = severity.toLowerCase();
  if (s.isEmpty || s == 'n/a') return null;
  if (s.startsWith('normal')) return RowStatus.ok;
  if (s.startsWith('error') || s.contains('high')) return RowStatus.error;
  if (s.startsWith('fault')) return RowStatus.warn;
  return null;
}

/// Every device's events plus system-level ones, newest first, each tagged with its device.
List<EventEntry> allEvents(PwrSystem s) {
  EventEntry tag(EventEntry e, String device) =>
      e.device.isNotEmpty ? e : EventEntry(code: e.code, name: e.name, device: device, time: e.time, daysAgo: e.daysAgo);
  final all = <EventEntry>[
    ...s.beacon.events.map((e) => tag(e, 'REbus Beacon')),
    ...s.inverter.activity.events.map((e) => tag(e, 'Inverter')),
    ...s.battery.activity.events.map((e) => tag(e, 'Battery')),
    for (final p in s.pvLinks) ...p.activity.events.map((e) => tag(e, p.name)),
    ...s.eventLog,
  ];
  all.sort((a, b) => a.daysAgo.compareTo(b.daysAgo));
  return all;
}

List<CheckRow> eventRows(List<EventEntry> events) {
  if (events.isEmpty) return const [CheckRow('Events', 'None', 'No events in the period PWRtools returned.')];
  final sorted = [...events]..sort((a, b) => a.daysAgo.compareTo(b.daysAgo));
  final statuses = eventStatuses(sorted);
  return [
    for (var i = 0; i < sorted.length; i++)
      CheckRow(
        '${sorted[i].code} · ${sorted[i].name}',
        '${sorted[i].device}\n${sorted[i].time}${eventInfo(sorted[i]) == null ? '' : '\nSeverity: ${eventInfo(sorted[i])!.severity}'}',
        eventDescription(sorted[i]),
        statuses[i],
        eventNotes(sorted[i]),
      ),
  ];
}

// ---------- pages ----------

/// One page in the left menu.
class SystemPage {
  final String id;
  final String title;
  final String subtitle;
  final List<CheckRow> rows;

  /// This device's latest updates and events, shown under its table.
  final DeviceActivity? activity;

  /// Devices and PV Links pages: one expandable card per device.
  final List<ExpandableView>? cards;

  const SystemPage({required this.id, required this.title, required this.subtitle, required this.rows, this.activity, this.cards});

  int count(RowStatus s) => rows.where((r) => r.status == s).length;
}

/// [nowUtc] and [agentOffset] are for tests; leave them out in the app.
List<SystemPage> buildPages(CustomerRecord rec, {DateTime? nowUtc, Duration? agentOffset}) {
  final s = rec.system;
  final c = rec.customer;
  final wall = customerClock(c, nowUtc: nowUtc);
  final agent = agentClock(c, wall, agentOffset: agentOffset);
  final pvVersions = s.pvLinks.map((p) => p.softwareVersion).where((v) => v.isNotEmpty).toSet();

  return [
    SystemPage(
      id: 'customer',
      title: 'Customer info',
      subtitle: 'From SF Pika and PWRfleet',
      rows: customerRows(c, customerWall: wall, agentWall: agent),
    ),
    if (s.devices.isNotEmpty)
      SystemPage(
        id: 'devices',
        title: 'Devices',
        subtitle: '${s.name} · ${s.serial} · from the REbus Beacon’s Device List',
        rows: deviceRows(s.devices),
        cards: deviceViews(s),
      ),
    SystemPage(id: 'beacon', title: 'REbus Beacon', subtitle: '${s.name} · ${s.serial}', rows: beaconRows(s.beacon), activity: s.beacon.activity),
    SystemPage(
      id: 'inverter',
      title: 'Inverter',
      subtitle: s.inverter.model,
      rows: inverterRows(s.inverter, timeZone: c.timeZone),
      activity: s.inverter.activity,
    ),
    SystemPage(
      id: 'battery',
      title: 'Battery',
      subtitle: '${s.battery.moduleCount} modules',
      rows: batteryRows(s.battery),
      activity: s.battery.activity,
    ),
    SystemPage(
      id: 'pv',
      title: 'PV Links',
      subtitle: '${s.pvLinks.length} detected${pvVersions.length == 1 ? ' · software ${pvVersions.first}' : ''}',
      rows: pvRows(s.pvLinks, daylight: isDaylight(wall)),
      cards: pvViews(s.pvLinks, daylight: isDaylight(wall)),
    ),
    SystemPage(id: 'events', title: 'Events', subtitle: 'All devices, newest first, from each Events tab', rows: eventRows(allEvents(s))),
  ];
}
