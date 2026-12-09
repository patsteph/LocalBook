# Closing sitting: what is left, in one short list (2026-12-08)

SITTING-2 is done except the items below. Everything there not named here passed. About 15 minutes at the Mac plus two unattended
runs (the bench, the model lab), the settings check (6 minutes), then the migration (8 minutes plus the move itself), then one optional
part. Once the settings cleanup (PR 11) is on dev, "Settings › Diagnostics" means: Settings › General › **Developer tools** on, then the
Diagnostics tab; the Lab is under Models while it is on.

**Before:** `git pull origin dev && git log --oneline -1` (expect the latest dev commit, at or after 9aad53b, CI green), rebuild in
Xcode. Old app quit. One Terminal: `cd testdata/flights && python3 -m http.server 8765`. Harbor Insights must exist (five files from
`testdata/flights/insights-notebook/`). **Send back, in one message:** the step numbers that did not pass with one line each, plus the
lines marked **send back**. Everything else is taken as passed.

## A. Retests and the steps never reported (10 minutes)

1. Settings › Diagnostics › **Research bench**, Notebook = Harbor Insights, **Run the bench**, leave it (about 10 minutes). Read it in
   step 7.
2. **8b** Harbor Insights › Canvas, nothing selected, inspector › **Run the away-time pass now**. Within a few seconds the line under it
   reads "Last pass at …: n connections drawn" (lavender dashed Curator lines appear, the camera does not move) or says why nothing was
   drawn ("no pair at or above 65 % … (best x %)", "fewer than two things on the map", "no map built yet"). Try it on AI Research
   too. **Send back:** both lines as they read, and whether the first lavender pairs are sensible.
3. **10** On Harbor Insights' Canvas select the 01-company-history chip (any source chip on another notebook), ask "When did the Austin
   move happen?" in the bar at the bottom. **Pass:** the answer chip lands beside it, joined by a line, and used only that source.
   **Review**: grade one answer Good; its review badge goes. The Contradictions insight exists, so a **red line** joins 01 and 02;
   click it: both claims in the inspector.
4. **5** Harbor Lights › Ask: `@curator which notebooks mention shipping credits?` **Pass:** chips reading "notebook · file" from both
   Harbor notebooks. Then a plain question in Harbor Insights: it cites only Harbor Insights.
5. **6** Settings › Agents › **Memory**: add "Patrick prefers short answers"; run `scripts/flights_smoke.sh <key>` again (nothing breaks);
   delete the memory.
6. **17** Terminal, with the smoke key: `curl -s -H "Authorization: Bearer <key>" -H "Content-Type: application/json" \
   -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"events_since","arguments":{}}}' http://127.0.0.1:8000/mcp`
   **Pass:** events of kinds source_added, question_asked, collected, approved … Same with `"name":"todays_digest"`: the brief's text.
   (This proves an outside agent can see what the agents did.)
7. **25** The bench from step 1: **Pass:** the header is green "Deep answer passes the bar"; deep answers no longer carry a
   "Where the sources disagree" section unless the disagreement is about the question (Q3, Q5, Q7 should have none; Q1 keeps
   63 vs 71), and Q6 (carriers of the Mountain and South regions) is written with its gap named, not refused. **Open blind sheet**:
   judge the 8 A/B pairs before opening the key. **Send back:** the report file, your 8 verdicts, the key.

## B. The model lab (3 minutes at the Mac, then unattended)

8. **33** Developer tools on (Settings › Diagnostics today; Settings › General after PR 11). Settings › Models gains a **Lab** segment.
9. **34–35** Lab: "Model under test" lists the models on this Mac (`name · family (maker)`, the current one "answering now"). "Ask the
   notebook questions too" on, Notebook = Harbor Insights, **Run the course**. A progress bar walks Speed test → Probe → Answer → Done
   while Ask in Harbor Lights still answers. At the end: a result card with the overall percent and a letter, six category rows, a
   Speed line; **Open report** is a Markdown file; the run sits under **Runs on this Mac**. **Send back:** the six percents, the overall
   and letter, the Speed line, any orange lines.
10. **37** Fast jobs (below Compare): "Judge on" = M2 · 16 GB. **Run fast jobs on …** with the answering model (about 2 minutes): a
    baseline row with routing n/24, follow-ups %, rewrites %, projected seconds, "x GB loaded: fits". **Run the decision head**: a
    "Decision head" row with "k unsure" and Passes/Below the bar with its check lines. If the caption says Apple Intelligence is on,
    pick **Apple Foundation Model** and **Run fast jobs** again: its own row, Passes/Below the bar, and the orange "counted as 1.5 GB"
    note. **Send back:** every row's line and verdict as it reads. This is the evidence for the fast layer; nothing in the app changes.
11. **37a** Still with Apple Foundation Model under test, **Run the course** (a few minutes): a result card with no **Use this model**
    button, orange lines on dropped passages and projected M2 seconds. **Compare two runs** (A = Gemma's, B = Apple's). **Send back:**
    the Notebook answers and Notebook boundary deltas, the speed line, the dropped-passages line.
12. **35a** Settings › Models › **Browse** (an orange line now says what Hugging Face answered, not just "can't be reached"; if it shows, **send back** its text): a shelf of cards with the Picks (Gemma 4 E4B first, "Answering"), each with maker · country,
    chips, size and a fit badge; **Only what fits this Mac** hides the red cards; with the internet, **More from Hugging Face** fills in
    below. **Send back:** the first card's badge and chips. Then **38**: Developer tools off; the Lab segment is gone, the runs are kept.

## C. Migration from the old app (8 minutes plus the move; the old app installed)

Your Swift app already holds a copy of the library, so first put it back to a first launch. Anything made only in the Swift app since
the first sitting goes with it: export it first if you care.

13. **39** Quit the old app. Settings › **Sync** › **Remove this Mac** › **Remove and delete library**. Quit and relaunch the Swift app.
    **Pass:** a sheet comes up by itself: "Your LocalBook library is on this Mac", the notebook and source counts, the first notebook
    names, the old version number, two buttons. If it says "No earlier LocalBook library found", click **Choose the folder…**, pick
    Library › Application Support › LocalBook, and **send back** that the entitlement did not take.
14. **40** **Not now**, quit, relaunch: no sheet. Sidebar › **Move my library here…** › **Migrate**. **Pass:** "Waking the LocalBook you
    had"; the old app's icon appears in the Dock with no window in front; within about a minute the sheet moves to "Moving your
    library": pages drift from one book into the other, the bar grows, the line names each notebook, "n of N notebooks here" counts
    up, notebooks appear in the sidebar as they finish. The window cannot be closed while it runs.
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

## Optional: Mac-to-Mac sync (10 minutes, a second Mac with the Swift app from the same commit)

25. **31–32** Hub: Settings › Sync › **Let a device pair with this one**. Companion: **Pair with a Mac…** › the hub › codes match ›
    **Codes match** on the hub. Companion: ask Harbor Insights "Who runs the Mountain region?" (quit the hub's app and ask again: still
    answers, "Mac not reachable, showing local copy"). Add a note and rename the notebook on the companion, **Sync Now**: both reach the
    hub. Rename back on the hub; Sync Now on the companion: renamed back. Companion › Collector: no Collector set up. **Send back:**
    anything that did not match, with the Mac it happened on.

## Fixtures

All present under `testdata/flights/`: `insights-notebook/`, `pages/`, `feeds/`, `mail/`, `research-bench.json`,
`scripts/flights_smoke.sh`, `scripts/flights_mailserver.py`. SITTING-2.md is kept for the step numbers quoted above.
