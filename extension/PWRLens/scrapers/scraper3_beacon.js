// SCRAPER #3 — REbus Beacon
//
// Pages (RCPn from scraper 1):
//   /systems/<id>/devices/<rcpn>/summary   state, TOU, schedule, versions
//   /systems/<id>/devices/<rcpn>/updates   latest rows (PWRlens keeps the top 5)
//   /systems/<id>/devices/<rcpn>/events    latest rows (PWRlens keeps the top 5)
//
// Returns page snapshots; parse.js turns them into PWRlens fields.

async function runScraper3Beacon(run, systemId, rcpn) {
  const tag = "Scraper 3";
  if (!rcpn) return null;
  const P = self.PWRlensParse;
  const summaryUrl = devicePage(systemId, rcpn, "summary");

  return withScraperWindow(summaryUrl, run, async (tabId) => {
    const summary = await readPage(tabId, summaryUrl, P.deviceSummaryReady, { run, tag, navigate: false });
    const { updates, events } = await readActivity(tabId, systemId, rcpn, run, tag);
    return { summary, updates, events };
  });
}
