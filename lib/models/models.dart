// Data models. The JSON shape here is the contract with the
// PWRtools scraper: it must output customers in exactly this format.
// See assets/data/customers.json for a full example.
// Every new field has a default, so older JSON still loads.

/// Numbers may arrive as numbers or as text ("126.2", "126.2 V");
/// both are accepted so a scraper doesn't crash the app.
double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final m = RegExp(r'-?\d+(\.\d+)?').firstMatch(v.toString().replaceAll(',', ''));
  return m == null ? 0 : double.parse(m.group(0)!);
}

int _i(dynamic v) => _d(v).round();
String _s(dynamic v) => v == null ? '' : v.toString();
double? _dOpt(dynamic v) => v == null ? null : _d(v);
List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
    ((v as List?) ?? const []).map((e) => f(e as Map<String, dynamic>)).toList();

class CustomerInfo {
  final String fullName;
  final String email;
  final String location;
  final String phone;

  /// IANA time zone PWRtools reports, e.g. "Pacific/Honolulu".
  final String timeZone;

  /// Short name for that zone, e.g. "HST".
  final String timeZoneAbbrev;

  /// Hours from UTC for that zone, e.g. -10 for Honolulu.
  final double utcOffsetHours;

  /// Demo only: a fixed customer clock time ("14:00"). Leave out for real data
  /// and PWRlens uses the real current time in the customer's zone.
  final String? demoLocalTime;

  const CustomerInfo({
    required this.fullName,
    required this.email,
    required this.location,
    required this.phone,
    this.timeZone = '',
    this.timeZoneAbbrev = '',
    this.utcOffsetHours = 0,
    this.demoLocalTime,
  });

  factory CustomerInfo.fromJson(Map<String, dynamic> j) => CustomerInfo(
        fullName: _s(j['fullName']),
        email: _s(j['email']),
        location: _s(j['location']),
        phone: _s(j['phone']),
        timeZone: _s(j['timeZone']),
        timeZoneAbbrev: _s(j['timeZoneAbbrev']),
        utcOffsetHours: _d(j['utcOffsetHours']),
        demoLocalTime: j['demoLocalTime'] as String?,
      );

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.map((p) => p[0]).take(2).join().toUpperCase();
  }

  /// City part of "street, city, zip, country".
  String get city {
    final parts = location.split(',');
    return parts.length > 1 ? parts[1].trim() : '';
  }
}

/// One row of the REbus Beacon's Device List tab.
class Device {
  final String name; // e.g. "PV Link", "unknown"
  final String rcpn;
  final String state; // e.g. "Running", "ERROR", "DEVICE OFFLINE"
  final double? lastUpdateHours; // null when PWRtools shows none

  /// Updates and events for devices without their own page (e.g. the ICM).
  final DeviceActivity activity;

  const Device({required this.name, required this.rcpn, required this.state, this.lastUpdateHours, this.activity = const DeviceActivity()});

  factory Device.fromJson(Map<String, dynamic> j) => Device(
        name: _s(j['name']),
        rcpn: _s(j['rcpn']),
        state: _s(j['state']),
        lastUpdateHours: _dOpt(j['lastUpdateHours']),
        activity: DeviceActivity.fromJson(j),
      );
}

/// A setpoint as shown on a Setpoints tab: raw value and its default.
class Setpoint {
  final String name; // e.g. "ExportOverride"
  final double value;
  final double defaultValue;

  const Setpoint({required this.name, required this.value, required this.defaultValue});

  bool get isDefault => value == defaultValue;

  factory Setpoint.fromJson(Map<String, dynamic> j) =>
      Setpoint(name: _s(j['name']), value: _d(j['value']), defaultValue: _d(j['default']));
}

/// One row of a device's Updates tab (newest first in the JSON).
class DeviceUpdate {
  final String time;
  final String state; // e.g. "0x0010 (16)" or "Making power"
  final String name; // e.g. "disabled"; may be empty
  final double power;
  final double voltage;
  final double? temp;

  const DeviceUpdate({required this.time, required this.state, this.name = '', this.power = 0, this.voltage = 0, this.temp});

  factory DeviceUpdate.fromJson(Map<String, dynamic> j) => DeviceUpdate(
        time: _s(j['time']),
        state: _s(j['state']),
        name: _s(j['name']),
        power: _d(j['power']),
        voltage: _d(j['voltage']),
        temp: _dOpt(j['temp']),
      );
}

/// Older name, kept so existing code and tests still compile.
typedef BeaconUpdate = DeviceUpdate;

/// Latest updates and events for one device.
class DeviceActivity {
  final List<DeviceUpdate> updates; // newest first
  final List<EventEntry> events; // newest first

  const DeviceActivity({this.updates = const [], this.events = const []});

  bool get isEmpty => updates.isEmpty && events.isEmpty;

