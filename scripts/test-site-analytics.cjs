const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync("site/assets/analytics.js", "utf8");

function load(initialPreference) {
  const listeners = {};
  const storage = new Map([["lift-chase-website-analytics", initialPreference]]);
  const settings = { addEventListener(type, callback) { this[type] = callback; } };
  const footer = { querySelector() { return { appendChild() {} }; } };
  const document = {
    referrer: "",
    head: { appendChild() {} },
    createElement(type) { return type === "button" ? settings : {}; },
    querySelector() { return footer; },
    addEventListener(type, callback) { listeners[type] = callback; }
  };
  const window = { LIFT_CHASE_GA4_ID: "G-TEST123" };
  vm.runInNewContext(source, {
    window, document,
    location: { origin: "https://example.com", pathname: "/" },
    localStorage: {
      getItem(key) { return storage.get(key); },
      setItem(key, value) { storage.set(key, value); }
    }
  });
  function click(placement) {
    listeners.click({ target: { closest() { return placement ? { dataset: { placement } } : null; } } });
  }
  function events() {
    return (window.dataLayer || []).filter(args => args[0] === "event" && args[1] === "app_store_click");
  }
  return { window, settings, click, events };
}

test("both download placements emit the dedicated event", () => {
  const site = load();
  site.click("hero");
  site.click("closing");
  site.click(null);
  assert.equal(site.events().length, 2);
  assert.equal(site.events()[0][2].placement, "hero");
  assert.equal(site.events()[1][2].placement, "closing");
});

test("opt-out suppresses events until enabled", () => {
  const site = load("declined");
  site.click("hero");
  assert.equal(site.events().length, 0);
  site.settings.click();
  site.click("hero");
  assert.equal(site.events().length, 1);
  site.settings.click();
  site.click("closing");
  assert.equal(site.events().length, 1);
});

test("homepage defines both tracked placements", () => {
  const home = fs.readFileSync("site/index.html", "utf8");
  assert.match(home, /class="app-store-link" data-placement="hero"/);
  assert.match(home, /class="app-store-link" data-placement="closing"/);
});
