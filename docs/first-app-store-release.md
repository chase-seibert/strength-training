# Lift Chase 1.0 release handoff

The App Store Connect draft uses the existing Apple Developer team
`96NAC4VTEN`, bundle ID `com.cseibert.StrengthLog`, SKU
`LIFTCHASE-IOS-001`, and English (U.S.). Apple assigned app ID
`6847308992`. [App Store Connect draft](https://appstoreconnect.apple.com/apps/6847308992/distribution/ios/version/inflight)

[Track the release checklist](../to-do/create-a-checklist-for-first-app-store-release-6cc4ebfa-c689-436a-afe9-57723cea2970.md).

## Local TestFlight candidate

```sh
make app-store-archive APP_STORE_VERSION=1.0 APP_STORE_BUILD=1
make app-store-export APP_STORE_VERSION=1.0 APP_STORE_BUILD=1
```

The archive is written to `build/app-store/LiftChase-1.0-1.xcarchive`.
The export writes a local distribution package under `build/app-store/export`.
Xcode needs distribution provisioning profiles for the iPhone app, Watch
app, and Live Activity extension. When provisioning through Xcode, use the
app's existing Apple Developer team. A local Xcode export uses the
`app-store-connect` method with the `export` destination.

The initial build 1 package was exported and verified at
`build/app-store/export/StrengthLog.ipa`. Apple’s upload validation required
`NSHealthShareUsageDescription` in addition to the workout export purpose
string. The rebuilt archive has both strings and still requests write access
only. Use the rebuilt archive for distribution. The earlier IPA predates the fix.
The command line reported “No Accounts” while Xcode's Accounts window showed
the signed-in team. The working route was to open the archive in Organizer and
choose Distribute App → Custom → App Store Connect → Export. Turn off automatic
version and build number management to preserve the archive's numbers, then
use automatic signing. The resulting IPA uses the team's Apple Distribution
certificate and includes all three provisioning profiles.

Xcode Organizer reported the corrected Lift Chase 1.0 (1) upload complete on
December 14, 2026. App Store Connect listed the upload as Processing when
verified. See [TestFlight in App Store Connect](https://appstoreconnect.apple.com/teams/2f08a534-be99-42e8-b93f-c4762a58de72/apps/6847308992/testflight/ios)
for processing and distribution status.

Chase confirmed on December 15, 2026 that he installed build 1 through
TestFlight and that the app worked on his iPhone.

## App Store Connect listing draft

On December 15, the English (U.S.) version 1.0 draft was saved with the
subtitle, Health & Fitness category, promotional text, description, keywords,
copyright, marketing URL, and review notes. Build 1 was removed pending selection of build 2. Five 6.9-inch
iPhone screenshots and one Watch screenshot were uploaded and verified in
Media Manager. The calculated age rating is 9+. The standard Apple license
agreement remains selected, and content rights were set to yes based on the
documented Free Exercise DB public-domain source.

The privacy policy URL was entered. The initial unpublished privacy-label
draft included Product Interaction, Fitness, and Other User Content for
analytics and optional coaching. Coaching is disabled in the Release build.
On December 15 the revised privacy responses were published with only
Product Interaction for analytics, not linked to identity or used for tracking.

Chase selected free pricing, all territories, and optional tips on December
15. The release uses StoreKit 2 consumable purchases from Settings → Leave a
tip. Configure the three products in App Store Connect before testing them.
The US tip price points are $0.99, $2.99, and $5.99, with Apple’s
localized prices shown in the app. All three consumables were created with
pricing for 175 countries or regions. The app is free and available in all
175 countries or regions on release. Chase verified tipping on his phone.

Build 1 uses the beta analytics audience and predates the tips and coaching
changes. Lift Chase 1.0 (2) was archived with the production configuration
and uploaded on December 15. Wait for processing and select build 2 for the
public version before submission. Resolve the Watch sharing design against Apple’s restriction on
storing personal health information in iCloud before submission.
See [App Review Guidelines 5.1.2 and 5.1.3](https://developer.apple.com/app-store/review/guidelines/#privacy).

The public Support URL still needs to be entered in App Store Connect. Review
contact and release timing remain to be finalized. No public review submission has been made.

## Tip purchases

Create consumable in-app purchases with these product IDs in the Lift Chase
App Store Connect record.

| Product ID | Display name | US price |
| --- | --- | --- |
| `com.cseibert.StrengthLog.tip.small` | Small tip | $0.99 |
| `com.cseibert.StrengthLog.tip.medium` | Medium tip | $2.99 |
| `com.cseibert.StrengthLog.tip.large` | Large tip | $5.99 |

The products have English (U.S.) localizations and prices. Complete each
product’s review screenshot and review information. Check the Paid Apps agreement and banking/tax status. Test
successful, cancelled, pending, and unavailable purchases in the sandbox or
TestFlight. Tips grant no content or entitlement. Include the first
in-app purchases with the app version when submitting for review.

The Watch companion uses a private CloudKit record type named
`KidsWatchCurrentExercise`. Before testing share invitations on TestFlight,
confirm the production container has that schema and verify sharing and
revocation with a second Apple Account. Before public review, resolve how the
workout and progress payload fits Apple's personal health information guidance.
[CloudKit production deployment](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)
and [App Review Guideline 5.1.3](https://developer.apple.com/app-store/review/guidelines/#health-and-health-research).

## Draft listing fields for Safari

| Field | Draft value |
| --- | --- |
| App name | Lift Chase |
| Subtitle | Shared strength workout log |
| Primary category | Health & Fitness |
| Promotional text | Log strength workouts on your own or with up to three people. Follow one routine and keep everyone’s sets, weights, and progress separate. |
| Keywords | weightlifting,gym,strength,sets,reps,routines,progress,training,fitness,partner,offline |
| Copyright | 2026 Chase Seibert |
| Marketing URL | https://chase-seibert.github.io/strength-training/ |
| Privacy Policy URL | https://chase-seibert.github.io/strength-training/privacy.html |
| Support URL after publication | https://chase-seibert.github.io/strength-training/support.html |

**Description**

Train together with Lift Chase, a workout log for solo lifters, partners, and
families. Start one routine for up to three people and track each person's sets,
reps, and weights side by side.

- Create routines or start from templates. Browse 873 exercises with form
  images and instructions available offline.
- Keep each person's history and progress separate, even when everyone follows
  the same routine.
- Track timed sets and rest, revisit personal records, and see your training
  volume over time.
- Optionally save completed workouts to Apple Health.

You can set up Lift Chase and log workouts offline. No Lift Chase account is
required.

**Review notes draft**

Tap Get Started. Add one or more participants and choose a starter routine, or
create a routine under Routines. Open the Workout tab, choose your routine and
participants, mark a set complete, and finish the workout. In Progress, you can
see the saved workout and each person's history. Apple Health export starts off
and asks for write permission when enabled in Settings. Usage analytics is
optional and starts off. No review account is needed for the main workout flow.
Add any reviewer steps for Watch sharing once the production path is verified.

**Media**

Capture the five iPhone screens using `make app-store-screenshots` with a
6.9-inch simulator destination. Keep the screenshot output in
`build/app-store/screenshots/iphone-69/` so the website assets stay independent.
Use the 422 × 514 Watch capture in `build/app-store/screenshots/watch/` for the
Watch screenshot set. Recheck supported sizes and transparency against
[Apple's screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).

Lead with the shared workout, followed by individual progress, the exercise
library, participant selection, and the welcome screen on iPhone.

The prepared support and privacy pages use
`chase.seibert+liftchase@gmail.com`. On December 15, the live AWS lifecycle
configuration showed an enabled rule expiring received analytics event records
after 180 days. After the GitHub Pages deployment, verify both public URLs
and the in-app Privacy Policy link.
The site was deployed from commit 53e927a on December 15. The support, privacy, and home pages returned HTTP 200. The support and privacy pages contain the supplied contact address. Enter the verified Support URL in App Store Connect.
