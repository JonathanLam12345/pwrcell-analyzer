// PWRtools scrapers (one file each) and the pipeline that runs them.
importScripts(
  "scrapers/parse.js",
  "scrapers/page_snapshot.js",
  "scrapers/common.js",
  "scrapers/scraper1_system.js",
  "scrapers/scraper2_contact.js",
  "scrapers/scraper3_beacon.js",
  "scrapers/scraper4_inverter.js",
  "scrapers/scraper5_battery.js",
  "scrapers/scraper6_pvlinks.js",
  "scrapers/pipeline.js"
);

const activeScrapes = {};

// ==========================================
// Helper function: Background Pre-Scrape (Reliable Small Window Method)
// ==========================================
function backgroundPreScrape(serialNumber) {
  if (activeScrapes[serialNumber]) return activeScrapes[serialNumber];

  activeScrapes[serialNumber] = new Promise((resolve) => {
    const targetUrl = `https://admin.ecobee.com/device/${serialNumber}/details`;

    // Use a small 400x400 window so React can hydrate properly without throttling
    chrome.windows.create({ 
      url: targetUrl, 
      type: 'popup',
      width: 2,
      height: 2,
      left: 0,
      top: 0,
      focused: false 
    }, (win) => {
      if (chrome.runtime.lastError || !win || !win.tabs || !win.tabs[0] || !win.tabs[0].id) {
        console.error("[Auto-Scraper] Window creation failed:", chrome.runtime.lastError);
        delete activeScrapes[serialNumber];
        resolve(null);
        return;
      }

      const tabId = win.tabs[0].id;
      const windowId = win.id;
      let settled = false;

      const cleanup = () => {
        if (settled) return;
        settled = true;
        clearInterval(interval);
        chrome.tabs.onUpdated.removeListener(tabListener);
        chrome.windows.remove(windowId, () => { void chrome.runtime.lastError; });
        delete activeScrapes[serialNumber];
      };

      const runScrape = () => {
        if (settled) return;

        chrome.scripting.executeScript({
          target: { tabId: tabId },
          func: () => {
            if (window.location.href.includes('login') || document.title.toLowerCase().includes('login')) {
              return "ERROR: Not logged in";
            }
            
            const cleanText = (el) => {
              if (!el) return null;
              const text = el.innerText.trim();
              if (text && text !== "" && text !== "undefined" && text !== "Loading..." && text !== "-") {
                return text;
              }
              return null;
            };

            const ddElement = document.querySelector('dt[aria-label="Name"] + dd, dt.sc-qdQuv[aria-label="Name"] + dd');
            let text = cleanText(ddElement);
            if (text) return text;

            const dts = document.querySelectorAll('dt');
            for (const dt of dts) {
              if (dt.getAttribute('aria-label') === 'Name') {
                text = cleanText(dt.nextElementSibling);
                if (text) return text;
              }
            }

            return null;
          }
        }, (results) => {
          if (chrome.runtime.lastError) {
            console.warn("[Auto-Scraper] Script execution warning:", chrome.runtime.lastError.message);
            return;
          }
          if (settled) return;

          const scrapedName = results && results[0] && results[0].result;
          if (scrapedName && !scrapedName.includes("ERROR")) {
            cleanup();
            chrome.storage.local.set({ [serialNumber]: scrapedName }, () => {
              console.log(`[Auto-Scraper] Successfully cached owner for ${serialNumber}: ${scrapedName}`);
              resolve(scrapedName);
            });
          } else if (scrapedName && scrapedName.includes("ERROR")) {
            console.error("[Auto-Scraper] Session error: Not logged into Ecobee admin portal.");
            cleanup();
            resolve(null);
          }
        });
      };

      const tabListener = (updatedTabId, changeInfo) => {
        if (updatedTabId === tabId && changeInfo.status === 'complete') {
          runScrape();
        }
      };
      chrome.tabs.onUpdated.addListener(tabListener);

      runScrape();
      const interval = setInterval(runScrape, 150); // Balanced polling interval

      setTimeout(() => {
        if (!settled) {
          console.warn(`[Auto-Scraper] Timeout reached for serial: ${serialNumber}`);
          cleanup();
          resolve(null);
        }
      }, 8000);
    });
  });

  return activeScrapes[serialNumber];
}

