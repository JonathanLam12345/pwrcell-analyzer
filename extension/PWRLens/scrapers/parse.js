// PWRlens: pure helpers that turn what the scrapers read from PWRtools into
// the JSON PWRlens reads (same shape as assets/data/customers.json).
//
// Nothing here touches Chrome or the page, so it can be tested with plain
// Node: `node --test extension/PWRLens/scrapers/test/parse.test.js`.
//
// Input is a page "snapshot" (see page_snapshot.js):
//   { url, text, noResultsText, lists: [{card, label, value, title}],
//     tables: [{card, headers: [..], rows: [[{text, title, link, href, captions}]]}] }

(function (root) {
  const TOP_ROWS = 5; // updates/events rows sent to PWRlens per device

  // ---------- small helpers ----------

  const clean = (v) => String(v ?? "").replace(/\s+/g, " ").trim();

  /** "--", "", "Invalid date" → "" */
  const val = (v) => {
    const s = clean(v);
    return s === "--" || s.toLowerCase() === "invalid date" ? "" : s;
  };

  /** "1,234.5" → 1234.5; "--" or "" → null */
  const num = (v) => {
    const s = val(v).replace(/,/g, "");
    if (!s) return null;
    const m = s.match(/-?\d+(\.\d+)?/);
    return m ? Number(m[0]) : null;
  };

  /** "grid connected" → "Grid connected" */
  const sentence = (v) => {
    const s = val(v);
    return s ? s.charAt(0).toUpperCase() + s.slice(1) : "";
  };

  /** "UTC-05:00" → -300 (minutes) */
  function offsetMinutes(text) {
    const m = String(text || "").match(/UTC\s*([+-])(\d{1,2}):?(\d{2})?/i);
    if (!m) return null;
    const mins = Number(m[2]) * 60 + Number(m[3] || 0);
    return m[1] === "-" ? -mins : mins;
  }

  /**
   * "2026-12-16 00:48:06 UTC-05:00" → epoch ms.
   * For table cells the offset comes from the column header, e.g.
   * parseTime("2026-12-16 01:00:00", "Time (UTC-05:00)").
   */
  function parseTime(text, offsetSource) {
    const m = String(text || "").match(
      /(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2}))?/
    );
    if (!m) return null;
    const off = offsetMinutes(text) ?? offsetMinutes(offsetSource) ?? 0;
    const utc = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0));
    return utc - off * 60000;
  }

  const hoursSince = (ms, now) =>
    ms == null ? null : Math.max(0, Math.round(((now - ms) / 3600000) * 100) / 100);

  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

  /** "2026-12-15 22:21:08" → "Dec 15, 10:21 PM" (as shown, no zone change) */
  function shortDateTime(text) {
    const m = String(text || "").match(/(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) return clean(text);
    const h = +m[4];
    const h12 = h % 12 === 0 ? 12 : h % 12;
    return `${MONTHS[+m[2] - 1]} ${+m[3]}, ${h12}:${m[5]} ${h < 12 ? "AM" : "PM"}`;
  }

  /** "2026-12-15 22:21:08" → "2026-12-15 22:21" */
  const minuteStamp = (text) => {
    const m = String(text || "").match(/\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}/);
    return m ? m[0].replace("T", " ") : clean(text);
  };

  /** "2026-12-15 16:59:29" → "4:59 PM" */
  function clockOnly(text) {
    const s = shortDateTime(text);
    const i = s.indexOf(", ");
    return i >= 0 ? s.slice(i + 2) : s;
  }

  /** "0x8030 (32816)" → "0x8030" */
  const hexCode = (text) => {
    const m = String(text || "").match(/0x[0-9a-f]+/i);
    return m ? "0x" + m[0].slice(2).toUpperCase() : clean(text);
  };

  // ---------- reading a snapshot ----------

  /** Label/value pairs from the page's lists, optionally only from one card. */
  function listMap(snapshot, cardTitle) {
    const out = {};
    for (const item of snapshot?.lists || []) {
      if (cardTitle && !clean(item.card).toLowerCase().includes(cardTitle.toLowerCase())) continue;
      const key = clean(item.label);
      if (key && !(key in out)) out[key] = { value: clean(item.value), title: clean(item.title) };
    }
    return out;
  }
  const listValue = (map, label) => map[label]?.value ?? "";
  const listTitle = (map, label) => map[label]?.title ?? "";

  function findTable(snapshot, test) {
    return (snapshot?.tables || []).find(test) || null;
  }

  /** Header index, case-insensitive; startsWith so "Time (UTC-05:00)" matches "Time". */
  function col(table, name) {
    const n = name.toLowerCase();
    return (table?.headers || []).findIndex((h) => clean(h).toLowerCase().startsWith(n));
  }

  const cellText = (row, i) => (i >= 0 && row[i] ? clean(row[i].text) : "");

  // ---------- scraper 1: dashboard + system summary ----------

  /** Dashboard (?user=email): no results, or the system id for the email. */
  function parseDashboard(snapshot, email) {
    const target = clean(email).toLowerCase();
    const noResults = clean(snapshot?.noResultsText).toLowerCase();
    if (/\b0 results found\b/.test(noResults) && noResults.includes(target)) {
      return { notFound: true };
    }
    const links = [];
    for (const t of snapshot?.tables || []) {
      for (const row of t.rows) {
        for (const c of row) {
          if (c.href && /\/systems\/[^/]+\/summary/.test(c.href)) links.push(c);
        }
      }
    }
    if (!links.length) return { ready: false };
    const exact = links.find((c) => clean(c.link || c.text).toLowerCase() === target);
    const pick = exact || links[0];
    const m = pick.href.match(/\/systems\/([^/?#]+)\/summary/);
    return { ready: true, systemId: m ? m[1] : null, matchedEmail: !!exact };
  }

  const CARD_TYPES = {
    beacons: "beacon",
    inverters: "inverter",
    icms: "icm",
    batteries: "battery",
    pvls: "pv",
  };

  /** System summary page: one entry per device row in the Beacons/Inverters/ICMs/Batteries/PVLs cards. */
  function parseSystemSummary(snapshot, now) {
    const devices = [];
    for (const t of snapshot?.tables || []) {
      const kind = CARD_TYPES[clean(t.card).toLowerCase()];
      if (!kind) continue;
      const iDevice = col(t, "Device");
      const iLast = col(t, "Last Status Update");
      const iFirst = col(t, "First Update");
      const iState = col(t, "State");
      const iHw = col(t, "HW Ver");
      const iSw = col(t, "SW Ver");
      const iTou = col(t, "TOU Status");
      const iSched = col(t, "Schedule Name");
      const iMode = col(t, "System Mode");
      const iPower = col(t, "Power");
      const iSoc = col(t, "SOC");
      for (const row of t.rows) {
        const dev = row[iDevice] || {};
        const caps = dev.captions || [];
        const capValue = (prefix) => {
          const c = caps.find((x) => clean(x).startsWith(prefix));
          return c ? clean(clean(c).slice(prefix.length)) : "";
        };
        const lastMs = parseTime(row[iLast]?.title);
        devices.push({
          kind,
          name: clean(dev.link) || clean(dev.text),
          rcpn: capValue("RCPn:"),
          serial: capValue("Serial:"),
          lastUpdateHours: hoursSince(lastMs, now),
          firstUpdate: cellText(row, iFirst),
          state: sentence(cellText(row, iState)),
          hwVersion: val(cellText(row, iHw)),
          softwareVersion: val(cellText(row, iSw)),
          touStatus: sentence(cellText(row, iTou)),
          scheduleName: val(cellText(row, iSched)),
          systemMode: val(cellText(row, iMode)),
          powerW: num(cellText(row, iPower)),
          socPct: num(cellText(row, iSoc)),
        });
      }
    }
    return devices;
  }

  /** Ready once at least one device card has rows. */
  const systemSummaryReady = (snapshot) =>
    (snapshot?.tables || []).some((t) => CARD_TYPES[clean(t.card).toLowerCase()] && t.rows.length > 0);

  // ---------- scraper 2: contact ----------

  function parseContact(snapshot) {
    const m = listMap(snapshot);
    const get = (l) => val(listValue(m, l));
    const name = [get("First Name"), get("Last Name")].filter(Boolean).join(" ");
    const address = [
      get("Address"),
      get("Address Line 2"),
      get("Address Line 3"),
      get("City"),
      get("State/Province/County"),
      get("Zipcode/Postcode"),
      get("Country"),
    ]
      .filter(Boolean)
      .join(", ");
    return {
      fullName: name,
      email: get("Email"),
      location: address,
      phone: formatPhone(get("Phone")),
      timeZone: get("Timezone"),
      company: get("Company"),
    };
  }
  const contactReady = (snapshot) => {
    const m = listMap(snapshot);
    return !!(val(listValue(m, "Email")) || val(listValue(m, "First Name")));
  };

  function formatPhone(raw) {
    const digits = String(raw || "").replace(/\D/g, "");
    const ten = digits.length === 11 && digits.startsWith("1") ? digits.slice(1) : digits;
    return ten.length === 10 ? `(${ten.slice(0, 3)}) ${ten.slice(3, 6)}-${ten.slice(6)}` : clean(raw);
  }

  /** Short zone name and UTC offset for an IANA zone at `now`, e.g. ("EST", -5). */
  function zoneInfo(timeZone, now) {
    const out = { timeZoneAbbrev: "", utcOffsetHours: null };
    if (!timeZone) return out;
    try {
      const part = (style) =>
        new Intl.DateTimeFormat("en-US", { timeZone, timeZoneName: style })
          .formatToParts(new Date(now))
          .find((p) => p.type === "timeZoneName")?.value || "";
      out.timeZoneAbbrev = part("short");
      const off = part("shortOffset"); // "GMT-5", "GMT+5:30", "GMT"
      const m = off.match(/GMT([+-])(\d{1,2})(?::(\d{2}))?/);
      out.utcOffsetHours = m ? (m[1] === "-" ? -1 : 1) * (Number(m[2]) + Number(m[3] || 0) / 60) : 0;
    } catch (_) {
      /* unknown zone: leave blank */
    }
    return out;
  }

  // ---------- device pages ----------

  /** Device summary page (beacon, inverter, battery, PV Link): label/value lists. */
  function parseDeviceSummary(snapshot, now) {
    const m = listMap(snapshot);
    const raw = {};
    for (const k of Object.keys(m)) raw[k] = m[k].value;
    return {
      raw,
      state: sentence(listValue(m, "State")),
      lastUpdateHours: hoursSince(parseTime(listTitle(m, "Last Status Update")), now),
      firstUpdate: val(listValue(m, "First Update")),
      softwareVersion: val(listValue(m, "Software Version")),
      hardwareVersion: val(listValue(m, "Hardware Version")),
    };
  }
  const deviceSummaryReady = (snapshot) => {
    const m = listMap(snapshot);
    return !!(val(listValue(m, "State")) && listTitle(m, "Last Status Update"));
  };

  /** SunSpec model page: Name → Value. */
  function parseSunspec(snapshot) {
    const t = findTable(snapshot, (x) => col(x, "Name") === 0 && col(x, "Value") >= 0);
    const out = {};
    if (!t) return out;
    const iName = col(t, "Name");
    const iValue = col(t, "Value");
    for (const row of t.rows) {
      const k = cellText(row, iName);
      if (k && !(k in out)) out[k] = cellText(row, iValue);
    }
    return out;
  }
  const sunspecReady = (snapshot) =>
    !!findTable(snapshot, (x) => col(x, "Name") === 0 && col(x, "Value") >= 0 && x.rows.length > 0);

  /** Setpoints page: [{name, value, default}], skipping the CRC row. */
  function parseSetpoints(snapshot) {
    const t = findTable(snapshot, (x) => col(x, "Label") >= 0 && col(x, "Default") >= 0);
    if (!t) return [];
    const iLabel = col(t, "Label");
    const iSigned = col(t, "Signed");
    const iDefault = col(t, "Default");
    const out = [];
    for (const row of t.rows) {
      const name = cellText(row, iLabel).split("|")[0].trim();
      if (!name || /^crc/i.test(name)) continue;
      const value = num(cellText(row, iSigned));
      const def = num(cellText(row, iDefault));
      if (value == null) continue;
      out.push({ name, value, default: def ?? value });
    }
    return out;
  }
  const setpointsReady = (snapshot) =>
    !!findTable(snapshot, (x) => col(x, "Label") >= 0 && col(x, "Default") >= 0 && x.rows.length > 0);

  /** The Updates / Events table (first table with a "Time (UTC…)" column). */
  const activityTable = (snapshot) => findTable(snapshot, (x) => col(x, "Time") === 0 && col(x, "State") >= 0);

  /** All rows of an Updates table, newest first, with times as epoch ms. */
  function parseUpdateRows(snapshot) {
    const t = activityTable(snapshot);
    if (!t) return [];
    const header = t.headers[col(t, "Time")];
    const i = {
      time: col(t, "Time"),
      state: col(t, "State"),
      name: col(t, "Name"),
      power: col(t, "Power"),
      energy: col(t, "Energy"),
      voltage: col(t, "Voltage"),
      temp: col(t, "Temp"),
    };
    return t.rows
      .map((row) => {
        const rawTime = cellText(row, i.time);
        return {
          ms: parseTime(rawTime, header),
          time: minuteStamp(rawTime),
          rawTime,
          state: cellText(row, i.state),
          name: cellText(row, i.name),
          power: num(cellText(row, i.power)),
          energy: num(cellText(row, i.energy)),
          voltage: num(cellText(row, i.voltage)),
          temp: num(cellText(row, i.temp)),
        };
      })
      .sort((a, b) => (b.ms ?? 0) - (a.ms ?? 0));
  }

  /** Update rows as PWRlens wants them (top 5). */
  const toUpdates = (rows) =>
    rows.slice(0, TOP_ROWS).map((r) => {
      const u = { time: r.time, state: r.state, name: r.name, power: r.power ?? 0, voltage: r.voltage ?? 0 };
      if (r.temp != null) u.temp = r.temp;
      return u;
    });

  /** Event rows as PWRlens wants them (top 5). */
  const toEvents = (rows, now) =>
    rows.slice(0, TOP_ROWS).map((r) => ({
      code: hexCode(r.state),
      name: r.name,
      time: shortDateTime(r.rawTime),
      daysAgo: r.ms == null ? 999 : Math.max(0, Math.round(((now - r.ms) / 86400000) * 100) / 100),
    }));

  /**
   * Hours the battery has said "charging" while its energy-in counter
   * (the Energy column of the Updates tab = WhIn) has not moved.
   * The Updates tab has no Charge In/Out columns, so this stands in for
   * PWRlens' "counters stuck" check. 0 when the battery isn't charging.
   */
  function counterUnchangedHours(rows) {
    const charging = (r) => /\bcharging\b/i.test(r.name) && !/discharging/i.test(r.name);
    if (rows.length < 2 || rows[0].energy == null || !charging(rows[0])) return 0;
    let oldest = rows[0];
    for (const r of rows.slice(1)) {
      if (r.energy !== rows[0].energy || !charging(r)) break;
      oldest = r;
    }
    if (rows[0].ms == null || oldest.ms == null) return 0;
    return Math.round(((rows[0].ms - oldest.ms) / 3600000) * 10) / 10;
  }

  /** When the latest state started, e.g. "4:59 PM" (from the Updates rows). */
  function stateSince(rows) {
    if (!rows.length) return "";
    let first = rows[0];
    for (const r of rows.slice(1)) {
      if (r.state !== rows[0].state) break;
      first = r;
    }
    return first === rows[rows.length - 1] ? "" : clockOnly(first.rawTime);
  }

  // ---------- building the PWRlens record ----------

  /**
   * parts = {
   *   email, summaryDevices (parseSystemSummary), contact (parseContact),
   *   beacon:   { summary, updates, events }              // pages, each may be null
   *   inverter: { summary, sunspec, updates, events, setpoints }
   *   batteries:[{ rcpn, summary, sunspec, updates, events, setpoints }]
   *   pvLinks:  [{ rcpn, summary, updates, events }]
   * }
   * Each page value is a snapshot or null (timed out).
   */
  function buildRecord(parts, now) {
    const devs = parts.summaryDevices || [];
    const contact = parts.contact || {};
    const zone = zoneInfo(contact.timeZone, now);
    const firstOf = (kind) => devs.find((d) => d.kind === kind) || {};

    // Devices list, PV Links numbered in the order PWRtools lists them.
    let pvIndex = 0;
    const pvNames = {};
    const devices = devs.map((d) => {
      let name = d.name;
      if (d.kind === "pv") {
        pvIndex += 1;
        name = `PV Link ${pvIndex}`;
        pvNames[d.rcpn] = name;
      }
      const out = { name, rcpn: d.rcpn, state: d.state };
      if (d.lastUpdateHours != null) out.lastUpdateHours = d.lastUpdateHours;
      return out;
    });

    // Beacon
    const bDev = firstOf("beacon");
    const b = parts.beacon || {};
    const bSum = b.summary ? parseDeviceSummary(b.summary, now) : null;
    const bUpd = b.updates ? parseUpdateRows(b.updates) : [];
    const bEvt = b.events ? parseUpdateRows(b.events) : [];
    const beacon = {
      lastUpdateHours: bSum?.lastUpdateHours ?? bDev.lastUpdateHours ?? 0,
      state: bSum?.state || bDev.state || "",
      touStatus: sentence(bSum?.raw?.TOU) || bDev.touStatus || "",
      scheduleName: val(bSum?.raw?.["Schedule Name"]) || bDev.scheduleName || "",
      nextChangeAt: val(bSum?.raw?.["Next Change At"]),
      firstUpdate: bSum?.firstUpdate || bDev.firstUpdate || "",
      softwareVersion: bSum?.softwareVersion || bDev.softwareVersion || "",
      updates: toUpdates(bUpd),
      events: toEvents(bEvt, now),
    };

    // Inverter
    const iDev = firstOf("inverter");
    const inv = parts.inverter || {};
    const iSum = inv.summary ? parseDeviceSummary(inv.summary, now) : null;
    const iSpec = inv.sunspec ? parseSunspec(inv.sunspec) : {};
    const iSet = inv.setpoints ? parseSetpoints(inv.setpoints) : [];
    const enaSet = iSet.find((s) => s.name.toLowerCase() === "enaislanding");
    const inverter = {
      model: clean((iDev.name || "").replace(/\s*inverter\s*$/i, "")),
      lastUpdateHours: iSum?.lastUpdateHours ?? iDev.lastUpdateHours ?? 0,
      state: iSum?.state || iDev.state || "",
      systemMode: val(iSum?.raw?.["System Mode"]) || iDev.systemMode || "",
      gridProfile: val(iSum?.raw?.["Grid Profile"]),
      acPowerW: num(iSum?.raw?.["AC Power (W)"]) ?? 0,
      ctPowerW: num(iSum?.raw?.["CT Power (W)"]) ?? 0,
      dcPowerW: num(iSum?.raw?.["DC Power (W)"]) ?? 0,
      ratedPowerW: num(iSum?.raw?.["Rated Power (W)"]) ?? 0,
      enaIslanding: enaSet ? enaSet.value : 0,
      phVphA: num(iSpec.PhVphA) ?? 0,
      phVphB: num(iSpec.PhVphB) ?? 0,
      softwareVersion: iSum?.softwareVersion || iDev.softwareVersion || "",
      setpoints: iSet,
      updates: toUpdates(inv.updates ? parseUpdateRows(inv.updates) : []),
      events: toEvents(inv.events ? parseUpdateRows(inv.events) : [], now),
    };

    // Batteries (PWRlens shows one battery today; the rest go in `batteries`)
    const batteries = (parts.batteries || []).map((p) => {
      const dev = devs.find((d) => d.rcpn === p.rcpn) || {};
      const sum = p.summary ? parseDeviceSummary(p.summary, now) : null;
      const spec = p.sunspec ? parseSunspec(p.sunspec) : {};
      const rows = p.updates ? parseUpdateRows(p.updates) : [];
      return {
        rcpn: p.rcpn,
        lastUpdateHours: sum?.lastUpdateHours ?? dev.lastUpdateHours ?? 0,
        state: sum?.state || dev.state || "",
        dcPowerW: num(sum?.raw?.["DC Power (W)"]) ?? dev.powerW ?? 0,
        socPct: num(sum?.raw?.["State of Charge (%)"]) ?? dev.socPct ?? 0,
        moduleCount: num(spec.NMod) ?? 0,
        ratedEnergyWh: num(sum?.raw?.["Rated Energy Capacity (Wh)"]) ?? 0,
        tempC: rows[0]?.temp ?? num(spec.THSin) ?? 0,
        stackVoltageV: num(spec.V) ?? 0,
        chargeInAh: num(spec.AhIn) ?? 0,
        chargeOutAh: num(spec.AhOut) ?? 0,
        chargeUnchangedHours: counterUnchangedHours(rows),
        softwareVersion: sum?.softwareVersion || dev.softwareVersion || "",
        setpoints: p.setpoints ? parseSetpoints(p.setpoints) : [],
        updates: toUpdates(rows),
        events: toEvents(p.events ? parseUpdateRows(p.events) : [], now),
      };
    });

    // PV Links
    const pvLinks = (parts.pvLinks || []).map((p, idx) => {
      const dev = devs.find((d) => d.rcpn === p.rcpn) || {};
      const sum = p.summary ? parseDeviceSummary(p.summary, now) : null;
      const rows = p.updates ? parseUpdateRows(p.updates) : [];
      const out = {
        name: pvNames[p.rcpn] || `PV Link ${idx + 1}`,
        rcpn: p.rcpn,
        state: sum?.state || dev.state || "",
        inputV: rows[0]?.voltage ?? 0,
        powerW: num(sum?.raw?.["DC Power (W)"]) ?? dev.powerW ?? 0,
        ratedPowerW: num(sum?.raw?.["Rated Power (W)"]) ?? 0,
        softwareVersion: sum?.softwareVersion || dev.softwareVersion || "",
        lastUpdateHours: sum?.lastUpdateHours ?? dev.lastUpdateHours ?? 0,
        updates: toUpdates(rows),
        events: toEvents(p.events ? parseUpdateRows(p.events) : [], now),
      };
      const since = stateSince(rows);
      if (since) out.since = since;
      return out;
    });

    const emptyBattery = {
      rcpn: "", lastUpdateHours: 0, state: "", dcPowerW: 0, socPct: 0, moduleCount: 0,
      ratedEnergyWh: 0, tempC: 0, stackVoltageV: 0, chargeInAh: 0, chargeOutAh: 0,
      chargeUnchangedHours: 0, softwareVersion: "", setpoints: [], updates: [], events: [],
    };

    return {
      customer: {
        fullName: contact.fullName || "",
        email: contact.email || parts.email || "",
        location: contact.location || "",
        phone: contact.phone || "",
        timeZone: contact.timeZone || "",
        timeZoneAbbrev: zone.timeZoneAbbrev,
        utcOffsetHours: zone.utcOffsetHours ?? 0,
      },
      system: {
        name: "PWRcell",
        serial: iDev.serial || "",
        summary: [],
        events: [],
        devices,
        beacon,
        inverter,
        battery: batteries[0] || emptyBattery,
        batteries,
        pvLinks,
        eventLog: [],
      },
    };
  }

  const api = {
    TOP_ROWS,
    clean, val, num, sentence, offsetMinutes, parseTime, hoursSince, shortDateTime,
    minuteStamp, hexCode, formatPhone, zoneInfo,
    parseDashboard, parseSystemSummary, systemSummaryReady,
    parseContact, contactReady,
    parseDeviceSummary, deviceSummaryReady,
    parseSunspec, sunspecReady,
    parseSetpoints, setpointsReady,
    activityTable, parseUpdateRows, toUpdates, toEvents, counterUnchangedHours, stateSince,
    buildRecord,
  };

  root.PWRlensParse = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof self !== "undefined" ? self : globalThis);
