async function isWebAppAdminEnabled() {
  const tabs = await chrome.tabs.query({
    url: [
      "https://pwrlens.web.app/*",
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

function extractSystemIdFromUrl(url) {
  if (!url) return null;
  const match = url.match(/\/systems\/([^/?#]+)\/summary/i);
  return match?.[1] || null;
}

function createHiddenPopup(url) {
  return new Promise((resolve, reject) => {
    chrome.windows.create(
      {
        url,
        type: "popup",
        width: 2,
        height: 2,
        left: 0,
        top: 0,
        focused: false,
      },
      (win) => {
        if (
          chrome.runtime.lastError ||
          !win ||
          !win.tabs ||
          !win.tabs[0] ||
          !win.tabs[0].id
        ) {
          reject(
            new Error(
              chrome.runtime.lastError?.message || "Failed to create popup window."
            )
          );
          return;
        }

        resolve({
          windowId: win.id,
          tabId: win.tabs[0].id,
        });
      }
    );
  });
}

function closePopupWindow(windowId) {
  if (typeof windowId !== "number") return;
  chrome.windows.remove(windowId, () => {
    void chrome.runtime.lastError;
  });
}



// ==========================================
// SCRAPER #1: Retrieve System ID
// ==========================================



function extractComponentRcpnsFromDoc() {
  const clean = (value) => (value || "").replace(/\s+/g, " ").trim();

  const getCardRcpns = (titleText) => {
    const card = [...document.querySelectorAll(".MuiCard-root")].find((el) =>
      clean(el.querySelector(".MuiCardHeader-title")?.textContent)
        .toLowerCase()
        .includes(titleText.toLowerCase())
    );

    if (!card) {
      return { foundCard: false, rcpns: [] };
    }

    const rows = [...card.querySelectorAll("tbody tr")];
    if (!rows.length) {
      return { foundCard: true, rcpns: [] };
    }

    const rcpns = rows
      .map((row) => {
        const captions = [...row.querySelectorAll(".MuiTypography-caption")].map(
          (el) => clean(el.textContent)
        );
        const rcpnLine = captions.find((text) => text.startsWith("RCPn:"));
        return rcpnLine ? clean(rcpnLine.replace(/^RCPn:/i, "")) : "";
      })
      .filter(Boolean);

    return { foundCard: true, rcpns };
  };

  const invertersResult = getCardRcpns("Inverters");
  const batteriesResult = getCardRcpns("Batteries");
  const pvlsResult = getCardRcpns("PVLs");

  const hasAnyCard =
    invertersResult.foundCard || batteriesResult.foundCard || pvlsResult.foundCard;

 


const ready = hasAnyCard && invertersResult.rcpns.length > 0;

  return {
    hasAnyCard,
    ready,
    componentRcpns: {
      inverters: invertersResult.rcpns,
      batteries: batteriesResult.rcpns,
      pvls: pvlsResult.rcpns,
    },
  };



}




function runScraperOneGetSystemId(initialTabId, targetEmail) {
  return new Promise((resolve, reject) => {
    let currentTabId = initialTabId;
    let clickedEmail = false;
    let extractedSystemId = null;
    let settled = false;
    let interval = null;
    let timeoutId = null;

    const onTabCreated = (tab) => {
      if (settled || !tab?.id) return;
      const tabUrl = tab.pendingUrl || tab.url || "";
      if (
        !tabUrl ||
        tabUrl.toLowerCase().includes("pwrtools.ces.generac.com") ||
        tab.openerTabId === initialTabId
      ) {
        currentTabId = tab.id;
      }
    };

    chrome.tabs.onCreated.addListener(onTabCreated);

    const cleanup = () => {
      if (settled) return;
      settled = true;
      chrome.tabs.onCreated.removeListener(onTabCreated);
      if (interval !== null) clearInterval(interval);
      if (timeoutId !== null) clearTimeout(timeoutId);
    };

    const findFallbackGeneracTab = async () => {
      const tabs = await chrome.tabs.query({
        url: ["https://pwrtools.ces.generac.com/*"],
      });
      if (!tabs.length) return null;

      const summaryTab = tabs.find((t) =>
        /\/systems\/([^/?#]+)\/summary/i.test(t.url || "")
      );
      if (summaryTab?.id) return summaryTab.id;

      const systemTab = tabs.find(
        (t) =>
          /\/systems\/([^/?#]+)/i.test(t.url || "") &&
          !/\/systems\/dashboard/i.test(t.url || "")
      );
      if (systemTab?.id) return systemTab.id;

      return tabs[tabs.length - 1]?.id || null;
    };

    interval = setInterval(async () => {
      if (settled) return;

      if (!currentTabId) {
        currentTabId = await findFallbackGeneracTab();
        if (!currentTabId) return;
      }

      chrome.scripting.executeScript(
        {
          target: { tabId: currentTabId },
          func: (email, alreadyClicked, currentSystemId) => {
            const clean = (value) => (value || "").replace(/\s+/g, " ").trim();
            const text = document.body?.innerText || "";
            const url = window.location.href;

            if (
              url.toLowerCase().includes("login") ||
              url.toLowerCase().includes("auth")
            ) {
              return { status: "WAITING_FOR_LOGIN", url };
            }

            if (
              text.includes("Validating Session") ||
              text.includes("Loading")
            ) {
              return { status: "VALIDATING_SESSION", url };
            }

            const match = url.match(/\/systems\/([^/?#]+)\/summary/i);
            const candidateId =
              match?.[1] && match[1].toLowerCase() !== "dashboard"
                ? match[1]
                : null;
            const systemId = currentSystemId || candidateId || null;

           


if (!alreadyClicked && !systemId) {
              const targetLower = email.toLowerCase();
              const links = [...document.querySelectorAll("a")];
              const link =
                links.find(
                  (a) => clean(a.textContent).toLowerCase() === targetLower
                ) ||
                links.find((a) =>
                  clean(a.textContent).toLowerCase().includes(targetLower)
                );

              if (!link) {
                return { status: "WAITING_FOR_CUSTOMER_LINK", url };
              }

              const href = link.getAttribute("href");
              link.scrollIntoView({ block: "center", inline: "nearest" });
              link.click();

              if (href && href.includes("/systems/")) {
                setTimeout(() => {
                  if (!/\/systems\/([^/?#]+)\/summary/i.test(window.location.href)) {
                    window.location.href = new URL(href, window.location.origin).href;
                  }
                }, 300);
              }

              return { status: "CLICKED_CUSTOMER", url };
            }







            if (!systemId) {
              return { status: "WAITING_FOR_SYSTEM_URL", url };
            }

            const getCardRcpns = (titleText) => {
              const card = [...document.querySelectorAll(".MuiCard-root")].find(
                (el) =>
                  clean(el.querySelector(".MuiCardHeader-title")?.textContent)
                    .toLowerCase()
                    .includes(titleText.toLowerCase())
              );

              if (!card) {
                return { foundCard: false, rcpns: [] };
              }

              const rows = [...card.querySelectorAll("tbody tr")];
              if (!rows.length) {
                return { foundCard: true, rcpns: [] };
              }

              const rcpns = rows
                .map((row) => {
                  const captions = [
                    ...row.querySelectorAll(".MuiTypography-caption"),
                  ].map((el) => clean(el.textContent));
                  const rcpnLine = captions.find((t) => t.startsWith("RCPn:"));
                  return rcpnLine
                    ? clean(rcpnLine.replace(/^RCPn:/i, ""))
                    : "";
                })
                .filter(Boolean);

              return { foundCard: true, rcpns };
            };

            const invertersResult = getCardRcpns("Inverters");
            const batteriesResult = getCardRcpns("Batteries");
            const pvlsResult = getCardRcpns("PVLs");

            const hasAnyCard =
              invertersResult.foundCard ||
              batteriesResult.foundCard ||
              pvlsResult.foundCard;

            if (!hasAnyCard || invertersResult.rcpns.length === 0) {
              return {
                status: "WAITING_FOR_COMPONENT_RCPNS",
                url,
                systemId,
                counts: {
                  inverters: invertersResult.rcpns.length,
                  batteries: batteriesResult.rcpns.length,
                  pvls: pvlsResult.rcpns.length,
                },
              };
            }

            return {
              status: "SCRAPED_SYSTEM_AND_RCPNS_SUCCESS",
              url,
              systemId,
              componentRcpns: {
                inverters: invertersResult.rcpns,
                batteries: batteriesResult.rcpns,
                pvls: pvlsResult.rcpns,
              },
            };
          },
          args: [targetEmail, clickedEmail, extractedSystemId],
        },
        async (results) => {
          if (settled) return;

          if (chrome.runtime.lastError) {
            const msg = chrome.runtime.lastError.message || "";
            if (msg.includes("No tab with id")) {
              const fallbackTabId = await findFallbackGeneracTab();
              if (fallbackTabId && fallbackTabId !== currentTabId) {
                currentTabId = fallbackTabId;
              }
            }
            console.warn(
              "[Generac][Scraper #1] Transient script warning:",
              msg
            );
            return;
          }

          const result = results?.[0]?.result;
          if (!result) return;

          console.log(
            `[Generac][Scraper #1] ${result.status}`,
            result.counts || ""
          );

          if (result.status === "CLICKED_CUSTOMER") {
            clickedEmail = true;
          }

          if (result.systemId && !extractedSystemId) {
            extractedSystemId = result.systemId;
            console.log(
              `[Generac][Scraper #1] Extracted System ID: ${extractedSystemId}`
            );
          }

          if (result.status === "SCRAPED_SYSTEM_AND_RCPNS_SUCCESS") {
            console.log(
              "[Generac][Scraper #1] Component RCPns:",
              result.componentRcpns
            );
            cleanup();
            resolve({
              systemId: extractedSystemId,
              componentRcpns: result.componentRcpns,
            });
          }
        }
      );
    }, 1000);

    timeoutId = setTimeout(() => {
      if (!settled) {
        cleanup();
        reject(
          new Error(
            "Timed out in Scraper #1 waiting for System ID and component RCPns."
          )
        );
      }
    }, 60000);
  });
}






// ==========================================
// SCRAPER #2: Retrieve Customer Personal Info


































// ==========================================
// SCRAPER #2: Retrieve Customer Personal Info
// ==========================================
function runScraperTwoGetCustomerContact(systemId) {
  return new Promise(async (resolve, reject) => {
    const contactUrl = `https://pwrtools.ces.generac.com/systems/${systemId}/contact`;
    let windowId = null;
    let tabId = null;
    let settled = false;
    let interval = null;
    let timeoutId = null;

    const cleanup = () => {
      if (settled) return;
      settled = true;
      if (interval !== null) clearInterval(interval);
      if (timeoutId !== null) clearTimeout(timeoutId);
      closePopupWindow(windowId);
    };

    try {
      const popup = await createHiddenPopup(contactUrl);
      windowId = popup.windowId;
      tabId = popup.tabId;
      console.log(`[Generac][Scraper #2] Opened ${contactUrl}`);
    } catch (err) {
      cleanup();
      reject(err);
      return;
    }

    interval = setInterval(() => {
      if (settled) return;

      chrome.scripting.executeScript(
        {
          target: { tabId },
          func: () => {
            const text = document.body?.innerText || "";
            const url = window.location.href;

            if (
              url.toLowerCase().includes("login") ||
              url.toLowerCase().includes("auth")
            ) {
              return { status: "WAITING_FOR_LOGIN", url };
            }

            if (
              text.includes("Validating Session") ||
              text.includes("Loading")
            ) {
              return { status: "VALIDATING_SESSION", url };
            }

            const items = [
              ...document.querySelectorAll(
                "ul.MuiList-root li.MuiListItem-root"
              ),
            ];

            if (!items.length) {
              return { status: "WAITING_FOR_CONTACT_LIST", url };
            }

            const clean = (value) =>
              (value || "").replace(/\s+/g, " ").trim();

           const toKey = (label) => {
              const words = (label || "")
                .replace(/[^a-zA-Z0-9]+/g, " ")
                .trim()
                .split(/\s+/)
                .filter(Boolean);

              if (!words.length) return "";

              return words
                .map((word, idx) => {
                  const lower = word.toLowerCase();
                  if (idx === 0) return lower;
                  return lower.charAt(0).toUpperCase() + lower.slice(1);
                })
                .join("");
            };

           





const rawFields = [];
            const rawContact = {};

            for (const li of items) {
              const label = clean(
                li.querySelector(".MuiTypography-subtitle2")?.textContent
              );
              const value = clean(
                li.querySelector(".MuiTypography-h6")?.textContent
              );

              if (label) {
                const key = toKey(label);
                if (key) {
                  rawContact[key] = value;
                }
                if (value && value !== "--") {
                  rawFields.push({ label, value });
                }
              }
            }

            const hasEmailOrName =
              Boolean(rawContact.email) ||
              Boolean(rawContact.firstName) ||
              Boolean(rawContact.lastName);

            if (!rawFields.length || !hasEmailOrName) {
              return { status: "WAITING_FOR_CONTACT_DATA", url };
            }

            const isValid = (v) => Boolean(v && v !== "--");

            const formatPhone = (rawPhone) => {
              if (!isValid(rawPhone)) return "";
              const digits = rawPhone.replace(/\D/g, "");
              const ten =
                digits.length === 11 && digits.startsWith("1")
                  ? digits.slice(1)
                  : digits;
              if (ten.length === 10) {
                return `(${ten.slice(0, 3)})${ten.slice(3, 6)}-${ten.slice(6)}`;
              }
              return rawPhone;
            };




        
const addressParts = [
              rawContact.address,
              rawContact.addressLine2,
              rawContact.addressLine3,
              rawContact.city,
              rawContact.stateProvinceCounty,
              rawContact.zipcodePostcode,
              rawContact.country,
            ]
              .map(clean)
              .filter(isValid);

            const combinedAddress = addressParts.join(", ");
            const formattedPhone = formatPhone(rawContact.phone);
            const fullName = [rawContact.firstName, rawContact.lastName]
              .map(clean)
              .filter(isValid)
              .join(" ");

            const contact = {};
            const fields = [];
            const addressKeys = new Set([
              "address",
              "addressline2",
              "addressline3",
              "city",
              "stateprovincecounty",
              "zipcodepostcode",
              "country",
            ]);

            let addedAddress = false;
            let addedFullName = false;
            for (const item of rawFields) {
              const key = toKey(item.label);
              const lowerKey = key.toLowerCase();

              if (addressKeys.has(lowerKey)) {
                if (!addedAddress && combinedAddress) {
                  contact.address = combinedAddress;
                  fields.push({ label: "Address", value: combinedAddress });
                  addedAddress = true;
                }
                continue;
              }

              if (lowerKey === "phone") {
                if (formattedPhone) {
                  contact.phone = formattedPhone;
                  fields.push({ label: item.label, value: formattedPhone });
                }
                continue;
              }

           

if (lowerKey === "firstname" || lowerKey === "lastname") {
                if (key) {
                  contact[key] = item.value;
                }

                if (!addedFullName && fullName) {
                  contact.fullName = fullName;
                  fields.push({ label: "Full Name", value: fullName });
                  addedFullName = true;
                }
                continue;
              }





              if (key) {
                contact[key] = item.value;
              }
              fields.push(item);
            }















            return {
              status: "SCRAPED_CONTACT_SUCCESS",
              url,
              contact,
              fields,
            };






          },
        },
        (results) => {
          if (settled) return;

          if (chrome.runtime.lastError) {
            console.warn(
              "[Generac][Scraper #2] Transient script warning:",
              chrome.runtime.lastError.message
            );
            return;
          }

          const result = results?.[0]?.result;
          if (!result) return;

          console.log(`[Generac][Scraper #2] ${result.status}`);

          if (result.status === "SCRAPED_CONTACT_SUCCESS") {
            console.log("[Generac][Scraper #2] Contact Info:", result.contact);
            const payload = {
              contact: result.contact,
              contactFields: result.fields,
            };
            cleanup();
            resolve(payload);
          }
        }
      );
    }, 1000);

    timeoutId = setTimeout(() => {
      if (!settled) {
        cleanup();
        reject(
          new Error("Timed out in Scraper #2 waiting for customer contact info.")
        );
      }
    }, 60000);
  });
}

// ==========================================
// SCRAPER #4: Retrieve Inverter Information
// ==========================================
function runScraperFourScrapeInverters(systemId) {
  return new Promise(async (resolve, reject) => {
    const summaryUrl = `https://pwrtools.ces.generac.com/systems/${systemId}/summary`;
    let windowId = null;
    let tabId = null;
    let settled = false;
    let interval = null;
    let timeoutId = null;

    const cleanup = () => {
      if (settled) return;
      settled = true;
      if (interval !== null) clearInterval(interval);
      if (timeoutId !== null) clearTimeout(timeoutId);
      closePopupWindow(windowId);
    };

    try {
      const popup = await createHiddenPopup(summaryUrl);
      windowId = popup.windowId;
      tabId = popup.tabId;
      console.log(`[Generac][Scraper #4] Opened ${summaryUrl}`);
    } catch (err) {
      cleanup();
      reject(err);
      return;
    }

    interval = setInterval(() => {
      if (settled) return;

      chrome.scripting.executeScript(
        {
          target: { tabId },
          func: () => {
            const text = document.body?.innerText || "";
            const url = window.location.href;

            if (
              url.toLowerCase().includes("login") ||
              url.toLowerCase().includes("auth")
            ) {
              return { status: "WAITING_FOR_LOGIN", url };
            }

            if (
              text.includes("Validating Session") ||
              text.includes("Loading")
            ) {
              return { status: "VALIDATING_SESSION", url };
            }

            const inverterCard = [
              ...document.querySelectorAll(".MuiCard-root"),
            ].find((card) =>
              card
                .querySelector(".MuiCardHeader-title")
                ?.textContent?.includes("Inverters")
            );

            if (!inverterCard) {
              return { status: "WAITING_FOR_INVERTER_CARD", url };
            }

            const headers = [
              ...inverterCard.querySelectorAll("thead th"),
            ].map((th) => th.textContent.trim());

            const getIndex = (header) =>
              headers.findIndex(
                (h) => h.trim().toLowerCase() === header.toLowerCase()
              );

            const col = {
              device: getIndex("Device"),
              lastStatus: getIndex("Last Status Update"),
              firstUpdate: getIndex("First Update"),
              state: getIndex("State"),
              hwVer: getIndex("HW Ver"),
              swVer: getIndex("SW Ver"),
              systemMode: getIndex("System Mode"),
              power: getIndex("Power"),
              actions: getIndex("Actions"),
            };

            const rows = inverterCard.querySelectorAll("tbody tr");
            if (!rows.length) {
              return { status: "WAITING_FOR_ROWS", url };
            }

            const firstRow = rows[0];
            const stateReady =
              firstRow.cells[col.state]?.textContent?.trim();
            const modeReady =
              firstRow.cells[col.systemMode]?.textContent?.trim();

            if (!stateReady || !modeReady) {
              return { status: "WAITING_FOR_REACT_RENDER", url };
            }

            const clean = (value) =>
              (value || "").replace(/\s+/g, " ").trim();

            const data = [...rows].map((row) => {
              const cells = row.cells;
              const deviceCell = cells[col.device];

              const captions = [
                ...deviceCell.querySelectorAll(".MuiTypography-caption"),
              ].map((x) => clean(x.textContent));

              const rcpn =
                captions
                  .find((x) => x.startsWith("RCPn:"))
                  ?.replace("RCPn:", "")
                  .trim() || "";

              const serial =
                captions
                  .find((x) => x.startsWith("Serial:"))
                  ?.replace("Serial:", "")
                  .trim() || "";

              const deviceLink = deviceCell.querySelector("a");

              const actions =
                col.actions >= 0
                  ? [...cells[col.actions].querySelectorAll("button")].map(
                      (btn) => clean(btn.textContent)
                    )
                  : [];

              return {
                device: {
                  name: clean(deviceLink?.textContent),
                  rcpn,
                  serial,
                },
                lastStatusUpdate: clean(
                  cells[col.lastStatus]?.textContent
                ),
                firstUpdate: clean(cells[col.firstUpdate]?.textContent),
                state: clean(cells[col.state]?.textContent),
                hwVer: clean(cells[col.hwVer]?.textContent),
                swVer: clean(cells[col.swVer]?.textContent),
                systemMode: clean(cells[col.systemMode]?.textContent),
                power: clean(cells[col.power]?.textContent),
                actions,
              };
            });

            return {
              status: "SCRAPED_SUCCESS",
              url,
              inverters: data,
              headers,
            };
          },
        },
        (results) => {
          if (settled) return;

          if (chrome.runtime.lastError) {
            console.warn(
              "[Generac][Scraper #4] Transient script warning:",
              chrome.runtime.lastError.message
            );
            return;
          }

          const result = results?.[0]?.result;
          if (!result) return;

          console.log(`[Generac][Scraper #4] ${result.status}`);

          if (result.status === "SCRAPED_SUCCESS") {
            console.log("HEADERS:", result.headers);
            console.table(result.inverters);

            const payload = {
              headers: result.headers,
              inverters: result.inverters,
            };
            cleanup();
            resolve(payload);
          }
        }
      );
    }, 1000);

    timeoutId = setTimeout(() => {
      if (!settled) {
        cleanup();
        reject(
          new Error("Timed out in Scraper #4 waiting for inverter data.")
        );
      }
    }, 60000);
  });
}

// ==========================================
// ORCHESTRATOR: Stage 1 -> Parallel Stage 2 & 4
// ==========================================
function handleOpenGeneracDashboard(request, sendResponse) {
  if (
    request.action !== "searchByEmail" &&
    request.action !== "openGeneracDashboard"
  ) {
    return false;
  }

  isWebAppAdminEnabled()
    .then((isAdmin) => {
      if (!isAdmin) {
        console.warn("[Generac] Blocked: Admin mode is not enabled in web app.");
        sendResponse({
          success: false,
          error: "Admin mode is not enabled.",
        });
        return;
      }

const targetEmail = (request.email || "").trim();
      if (!targetEmail) {
        sendResponse({
          success: false,
          error: "Missing customer email in search request.",
        });
        return;
      }


   const dashboardUrl = `https://pwrtools.ces.generac.com/systems/dashboard?user=${encodeURIComponent(
       targetEmail
     )}`;

            createHiddenPopup(dashboardUrl)
        .then(async ({ tabId: dashboardTabId, windowId: dashboardWindowId }) => {
          try {
           


// Stage 1: Get System ID and component RCPns (Inverters, Batteries, PVLs)
            const stageOneResult = await runScraperOneGetSystemId(
              dashboardTabId,
              targetEmail
            );
            const systemId = stageOneResult.systemId;
            const componentRcpns = stageOneResult.componentRcpns;

            // Close the Stage 1 dashboard window once System ID and RCPns are captured
            closePopupWindow(dashboardWindowId);

            // Stage 2 & Stage 4: Run simultaneously in their own windows
            const [contactData, inverterData] = await Promise.all([
              runScraperTwoGetCustomerContact(systemId),
              runScraperFourScrapeInverters(systemId),
            ]);

//            sendResponse({
//              success: true,
//              systemId,
//              componentRcpns,
//              contact: contactData.contact,
//              contactFields: contactData.contactFields,
//              headers: inverterData.headers,
//              inverters: inverterData.inverters,
//            });

sendResponse({
              success: true,
              systemId: systemId || null,
              componentRcpns: componentRcpns || null,
              contact: contactData?.contact || null,
              contactFields: contactData?.contactFields || [],
              headers: inverterData?.headers || [],
              inverters: inverterData?.inverters || [],
            });







          } catch (err) {
            console.error("[Generac] Pipeline failed:", err);
            closePopupWindow(dashboardWindowId);
            sendResponse({
              success: false,
              error: err?.message || "Generac scrape failed.",
            });
          }
        })
        .catch((err) => {
          console.error("Failed to open dashboard window:", err);
          sendResponse({
            success: false,
            error: err?.message || "Failed to open window.",
          });
        });
    })
    .catch((err) => {
      console.error("[Generac] Failed to verify admin mode:", err);
      sendResponse({
        success: false,
        error: err?.message || "Failed to verify admin mode.",
      });
    });

  return true;
}

chrome.runtime.onMessageExternal.addListener((request, sender, sendResponse) => {
  if (!request) {
    return false;
  }
  return handleOpenGeneracDashboard(request, sendResponse);
});