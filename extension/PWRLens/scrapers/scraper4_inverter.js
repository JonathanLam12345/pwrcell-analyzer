// SCRAPER #4 — Inverter
//
// Pages (RCPn from scraper 1):
//   …/summary              state, grid profile, AC/CT/DC power, system mode, rated power
//   …/sunspec?model=102    PhVphA and PhVphB (phase voltages)
//   …/updates, …/events    latest rows (top 5 kept)
//   …/setpoints            every setpoint with its default (EnaIslanding, ExportOverride…)

async function runScraper4Inverter(run, systemId, rcpn) {
  const tag = "Scraper 4";
  if (!rcpn) return null;
  const P = self.PWRlensParse;
  const summaryUrl = devicePage(systemId, rcpn, "summary");

  return withScraperWindow(summaryUrl, run, async (tabId) => {
    const summary = await readPage(tabId, summaryUrl, P.deviceSummaryReady, { run, tag, navigate: false });
    const sunspec = await readPage(tabId, devicePage(systemId, rcpn, "sunspec?model=102"), P.sunspecReady, { run, tag });
    const { updates, events } = await readActivity(tabId, systemId, rcpn, run, tag);
    const setpoints = await readPage(tabId, devicePage(systemId, rcpn, "setpoints"), P.setpointsReady, { run, tag });
    return { summary, sunspec, updates, events, setpoints };
  });
}
