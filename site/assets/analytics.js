(() => {
  const id = window.LIFT_CHASE_GA4_ID;
  if (typeof id !== "string" || !/^G-[A-Z0-9]+$/.test(id)) return;

  const storageKey = "lift-chase-website-analytics";
  let active = false;
  let choice = "";
  try { choice = localStorage.getItem(storageKey) || ""; } catch (_) { /* Ask each visit. */ }

  function start() {
    if (active) return;
    active = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = function () { window.dataLayer.push(arguments); };
    window.gtag("js", new Date());
    window.gtag("config", id, {
      allow_google_signals: false,
      allow_ad_personalization_signals: false,
      page_location: location.origin + location.pathname,
      page_referrer: document.referrer ? safeOrigin(document.referrer) : ""
    });
    const script = document.createElement("script");
    script.async = true;
    script.src = "https://www.googletagmanager.com/gtag/js?id=" + encodeURIComponent(id);
    document.head.appendChild(script);
  }

  function safeOrigin(url) {
    try { return new URL(url).origin; } catch (_) { return ""; }
  }

  function save(value) {
    choice = value;
    try {
      localStorage.setItem(storageKey, value);
      return true;
    } catch (_) { return false; }
  }

  const panel = document.createElement("section");
  panel.className = "analytics-panel";
  panel.setAttribute("aria-label", "Website analytics settings");
  const description = document.createElement("p");
  description.textContent = "Allow Google Analytics to measure website visits?";
  panel.appendChild(description);
  const accept = document.createElement("button");
  accept.type = "button";
  accept.textContent = "Allow analytics";
  const decline = document.createElement("button");
  decline.type = "button";
  decline.textContent = "Decline analytics";
  panel.append(accept, decline);
  panel.hidden = true;
  document.body.appendChild(panel);

  function choose(value) {
    const saved = save(value);
    panel.hidden = true;
    if (value === "allowed") {
      start();
    } else if (active) {
      // Disable collection immediately and reload to remove the loaded tag.
      window["ga-disable-" + id] = true;
      if (saved) location.reload();
      else {
        description.textContent = "Analytics is disabled for this visit. Browser storage could not save your choice.";
        panel.hidden = false;
      }
    }
  }
  accept.addEventListener("click", () => choose("allowed"));
  decline.addEventListener("click", () => choose("declined"));
  const footer = document.querySelector(".site-footer");
  if (footer) {
    const settings = document.createElement("button");
    settings.type = "button";
    settings.className = "analytics-settings";
    settings.textContent = "Website analytics settings";
    settings.addEventListener("click", () => { panel.hidden = false; accept.focus(); });
    (footer.querySelector("nav") || footer).appendChild(settings);
  }
  if (choice === "allowed") start();
  else if (choice !== "declined") panel.hidden = false;
})();
