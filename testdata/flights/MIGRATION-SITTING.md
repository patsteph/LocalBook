# Second-machine sitting: the migration, the tester settings and Mac-to-Mac sync (deferred 2026-12-10)

Patrick's own Mac already holds the moved library and the link to the old app is cut, so these run later, on another Mac, when the
app is packaged for outside testers: the migration (closing list section C, SITTING-2 39–45 and 16a), the six-tab settings check
(section D) and Mac-to-Mac sync (the optional part). About 25 minutes plus the move itself.

**Before:** the old app installed and holding a library on that Mac; the Swift app from the packaged build; `git log --oneline -1`
on the build if it came from a checkout. **Send back, in one message:** the step numbers that did not pass with one line each,
plus the lines marked **send back**.

If the Swift app on that Mac already holds a library, first put it back to a first launch (Settings › Sync › Remove this Mac).

**Work laptop (2026-12-14, updated 2026-12-18):** build 6+ installs as `LocalBook Desktop.app` and no longer replaces the old `LocalBook.app`. Builds 2–5 did replace it (no Trash); on the work laptop it is gone, so first `./build.sh --rebuild` in the old checkout (or restore from Time Machine) and leave the result in Applications as `LocalBook.app` or `LocalBook Classic.app` (Launch Services finds it by bundle id). Its library there is ENCRYPTED (8.4 GB `LocalBook.sparsebundle`): step 40b applies. Then install from TestFlight (the TestFlight app from the Mac App Store, then the invitation). Let the
first launch finish its downloads before step 39. Settings › Models › Locker must say **FLUX.1 schnell** as the image model (the
default on a Mac that never had Klein; Klein's Qwen encoder is not allowed on that machine). The old app there is a dev build: if
the chooser in step 39 finds no `LocalBook` folder, pick `LocalBook-dev` next to it. The move of a library with thousands of
items takes a while; leave the window open. Open the new app first and the old app second on purpose: the move must
still work (the new app lets go of ports 8000 and 47603 while the old app wakes, and takes them back after; Settings ›
Sync and Agents show them listening again at the end). Step 24a needs an IMAP account; skip it where work mail offers none. The optional
Mac-to-Mac part needs the second Mac and waits.

13. **39** Quit the old app. Settings › **Sync** › **Remove this Mac** › **Remove and delete library**. Quit and relaunch the Swift app.
    **Pass:** a sheet comes up by itself (the old app is installed, so the Swift app knows to ask): "The LocalBook you had is on
    this Mac" with one button, **Show me the folder…**. It opens a chooser already AT Library › Application Support (the folder that
    holds `LocalBook`, its `.sparsebundle`, `.keys` and flags; build 6+, it was inside `LocalBook` before); click **Use This Folder**
    there without opening anything. The sheet then reads "Your LocalBook library is on this Mac" with the notebook and source counts, the
    first notebook names, the old version number, two buttons. (The App Store build may not read another app's folder on its own;
    this one grant is remembered, so the chooser never comes back, not even after **Not now** in step 40.)
14. **40** **Not now**, quit, relaunch: no sheet. Sidebar › **Move my library here…** › **Migrate**. **Pass:** "Waking the LocalBook you
    had" with a **Don't wait, read the folder instead** button and a line saying the folder is read after 90 seconds; the old app's icon
    appears in the Dock with no window in front; within about a minute the sheet moves to "Moving your
    library": pages drift from one book into the other, the bar grows, the line names each notebook, "n of N notebooks here" counts
    up, notebooks appear in the sidebar as they finish. The window cannot be closed while it runs.
14a. **40a (old app gone or unable to hand over, build 5+; copy-first in build 7+)** On a Mac where the old app was replaced by
    the TestFlight install (or renamed away and not opened), the sheet's offer carries the line "The LocalBook you had is not
    installed any more … Migrate reads its folder directly"; **Migrate** skips the waking step and goes straight to "Moving your
    library". Build 7+: the folder is COPIED first and indexed afterwards, so the move never waits for the search model (build 6
    failed here with "the search model is not ready yet" on a fresh install that had never downloaded it). **Pass:** "Copying the
    folder… passages are indexed for search afterwards" names each source ("n of N"); it finishes with "Everything is here", a line
    "Read from the folder: N sources copied", and a note that passages are being indexed (or "indexed, search ready" if the model
    was already down); the sidebar status dot shows yellow "Indexing… n of N passages" until it is done, then a question answers
    from the moved copy. Settings › Models must show the search model downloading or loaded within a minute of launch on a FRESH
    install, before any Migrate (build 6 showed "No models downloaded yet" there: the models never started on an unpaired, empty
    Mac). Sources the old app kept no text for are listed under "could not be copied". If the old app IS installed but stalls,
    **Don't wait, read the folder instead** (or 90 seconds) leads to the same screen; an old app from before 16 November 2026
    answers 404 and the sheet says so, then reads the folder on its own. **Send back:** how long the copy took, the source count,
    and how long the indexing line stayed.
