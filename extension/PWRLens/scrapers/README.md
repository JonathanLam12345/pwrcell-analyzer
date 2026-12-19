# PWRlens PWRtools scrapers

The extension reads one customer's system from PWRtools and hands it to the
PWRlens web app in the same JSON format as `assets/data/customers.json`.
Nothing is saved or sent anywhere else.

## Flow

```
Web app  ──chrome.runtime.sendMessage(extId, {action: "scrapeCustomer", email})──▶  background.js
                                                                                     │
Stage 1  scraper1_system.js   dashboard?user=<email> → system ID → system summary (every device + RCPn)
         "0 results found" → reply { notFound: true }, nothing else runs
                                                                                     │
Stage 2  (all at once, each in its own 2×2 px window at Chrome's top-left)
         scraper2_contact.js    /contact
         scraper3_beacon.js     beacon  summary, updates, events
         scraper4_inverter.js   inverter summary, sunspec?model=102, updates, events, setpoints
         scraper5_battery.js    each battery: summary, sunspec?model=64252, updates, events, setpoints
         scraper6_pvlinks.js    each PV Link: summary, updates, events
                                                                                     │
parse.js buildRecord() → { success: true, record, skippedPages, seconds }  ──▶  ScraperCustomerSource (Dart)
```

## Files

| File | What it does |
| --- | --- |
| `common.js` | Tiny 2×2 px windows at Chrome's top-left, `readPage()` with the per-page timer (`PAGE_TIMEOUT_MS`, 25 s), login detection, Admin Mode check |
| `page_snapshot.js` | Runs inside the PWRtools page and returns its tables and label/value lists as plain data |
| `parse.js` | Pure functions: snapshot → fields → PWRlens record. No Chrome needed, so it's unit-tested |
| `scraper1_system.js` … `scraper6_pvlinks.js` | One scraper each: which pages to open and when each is "ready" |
| `pipeline.js` | Runs stage 1, then stage 2 in parallel, builds the record, answers the web app |
| `test/parse.test.js` | `node --test extension/PWRLens/scrapers/test/parse.test.js` |
| `test/pwrtools_samples.json` | Snapshots of the sample pages from "About Extension.pdf", with customer details, system ID, RCPns and serial replaced by fake values |

## Behaviour

- A page that doesn't load within 25 s is skipped; the scraper keeps going and the
  URL is listed in `skippedPages`. Fields from that page fall back to the system
  summary, or are left empty.
- A scraper that fails returns nothing for its part; the others still finish.
- Not signed in to PWRtools → `{ success: false, loginRequired: true }`.
- Admin Mode off in the web app → `{ success: false, adminRequired: true }` (kept from the earlier version).
- A new search cancels one still running.
- Updates and events: the top 5 most recent rows per device go to PWRlens.
- `openGeneracDashboard` still works as an alias for `scrapeCustomer`.

## Field notes

- **Times**: table times use the column header's offset (`Time (UTC-05:00)`); "last update" uses the `title` attribute (`2026-12-16 00:48:06 UTC-05:00`).
- **Customer time zone**: the contact page's Timezone (IANA name); abbreviation and UTC offset are worked out for today.
- **Serial**: the inverter serial from the system summary.
- **Battery modules**: `NMod` from SunSpec model 64252. **Charge counters**: `AhIn` / `AhOut` from the same page.
- **Battery "counters stuck"**: the Updates tab has Energy (= WhIn) but not Ah, so this counts hours the battery says "charging" while Energy doesn't move.
- **PV Link input voltage**: taken from the latest Updates row's Voltage. See open questions.
- **More than one battery**: all go in `system.batteries`; PWRlens shows the first as `system.battery` for now.
- **PV Links** are named PV Link 1, 2, 3… in the order PWRtools lists them.

## Open questions

1. Is the PV Link Updates "Voltage" the solar input or the REbus voltage (~386 V)? If it's REbus, PWRlens' "no voltage from the string" check can't fire. A PV Link SunSpec page with the input voltage would fix it.
2. Is there an ICM page worth reading? The ICM currently appears only in the device list.
3. The Beacon's Events page wasn't in the PDF; it's read the same way as the others.
