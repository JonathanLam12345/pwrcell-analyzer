import 'package:flutter_test/flutter_test.dart';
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
}