  factory DeviceActivity.fromJson(Map<String, dynamic> j) => DeviceActivity(
        updates: _list(j['updates'], DeviceUpdate.fromJson),
        events: _list(j['events'], EventEntry.fromJson),
      );
}

class Beacon {
  final double lastUpdateHours;
  final String state;
  final String touStatus;
  final String scheduleName;
  final String nextChangeAt; // as PWRtools shows it, e.g. "6:00 PM HST" or "Invalid date"
  final String firstUpdate; // e.g. "5 years ago"
  final String softwareVersion;
  final List<DeviceUpdate> updates;
  final List<EventEntry> events;

  const Beacon({
    required this.lastUpdateHours,
    required this.state,
    required this.touStatus,
    required this.scheduleName,
    this.nextChangeAt = '',
    this.firstUpdate = '',
    this.softwareVersion = '',
    this.updates = const [],
    this.events = const [],
  });

  DeviceActivity get activity => DeviceActivity(updates: updates, events: events);

  factory Beacon.fromJson(Map<String, dynamic> j) => Beacon(
        lastUpdateHours: _d(j['lastUpdateHours']),
        state: _s(j['state']),
        touStatus: _s(j['touStatus']),
        scheduleName: _s(j['scheduleName']),
        nextChangeAt: _s(j['nextChangeAt']),
        firstUpdate: _s(j['firstUpdate']),
        softwareVersion: _s(j['softwareVersion']),
        updates: _list(j['updates'], DeviceUpdate.fromJson),
        events: _list(j['events'], EventEntry.fromJson),
      );
}

class Inverter {
  final String model;
  final double lastUpdateHours;
  final String state;
  final String systemMode;
  final String gridProfile;
  final int acPowerW;
  final int ctPowerW;
  final int dcPowerW;
  final int ratedPowerW;
  final int enaIslanding;
  final double phVphA;
  final double phVphB;
  final String softwareVersion;

  /// Every setpoint PWRtools shows; PWRlens lists the ones not at default.
  final List<Setpoint> setpoints;
  final DeviceActivity activity;

  const Inverter({
    required this.model,
    required this.lastUpdateHours,
    required this.state,
    required this.systemMode,
    required this.gridProfile,
    required this.acPowerW,
    required this.ctPowerW,
    required this.dcPowerW,
    required this.enaIslanding,
    required this.phVphA,
    required this.phVphB,
    this.ratedPowerW = 0,
    this.softwareVersion = '',
    this.setpoints = const [],
    this.activity = const DeviceActivity(),
  });

  factory Inverter.fromJson(Map<String, dynamic> j) => Inverter(
        model: _s(j['model']),
        lastUpdateHours: _d(j['lastUpdateHours']),
        state: _s(j['state']),
        systemMode: _s(j['systemMode']),
        gridProfile: _s(j['gridProfile']),
        acPowerW: _i(j['acPowerW']),
        ctPowerW: _i(j['ctPowerW']),
        dcPowerW: _i(j['dcPowerW']),
        ratedPowerW: _i(j['ratedPowerW']),
        enaIslanding: _i(j['enaIslanding']),
        phVphA: _d(j['phVphA']),
        phVphB: _d(j['phVphB']),
        softwareVersion: _s(j['softwareVersion']),
        setpoints: _list(j['setpoints'], Setpoint.fromJson),
        activity: DeviceActivity.fromJson(j),
      );
}

class Battery {
  final String rcpn;
  final double lastUpdateHours;
  final String state;
  final int dcPowerW;
  final double socPct;
  final int moduleCount;
  final int? modulesInstalled; // from install records, when known
  final int ratedEnergyWh;
  final double tempC; // heatsink temperature from the Updates tab
  final double stackVoltageV;
  final double chargeInAh;
  final double chargeOutAh;

  /// How long Charge In and Charge Out have both been unchanged, in hours
  /// (worked out by the scraper from the Updates tab).
  final double chargeUnchangedHours;
  final String softwareVersion;

  /// Battery setpoints as PWRtools shows them (SoC values ×10, e.g. 200 = 20%).
  final List<Setpoint> setpoints;
  final DeviceActivity activity;

  const Battery({
    required this.state,
    required this.dcPowerW,
    required this.socPct,
    required this.moduleCount,
    required this.tempC,
    this.rcpn = '',
    this.lastUpdateHours = 0,
    this.modulesInstalled,
    this.ratedEnergyWh = 0,
    this.stackVoltageV = 0,
    this.chargeInAh = 0,
    this.chargeOutAh = 0,
    this.chargeUnchangedHours = 0,
    this.softwareVersion = '',
    this.setpoints = const [],
    this.activity = const DeviceActivity(),
  });