14b. **40b (encrypted old library, build 6+)** When the old app had **Encryption at rest** on, its library is inside
    `LocalBook.sparsebundle` beside the folder and the folder itself is EMPTY once the old app is gone (the work laptop: 8.4 GB
    image, 2026-12-18). Before the chooser the sheet may already say "Your earlier LocalBook library is on this Mac" (it can see the image exists but
    not read it) with **Show me the folder…**; the chooser ALWAYS comes first, since without the grant the app cannot read the
    volume once it is open. After the chooser (step 39) the sheet reads **"Your library is locked"** naming the image and its size.
    WITH the old app installed (renamed `LocalBook Classic.app` or not): the text says Migrate opens that app to unlock it, a
    **Migrate** button sits in the footer and the Terminal command is folded under "Or unlock it yourself in Terminal". **Migrate**:
    "Waking the LocalBook you had", the old app's icon appears, it mounts the volume itself, then "Moving your library" by hand-over
    (step 40). **Pass:** no password dialog, no port error, "Everything is here" with the real counts.
    WITHOUT the old app: one Terminal command in a box, **Copy the command**, **Open Terminal**, footer "Waiting for the volume to
    open…" with **Look again**. Copy, Open Terminal, paste, Return (click Allow if macOS asks about the key). **Pass:** within a few
    seconds the sheet moves ON ITS OWN to "Your LocalBook library is on this Mac" with the real counts (thousands of sources on the
    work laptop, not the October dev folder's handful; PASSED on Patrick's MBP 2026-12-18: 22 notebooks, 1,112 sources), and
    **Migrate** then runs step 40a. If a bookmark from build 5 pointed at the empty
    `LocalBook` folder, the sheet first says **"That folder is empty"** with **Choose Application Support…**: choose it, same result.
    **Send back:** the exact text if Terminal prints anything but a `/dev/disk…` line, and whether the sheet moved on by itself.
14c. **40c (nothing dead-ends, build 7+)** Three recoveries, each on its own screen with a way on: (i) WAKE WITHOUT UNLOCK:
    if the old app is woken for a locked library and the volume is still not open when it gives up (90 s, "Don't wait", or a
    404), the sheet goes BACK to "Your library is locked" with an orange line "The last try did not open it: …" and the
    Terminal command; it still moves on by itself once the volume is up. Never "The move did not finish" for a locked folder.
    (ii) CUT SHORT: quit the app (⌘Q) in the middle of "Copying the folder…" and relaunch. **Pass:** the sheet comes up by
    itself as "Your move was cut short" with **Migrate**; Migrate copies only what is missing (the counts at the end are the
    full library, nothing doubled; Sources lists each once). (iii) NO MODEL: with Wi-Fi off on a fresh install, Migrate still
    finishes ("Everything is here"); the indexing note says the passages wait for the search model; turn Wi-Fi on and within
    ten minutes (the app retries at 30 s, 1, 2, 4, 8, then every 10 min) Settings › Models shows it downloading, then the
    sidebar dot shows "Indexing…", then a question answers. Also: an old app this move OPENED is quit again when the move
    ends (one you opened yourself stays), and Settings › Sync and Agents show the ports listening again within 10 s.
15. **41** At the end: "Everything is here" with counts for notebooks, sources, passages, texts, notes, Studio items, agent keys and
    seconds; the agent-key count matches the old app's Settings › Companions › Agent keys. **See what's new**: three groups (new,
    changed, not here yet). **Done**. Help › **What's New in LocalBook** opens it again.
16. **42–43** Ask Harbor Lights a question: it answers from the moved copy. **Move my library here…** › **Migrate** once more: a quick
    pass, every notebook "up to date", Done within a minute. Everything else came over without asking: the Done screen's rows show
    Collectors, People set-ups, mail senders routed, "Curator profile", memories, findings and highlights, videos; **Collector** for a
    notebook that had one shows its feeds and keywords; **Curator** shows the old name and personality; Insights › **Findings** lists
    the old findings; Studio plays an old video; the Canvas of a notebook with an old journey has its questions with no menu action;
    Settings › Sync lists your iPhone. If the old app had a preferred notebook, the window opened on it. **Send back:** how long the
    first move took, the counts, whether the picture stuttered or the fans came on, and any row that reads 0 where the old app had
    something.
