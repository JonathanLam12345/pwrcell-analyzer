// PWRlens: runs the six PWRtools scrapers for one customer email.
//
// Two-stage pipeline:
//   Stage 1  Scraper 1 finds the system ID and every device's RCPn.
//            No account for the email → stop here; nothing else runs.
//   Stage 2  Scrapers 2–6 run at the same time, each in its own tiny
//            2×2 px window at the top-left of Chrome. A scraper that finishes early waits for the rest.
//            A page that takes too long is skipped (see PAGE_TIMEOUT_MS).
// Then parse.js builds one PWRlens customer record (same format as
// assets/data/customers.json) and it goes straight back to the web app.
// Nothing is saved or sent anywhere else.

let activeRun = null; // one search at a time

async function scrapeCustomer(email) {
  const clean = (email || "").trim();
  if (!clean) return { success: false, error: "No email to search." };

  if (activeRun) activeRun.stop(); // a new search replaces the old one
  const run = new ScrapeRun(clean);
  activeRun = run;
  const started = Date.now();

  try {
    // ----- Stage 1 -----
    const stage1 = await runScraper1System(run);
    if (stage1.notFound) {
      run.stop();
      return { success: false, notFound: true, error: `No PWRcell system found for ${clean}` };
    }
    const { systemId, devices } = stage1;
    const rcpnsOf = (kind) => devices.filter((d) => d.kind === kind && d.rcpn).map((d) => d.rcpn);

    // ----- Stage 2 (all at once) -----
    // A scraper that fails returns null instead of stopping the others.
    const safe = (tag, p) =>
      p.catch((err) => {
        if (err instanceof PwrtoolsLoginError) throw err;
        warn(tag, "failed:", err?.message || err);
        return null;
      });

    const [contact, beacon, inverter, batteries, pvLinks] = await Promise.all([
      safe("Scraper 2", runScraper2Contact(run, systemId)),
      safe("Scraper 3", runScraper3Beacon(run, systemId, rcpnsOf("beacon")[0])),
      safe("Scraper 4", runScraper4Inverter(run, systemId, rcpnsOf("inverter")[0])),
      safe("Scraper 5", runScraper5Batteries(run, systemId, rcpnsOf("battery"))),
      safe("Scraper 6", runScraper6PvLinks(run, systemId, rcpnsOf("pv"))),
    ]);

    if (run.stopped) return { success: false, cancelled: true, error: "Search was replaced by a newer one." };

    const record = self.PWRlensParse.buildRecord(
      {
        email: clean,
        summaryDevices: devices,
        contact,
        beacon,
        inverter,
        batteries: batteries || [],
        pvLinks: pvLinks || [],
      },
      Date.now()
    );

    const seconds = Math.round((Date.now() - started) / 1000);
    log("Pipeline", `Done in ${seconds}s.`, run.timedOutPages.length ? `Skipped: ${run.timedOutPages.join(", ")}` : "");
    return { success: true, record, skippedPages: run.timedOutPages, seconds };
  } catch (err) {
    run.stop();
    warn("Pipeline", err);
    return {
      success: false,
      loginRequired: err instanceof PwrtoolsLoginError,
      error: err?.message || "PWRtools scrape failed.",
    };
  } finally {
    if (activeRun === run) activeRun = null;
  }
}

/**
 * Message from the PWRlens web app:
 *   { action: "scrapeCustomer", email }
 * Reply:
 *   { success: true, record, skippedPages, seconds }
 *   { success: false, notFound | loginRequired | adminRequired, error }
 * "openGeneracDashboard" is kept as an alias for Jonathan's earlier test button.
 */
function handleScrapeMessage(request, sendResponse) {
  if (request.action !== "scrapeCustomer" && request.action !== "openGeneracDashboard") return false;

  // Admin mode only selects the extension ID in PWRlens; do not block scraping.
  scrapeCustomer(request.email)
    .then((result) => sendResponse(result))
    .catch((err) =>
      sendResponse({
        success: false,
        error: err?.message || "PWRtools scrape failed.",
      })
    );
  return true; // reply comes later

}