// ==========================================
// Helper function: Scrape Wire Installation Buttons
// ==========================================
function backgroundScrapeWires(serialNumber) {
  return new Promise((resolve) => {
    const targetUrl = `https://admin.ecobee.com/device/${serialNumber}/debug-tool/installation`;

    chrome.windows.create({ 
      url: targetUrl, 
      type: 'popup',
      width: 2,
      height: 2,
      left: 0,
      top: 0,
      focused: false 
    }, (win) => {
      if (chrome.runtime.lastError || !win || !win.tabs || !win.tabs[0] || !win.tabs[0].id) {
        resolve([]);
        return;
      }

      const tabId = win.tabs[0].id;
      const windowId = win.id;
      let settled = false;

      const cleanup = () => {
        if (settled) return;
        settled = true;
        clearInterval(interval);
        chrome.tabs.onUpdated.removeListener(tabListener);
        chrome.windows.remove(windowId, () => { void chrome.runtime.lastError; });
      };

      const runScrape = () => {
        if (settled) return;

        chrome.scripting.executeScript({
          target: { tabId: tabId },
          func: () => {
            if (window.location.href.includes('login') || document.title.toLowerCase().includes('login')) {
              return "ERROR: Not logged in";
            }

            const wireElements = document.querySelectorAll('[data-testid="left-wire"], [data-testid="right-wire"]');
            const buttonNames = [];

            wireElements.forEach(el => {
              const parent = el.parentElement;
              if (parent) {
                const btn = parent.querySelector('button');
                if (btn && btn.innerText) {
                  const text = btn.innerText.trim();
                  if (text && text !== "Loading...") buttonNames.push(text);
                }
              }
            });
            return buttonNames;
          }
        }, (results) => {
          if (chrome.runtime.lastError || settled) return;

          const scrapedWires = results && results[0] && results[0].result;
          if (Array.isArray(scrapedWires) && scrapedWires.length > 0) {
            cleanup();
            resolve(scrapedWires);
          } else if (scrapedWires && typeof scrapedWires === 'string' && scrapedWires.includes("ERROR")) {
            cleanup();
            resolve([]);
          }
        });
      };

      const tabListener = (updatedTabId, changeInfo) => {
        if (updatedTabId === tabId && changeInfo.status === 'complete') {
          runScrape();
        }
      };
      chrome.tabs.onUpdated.addListener(tabListener);

      runScrape();
      const interval = setInterval(runScrape, 150);

      setTimeout(() => {
        if (!settled) {
          cleanup();
          resolve([]);
        }
      }, 8000);
    });
  });
}

// ==========================================
// EXTERNAL MESSAGING (Root Level)
// ==========================================
chrome.runtime.onMessageExternal.addListener((request, sender, sendResponse) => {

  if (request.action === 'updateToggle') {
    const smartAnalyzerEnabled = request.enabled;
    chrome.storage.local.set({ smartAnalyzerEnabled: smartAnalyzerEnabled }, () => {
      sendResponse({ success: true });
    });
    return true;
  }

  if (request.action === "getVersion") {
    sendResponse({ version: chrome.runtime.getManifest().version });
    return false; 
  }

  if (request.action === "clearCache") {
    const serialNumber = request.serialNumber;
    if (serialNumber) {
      chrome.storage.local.remove([serialNumber, `${serialNumber}_wires`], () => {
        console.log(`[Cache] Cleared data for serial: ${serialNumber}`);
        sendResponse({ success: true });
      });
    } else {
      chrome.storage.local.clear(() => {
        console.log("[Cache] Entire local storage cleared.");
        sendResponse({ success: true });
      });
    }
    return true;
  }

  if (request.action === "fetchDeviceDetails") {
    const serialNumber = request.serialNumber;
    console.log(`[Ext] Received fetchDeviceDetails for serial: ${serialNumber}`);

    chrome.storage.local.get([serialNumber, `${serialNumber}_wires`], async (result) => {
      let cachedName = result[serialNumber];
      let cachedWires = result[`${serialNumber}_wires`];

      const namePromise = cachedName ? Promise.resolve(cachedName) : backgroundPreScrape(serialNumber);
      const wiresPromise = (cachedWires && Array.isArray(cachedWires)) ? Promise.resolve(cachedWires) : backgroundScrapeWires(serialNumber);

      const [fullName, wireButtons] = await Promise.all([namePromise, wiresPromise]);

      if (wireButtons && wireButtons.length > 0) {
        chrome.storage.local.set({ [`${serialNumber}_wires`]: wireButtons });
      }

      sendResponse({ 
        success: true, 
        fullName: fullName || "Not Found", 
        wireButtons: wireButtons || [] 
      });
    });

    return true; 
  }






// PWRlens search: run the six PWRtools scrapers (scrapers/pipeline.js)
  if (request.action === "scrapeCustomer" || request.action === "openGeneracDashboard") {
    return handleScrapeMessage(request, sendResponse);
  }










});






