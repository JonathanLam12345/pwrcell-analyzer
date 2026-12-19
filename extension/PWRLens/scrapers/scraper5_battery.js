// SCRAPER #5 — Batteries (there can be more than one)
//
// Pages per battery RCPn (from scraper 1):
//   …/summary               state, SoC, DC power, rated energy
//   …/sunspec?model=64252   NMod (module count), AhIn/AhOut, string voltage, heat-sink temp
//   …/updates, …/events     latest rows (top 5 kept)
//   …/setpoints             MinSoCAbs, MaxSoCAbs, MinSoCRsrv… with defaults (SoC values are ×10)
//
// Batteries are read one after another in the same window.

async function runScraper5Batteries(run, systemId, rcpns) {
  const tag = "Scraper 5";
  if (!rcpns?.length) return [];
  const P = self.PWRlensParse;
  const firstUrl = devicePage(systemId, rcpns[0], "summary");

  return withScraperWindow(firstUrl, run, async (tabId) => {
    const out = [];
    for (const [i, rcpn] of rcpns.entries()) {
      const summaryUrl = devicePage(systemId, rcpn, "summary");
      const summary = await readPage(tabId, summaryUrl, P.deviceSummaryReady, { run, tag, navigate: i > 0 });
      const sunspec = await readPage(tabId, devicePage(systemId, rcpn, "sunspec?model=64252"), P.sunspecReady, { run, tag });
      const { updates, events } = await readActivity(tabId, systemId, rcpn, run, tag);
      const setpoints = await readPage(tabId, devicePage(systemId, rcpn, "setpoints"), P.setpointsReady, { run, tag });
      out.push({ rcpn, summary, sunspec, updates, events, setpoints });
    }
    return out;
  });
}
