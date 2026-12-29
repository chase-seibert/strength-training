# Lift Chase site draft

The static homepage and privacy policy are served directly from this directory. The simulator screenshot PNGs in `assets/screenshots/` are the unmodified masters used on the pages and intended for the App Store listing.

Capture iPhone screenshots in Dark appearance using `make app-store-screenshots`.
The screenshot UI test launch helper selects Dark for every capture.

Preview locally from the repository root:

```sh
make site-serve
```

The homepage sends visitors to `/try/` before they continue to the free workout
log at `/workout/`. The browser stores names, routines, active workouts, history,
and appearance in local storage. To check
the starter routines, set logging, participant changes, and countdowns, run
`make site-workout-test`. Starter exercise thumbnails are copied from
the iPhone app’s bundled exercise images.

## Blog posts

The blog index is `blog/index.html`. Each post is a separate HTML file in
`blog/`, with its own URL. Add new entries to the index in reverse publication
date order. Use a `<time datetime="YYYY-MM-DD">` element on the index and
article, and update the article's title, description, canonical URL, and social
metadata. Shared blog styles live in `assets/site.css`.

Public pages use `assets/images/lift-chase-social.jpg` as their default social
preview. Use the absolute published image URL and declare the image dimensions
and alt text in the page's Open Graph tags.

Update `sitemap.xml` when adding or removing public pages. Use the published
URL and a trailing slash for directory indexes.

The first post is based on `../docs/lift-chase-why-i-wrote-this-outline.md`.
The site copy includes minor spelling corrections. Update the HTML when editing
the published article, since the site serves the HTML directly.

The site is not published by this preview command. The repository's GitHub Pages workflow publishes the contents of `site/` after Pages is enabled with GitHub Actions as its source.

## Google Analytics provisioning checklist

- [ ] Sign in at [Google Analytics](https://analytics.google.com/) with the Google account that should own the site. Reuse the existing organization Analytics account if appropriate. Create a separate GA4 property for Lift Chase website reporting unless an existing property already covers this site intentionally.
- [ ] In Admin, create the property with the desired reporting time zone and currency. Grant the people who manage reporting or configuration appropriate access.
- [ ] Under Data collection and modification → Data streams, add a **Web** stream. Use `https://chase-seibert.github.io/strength-training/` as the website URL and name it Lift Chase website. Reuse an existing matching web stream if one exists.
- [ ] Copy the **Measurement ID** (`G-…`) from the web stream into `assets/analytics-config.js` as `window.LIFT_CHASE_GA4_ID`. The ID is public; never put an API secret in the site.
- [ ] Review Enhanced Measurement in the stream. Start with page views and disable additional automatic events unless needed, particularly outbound links and URL query collection. Review Google signals, advertising personalization, data retention and access settings. The site integration disables advertising signals.
- [ ] Review the website privacy notice and applicable consent requirements before publishing. The site loads Google’s tag by default and offers a footer control to disable it. Previous opt-outs are respected.
- [ ] Preview with `make site-serve`, then publish through the GitHub Pages workflow. Confirm the tag loads by default, and check GA4 Realtime after visiting the published site. Google notes collection may take up to 30 minutes to start.
- [ ] Verify the footer opt-out, page navigation and the correct property in Realtime. Avoid sending personal information or sensitive workout data to Google.

The download buttons send `app_store_click` with a `placement` of `hero`,
`closing`, or `web_interstitial` when website analytics is enabled. In GA4, open Admin → Data display
→ Events and mark `app_store_click` as a key event. Verify it in Realtime after
clicking a button. This measures App Store visits initiated from the site, not
completed installations. Run `make site-analytics-test` for the local tests.

Google’s [GA4 setup guide](https://support.google.com/analytics/answer/14183469) explains property and web stream creation. This integration measures the website only; it does not change the iOS app’s analytics.
