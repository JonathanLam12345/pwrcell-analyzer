// PWRlens: shared plumbing for the six PWRtools scrapers.
//
// Each scraper opens ONE tiny (2×2 px) popup at the top-left of Chrome, visits its pages
// one after another in that window, then closes it. Every page has its own
// timer (PAGE_TIMEOUT_MS): if a page gets stuck, the scraper gives up on that
// page, keeps what it has and moves on instead of freezing.

const PWRTOOLS = "https://pwrtools.ces.generac.com";
const PAGE_TIMEOUT_MS = 25000; // per page
const POLL_MS = 800;
const EMPTY_TABLE_SETTLE_POLLS = 5; // "empty" (no rows / 0 results) must last this many polls (~4 s)

const log = (tag, ...args) => console.log(`[PWRlens][${tag}]`, ...args);
const warn = (tag, ...args) => console.warn(`[PWRlens][${tag}]`, ...args);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Thrown when the agent isn't signed in to PWRtools. */
class PwrtoolsLoginError extends Error {
  constructor() {
    super("Please sign in to PWRtools in Chrome, then search again.");
    this.code = "LOGIN";
  }
}

/** Shared "stop everything" flag for one search. */
class ScrapeRun {
  constructor(email) {
    this.email = email;
    this.stopped = false;
    this.windows = new Set();
    this.timedOutPages = [];
  }
  stop() {
    this.stopped = true;
    for (const id of this.windows) closeWindow(id);
    this.windows.clear();
  }
}

/**
 * Tiny 2×2 px popup at the top-left corner of the agent's Chrome window,
 * so it never gets in the way. Not focused, so typing isn't interrupted.
 */
async function openCornerWindow(url, run) {
  let left = 0;
  let top = 0;
  try {
    const current = await chrome.windows.getLastFocused();
    left = Math.max(0, current.left || 0);
    top = Math.max(0, current.top || 0);
  } catch (_) {
    /* keep 0,0 */
  }
  const base = { url, type: "popup", width: 2, height: 2, focused: false };
  let win;
  try {
    win = await chrome.windows.create({ ...base, left, top });
  } catch (_) {
    // Chrome refuses windows it thinks are off-screen; fall back to the screen's top-left.
    win = await chrome.windows.create({ ...base, left: 0, top: 0 });
  }
  if (!win?.tabs?.[0]?.id) throw new Error("Could not open a PWRtools window.");
  run?.windows.add(win.id);
  return { windowId: win.id, tabId: win.tabs[0].id };
}

function closeWindow(windowId) {
  if (typeof windowId !== "number") return;
  chrome.windows.remove(windowId, () => void chrome.runtime.lastError);
}

async function snapshot(tabId) {
  try {
    const res = await chrome.scripting.executeScript({ target: { tabId }, func: pwrlensPageSnapshot });
    return res?.[0]?.result || null;
  } catch (_) {
    return null; // page still navigating
  }
}

const samePage = (a, b) => {
  try {
    const x = new URL(a);
    const y = new URL(b);
    if (x.pathname.replace(/\/$/, "") !== y.pathname.replace(/\/$/, "")) return false;
    // Every query value we asked for (e.g. user=…, model=102) must still be there;
    // extra ones PWRtools adds are fine.
    for (const [k, v] of y.searchParams) {
      if (x.searchParams.get(k) !== v) return false;
    }
    return true;
  } catch (_) {
    return false;
  }
};

/**
 * Load `url` in the scraper's tab and wait until `isReady(snapshot)` is true.
 * Returns the snapshot, or null if the page timed out (or the run stopped).
 * `isEmpty(snapshot)` (optional): page loaded but legitimately has no rows,
 * accepted once it has stayed that way for a few polls.
 */
async function readPage(tabId, url, isReady, { run, tag, isEmpty, navigate = true } = {}) {
  if (navigate) await chrome.tabs.update(tabId, { url });
  const deadline = Date.now() + PAGE_TIMEOUT_MS;
  let emptyPolls = 0;
  let onLoginPage = false;
  while (Date.now() < deadline) {
    if (run?.stopped) return null;
    await sleep(POLL_MS);
    const snap = await snapshot(tabId);
    if (!snap) continue;
    // PWRtools often passes through its sign-in/redirect pages on its own
    // (session refresh) when a new window opens. Wait it out; only call it
    // "not signed in" if the page is still there when the timer runs out.
    if (snap.status === "LOGIN") {
      onLoginPage = true;
      continue;
    }
    if (onLoginPage && snap.status === "OK" && !samePage(snap.url, url)) {
      // Back from sign-in but on a different page: open ours again.
      onLoginPage = false;
      await chrome.tabs.update(tabId, { url });
      continue;
    }
    onLoginPage = false;
    if (snap.status !== "OK" || !samePage(snap.url, url) || snap.loadingText) continue;
    if (isReady(snap)) return snap;
    if (isEmpty && isEmpty(snap)) {
      emptyPolls += 1;
      if (emptyPolls >= EMPTY_TABLE_SETTLE_POLLS) return snap;
    } else {
      emptyPolls = 0;
    }
  }
  if (onLoginPage) throw new PwrtoolsLoginError();
  warn(tag || "page", `Timed out after ${PAGE_TIMEOUT_MS / 1000}s: ${url}`);
  run?.timedOutPages.push(url);
  return null;
}

/**
 * Runs `work(tabId)` in its own corner window opened at `firstUrl`,
 * and always closes the window afterwards.
 */
async function withScraperWindow(firstUrl, run, work) {
  const { windowId, tabId } = await openCornerWindow(firstUrl, run);
  try {
    return await work(tabId);
  } finally {
    run?.windows.delete(windowId);
    closeWindow(windowId);
  }
}

const devicePage = (systemId, rcpn, page) =>
  `${PWRTOOLS}/systems/${systemId}/devices/${rcpn}/${page}`;

// Ready checks for the Updates / Events tables.
const P = self.PWRlensParse;
const activityReady = (s) => {
  const t = P.activityTable(s);
  return !!(t && t.rows.length > 0);
};
const activityEmpty = (s) => {
  const t = P.activityTable(s);
  return !!(t && t.rows.length === 0);
};

/** Reads a device's Updates and Events pages (shared by scrapers 3–6). */
async function readActivity(tabId, systemId, rcpn, run, tag) {
  const updates = await readPage(tabId, devicePage(systemId, rcpn, "updates"), activityReady, {
    run, tag, isEmpty: activityEmpty,
  });
  const events = await readPage(tabId, devicePage(systemId, rcpn, "events"), activityReady, {
    run, tag, isEmpty: activityEmpty,
  });
  return { updates, events };
}

///** True when the PWRlens web app has Admin Mode on (kept from Jonathan's version). */
//async function isWebAppAdminEnabled() {
//  const tabs = await chrome.tabs.query({
//    url: ["https://pwrlens.web.app/*", "https://ecobee-csv-analyzer.web.app/*", "http://localhost:*/*"],
//  });
//  for (const tab of tabs) {
//    if (!tab.id) continue;
//    try {
//      const results = await chrome.scripting.executeScript({
//        target: { tabId: tab.id },
//        func: () => {
//          const raw = window.localStorage.getItem("flutter.isAdmin") ?? window.localStorage.getItem("isAdmin");
//          return raw !== null && raw.trim().toLowerCase() === "true";
//        },
//      });
//      if (results?.[0]?.result === true) return true;
//    } catch (_) {
//      /* tab can't run scripts yet */
//    }
//  }
//  return false;
//}
