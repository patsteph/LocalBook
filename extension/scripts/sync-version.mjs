#!/usr/bin/env node
/**
 * Copy the Mac app's version into extension/package.json before WXT builds.
 *
 * WXT writes the manifest's `version` from package.json, which is what chrome://extensions and about:addons show.
 * The Mac app's version lives in mac/LocalBook/project.yml (MARKETING_VERSION); this runs as `prebuild`, so a build
 * from any checkout re-derives it and a stale manifest cannot be produced. Only the first `"version"` line is
 * rewritten, so the file's formatting is left exactly as it was.
 */
import { readFileSync, writeFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath } from "node:url"

const here = dirname(fileURLToPath(import.meta.url))
const extPkgPath = join(here, "..", "package.json")
const projectYml = join(here, "..", "..", "mac", "LocalBook", "project.yml")

const match = readFileSync(projectYml, "utf8").match(/MARKETING_VERSION:\s*"?([0-9]+(?:\.[0-9]+)*)"?/)
if (!match) {
  console.error("[sync-version] no MARKETING_VERSION in mac/LocalBook/project.yml")
  process.exit(1)
}
const version = match[1]
const pkg = readFileSync(extPkgPath, "utf8")
const updated = pkg.replace(/"version":\s*"[^"]*"/, `"version": "${version}"`)
if (updated !== pkg) {
  writeFileSync(extPkgPath, updated)
  console.log(`[sync-version] extension version -> ${version}`)
} else {
  console.log(`[sync-version] extension version already ${version}`)
}
