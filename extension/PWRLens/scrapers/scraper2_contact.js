// SCRAPER #2 — Customer contact info
//
// Page: /systems/<systemId>/contact
// Reads name, email, address, phone and the site's time zone.

async function runScraper2Contact(run, systemId) {
  const tag = "Scraper 2";
  const P = self.PWRlensParse;
  const url = `${PWRTOOLS}/systems/${systemId}/contact`;

  return withScraperWindow(url, run, async (tabId) => {
    const page = await readPage(tabId, url, P.contactReady, { run, tag, navigate: false });
    return page ? P.parseContact(page) : null;
  });
}
