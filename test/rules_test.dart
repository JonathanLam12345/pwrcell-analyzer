import 'package:flutter_test/flutter_test.dart';
import 'package:pwrlens/data/event_catalog.dart';
import 'package:pwrlens/models/models.dart';
import 'package:pwrlens/rules/rules.dart';

Inverter _inv(double a, double b, {double hours = 1}) => Inverter(
      model: 'X',
      lastUpdateHours: hours,
      state: '',
      systemMode: '',
      gridProfile: '',
      acPowerW: 0,
      ctPowerW: 0,
      dcPowerW: 0,
      enaIslanding: 1,
      phVphA: a,
      phVphB: b,
    );

RowStatus _phase(Inverter i) => inverterRows(i).firstWhere((r) => r.label == 'Phase voltage').status;

void main() {
  test('phase voltage inside 240–248 V is normal', () {
    expect(_phase(_inv(121, 122)), RowStatus.ok);
  });

  test('phase voltage above 248 V is an error (demo customer: 252.2 V)', () {
    expect(_phase(_inv(126.0, 126.2)), RowStatus.error);
  });

  test('one leg near 0 V is an error', () {
    expect(_phase(_inv(122, 0)), RowStatus.error);
  });

  test('data older than 24 hours is a warning', () {
    final row = inverterRows(_inv(121, 122, hours: 26)).firstWhere((r) => r.label == 'Last status update');
    expect(row.status, RowStatus.warn);
    expect(row.value, '1 day ago');
  });

  test('a PV Link at 0 V while others produce is an error', () {
    final rows = pvRows(const [
      PvLink(name: 'PV Link 1', state: 'Running', inputV: 312, powerW: 1610),
      PvLink(name: 'PV Link 2', state: 'Low voltage', inputV: 0, powerW: 0),
    ]);
    expect(rows[0].status, RowStatus.ok);
    expect(rows[1].status, RowStatus.error);
  });

  test('numbers sent as text are parsed', () {
    final b = BeaconUpdate.fromJson({'time': 't', 'state': 's', 'name': 'n', 'power': '0', 'voltage': '0.0 V', 'temp': '37.5'});
    expect(b.temp, 37.5);
    expect(b.voltage, 0.0);
  });

  test('night time skips PV Link alarms', () {
    final rows = pvRows(const [
      PvLink(name: 'PV Link 1', state: 'Low sun', inputV: 0, powerW: 0),
      PvLink(name: 'PV Link 2', state: 'Low sun', inputV: 0, powerW: 0),
    ], daylight: false);
    expect(rows.every((r) => r.status == RowStatus.ok), isTrue);
  });

  test('LOW SUN in daylight while others produce is a warning', () {
    final rows = pvRows(const [
      PvLink(name: 'PV Link 1', state: 'Making power', inputV: 300, powerW: 1500),
      PvLink(name: 'PV Link 2', state: 'Low sun', inputV: 40, powerW: 10),
    ]);
    expect(rows[1].status, RowStatus.warn);
  });

  test('offline device is an error; unknown device is named from its RCPn', () {
    final rows = deviceRows(const [
      Device(name: 'unknown', rcpn: '00010008C993', state: 'DEVICE OFFLINE'),
      Device(name: 'unknown', rcpn: '00010013AAAA', state: 'Running'),
      Device(name: 'PWRcell Battery', rcpn: '00010008E0C5', state: 'ERROR'),
    ]);
    expect(rows[0].status, RowStatus.error);
    expect(rows[0].label, 'Unknown (battery?)');
    expect(rows[1].status, RowStatus.warn);
    expect(rows[2].status, RowStatus.error);
  });

  test('battery: below reserve warns, stuck counters are an error, setpoints shown ÷10', () {
    final rows = batteryRows(const Battery(
      state: 'Standby',
      dcPowerW: 0,
      socPct: 10,
      moduleCount: 5,
      tempC: 30,
      chargeInAh: 344540,
      chargeOutAh: 327181,
      chargeUnchangedHours: 170,
      setpoints: [
        Setpoint(name: 'MinSoCRsrv', value: 150, defaultValue: 200),
        Setpoint(name: 'MaxSoCAbs', value: 800, defaultValue: 1000),
      ],
    ));
    RowStatus st(String label) => rows.firstWhere((r) => r.label == label).status;
    expect(st('State of charge (%)'), RowStatus.warn);
    expect(st('Charge In / Charge Out (Ah)'), RowStatus.error);
    expect(rows.firstWhere((r) => r.label == 'Reserve Minimum SoC (%)').value, '15');
    expect(st('Absolute Maximum SoC (%)'), RowStatus.warn);
  });

  test('grid profile that does not match the time zone is a warning', () {
    final inv = Inverter(
      model: 'X', lastUpdateHours: 1, state: 'Grid connected', systemMode: '', gridProfile: '1 - HECO SRD V1.1',
      acPowerW: 0, ctPowerW: 0, dcPowerW: 0, enaIslanding: 1, phVphA: 121, phVphB: 122,
    );
    final row = inverterRows(inv, timeZone: 'America/Puerto_Rico').firstWhere((r) => r.label == 'Grid profile');
    expect(row.status, RowStatus.warn);
  });

  test('battery fault codes in the last 7 days are errors', () {
    final rows = eventRows(const [
      EventEntry(code: '0xB821', name: 'battery not ready', device: 'Battery', time: 't', daysAgo: 1),
      EventEntry(code: '0x8030', name: 'daily event', device: 'Battery', time: 't', daysAgo: 0.5),
    ]);
    expect(rows.firstWhere((r) => r.label.startsWith('0xB821')).status, RowStatus.error);
    expect(rows.firstWhere((r) => r.label.startsWith('0x8030')).status, RowStatus.ok);
  });

  test('demo customer local time and agent time', () {
    const c = CustomerInfo(fullName: 'J', email: 'e', location: 'l', phone: 'p',
        timeZone: 'Pacific/Honolulu', timeZoneAbbrev: 'HST', utcOffsetHours: -10, demoLocalTime: '14:00');
    final wall = customerClock(c, nowUtc: DateTime.utc(2026, 12, 15, 1));
    expect(fmtTime(wall), '2:00 PM');
    final agent = agentClock(c, wall, agentOffset: const Duration(hours: -5));
    expect(fmtTime(agent), '7:00 PM');
    expect(isDaylight(wall), isTrue);
  });

  test('update rows: errors and low voltage are highlighted', () {
    expect(updateStatus(const DeviceUpdate(time: 't', state: 'ERROR')), RowStatus.error);
    expect(updateStatus(const DeviceUpdate(time: 't', state: 'DEVICE OFFLINE')), RowStatus.error);
    expect(updateStatus(const DeviceUpdate(time: 't', state: 'Low voltage')), RowStatus.warn);
    expect(updateStatus(const DeviceUpdate(time: 't', state: 'Making power')), RowStatus.ok);
  });

  test('daily events never count as repeats', () {
    final daily = [for (var i = 0; i < 7; i++) EventEntry(code: '0x8030', name: 'daily event', device: 'B', time: 't', daysAgo: i + 0.5)];
    expect(eventStatuses(daily).every((s) => s == RowStatus.ok), isTrue);
  });

  test('PV Link detail rows flag zero input voltage', () {
    const links = [
      PvLink(name: 'PV Link 1', state: 'Making power', inputV: 312, powerW: 1610, ratedPowerW: 2500),
      PvLink(name: 'PV Link 2', state: 'Low voltage', inputV: 0, powerW: 0, ratedPowerW: 2500),
    ];
    final views = pvViews(links);
    expect(views[1].summary.status, RowStatus.error);
    expect(views[1].details.firstWhere((r) => r.label == 'Input voltage (V)').status, RowStatus.error);
    expect(views[0].details.firstWhere((r) => r.label == 'Share of rating').value, '64%');
  });

  test('events use Description, Diagnostic notes and severity from the diagnostics pages', () {
    EventCatalog.current = EventCatalog.fromJsonString('''
{"battery": {
  "0xB821": {"type": "event", "display": "battery not ready", "severity": "Fault (Med)",
             "description": "Unable to connect to battery modules.", "diagnosticNotes": ""},
  "0xB901": {"type": "event", "display": "BMS generic", "severity": "Fault (High)",
             "description": "BMU is going into error state.", "diagnosticNotes": "Check for preceding events."}},
 "inverter": {"0x840*": {"type": "event", "display": "unauthorized sysmode", "severity": "Fault (Low)",
             "description": "Invalid system mode requested.", "diagnosticNotes": "N/A"}}}
''');
    final rows = eventRows(const [
      EventEntry(code: '0xB821', name: 'battery not ready', device: 'Battery', time: 't', daysAgo: 1),
      EventEntry(code: '0xB901', name: 'BMS generic', device: 'PWRcell Battery', time: 't', daysAgo: 2),
      EventEntry(code: '0x8403', name: 'unauthorized sysmode', device: 'Inverter', time: 't', daysAgo: 3),
    ]);
    expect(rows[0].status, RowStatus.warn); // Fault (Med)
    expect(rows[0].description, 'Unable to connect to battery modules.');
    expect(rows[1].status, RowStatus.error); // Fault (High)
    expect(rows[1].notes, 'Check for preceding events.');
    expect(rows[2].description, 'Invalid system mode requested.'); // wildcard 0x840*
    expect(rows[2].notes, ''); // "N/A" hidden
    EventCatalog.current = EventCatalog.empty;
  });
}
