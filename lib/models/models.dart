// Data models. The JSON shape here is the contract with the
// PWRtools scraper: it must output customers in exactly this format.
// See assets/data/customers.json for a full example.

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

class CustomerInfo {
  final String fullName;
  final String email;
  final String location;
  final String phone;

  const CustomerInfo({required this.fullName, required this.email, required this.location, required this.phone});

  factory CustomerInfo.fromJson(Map<String, dynamic> j) => CustomerInfo(
        fullName: _s(j['fullName']),
        email: _s(j['email']),
        location: _s(j['location']),
        phone: _s(j['phone']),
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

class BeaconUpdate {
  final String time;
  final String state;
  final String name;
  final double power;
  final double voltage;
  final double temp;

  const BeaconUpdate({required this.time, required this.state, required this.name, required this.power, required this.voltage, required this.temp});

  factory BeaconUpdate.fromJson(Map<String, dynamic> j) => BeaconUpdate(
        time: _s(j['time']),
        state: _s(j['state']),
        name: _s(j['name']),
        power: _d(j['power']),
        voltage: _d(j['voltage']),
        temp: _d(j['temp']),
      );
}

class Beacon {
  final double lastUpdateHours;
  final String state;
  final String touStatus;
  final String scheduleName;
  final List<BeaconUpdate> updates;

  const Beacon({required this.lastUpdateHours, required this.state, required this.touStatus, required this.scheduleName, required this.updates});

  factory Beacon.fromJson(Map<String, dynamic> j) => Beacon(
        lastUpdateHours: _d(j['lastUpdateHours']),
        state: _s(j['state']),
        touStatus: _s(j['touStatus']),
        scheduleName: _s(j['scheduleName']),
        updates: ((j['updates'] as List?) ?? const [])
            .map((u) => BeaconUpdate.fromJson(u as Map<String, dynamic>))
            .toList(),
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
  final int enaIslanding;
  final double phVphA;
  final double phVphB;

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
        enaIslanding: _i(j['enaIslanding']),
        phVphA: _d(j['phVphA']),
        phVphB: _d(j['phVphB']),
      );
}

class Battery {
  final String state;
  final int dcPowerW;
  final double socPct;
  final int moduleCount;
  final double absMinSocPct;
  final double maxReserveSocPct;
  final double tempC;

  const Battery({
    required this.state,
    required this.dcPowerW,
    required this.socPct,
    required this.moduleCount,
    required this.absMinSocPct,
    required this.maxReserveSocPct,
    required this.tempC,
  });

  factory Battery.fromJson(Map<String, dynamic> j) => Battery(
        state: _s(j['state']),
        dcPowerW: _i(j['dcPowerW']),
        socPct: _d(j['socPct']),
        moduleCount: _i(j['moduleCount']),
        absMinSocPct: _d(j['absMinSocPct']),
        maxReserveSocPct: _d(j['maxReserveSocPct']),
        tempC: _d(j['tempC']),
      );
}

class PvLink {
  final String name;
  final String state;
  final double inputV;
  final int powerW;
  final String? since;

  const PvLink({required this.name, required this.state, required this.inputV, required this.powerW, this.since});

  factory PvLink.fromJson(Map<String, dynamic> j) => PvLink(
        name: _s(j['name']),
        state: _s(j['state']),
        inputV: _d(j['inputV']),
        powerW: _i(j['powerW']),
        since: j['since'] as String?,
      );
}

class PwrSystem {
  final String name;
  final String serial;
  final List<String> summary; // may contain **bold** markers
  final List<String> events;
  final Beacon beacon;
  final Inverter inverter;
  final Battery battery;
  final List<PvLink> pvLinks;

  const PwrSystem({
    required this.name,
    required this.serial,
    required this.summary,
    required this.events,
    required this.beacon,
    required this.inverter,
    required this.battery,
    required this.pvLinks,
  });

  factory PwrSystem.fromJson(Map<String, dynamic> j) => PwrSystem(
        name: _s(j['name']),
        serial: _s(j['serial']),
        summary: ((j['summary'] as List?) ?? const []).map((e) => e.toString()).toList(),
        events: ((j['events'] as List?) ?? const []).map((e) => e.toString()).toList(),
        beacon: Beacon.fromJson(j['beacon'] as Map<String, dynamic>),
        inverter: Inverter.fromJson(j['inverter'] as Map<String, dynamic>),
        battery: Battery.fromJson(j['battery'] as Map<String, dynamic>),
        pvLinks: ((j['pvLinks'] as List?) ?? const [])
            .map((p) => PvLink.fromJson(p as Map<String, dynamic>))
            .toList(),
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