16a. **43, added 2026-12-08** The Done screen also counts visuals, "briefing styles of yours", "Voice profile" (or "No voice profile to
    bring"), blocked senders, weekly bundles and routing rules, matching the old app. Studio of a notebook that had visuals shows them
    and opens one as the picture it was; Studio › **Make Briefing** › **Style** lists your old custom skills marked "· yours" above the
    built-in ones; Insights › **Writing** › Style › **My voice** reads "From your voice profile… in the LocalBook you had";
    Correspondent › **Inboxes** › **Senders** lists the blocked senders ("Blocked") and the weekly ones ("Weekly, Monday 8:00"), and
    the ⋯ menu on a waiting item can block or bundle a sender.
16a. **43, added 2026-12-08** The Done screen's next two rows read visuals, "briefing styles of yours", "Voice profile" (or "No voice
    profile to bring"), blocked senders, weekly bundles, routing rules, each matching the old app. Studio of a notebook that had visuals
    lists them and opens one as the picture it was. Studio › **Make Briefing** › **Style**: your old custom skills marked "· yours" above
    Summary, Deep Dive, FAQ…; make one with a style and the text follows it. Insights › **Writing** › Style › **My voice**: the line
    "From your voice profile… in the LocalBook you had". Correspondent › **Inboxes** › **Senders**: the old blocked senders read
    "Blocked", the weekly ones "Weekly, Monday 8:00"; **Unblock** and the Live/Weekly switch work; the ⋯ menu on a waiting item offers
    "Bundle this sender weekly" and "Block this sender". **Send back:** any of these that read 0 or empty where the old app had something.
17. **44** The Done screen says "Your iPhone needs one tap to follow". On the iPhone, Settings › Mac › **Pair with a Mac**, pick this Mac;
    **Codes match** on the Done screen. **Pass:** the phone syncs from the Swift Mac within a minute with the same notebooks.
18. **45** After the move, Settings › **Sync** no longer says "Paired with" the old LocalBook, and never "Mac not reachable" once the old
    app is quit. Pair with the old app once more (its Sync › Let a device pair), then **Forget the pairing, keep the library here**:
    the pairing goes, every notebook stays and still answers.


## D. Settings for testers (6 minutes; after PR 11 is on dev)

Clear the one switch first in Terminal: `defaults delete com.patsteph.localbook.mac developerTools` (it may say the pair does not
exist; fine).

20. Settings. **Pass:** six tabs (General · Sync · Models · Library · Agents · Security), no Diagnostics. **General** holds Read aloud,
    Studio voices, **While the window is closed** (menu bar, ⌃⌥L / ⌃⌥N, open at login) and, at the bottom, a **Developer tools**
    switch, off. **Security** holds Backups, Recovery phrase, Restore, Lock and Encryption at rest, nothing about the menu bar.
21. **Models**: two segments (Locker · Browse). Locker ends with **This Mac** (memory, available to models, in use, device). **Browse ›
    Image models**: the two FLUX rows with Use, then **Studio backdrops** with the chosen model's state and a **Remove … weights**
    button for a downloaded model not in use. **Library**: On this Mac and Watched folders only; no Maintenance, no Studio visuals, no
    Move My Library Here. **Sync**: no Move My Library Here either (the Notebook menu still has it).
22. **Agents › Agent keys**: scopes read Chat API · Search and read · Audio · Memory · Events · Every notebook. Issue a key named
    `settings-check` with Search and read: the sheet still shows the wire names (`mcp`) in the Claude Code command and the JSON. Revoke it.
23. **General › Developer tools** on. **Pass:** a **Diagnostics** tab appears (Research bench, Maintenance with Re-index and Repair,
    Compute, Logs) and Models gains **Lab**, opening with **Speed test** above Model lab; earlier lab runs still under Runs on this Mac.
24. Developer tools off: Diagnostics and Lab gone at once, six tabs. Studio › make one Visual in Harbor Insights: the status passes
    "Looking it over…" (the critic is always on now); the picture arrives as before.

24a. Correspondent › Inboxes, **Mail on this Mac**, add or edit an inbox. **Pass:** below the inbox picker a **Filing and marking**
    section with Server, Port, TLS, User name and App password, the server and user name shown greyed from the chosen inbox. With an
    app password entered, **Test** ends with "accepts the sign-in for filing"; with none, with "messages will not be filed or
    marked". Forward one message to that inbox and **Check mail now**: the forward lands and is marked read or filed in Mail within
    a sync (Mail is only asked to *send*, and macOS asks once to allow it; nothing asks to control Mail otherwise).

## Optional: Mac-to-Mac sync (10 minutes, a second Mac with the Swift app from the same commit)

25. **31–32** Hub: Settings › Sync › **Let a device pair with this one**. Companion: **Pair with a Mac…** › the hub › codes match ›
    **Codes match** on the hub. Companion: ask Harbor Insights "Who runs the Mountain region?" (quit the hub's app and ask again: still
    answers, "Mac not reachable, showing local copy"). Add a note and rename the notebook on the companion, **Sync Now**: both reach the
    hub. Rename back on the hub; Sync Now on the companion: renamed back. Companion › Collector: no Collector set up. **Send back:**
    anything that did not match, with the Mac it happened on.

