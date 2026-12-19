// Run: node --test extension/PWRLens/scrapers/test/parse.test.js
//
// pwrtools_samples.json holds page snapshots taken (with page_snapshot.js,
// in Chrome) from the sample PWRtools HTML in "About Extension.pdf".
// Customer details, the system ID, RCPns and the serial were replaced with
// fake values before saving.

const test = require("node:test");
const assert = require("node:assert/strict");
const P = require("../parse.js");
const S = require("./pwrtools_samples.json");

const NOW = Date.parse("2026-12-16T07:00:00Z");
const EMAIL = "test.customer@example.com";

test("dashboard: finds the system id for the email", () => {
  const r = P.parseDashboard(S.dashboard, EMAIL);
  assert.equal(r.ready, true);
  assert.equal(r.systemId, "00000000-0000-4000-8000-000000000001");
  assert.equal(r.matchedEmail, true);
});

test("dashboard: 0 results means not found", () => {
  assert.deepEqual(P.parseDashboard(S.noresults, "nobody@example.com"), { notFound: true });
});

test("system summary: every device card row with RCPn", () => {
  const devs = P.parseSystemSummary(S.system_summary, NOW);
  assert.deepEqual(devs.map((d) => d.kind), ["beacon", "inverter", "icm", "battery", "pv", "pv", "pv"]);
  const inv = devs.find((d) => d.kind === "inverter");
  assert.equal(inv.rcpn, "00010007AAA2");
  assert.equal(inv.serial, "XVT07-00000");
  assert.equal(inv.state, "Grid connected");
  assert.ok(inv.lastUpdateHours > 0);
});

test("contact: name, address, phone, time zone", () => {
  const c = P.parseContact(S.contact);
  assert.equal(c.fullName, "Jane Tester");
  assert.equal(c.email, EMAIL);
  assert.equal(c.phone, "(555) 555-0100");
  assert.equal(c.timeZone, "America/New_York");
  assert.ok(c.location.includes("Testville"));
});

test("times: header offset and title offset", () => {
  assert.equal(P.parseTime("2026-12-16 01:00:00", "Time (UTC-05:00)"), Date.parse("2026-12-16T06:00:00Z"));
  assert.equal(P.parseTime("2026-12-16 00:48:06 UTC-05:00"), Date.parse("2026-12-16T05:48:06Z"));
  assert.equal(P.shortDateTime("2026-12-15 22:21:08"), "Dec 15, 10:21 PM");
  assert.equal(P.hexCode("0xb011 (45073)"), "0xB011");
});

test("setpoints: name without unit, value and default, no CRC row", () => {
  const sp = P.parseSetpoints(S.bat_setpoints);
  assert.ok(!sp.some((s) => /^crc/i.test(s.name)));
  assert.deepEqual(sp.find((s) => s.name === "MaxSoCAbs"), { name: "MaxSoCAbs", value: 800, default: 1000 });
});

test("updates and events: newest first, top 5 only", () => {
  const rows = P.parseUpdateRows(S.inv_events);
  const events = P.toEvents(rows, NOW);
  assert.equal(events.length, 5);
  assert.equal(events[0].code, "0x8030");
  assert.equal(events[0].name, "daily event");
  assert.ok(events[0].daysAgo <= events[1].daysAgo);
  const updates = P.toUpdates(P.parseUpdateRows(S.pv_updates));
  assert.equal(updates.length, 5);
  assert.deepEqual(Object.keys(updates[0]), ["time", "state", "name", "power", "voltage", "temp"]);
});

test("full record matches the PWRlens JSON shape", () => {
  const devices = P.parseSystemSummary(S.system_summary, NOW);
  const rcpn = (kind) => devices.filter((d) => d.kind === kind).map((d) => d.rcpn);
  const rec = P.buildRecord(
    {
      email: EMAIL,
      summaryDevices: devices,
      contact: P.parseContact(S.contact),
      beacon: { summary: S.beacon_summary, updates: S.beacon_updates, events: null },
      inverter: {
        summary: S.inv_summary, sunspec: S.inv_sunspec, updates: S.inv_updates,
        events: S.inv_events, setpoints: S.inv_setpoints,
      },
      batteries: [{
        rcpn: rcpn("battery")[0], summary: S.bat_summary, sunspec: S.bat_sunspec,
        updates: S.bat_updates, events: S.bat_events, setpoints: S.bat_setpoints,
      }],
      pvLinks: rcpn("pv").map((r) => ({ rcpn: r, summary: S.pv_summary, updates: S.pv_updates, events: S.pv_events })),
    },
    NOW
  );

  // Keys PWRlens' Dart models read (lib/models/models.dart)
  for (const k of ["fullName", "email", "location", "phone", "timeZone", "timeZoneAbbrev", "utcOffsetHours"]) {
    assert.ok(k in rec.customer, `customer.${k}`);
  }
  assert.equal(rec.customer.timeZoneAbbrev, "EST");
  assert.equal(rec.customer.utcOffsetHours, -5);
  assert.equal(rec.system.serial, "XVT07-00000");
  assert.deepEqual(rec.system.devices.filter((d) => /PV Link/.test(d.name)).map((d) => d.name), [
    "PV Link 1", "PV Link 2", "PV Link 3",
  ]);

  const inv = rec.system.inverter;
  assert.equal(inv.model, "PWRcell XVT076A03");
  assert.equal(inv.phVphA, 122.4);
  assert.equal(inv.phVphB, 123.2);
  assert.equal(inv.ratedPowerW, 7600);
  assert.equal(inv.ctPowerW, -2570);
  assert.equal(inv.enaIslanding, 1);
  assert.equal(inv.systemMode, "Clean Backup");
  assert.ok(inv.setpoints.some((s) => s.name === "ExportOverride"));

  const bat = rec.system.battery;
  assert.equal(bat.socPct, 75);
  assert.equal(bat.moduleCount, 3);
  assert.equal(bat.ratedEnergyWh, 9000);
  assert.equal(bat.stackVoltageV, 139.1);
  assert.equal(bat.chargeUnchangedHours, 0); // discharging, so not "stuck"
  assert.equal(rec.system.batteries.length, 1);

  assert.equal(rec.system.pvLinks.length, 3);
  const pv = rec.system.pvLinks[0];
  assert.equal(pv.name, "PV Link 1");
  assert.equal(pv.ratedPowerW, 2500);
  assert.equal(pv.state, "Low sun");
  assert.equal(pv.events[0].code, "0xB011");
  assert.equal(pv.updates.length, 5);
});
