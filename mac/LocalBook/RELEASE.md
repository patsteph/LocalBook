# Shipping LocalBook for Mac to testers

Testers get a **Developer ID, notarized** build from a GitHub release, not a Mac TestFlight build. Why:

- The app reads the old LocalBook's folder and drives Mail.app through **temporary-exception entitlements**
  (`project.yml`). App Review (Beta App Review included) rejects those, and the one-click migration depends on them.
  Notarization does not care about entitlements; it only checks the signature, the hardened runtime and malware.
- App Store Connect refuses or stalls uploads from **beta Xcode** for days at a time; notarization accepts them.
- Nothing expires (TestFlight builds die after 90 days), and every tester already has access to the GitHub repo.
- Gatekeeper on macOS 15 and 26 no longer has the Control-click "Open anyway" shortcut, so an un-notarized app is a
  trip to System Settings for every tester. A notarized app just opens.

Trade-off: no automatic updates. A new build is a new GitHub release; testers replace the app in /Applications.
Their library lives in the app's container and survives.

## Once

1. **Developer ID certificate.** Xcode › Settings › Accounts › your team › Manage Certificates › + › *Developer ID
   Application*. Only the Account Holder of the team can create it.
2. **Team id** where the script finds it: `echo TEAMID > ~/.localbook-team` (or export `LOCALBOOK_TEAM_ID`). It is never
   committed; `project.yml` keeps `DEVELOPMENT_TEAM: ""`.
3. **Notary credentials** in the keychain, with an app-specific password from appleid.apple.com › Sign-In and Security:
   ```bash
   xcrun notarytool store-credentials LocalBook --apple-id YOU@EXAMPLE.COM --team-id TEAMID
   ```
   (paste the app-specific password when asked.)

## Each build

```bash
git checkout master && git pull origin master
git log --oneline -1                       # the commit you are shipping
scripts/mac/tester-build.sh                     # about 10 min: archive, export, notarize, staple, zip
```

The script writes `dist/mac/LocalBook-<version>-<build>.zip` and its `.sha256`. The build number is the commit count
of HEAD, so it rises by itself; the version is `MARKETING_VERSION` in `project.yml`. The reranker model
(`ios/LocalBookLab/tools/cache/RerankerL12.mlpackage`, not committed) is included when it is on your disk, so build
from the Mac that has it.

Then on GitHub: Releases › Draft a new release › tag `mac-v<version>-<build>` on `master` › paste the version's
section of `CHANGELOG.md` › attach the zip and the `.sha256` › Publish. Send testers the link and `TESTERS.md`.

Checks before publishing (the script prints the first two):

- `spctl -a -vv -t exec LocalBook.app` says `accepted` and `source=Notarized Developer ID`.
- `codesign -d --entitlements - LocalBook.app` lists the sandbox, the keychain group and the two temporary exceptions.
- Open the exported app once yourself on a Mac that has never seen it (or `xattr -w com.apple.quarantine ...` is not
  needed: Safari sets the quarantine flag when a tester downloads it, which is exactly what you want to have tried).

## If you would rather click

Xcode › Product › Archive › Distribute App › **Direct Distribution** › Automatic signing › Upload. Xcode notarizes,
then **Export Notarized App** appears on the archive. Zip the app with `ditto -c -k --keepParent LocalBook.app
LocalBook.zip`. Same result; the script just does it without the clicks and sets the build number.

## When the time comes for the Mac App Store

Drop the two temporary exceptions (migration then needs a folder chooser; Mail needs the user to grant automation
another way), archive with a release Xcode, and `Distribute App › TestFlight & App Store`. Everything else
(sandbox, hardened runtime, Keychain Sharing, provisioning) is already as the store wants it.
