#!/usr/bin/env bash
# Pre-archive check for the Mac app (mac/LocalBook). Run from the repo root on the Mac that archives:
#   scripts/mac/preflight.sh <expected build number>
# Exits non-zero, saying why, when the checkout is not what App Store Connect should get.
set -u
expected="${1:-}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
yml="mac/LocalBook/project.yml"
fail=0
say() { printf '%s\n' "$*"; }
bad() { say "  ✘ $*"; fail=1; }
ok()  { say "  ✓ $*"; }

say "LocalBook for Mac: pre-archive check"
git fetch -q origin master --tags 2>/dev/null || say "  (could not fetch origin; checking against what is local)"
head="$(git rev-parse HEAD)"; short="$(git rev-parse --short HEAD)"
remote="$(git rev-parse origin/master 2>/dev/null || echo none)"
branch="$(git rev-parse --abbrev-ref HEAD)"
say "  commit $short on $branch"
if [ "$head" = "$remote" ]; then ok "HEAD is origin/master"; else bad "HEAD is not origin/master ($(git rev-parse --short "$remote" 2>/dev/null || echo '?')): git checkout master && git pull origin master"; fi
# Only what the archive is built from counts: the Mac app and the Swift package. project.yml's local team id and
# xcodegen's outputs (the .xcodeproj, Info.plist, the entitlements file) are expected to differ; files elsewhere
# (iOS project, Python app, scratch) cannot reach the archive.
dirty="$(git status --porcelain -- mac swift | grep -v " $yml$" | grep -v "LocalBook.xcodeproj\|mac/LocalBook/Resources/Info.plist\|mac/LocalBook/Resources/LocalBook.entitlements" || true)"
if [ -z "$dirty" ]; then ok "mac/ and swift/ match the commit (project.yml's team id and xcodegen outputs excepted)"; else bad "uncommitted changes in what the archive builds from:"; printf '%s\n' "$dirty" | sed 's/^/      /'; fi
elsewhere="$(git status --porcelain | grep -v "^.. mac/\|^.. swift/" | wc -l | tr -d ' ')"
[ "$elsewhere" != "0" ] && say "  ($elsewhere changed or untracked file(s) outside mac/ and swift/ ignored: they do not reach the archive)"

build="$(grep -E '^\s*CURRENT_PROJECT_VERSION:' "$yml" | head -1 | sed -E 's/.*"([0-9]+)".*/\1/')"
version="$(grep -E '^\s*MARKETING_VERSION:' "$yml" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
say "  version $version build $build"
if [ -n "$expected" ]; then
  if [ "$build" = "$expected" ]; then ok "build number is $expected"; else bad "build number is $build, expected $expected: edit CURRENT_PROJECT_VERSION in $yml, commit, push"; fi
else
  say "  (pass the build number you expect as the first argument to have it checked)"
fi
last_tag="$(git tag -l 'mac-v*' | sed -E 's/.*-([0-9]+)$/\1 &/' | sort -n | tail -1 | awk '{print $2}')"
if [ -n "$last_tag" ]; then
  last_build="${last_tag##*-}"
  if [ "$build" -gt "$last_build" ] 2>/dev/null; then ok "higher than the last tag ($last_tag)"; else bad "not higher than the last tag $last_tag (App Store Connect refuses a repeat)"; fi
else
  say "  (no mac-v* tag yet; the first upload needs none)"
fi

if grep -v "^\s*#" "$yml" | grep -q "temporary-exception"; then bad "project.yml carries a temporary-exception entitlement (Beta App Review refuses it)"; else ok "no temporary-exception entitlement"; fi
if grep -q "com.apple.mail.compose" "$yml"; then ok "Mail scripting target is the compose group"; else bad "Mail scripting target (com.apple.mail.compose) missing"; fi
if [ "$(grep -c 'ARCHS: arm64' "$yml")" -ge 2 ] && grep -q "EXCLUDED_ARCHS: x86_64" "$yml"; then ok "arm64-only archive settings on project and target"; else bad "ARCHS arm64 / EXCLUDED_ARCHS x86_64 must be set on the project AND the target (Float16 has no Intel type)"; fi
if grep -q "importOldFolder" mac/LocalBook/Sources/Migration.swift && grep -q "phoneHost.stop()" mac/LocalBook/Sources/Migration.swift; then ok "migration: port release and folder fallback are in the tree"; else bad "migration fixes missing from Migration.swift: this checkout is older than build 5"; fi
if grep -q "case locked(OldLibraryLock.Locked)" mac/LocalBook/Sources/Migration.swift && [ -f swift/LocalBookCore/Sources/LocalBookCore/Library/OldLibraryLock.swift ]; then ok "migration: encrypted (locked) old library path is in the tree"; else bad "encrypted old-library path missing (OldLibraryLock): this checkout is older than build 6"; fi
if grep -q '^ *PRODUCT_NAME: LocalBook Desktop$' "$yml" && grep -q '^ *CFBundleName: LocalBook$' "$yml"; then ok "app file is LocalBook Desktop.app, shown as LocalBook (never replaces the old LocalBook.app)"; else bad "PRODUCT_NAME must be 'LocalBook Desktop' with CFBundleName LocalBook (build 6+): the install would replace the old app"; fi
if grep -q "func indexPending()" swift/LocalBookCore/Sources/LocalBookEngines/Library/LibraryModel.swift && grep -q "stageText" swift/LocalBookCore/Sources/LocalBookEngines/Library/LibraryImport.swift && ! grep -q "if paired || !library.notebooks.isEmpty" mac/LocalBook/Sources/AppModel.swift && grep -q "func retrySearchLater" swift/LocalBookCore/Sources/LocalBookEngines/Library/LibraryModel.swift && grep -q "migration.started" mac/LocalBook/Sources/Migration.swift; then ok "migration: copy first, index after; models start on every launch and retry; a cut-short move is offered again"; else bad "build-7 migration fixes missing (indexPending/stageText/unconditional startModels): this checkout is older than build 7"; fi
if [ -f mac/LocalBook/Sources/LibraryHealth.swift ] && [ -f swift/LocalBookCore/Sources/LocalBookCore/Library/SQLiteText.swift ] && grep -q "showWhatsNewAfterUpdate" mac/LocalBook/Sources/AppModel.swift; then ok "build 8: health light, hardening (NULL-safe SQLite text) and What's New after an update are in the tree"; else bad "build 8 work missing (LibraryHealth.swift, SQLiteText.swift or What's New after update): this checkout is older than build 8"; fi
if [ -f mac/LocalBook/Resources/PrivacyInfo.xcprivacy ]; then ok "PrivacyInfo.xcprivacy present"; else bad "PrivacyInfo.xcprivacy missing"; fi
xc="$(xcode-select -p 2>/dev/null || true)"
case "$xc" in *beta*|*Beta*) bad "xcode-select points at a beta Xcode ($xc); TestFlight needs the release Xcode";; "") say "  (xcode-select not found; not a Mac?)";; *) ok "Xcode: $xc";; esac

if [ "$fail" -ne 0 ]; then say "NOT READY: fix the lines marked ✘, then run this again."; exit 1; fi
say "READY: archive $short as $version ($build), then tag mac-v$version-$build after the upload."
