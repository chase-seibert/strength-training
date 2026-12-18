# First App Store release checklist

Use this as the release source of truth. Check an item only when its evidence is available. A checked groundwork item below means the artifact exists in this repository; it does not mean it is approved or ready to submit. Verify App Store Connect's current questions and requirements during release preparation.

## First TestFlight checkpoint

The [release handoff](../docs/first-app-store-release.md) holds the draft listing fields for Safari, media locations, and archive and export commands.

- [x] Created the [Lift Chase 1.0 draft](https://appstoreconnect.apple.com/apps/6847308992/distribution/ios/version/inflight) in the confirmed Apple Developer team. The draft uses the existing bundle ID, U.S. English, and SKU `LIFTCHASE-IOS-001`.
- [x] Prepared separate local archive and export targets. The export uses Xcode's App Store Connect distribution method and writes an IPA locally.
- [x] Built and verified signatures for the local Lift Chase 1.0 (1) archive. It contains the iPhone app, the Watch companion, and the Live Activity extension under the approved team. The archive includes the app and Watch privacy manifests and excludes the debug workout fixture.
- [x] Prepared usage analytics for the TestFlight audience. Settings offers an opt-in choice, off by default. Distribution events carry feature usage only, with no workout properties.
- [x] Generated five iPhone store screenshots at 1320 × 2868 and prepared the 422 × 514 Watch screenshot. The five iPhone capture tests passed.
- [x] Built and installed a Release build on Chase's iPhone 17 Pro. The phone was locked when Xcode tried to launch it.
- [x] Exported and verified the initial distribution package for the iPhone app, Watch app, and Live Activity extension. The local IPA predates the HealthKit purpose string fix.
- [x] Rebuilt with both HealthKit purpose strings and uploaded Lift Chase 1.0 (1) through Xcode Organizer. Verify Apple’s processing status in [TestFlight](https://appstoreconnect.apple.com/teams/2f08a534-be99-42e8-b93f-c4762a58de72/apps/6847308992/testflight) before assigning testers.
- [x] Chase installed build 1 through TestFlight and confirmed the app worked on his iPhone on December 15, 2026.
- [ ] Verify permission and analytics behavior on a device. Confirm production CloudKit schema and cross-account Watch sharing separately.
- [x] Prepare the support and privacy pages using the supplied contact address and verify the live analytics retention rule. The revised pages were deployed and their public URLs returned HTTP 200 on December 15.

## Repository groundwork confirmed

- [x] App icon asset exists at `StrengthLog/Assets.xcassets/AppIcon.appiconset/`.
- [x] Release-site, support, and privacy pages are prepared in `site/`. The local policy excludes coaching, which is disabled in Release.
- [x] Simulator screenshot generation is available through `make app-store-screenshots`; review the resulting images before treating them as store assets.
- [x] Archive and local export commands are documented in the release handoff and available in the Makefile.

## 1. Product and Apple account setup

- [ ] Confirm the final store name, installed app name, subtitle, product positioning, and supported device families. The current display name is “Lift Chase,” while the project and bundle identifier retain “StrengthLog.”
- [x] Confirmed the existing bundle identifier `com.cseibert.StrengthLog` and recorded the draft SKU in the release handoff.
- [ ] Confirm the Apple Developer Program membership, team access, App Store Connect role, and any pending program agreements are active for the account that will submit the app.
- [x] Created the iOS app record in App Store Connect with the matching bundle ID. The release handoff records app ID `6847308992`, locale `en-US`, and SKU `LIFTCHASE-IOS-001`.
- [x] Decide initial price and territories. Free with optional tips, all regions.
- [ ] Confirm release timing and manual or automatic release.
- [x] Enter Health & Fitness and complete the age questionnaire for a calculated 9+ rating. The Kids category was not selected.
- [x] Set third-party content rights to yes based on the documented Free Exercise DB license. Apple’s standard license agreement remains selected.
- [ ] Verify export-compliance declarations for the final shipping build. Treat encryption questions as separate from privacy disclosures.

## 2. Prepare the shipping build

- [ ] Set the approved marketing version and a new, unique build number in the app and any embedded Watch target; verify the values in the archived product.
- [ ] Confirm the final display name, bundle IDs, minimum iOS version, supported devices, icons, launch experience, and release configuration are correct.
- [ ] Audit the Release build configuration, including analytics enablement, endpoints, identifiers, key handling, and opt-in behavior. Keep source credentials out of Git; treat any app-bundled analytics secret as extractable, and confirm it is app-scoped, revocable, and rotatable.
- [ ] Confirm Debug menus, previews, fixtures, test data, and developer-only behavior are excluded from the submitted app.
- [ ] Verify signing and provisioning for the production app, Watch app, and extensions. Confirm required HealthKit, App Group, and iCloud/CloudKit capabilities match the selected Apple team and App Store provisioning.
- [ ] Audit required-reason APIs and embedded SDKs. Add or correct the app's privacy manifest if required, then inspect the archive's privacy report and confirm its declarations match actual behavior.
- [ ] Produce a signed App Store distribution archive, validate and export it, and document the reproducible command. Do not treat `make phone-deploy` as a substitute: it deploys a development build to a local phone, not an App Store distribution archive.
- [ ] Confirm the archive installs and launches from TestFlight on a physical supported iPhone; verify the embedded Watch app separately if it is included in the release.

## 3. Privacy, support, and compliance

- [ ] Trace and document every data flow in the shipping configuration: local SwiftData workout history and participant labels; optional write-only Apple Health export; Kids Watch private iCloud sharing; product analytics; notifications; and StoreKit tip purchases. Lift Coach/OpenAI requests are disabled in Release.
- [ ] Decide which optional features are available and enabled in the submitted build. Verify their consent, permission prompts, network destinations, data fields, service retention, and deletion/revocation behavior against the actual code and production settings.
- [ ] Reconcile `site/privacy.html`, App Store Connect App Privacy answers, the privacy manifest, and in-app privacy information. The revised policy describes opt-in analytics, and the live AWS rule expires received event records after 180 days.
- [ ] Replace the privacy page's placeholder contact, remove draft language, publish the final HTTPS privacy-policy URL, and open it from a fresh browser session to confirm it is publicly accessible.
- [x] Publish the support page with the supplied contact and first-use guidance. The public URL returned HTTP 200 on December 15. Enter the Support URL in App Store Connect and verify mobile rendering.
- [ ] Add and verify an in-app path to the public privacy policy and support contact. A website link alone does not replace accessible in-app information.
- [ ] Complete App Store Connect privacy, age-rating, content-rights, and export-compliance forms. Ensure every answer matches the archived app, including analytics and optional Health/iCloud/cloud features.
- [ ] Confirm system permission descriptions are accurate and users see each permission request in context. Test denial and later recovery for Health access, notifications, and any other requested capability.
- [ ] Review the public policy, support page, app copy, and store listing for consistent product naming, contact details, feature claims, and privacy statements.

## 4. Store listing and release media

- [x] Draft the first locale’s metadata in the release handoff and save the subtitle, promotional text, description, keywords, copyright, marketing URL, and review notes in App Store Connect. Add the support URL after deployment and confirm any remaining version fields.
- [ ] Write listing copy that matches shipped behavior. Explain the no-account/offline core accurately while disclosing optional analytics, Health export, iCloud sharing, and optional tips where relevant; do not imply those optional services work offline.
- [ ] Generate a clean, deterministic screenshot set using `make app-store-screenshots`. Review every image for legibility, truthful UI, privacy, correct exercise count (currently 873 in the catalog), supported display sizes, and absence of personal data.
- [ ] Decide whether App Previews are needed. If used, follow Apple's current capture and content rules and review the exported videos themselves; do not assume a website demo or simulator mockup qualifies.
- [x] Uploaded and verified five ordered iPhone screenshots and one Watch screenshot in English (U.S.). Build 1 was removed from the draft pending selection of production build 2.
- [x] Published the revised privacy responses with Product Interaction for analytics, not linked to identity or used for tracking.
- [ ] Complete all version-specific App Store Connect fields not covered by local metadata tooling, including build selection, age rating, privacy answers, encryption/export compliance, review details, and pricing/availability.
- [ ] Write App Review notes with the core flow, any optional setup needed to review connected features, permission behavior, and how to reach relevant screens. State clearly that no account is needed for core workout logging.

- [x] Implement optional one-time tips in Settings using StoreKit 2.
- [x] Create and price the three consumable tip products in App Store Connect. Chase verified tipping on his phone.
- [ ] Add review screenshots for the tip products and confirm the Paid Apps agreement. See the [release handoff](../docs/first-app-store-release.md#tip-purchases).

## 5. Validation and submission

- [ ] Run the repository's appropriate checks (`make lint` and `make test`) and resolve failures before preparing the submission archive.
- [ ] Run the app from a fresh install and test an upgrade over an existing local store. Verify onboarding, workout creation/completion, history, routines, exercise catalog, and persistence after relaunch.
- [ ] Verify core logging works offline without an account. Test optional features separately: Health export off/on and permission denial; private iCloud sharing setup/revocation; analytics behavior under the chosen production policy; StoreKit tip success, cancellation, pending and unavailable states; and notification permission/behavior.
- [ ] Test the release build on real supported devices. Check iPhone layouts, accessibility basics, launch performance, background/foreground behavior, Watch install and communication if included, and recovery after interrupted or failed network operations.
- [x] Upload the production distribution build 1.0 (2) to App Store Connect.
- [ ] Wait for processing, resolve any compliance information, and attach build 2 to version 1.0.
- [ ] Distribute through internal TestFlight first. Exercise the release build with a clean install and realistic use; collect and resolve blocking crashes, data-loss issues, broken links, permission failures, or inaccurate claims before external testing or submission.
- [ ] Complete any needed external TestFlight review and beta feedback pass. Keep TestFlight approval distinct from App Store approval.
- [ ] Review the final App Store Connect record end to end: metadata, links, screenshots, questionnaires, build, review notes, price/territories, and manual/automatic release choice.
- [ ] Submit the selected version for App Review. Track review status and answer reviewer questions with a build-specific explanation; fix and resubmit if rejected.

## 6. Release and first-week follow-up

- [ ] After approval, release the version using the selected manual or automatic release setting. Confirm the public listing, price, supported devices, screenshots, privacy URL, and support URL from a fresh App Store session.
- [ ] Install the public App Store version on a clean device and verify first launch and core workout logging, not just the TestFlight build.
- [ ] Check the public website and policy after publishing, including direct links and cached pages. Confirm support contact and privacy information are still correct.
- [ ] Monitor App Store Connect downloads, crash reports, ratings/reviews, and support requests during the first week; triage crashes, data-loss reports, privacy concerns, and store metadata errors.
- [ ] Keep website App Store-link clicks separate from App Store installs in launch reporting. A click event measures the click; use App Store Connect's download/sales reporting for install counts.
- [ ] Record the released version/build, review outcome, publication date, known issues, and follow-up work in the release notes or task tracker.

## Release decisions and evidence to keep

- Final store and installed names; bundle ID, SKU, App Store Connect app ID; owner and submission account.
- Version/build, archive validation result, selected release configuration, and TestFlight evidence.
- Approved listing text and media; public privacy/support URLs and verification date.
- App Privacy and export-compliance answers, privacy-manifest/archive review, analytics policy, and any unresolved reviewer feedback.
- Pricing, territories, release timing, and post-launch checks.

## Sideline Save release lessons applied

- A successful local phone install, a TestFlight upload, and an App Store distribution archive are separate outcomes; track and verify each one independently.
- Store metadata tools do not necessarily fill App Store Connect questionnaires, select a build, upload every screenshot, or submit for review. Keep those manual steps visible and read the values back after changes.
- The privacy manifest, App Store Connect App Privacy answers, public privacy policy, in-app privacy information, and support URL are separate deliverables that must agree with the submitted build and service configuration.
- Generate store media with a repeatable fixture, then inspect the actual exported images and videos for accuracy and policy fit. Website demos and marketing images are not automatically valid store media.
- Measure App Store installs with App Store Connect reporting. Website App Store-button events measure clicks, not completed downloads.
