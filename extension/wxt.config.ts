import { defineConfig } from "wxt"

// The manifest `key` of the extension LocalBook has shipped since v1: it fixes the Chromium extension ID to
// opnfhnhhcahpkglaepaplpafogdhemon, which the Mac app's /auth/bootstrap trusts, so a Chromium install works before
// a key is pasted. Gecko (Firefox, Zen) ignores it and gives every install a random origin; there the pasted key is
// the whole handshake.
const CHROMIUM_KEY =
  "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA1i8wBUyKF7CAh3MZIvPSjaMS8dLpmzWYk/dTFUH0ZU1RIPAK98iBode4O978oJZoj8RGktc6ieCo3Y7g27Ka5c9JXfbuAknpq03tPjpIltHiWByQTlgrEdlSfWDoOqz4M3ZnnkOF4nVyH2TJqq+TrNyDiHAoYuvj5UGMS49ZR503q5O//CwRGebO5DpgIDDELIuOjXmRgSqupiGWYEPktjQOweum84J6ovDaOInvCb0vTXOXRDFPLrzXTOz+Y56zIEW/cfoIP+lSK4+/XtXM+OtPXmUs4iCMVc9sYHcZQX6FM3tbZlvU7tpOY4w3OGP2I1ophgDIIggFV/fjtE4qHQIDAQAB"

/** Where Gecko browsers look for updates: the repository's release branch, public, over HTTPS. */
const UPDATE_URL = "https://raw.githubusercontent.com/patsteph/LocalBook/master/extension/updates.json"

export default defineConfig({
  modules: ["@wxt-dev/module-react"],
  // Firefox too builds as MV3 (event page instead of a service worker; WXT writes `background.scripts` there).
  manifestVersion: 3,
  hooks: {
    // Firefox opens a new add-on's sidebar by itself at install; the popup is the first surface there, so no.
    "build:manifestGenerated": (_wxt, manifest) => {
      const sidebar = (manifest as { sidebar_action?: Record<string, unknown> }).sidebar_action
      if (sidebar) sidebar.open_at_install = false
    },
  },
  manifest: ({ browser }) => ({
    name: "LocalBook Companion",
    short_name: "LocalBook",
    description:
      "Save pages, selections and videos into LocalBook, summarize the page on screen, and ask your notebooks. Everything stays on your Mac.",
    permissions: ["storage", "tabs", "scripting", "contextMenus", "notifications"],
    host_permissions: ["<all_urls>"],
    icons: { 16: "icon/16.png", 32: "icon/32.png", 48: "icon/48.png", 128: "icon/128.png" },
    action: { default_title: "LocalBook Companion" },
    ...(browser === "firefox"
      ? {
          browser_specific_settings: {
            gecko: {
              id: "companion@localbook.app",
              strict_min_version: "128.0",
              // Zen and Firefox check this file for a newer signed .xpi (the release script writes it).
              update_url: UPDATE_URL,
              // AMO requires this of new add-ons since November 2025: the extension collects nothing.
              data_collection_permissions: { required: ["none"] },
            },
          },
        }
      : { key: CHROMIUM_KEY }),
  }),
})
