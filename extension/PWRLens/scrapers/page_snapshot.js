// PWRlens: runs INSIDE a PWRtools page (via chrome.scripting.executeScript)
// and returns a plain snapshot of what's on screen. It must stay
// self-contained: Chrome sends only this function's source to the page,
// so it can't use anything defined outside it.
//
// Parsing what the snapshot means happens in parse.js, which can be tested
// without a browser.

function pwrlensPageSnapshot() {
  const clean = (v) => (v || "").replace(/\s+/g, " ").trim();
  const url = window.location.href;
  const text = document.body ? document.body.innerText || "" : "";

  // Sign-in or redirect page: another site, or a login/auth path on PWRtools.
  // (Only the host and path are checked, so an email in the query can't trip it.)
  const onPwrtools = window.location.hostname === "pwrtools.ces.generac.com";
  if (!onPwrtools || /\/(login|signin|sign-in|auth|oauth|callback)\b/i.test(window.location.pathname)) {
    return { status: "LOGIN", url };
  }
  if (text.includes("Validating Session")) {
    return { status: "LOADING", url };
  }

  const cardTitle = (el) => {
    const card = el.closest(".MuiCard-root");
    const t = card && card.querySelector(".MuiCardHeader-title");
    return t ? clean(t.textContent) : "";
  };

  const cell = (td) => {
    const titled = td.hasAttribute("title") ? td : td.querySelector("[title]");
    const a = td.querySelector("a");
    return {
      text: clean(td.textContent),
      title: titled ? titled.getAttribute("title") || "" : "",
      link: a ? clean(a.textContent) : "",
      href: a ? a.getAttribute("href") || "" : "",
      captions: [...td.querySelectorAll(".MuiTypography-caption")].map((c) => clean(c.textContent)),
    };
  };

  const tables = [...document.querySelectorAll("table")].map((table) => ({
    card: cardTitle(table),
    headers: [...table.querySelectorAll("thead th")].map((th) => clean(th.textContent)),
    rows: [...table.querySelectorAll("tbody tr")].map((tr) => [...tr.children].map(cell)),
  }));

  const lists = [...document.querySelectorAll("li.MuiListItem-root")]
    .map((li) => {
      const label = li.querySelector(".MuiTypography-subtitle2");
      if (!label) return null;
      const value = label.nextElementSibling;
      const titled = value && (value.hasAttribute("title") ? value : value.querySelector("[title]"));
      return {
        card: cardTitle(li),
        label: clean(label.textContent),
        value: value ? clean(value.textContent) : "",
        title: titled ? titled.getAttribute("title") || "" : "",
      };
    })
    .filter(Boolean);

  const noResults = [...document.querySelectorAll("p")].find((p) =>
    /\b\d+ results? found\b/i.test(p.textContent || "")
  );

  return {
    status: "OK",
    url,
    loadingText: /\bLoading\b/.test(text) && tables.length === 0 && lists.length === 0,
    noResultsText: noResults ? clean(noResults.textContent) : "",
    tables,
    lists,
  };
}
