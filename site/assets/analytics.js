(() => {
  const id = window.LIFT_CHASE_GA4_ID;
  if (typeof id !== "string" || !/^G-[A-Z0-9]+$/.test(id)) return;

  const storageKey = "lift-chase-website-analytics";
  let disabled = false;
  let active = false;
  try { disabled = localStorage.getItem(storageKey) === "declined"; } catch (_) { /* Use the default. */ }

  function safeOrigin(url) {
    try { return new URL(url).origin; } catch (_) { return ""; }
  }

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

  if (!disabled) start();
  else window["ga-disable-" + id] = true;

  document.addEventListener("click", (event) => {
    const link = event.target?.closest?.("a.app-store-link");
    if (!link || disabled || !active || typeof window.gtag !== "function") return;
    window.gtag("event", "app_store_click", {
      send_to: id,
      placement: link.dataset.placement || "unknown",
      transport_type: "beacon"
    });
  });

  const footer = document.querySelector(".site-footer");
  if (!footer) return;
  const settings = document.createElement("button");
  settings.type = "button";
  settings.className = "analytics-settings";
  function updateLabel() {
    settings.textContent = disabled ? "Enable website analytics" : "Disable website analytics";
  }
  updateLabel();
  settings.addEventListener("click", () => {
    disabled = !disabled;
    window["ga-disable-" + id] = disabled;
    try { localStorage.setItem(storageKey, disabled ? "declined" : "allowed"); } catch (_) { /* Choice lasts this visit. */ }
    if (!disabled) start();
    updateLabel();
  });
  (footer.querySelector("nav") || footer).appendChild(settings);
})();
