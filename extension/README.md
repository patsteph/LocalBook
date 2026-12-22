# LocalBook Companion (browser extension)

Saves pages, selections, links and YouTube videos into a LocalBook notebook, summarizes the page on screen, and asks a
notebook (or the page) with the models on your Mac. One codebase on [WXT](https://wxt.dev), two builds: Chromium
(Chrome, Edge, Brave, Arc) and Gecko (Firefox, Zen).

Everything goes to the LocalBook app on this Mac over `http://127.0.0.1:8000` and nowhere else. The extension stores
only the key, the address and the chosen notebook.

## Connect

1. In LocalBook: **Settings › Agents › Browser extension › Connect a Browser…** and copy the key.
2. In the extension: click its icon, then the gear, paste the key and **Save and test**.

Chromium builds carry the manifest `key` that fixes the extension ID LocalBook has always trusted, so there the
extension usually connects before any key is pasted; the key makes it certain. Firefox and Zen give every install a
random origin, so there the key is required.

## Install

**Chrome, Edge, Brave, Arc**: unzip `localbook-companion-<version>-chrome.zip` from the GitHub release, open
`chrome://extensions`, turn on Developer mode, **Load unpacked**, pick the folder. Pin the icon; it opens the side panel.

**Zen, Firefox**: open the signed `localbook-companion-<version>-firefox.xpi` from the release (File › Open, or drag it
onto the window) and accept. The icon opens a popup; the same panel is also available in the sidebar (View › Sidebar ›
LocalBook Companion, or the popup's sidebar button). Site access is asked for at install; if it was declined, the
extension's settings offer it again (needed to read pages; saving a link never needs it).

Zen refuses unsigned add-ons (the `xpinstall.signatures.required` switch does nothing there), so a release must be
signed. For development, `about:debugging#/runtime/this-firefox` › **Load Temporary Add-on…** loads
`.output/firefox-mv3/manifest.json` until the browser quits.

## Build

```sh
cd extension
npm install
npm run build     # .output/chrome-mv3 and .output/firefox-mv3
npm run zip       # the two install zips + the sources zip AMO wants
npm run dev       # Chromium with reload; npm run dev:firefox for Firefox
```

The version is copied from `mac/LocalBook/project.yml` (MARKETING_VERSION) before every build.

### Signing for Zen and Firefox

Needs a free Mozilla developer account (addons.mozilla.org). Sign **unlisted** (self-distributed): the add-on is not
published on AMO; Mozilla only signs it, usually within minutes.

Either upload `.output/localbook-companion-<version>-firefox.zip` (and the `-sources.zip` when asked) at
<https://addons.mozilla.org/developers/addon/submit/distribution> choosing "On your own", or from the command line with
an API key from <https://addons.mozilla.org/developers/addon/api/key/>:

```sh
npx web-ext sign --channel unlisted --source-dir .output/firefox-mv3 \
  --api-key "$AMO_JWT_ISSUER" --api-secret "$AMO_JWT_SECRET" --artifacts-dir .output
```

The signed `.xpi` goes on the GitHub release next to the Chromium zip. The add-on ID is `companion@localbook.app`
(`browser_specific_settings.gecko.id` in `wxt.config.ts`); keep it, or Firefox treats a new build as a different add-on.

## What talks to what

| Extension | LocalBook route | Needs |
|---|---|---|
| Connection check, notebook list | `GET /browser/status`, `GET /browser/notebooks` | key (scope `browser`) or the Chromium app token |
| Already saved? | `GET /browser/exists` | same |
| Save page / selection / link / video | `POST /browser/capture`, `/browser/capture/selection`, `/browser/capture/youtube` | same |
| Summarize this page | `POST /browser/summarize` (page text in, Markdown summary + key points out) | same; runs the answer model |
| Ask the notebook / this page | `POST /browser/ask` (`notebook_id` + `question`, or `page_text` + `question`) | same; `ask_notebook` behind it, or the page alone |

A thin page capture (little or no text, e.g. a saved link or a page the extension could not read) makes the app load
the address itself. `503` means the model is busy or still loading; the panel says so and the person tries again.

## Layout

```
entrypoints/background.ts   right-click menus per notebook, captures from them, opening the panel
entrypoints/content.ts      answers "read this page" (article text + selection); nothing runs until asked
entrypoints/sidepanel/      the panel (Chromium side panel; Gecko sidebar)
entrypoints/popup/          the same panel as a popup (Gecko only; Chromium opens the side panel)
entrypoints/options/        key, address, site access
src/api.ts                  settings, authentication, the routes
src/extract.ts              reading the page, with the executeScript fallback
src/App.tsx, src/Options.tsx, src/Markdown.tsx, src/styles.css
```
