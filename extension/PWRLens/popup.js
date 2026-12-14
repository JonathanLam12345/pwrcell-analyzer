async function isWebAppAdminEnabled() {
  const tabs = await chrome.tabs.query({
    url: [
      "https://ecobee-csv-analyzer.web.app/*",
      "http://localhost:*/*",
    ],
  });

  for (const tab of tabs) {
    if (!tab.id) continue;

    try {
      const results = await chrome.scripting.executeScript({
        target: { tabId: tab.id },
        func: () => {
          const rawValue =
            window.localStorage.getItem("flutter.isAdmin") ??
            window.localStorage.getItem("isAdmin");

          if (rawValue === null) return false;
          return rawValue.trim().toLowerCase() === "true";
        },
      });

      if (results?.[0]?.result === true) {
        return true;
      }
    } catch (err) {
      // Ignore tabs that cannot run scripts yet and check remaining matching tabs
    }
  }

  return false;
}

document.addEventListener("DOMContentLoaded", async () => {
  const dotEl = document.getElementById("admin-mode-dot");
  if (!dotEl) return;

  try {
    const enabled = await isWebAppAdminEnabled();
    dotEl.className = `status-dot ${enabled ? "enabled" : "disabled"}`;
  } catch (err) {
    dotEl.className = "status-dot disabled";
  }
});