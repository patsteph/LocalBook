# LocalBook Companion (browser extension)

Saves pages, selections, links and YouTube videos into a LocalBook notebook, summarizes the page on screen, and asks a
notebook (or the page) with the models on your Mac. **One extension, the same everywhere**: Chrome, Dia, Arc, Edge and
Brave (Chromium) and Zen and Firefox (Gecko), from one codebase on [WXT](https://wxt.dev).

Everything goes to the LocalBook app on this Mac over `http://127.0.0.1:8000` and nowhere else. The extension stores
only the key, the address and the chosen notebook.

## The same in every browser

| | Chrome, Dia, Arc, Edge, Brave | Zen, Firefox |
|---|---|---|
| Toolbar icon | opens the panel as a popup | opens the panel as a popup |
| Keep it open at the side | the popup's ▭ button opens it in the **side panel** | the ▭ button opens it in the **sidebar** |
| Right-click menus | Save page / selection / link › notebook, Summarize this page, Open LocalBook Companion | same |
| Summarize, Ask | run in the background; close the popup and the answer is waiting when it reopens, in any surface | same |
| Connecting | the pasted key (the app also recognises the pinned Chromium ID without one) | the pasted key |
| Install | load the built folder (Developer mode › Load unpacked) | open the signed `.xpi` |
| Update | rebuild (or unzip the new release) and press Update on the extensions page | automatic, once a day |

Dia renders Chromium side panels since its December 2025 release; everything else is plain Chromium. Zen's own
sidebar has changed between versions, so the popup is the first surface there and the sidebar is the extra.

## Connect

1. In LocalBook: **Settings › Agents › Browser extension › Connect a Browser…** and copy the key.
2. In the extension: click its icon, then the gear, paste the key and **Save and test**.

One key serves every browser on the Mac. Issuing a new one replaces it everywhere.

## Install

### From the repository (the dev loop, any browser)

```sh
cd extension
npm install
npm run build        # .output/chrome-mv3 and .output/firefox-mv3
```

- **Chrome, Dia, Arc, Edge, Brave**: open the extensions page (`chrome://extensions`; in Dia, Extensions from the
  menu), turn on **Developer mode**, **Load unpacked**, pick `extension/.output/chrome-mv3`. Updating: pull, build,
  press **Update** on that page (it reloads unpacked extensions from disk).
- **Zen, Firefox, unsigned (one browser session)**: `about:debugging#/runtime/this-firefox` › **Load Temporary
  Add-on…** › `extension/.output/firefox-mv3/manifest.json`. Zen refuses unsigned add-ons otherwise (the
  `xpinstall.signatures.required` switch does nothing there), so for a lasting install use a signed release.

### From a release (testers)

Assets of the GitHub release `extension-v<version>`:

- `localbook-companion-<version>-chrome.zip`: unzip anywhere permanent, then Load unpacked as above. To update,
  unzip the next release over it and press Update.
- `localbook-companion-<version>-firefox.xpi`: open it in Zen or Firefox (File › Open, or drag it onto a window) and
  accept. It updates itself: the manifest's `update_url` points at `extension/updates.json` on the `master` branch,
  which each release rewrites.

Site access is asked for at install in Gecko; if it was declined, the extension's settings offer it again (needed to
read pages; saving a link never needs it).

## Release (one command, both families)

Needs a free Mozilla developer account once: create API credentials at
<https://addons.mozilla.org/developers/addon/api/key/> and export them as `AMO_JWT_ISSUER` and `AMO_JWT_SECRET`.
Then, from `extension/`:

```sh
npm run release               # build + zip both, sign the Gecko build unlisted, rewrite updates.json
npm run release -- --publish  # …and create the GitHub release extension-v<version> with the zip and the .xpi
```

Signing is **unlisted** (self-distributed): Mozilla signs the file, usually within minutes, and nothing is published
on addons.mozilla.org. The source zip WXT makes is uploaded alongside, as AMO asks. Afterwards commit
`extension/updates.json`; Zen and Firefox pick the new version up once it is on `master`.

Without the two variables the script still builds and zips, and says that the Gecko build is unsigned.

Rules that keep updates working:

- The add-on ID is `companion@localbook.app` (`browser_specific_settings.gecko.id` in `wxt.config.ts`). Keep it, or
  Firefox treats a new build as a different add-on.
- The version comes from `mac/LocalBook/project.yml` (MARKETING_VERSION), copied in by `scripts/sync-version.mjs`
  before every build; Firefox only updates to a higher version.
- Lint the Gecko build as a self-hosted add-on: `npx web-ext lint --source-dir .output/firefox-mv3 --self-hosted`
  (the warnings about `innerHTML` come from React's own bundle).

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
entrypoints/background.ts   right-click menus per notebook, captures, the summarize/ask jobs, opening the panel
entrypoints/content.ts      answers "read this page" (article text + selection); nothing runs until asked
entrypoints/popup/          the panel as the toolbar popup (every browser)
entrypoints/sidepanel/      the same panel pinned: Chromium side panel, Gecko sidebar
entrypoints/options/        key, address, site access, how updates work
src/api.ts                  settings, authentication, the routes
src/jobs.ts                 background jobs in session storage, shared by every surface
src/extract.ts              reading the page, with the executeScript fallback
src/App.tsx, src/Options.tsx, src/Markdown.tsx, src/styles.css
scripts/sync-version.mjs    version from mac/LocalBook/project.yml
scripts/release.mjs         build, zip, sign, updates.json, GitHub release
updates.json                what Zen and Firefox poll for updates (rewritten by the release script)
```
