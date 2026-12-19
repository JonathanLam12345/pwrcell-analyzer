// SCRAPER #6 — PV Links (usually several)
//
// Pages per PV Link RCPn (from scraper 1):
//   …/summary              state, DC power, rated power, versions
//   …/updates, …/events    latest rows (top 5 kept); input voltage and
//                          "problem since" come from the Updates rows
//
// PV Links are read one after another in the same window.

async function runScraper6PvLinks(run, systemId, rcpns) {
  const tag = "Scraper 6";
  if (!rcpns?.length) return [];
  const P = self.PWRlensParse;
  const firstUrl = devicePage(systemId, rcpns[0], "summary");

  return withScraperWindow(firstUrl, run, async (tabId) => {
    const out = [];
    for (const [i, rcpn] of rcpns.entries()) {
      const summaryUrl = devicePage(systemId, rcpn, "summary");
      const summary = await readPage(tabId, summaryUrl, P.deviceSummaryReady, { run, tag, navigate: i > 0 });
      const { updates, events } = await readActivity(tabId, systemId, rcpn, run, tag);
      out.push({ rcpn, summary, updates, events });
    }
    return out;
  });
}
