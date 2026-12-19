// SCRAPER #1 — System ID and device list
//
// 1. Opens the PWRtools dashboard searched by the customer's email:
//      /systems/dashboard?user=<email>
//    "0 results found …" → the account doesn't exist; the whole search stops.
// 2. Takes the system ID from the customer's link (/systems/<id>/summary).
// 3. Opens that summary page and reads every device card (Beacons, Inverters,
//    ICMs, Batteries, PVLs): name, RCPn, serial, state, versions, last update.
//    Scrapers 2–6 need the system ID and these RCPns to build their URLs.
//
// Returns { notFound: true } or { systemId, devices }.

async function runScraper1System(run) {
  const tag = "Scraper 1";
  const P = self.PWRlensParse;
  // Keep "@" as-is: PWRtools reads the user= value literally (name%40… finds nothing).
  const dashboardUrl = `${PWRTOOLS}/systems/dashboard?user=${encodeURIComponent(run.email).replace(/%40/gi, "@")}`;

  return withScraperWindow(dashboardUrl, run, async (tabId) => {
    const dash = await readPage(
      tabId,
      dashboardUrl,
      (s) => P.parseDashboard(s, run.email).ready,
      // "0 results found" only counts once it names this email and has stayed
      // on screen for a few seconds (PWRtools can show it while still searching).
      { run, tag, navigate: false, isEmpty: (s) => P.parseDashboard(s, run.email).notFound }
    );
    if (!dash) throw new Error("PWRtools didn't load the search results in time.");

    const found = P.parseDashboard(dash, run.email);
    if (found.notFound) {
      log(tag, "No account for this email.");
      return { notFound: true };
    }
    if (!found.systemId) throw new Error("Couldn't find the system link in PWRtools.");
    log(tag, "System ID:", found.systemId);

    const summaryUrl = `${PWRTOOLS}/systems/${found.systemId}/summary`;
    const summary = await readPage(tabId, summaryUrl, P.systemSummaryReady, { run, tag });
    if (!summary) throw new Error("PWRtools didn't load the system summary in time.");

    const devices = P.parseSystemSummary(summary, Date.now());
    log(tag, `Found ${devices.length} devices.`);
    return { systemId: found.systemId, devices };
  });
}
