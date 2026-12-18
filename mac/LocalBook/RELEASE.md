# Shipping LocalBook for Mac: TestFlight, then the Mac App Store

The Mac app ships the way the iPhone app does: archive in Xcode, upload to App Store Connect, TestFlight for testers,
the App Store later. TestFlight installs updates by itself, so every new build reaches testers without a download link.

> **Build 6 and later:** the product is `LocalBook Desktop.app` (PRODUCT_NAME), shown as "LocalBook" (CFBundleDisplayName and
> CFBundleName). The file name keeps a TestFlight install from replacing the earlier `LocalBook.app`, which the migration
> wakes to unlock and hand over the old library. The scheme, target and bundle id are unchanged; `scripts/mac/preflight.sh`
> checks the names before an archive.

## What App Review needs, and where the app stands

Beta App Review (the first build of each version) applies App Review's rules to the entitlements. Since 2026-12-11 the
app carries nothing a reviewer refuses:

- **Sandbox**, hardened runtime, Keychain Sharing (one group, our own; this is what embeds the provisioning profile
  the Secure Enclave key needs): as the store wants them.
- **The migration** reads the old LocalBook's folder through a folder the user picks once (kept as a security-scoped
  bookmark), not a `temporary-exception` path. The sheet knows the old app is installed (Launch Services) and opens
  the chooser at the right folder.
- **The Correspondent** asks Mail only to *send* (`scripting-targets` → `com.apple.mail.compose`, the one scripting
  group Mail offers); filing, marking and deleting run on the account's IMAP server with an app password.
- Privacy manifest (`Resources/PrivacyInfo.xcprivacy`: no tracking, no collected data), usage strings for microphone,
  speech, camera, local network and Apple events, `ITSAppUsesNonExemptEncryption` false, category Productivity.

Keep it that way: no `temporary-exception` key of any kind, and nothing that reaches outside the sandbox without the
user choosing it.

## Once: App Store Connect

1. developer.apple.com › Identifiers: `com.patsteph.localbook.mac` exists (Xcode registers it on the first archive).
   The Mac app has its own record, since its bundle id differs from the iPhone app's; one shared record would mean
   renaming the Mac bundle id, which would orphan every paired device and library.
2. appstoreconnect.apple.com › Apps › **+** › New App › macOS, that bundle id, SKU `localbook-mac`. The **name** must be
   unique in the store, so plain "LocalBook" (the iPhone record) is taken; use **LocalBook Desktop**. Never put
   "Mac", "macOS" or another Apple name in the app name, subtitle or icon: Beta App Review rejects it under
   guideline 5.2.5 (build 3, 2026-12-15, was named "LocalBook for Mac"). The bundle shows "LocalBook" on the Mac
   itself (`CFBundleDisplayName`); the store name is separate and can change any time.
3. App Information: category Productivity; privacy policy https://www.patrickjstephens.com/projects/localbook/privacy.
4. TestFlight › Test Information: feedback email stephensuc@gmail.com, the privacy URL, and the Beta App Review notes
   below. Beta App Review usually answers within a day; later builds of the same version skip it.
5. Testers: TestFlight › External Testing › a group (say "Mac testers") › add by email. Testers install the TestFlight
   app from the Mac App Store (macOS 13 or later) and accept the invitation there.

### Beta App Review notes (paste into Test Information)

> LocalBook keeps notebooks of the user's own documents, notes and recordings and answers questions from them with
> models that run on the Mac. No account, no sign-in, no server of ours: on first launch the app downloads its models
> from Hugging Face (several GB; the window shows progress) and then works offline. The microphone and speech
> recognition are for dictation and meeting recording the user starts; the camera scans pages; the local network
> finds the user's own iPhone and other Macs for sync; Apple events to Mail send the replies the user's mail assistant
> writes. "Migrate" appears only when the earlier LocalBook (a separate app) is installed on the Mac, and asks the user
> to choose its library folder; a screen recording of that flow is attached because a reviewer will not have the old
> app.

Record the migration once (about a minute) with Screen Recording and attach it.

## Each build

1. `git checkout master && git pull origin master && git log --oneline -1`: the commit you are shipping.
2. Raise `CURRENT_PROJECT_VERSION` in `project.yml` (the build number; App Store Connect refuses a repeat) and, for a
   new version, `MARKETING_VERSION`. Commit and push, so the tag matches the build.
   Then `scripts/mac/preflight.sh <build>` from the repo root: it refuses to go on unless the checkout IS `origin/master`,
   the build number is the one you expect and higher than the last `mac-v*` tag, the entitlements carry no temporary
   exception, the archive is arm64-only and the migration's folder fallback is in the tree. Build 4 (2026-12-16) shipped
   from a stale checkout without the migration fix; this check exists so that cannot happen again.
3. `xcodegen generate`, then archive from Terminal so the architecture cannot drift (the package uses `Float16`,
   which Swift has no type for on Intel, so a universal archive fails in LocalBookCore):
   ```bash
   cd mac/LocalBook && xcodegen generate
   xcodebuild archive -project LocalBook.xcodeproj -scheme LocalBook -configuration Release \
     -destination 'generic/platform=macOS,arch=arm64' -archivePath ~/Desktop/LocalBook.xcarchive \
     ARCHS=arm64 EXCLUDED_ARCHS=x86_64 -allowProvisioningUpdates
   open ~/Desktop/LocalBook.xcarchive
   ```
   The archive opens in Xcode's Organizer: Distribute App › **TestFlight & App Store** › Upload (automatic
   signing). (Product › Archive in Xcode does the same when its destination reads "Any Mac (Apple Silicon)".)
4. App Store Connect › TestFlight: when processing ends, the build joins the tester group (the first build of a version
   waits for Beta App Review). Add "What to Test": the version's section of `CHANGELOG.md`.
5. Tag the release on GitHub by hand (`mac-v<version>-<build>`), as for the iPhone builds.

The reranker model (`ios/LocalBookLab/tools/cache/RerankerL12.mlpackage`, not committed) is included when it is on
your disk, so archive from the Mac that has it. Known pitfall: the Mac job on CI builds unsigned
(`CODE_SIGNING_ALLOWED=NO`); only the archive on your Mac exercises signing and the provisioning profile.

## Later: the Mac App Store

Same record, same archive: App Store › a version › pick the build › screenshots (at least one 1280×800 or larger) ›
Submit for Review. Nothing in the entitlements has to change.
