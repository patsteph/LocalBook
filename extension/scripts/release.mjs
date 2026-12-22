#!/usr/bin/env node
/**
 * One command for a release of LocalBook Companion in every browser:
 *
 *   npm run release            build both targets, zip them, sign the Gecko build (when AMO credentials are set),
 *                              write updates.json so Zen and Firefox update themselves
 *   npm run release -- --publish   …and create the GitHub release "extension-v<version>" with the assets
 *
 * Chromium browsers (Chrome, Dia, Arc, Edge, Brave) load the unpacked folder and have no self-update outside the
 * Chrome Web Store; the release zip is for people who do not build from the repository.
 *
 * Gecko browsers (Zen, Firefox) refuse unsigned add-ons. Mozilla signs "unlisted" builds through addons.mozilla.org
 * in minutes; the result is a .xpi. The manifest's update_url points at extension/updates.json on the master
 * branch, so once that file names a newer version and its .xpi, every install updates itself within a day.
 *
 * Environment: AMO_JWT_ISSUER and AMO_JWT_SECRET from https://addons.mozilla.org/developers/addon/api/key/
 * (without them the Gecko step is skipped and said so). --publish needs the gh CLI signed in.
 */
import { execSync, spawnSync } from "node:child_process"
import { existsSync, readdirSync, readFileSync, renameSync, writeFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"

const here = dirname(fileURLToPath(import.meta.url))
const root = join(here, "..")
const out = join(root, ".output")
const publish = process.argv.includes("--publish")
const REPO = "patsteph/LocalBook"
const GECKO_ID = "companion@localbook.app"

function run(cmd, opts = {}) {
  console.log(`\n$ ${cmd}`)
  execSync(cmd, { cwd: root, stdio: "inherit", ...opts })
}

run("node scripts/sync-version.mjs")
const version = JSON.parse(readFileSync(join(root, "package.json"), "utf8")).version
const tag = `extension-v${version}`
console.log(`\nLocalBook Companion ${version} (${tag})`)

run("npx wxt build -b chrome")
run("npx wxt build -b firefox")
run("npx wxt zip -b chrome")
run("npx wxt zip -b firefox")

const chromeZip = join(out, `localbook-companion-${version}-chrome.zip`)
const sourcesZip = join(out, `localbook-companion-${version}-sources.zip`)
const xpi = join(out, `localbook-companion-${version}-firefox.xpi`)

// MARK: sign for Zen and Firefox

const issuer = process.env.AMO_JWT_ISSUER, secret = process.env.AMO_JWT_SECRET
if (issuer && secret) {
  const r = spawnSync(
    "npx",
    ["web-ext", "sign", "--channel", "unlisted", "--source-dir", join(out, "firefox-mv3"), "--artifacts-dir", out,
     "--api-key", issuer, "--api-secret", secret, "--upload-source-code", sourcesZip, "--no-input"],
    { cwd: root, stdio: "inherit" },
  )
  if (r.status !== 0) {
    console.error("\nSigning failed; the Chromium build is done, the Gecko build is not signed.")
    process.exit(r.status ?? 1)
  }
  // web-ext names the file after the add-on id and version; give it the release name.
  const signed = readdirSync(out).find((f) => f.endsWith(".xpi") && f !== `localbook-companion-${version}-firefox.xpi`)
  if (signed) renameSync(join(out, signed), xpi)
  if (!existsSync(xpi)) {
    console.error("\nSigning reported success but no .xpi is in .output/")
    process.exit(1)
  }
  const updates = {
    addons: {
      [GECKO_ID]: {
        updates: [{ version, update_link: `https://github.com/${REPO}/releases/download/${tag}/localbook-companion-${version}-firefox.xpi` }],
      },
    },
  }
  writeFileSync(join(root, "updates.json"), JSON.stringify(updates, null, 2) + "\n")
  console.log(`\nSigned: ${xpi}\nupdates.json now points Zen and Firefox at ${tag}. Commit it; it takes effect once it is on master.`)
} else {
  console.log("\nAMO_JWT_ISSUER / AMO_JWT_SECRET not set: skipping the Gecko signing step (Zen needs the signed .xpi).")
}

// MARK: GitHub release

if (publish) {
  const assets = [chromeZip, existsSync(xpi) ? xpi : null].filter(Boolean).map((p) => `"${p}"`).join(" ")
  const notes = `LocalBook Companion ${version}.\n\n` +
    `Chrome, Dia, Arc, Edge, Brave: unzip localbook-companion-${version}-chrome.zip, chrome://extensions › Developer mode › Load unpacked.\n` +
    (existsSync(xpi) ? `Zen, Firefox: open localbook-companion-${version}-firefox.xpi in the browser. Installed copies update themselves.\n` : "") +
    `\nThen LocalBook › Settings › Agents › Browser extension › Connect a Browser…, and paste the key into the extension's settings.`
  const exists = spawnSync("gh", ["release", "view", tag], { cwd: root, stdio: "ignore" }).status === 0
  if (exists) run(`gh release upload ${tag} ${assets} --clobber`)
  else run(`gh release create ${tag} ${assets} --title "LocalBook Companion ${version}" --notes "${notes.replace(/"/g, '\\"')}"`)
}

console.log("\nDone.")