  /// The setpoint with this name, if PWRtools showed it.
  Setpoint? setpoint(String name) {
    for (final s in setpoints) {
      if (s.name == name) return s;
    }
    return null;
  }

  factory Battery.fromJson(Map<String, dynamic> j) => Battery(
        rcpn: _s(j['rcpn']),
        lastUpdateHours: _d(j['lastUpdateHours']),
        state: _s(j['state']),
        dcPowerW: _i(j['dcPowerW']),
        socPct: _d(j['socPct']),
        moduleCount: _i(j['moduleCount']),
        modulesInstalled: j['modulesInstalled'] == null ? null : _i(j['modulesInstalled']),
        ratedEnergyWh: _i(j['ratedEnergyWh']),
        tempC: _d(j['tempC']),
        stackVoltageV: _d(j['stackVoltageV']),
        chargeInAh: _d(j['chargeInAh']),
        chargeOutAh: _d(j['chargeOutAh']),
        chargeUnchangedHours: _d(j['chargeUnchangedHours']),
        softwareVersion: _s(j['softwareVersion']),
        setpoints: _list(j['setpoints'], Setpoint.fromJson),
        activity: DeviceActivity.fromJson(j),
      );
}

class PvLink {
  final String name;
  final String state; // e.g. "Making power", "Low sun"
  final double inputV;
  final int powerW;
  final int ratedPowerW;
  final String softwareVersion;
  final String? since;
  final String rcpn;
  final double? lastUpdateHours;
  final DeviceActivity activity;

  const PvLink({
    required this.name,
    required this.state,
    required this.inputV,
    required this.powerW,
    this.ratedPowerW = 0,
    this.softwareVersion = '',
    this.since,
    this.rcpn = '',
    this.lastUpdateHours,
    this.activity = const DeviceActivity(),
  });

  factory PvLink.fromJson(Map<String, dynamic> j) => PvLink(
        name: _s(j['name']),
        state: _s(j['state']),
        inputV: _d(j['inputV']),
        powerW: _i(j['powerW']),
        ratedPowerW: _i(j['ratedPowerW']),
        softwareVersion: _s(j['softwareVersion']),
        since: j['since'] as String?,
        rcpn: _s(j['rcpn']),
        lastUpdateHours: _dOpt(j['lastUpdateHours']),
        activity: DeviceActivity.fromJson(j),
      );
}

/// One entry from a device's Events tab.
class EventEntry {
  final String code; // e.g. "0xB821"
  final String name; // e.g. "battery not ready"
  final String device; // e.g. "Battery"
  final String time; // as shown, e.g. "Dec 15, 4:00 AM HST"
  final double daysAgo;

  const EventEntry({required this.code, required this.name, required this.device, required this.time, required this.daysAgo});

  factory EventEntry.fromJson(Map<String, dynamic> j) => EventEntry(
        code: _s(j['code']),
        name: _s(j['name']),
        device: _s(j['device']),
        time: _s(j['time']),
        daysAgo: _d(j['daysAgo']),
      );
}

class PwrSystem {
  final String name;
  final String serial;
  final List<String> summary; // may contain **bold** markers
  final List<String> events; // plain-language recent events for the Overview
  final List<Device> devices;
  final Beacon beacon;
  final Inverter inverter;
  final Battery battery;
  final List<PvLink> pvLinks;
  final List<EventEntry> eventLog;

  const PwrSystem({
    required this.name,
    required this.serial,
    required this.summary,
    required this.events,
    required this.beacon,
    required this.inverter,
    required this.battery,
    required this.pvLinks,
    this.devices = const [],
    this.eventLog = const [],
  });

  factory PwrSystem.fromJson(Map<String, dynamic> j) => PwrSystem(
        name: _s(j['name']),
        serial: _s(j['serial']),
        summary: ((j['summary'] as List?) ?? const []).map((e) => e.toString()).toList(),
        events: ((j['events'] as List?) ?? const []).map((e) => e.toString()).toList(),
        devices: _list(j['devices'], Device.fromJson),
        beacon: Beacon.fromJson(j['beacon'] as Map<String, dynamic>),
        inverter: Inverter.fromJson(j['inverter'] as Map<String, dynamic>),
        battery: Battery.fromJson(j['battery'] as Map<String, dynamic>),
        pvLinks: _list(j['pvLinks'], PvLink.fromJson),
        eventLog: _list(j['eventLog'], EventEntry.fromJson),
      );
}

class CustomerRecord {
  final CustomerInfo customer;
  final PwrSystem system;

  const CustomerRecord({required this.customer, required this.system});

  factory CustomerRecord.fromJson(Map<String, dynamic> j) => CustomerRecord(
        customer: CustomerInfo.fromJson(j['customer'] as Map<String, dynamic>),
        system: PwrSystem.fromJson(j['system'] as Map<String, dynamic>),
      );
}
