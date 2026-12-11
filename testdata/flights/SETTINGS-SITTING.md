# Settings cleanup sitting: six tabs for testers (2026-12-08, 6 minutes)

The settings cleanup moved every test, gate and lab tool out of the tabs a tester sees. Diagnostics and the Models › Lab segment exist
only while **Developer tools** (Settings › General, at the bottom) is on; the Phase 3 gates against the old app (embedding parity,
ingestion diff, citation gate, visual golden set) are gone for good. Nothing else changed behaviour.

**Before:** `git pull origin dev && git log --oneline -1` (expect the latest dev commit, CI green), rebuild in Xcode. To see the
tester's first impression, clear the one switch first in Terminal: `defaults delete com.patsteph.localbook.mac developerTools`
(it may say the pair does not exist; that is fine).

**Send back, in one message:** the step numbers that did not pass with one line each. Everything else is taken as passed.

1. Settings. **Pass:** six tabs (General · Sync · Models · Library · Agents · Security), no Diagnostics. **General** holds Read aloud,
   Studio voices, **While the window is closed** (menu bar, ⌃⌥L / ⌃⌥N, open at login) and, at the bottom, a **Developer tools**
   switch, off. **Security** holds Backups, Recovery phrase, Restore, Lock and Encryption at rest, and nothing about the menu bar.
2. **Models**: two segments (Locker · Browse). Locker ends with **This Mac** (memory, available to models, in use, device); no
   recipe line. **Browse › Image models**: the two FLUX rows with Use, and below them **Studio backdrops** with the chosen model's
   state (Ready / Downloading / the weights download after the answer model is ready) and a **Remove … weights** button for a
   downloaded model that is not in use. **Library**: On this Mac (three counts, Show in Finder) and Watched folders only; no
   Maintenance, no Studio visuals, no Move My Library Here. **Sync**: no Move My Library Here either (Notebook menu still has it).
3. **Agents › Agent keys**: the scopes read Chat API · Search and read · Audio · Memory · Events · Every notebook; an existing key's
   line uses the same words. Issue a key named `settings-check` with Search and read: the sheet still shows the wire names (`mcp`)
   in the Claude Code command and the JSON. Revoke it.
4. **General › Developer tools** on. **Pass:** a **Diagnostics** tab appears (Research bench with Harbor Insights preselected,
   Maintenance with Re-index and Repair, Compute with "Search runs on", Logs with Show in Finder and Show Reports), and Models gains
   **Lab**, which now opens with **Speed test** (Run, and the earlier speed runs listed) above Model lab; the earlier lab runs are
   still under Runs on this Mac.
5. Developer tools off. **Pass:** Diagnostics and Lab are gone at once; Settings is back to six tabs. Studio › make one Visual in
   Harbor Insights: the status passes through "Looking it over…" (the critic is always on now); the picture arrives as before.
