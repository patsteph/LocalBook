# Second sitting: everything not yet passed, in about 50 minutes (2026-12-03)

> Superseded 2026-12-08 by SITTING-3.md (the closing list); the step numbers there refer to this file.

The first sitting (SITTING.md) passed sections A, C, D and F steps 20–21 on 12/01–12/02, and the visuals close-out (its section E)
closed in its own thread (C4 explained, C6 15 of 15). This plan covers what is left, folds in the work that landed since (the new
sidebar, the Constellation explorer, the Canvas at the old depth, the menu bar item, deep answers), and drops what the first plan
checked twice. About 50 minutes at the Mac, plus two unattended runs (the research bench, the model lab), plus two optional parts.

**Before:** `git pull origin dev && git log --oneline -1` (expect the latest dev commit, at or after 0a5fb07, CI green), rebuild
in Xcode. Old app quit. Two Terminals, left running: `cd testdata/flights && python3 -m http.server 8765` and
`python3 scripts/flights_mailserver.py testdata/flights/mail`. Harbor Lights and Harbor Insights exist from the first sitting; if
Harbor Insights is gone, make it again from `testdata/flights/insights-notebook/` (five files, a minute). Everything below is the
Swift app. "Pill" means the strip along the top of the content pane: Ask · Sources · Studio · Notes · Insights · Canvas · More.

**Send back, in one message:** the step numbers that did not pass with one line each, plus the lines marked **send back**. Everything
else is taken as passed.

## 1. Start the unattended run, then the layout (4 minutes)

1. Settings › Diagnostics › **Research bench**: Harbor Insights preselected, **Run the bench**, leave it. It takes about 10 minutes
   on its own; you read it in step 23.
2. The sidebar: notebook sections fold, and one **Agents** group (Curator, Correspondent) folds and stays folded after a relaunch.
   The strip along the top (Ask · Sources · Studio …) picks the view; switch notebooks and the view stays. **More › People** shows
   People. Window › **Curator in New Window** opens the Curator in its own window.
3. Flip System Settings › Appearance to dark and back while looking at Ask, Studio, Insights and Canvas. **Send back:** any hard line,
   sharp corner or fixed-colour surface, with the pane it is in (the Constellation's dark sky is by design).

## 2. Agents reach the app (5 minutes)

4. Settings › **Agents**: "Listening on 127.0.0.1:8000". Under Agent keys type `smoke` in the **Name** field, tick **all_notebooks**,
   **Issue Key**, copy it. Terminal: `scripts/flights_smoke.sh <key>`. **Pass:** health JSON, a session id, tools/list naming
   `list_notebooks, list_sources, search_notebook, search_notebooks, ask_notebook …`, your notebooks, passages, `/v1/models`, a completion,
   and 401 for the bad key. **Send back:** the first line that is not that.
5. In Harbor Lights' Ask: `@curator which notebooks mention shipping credits?` **Pass:** chips reading "notebook · file" from both Harbor
   notebooks. Then a plain question in Harbor Insights: it cites only Harbor Insights.
6. Settings › Agents › **Memory**: add "Patrick prefers short answers"; re-run the smoke script (nothing breaks); delete the memory.

## 3. The one Insight left (2 minutes)

7. Harbor Insights › **Insights** pill › **Comparison**: the pickers list each source by title, with the file name after a dot when it
   differs (`… · 01-company-history.md`). Pick 01-company-history and 02-press-clipping, focus "numbers". **Pass:** employee count and
   founding year under "They differ on", in about 30 seconds.

## 4. Canvas and Constellation at the old depth (10 minutes)

8. Harbor Lights › **Canvas** pill (⌥⌘5). With no questions asked yet it says **No journey yet** and explains that each answer in Ask
   lands here as it finishes; if it does, go to Ask, ask two questions about the sources, come back: **Refresh · 2 new** (or
   **Build the map**). On AI Research (moved from the old app) with no journey: the Build menu (▾) › **Bring the journey from the LocalBook
   you had…** reads the old database (no old app needed; a folder picker if the entitlement did not take): "Brought n questions" and the
   map builds from them. **Build the map** (or **Refresh · n new**). **Pass:** cards arrive folded with kind icons and counts; double-click
   opens one; **Cards › Expand all**. Chips carry a coloured kind label and "i/n"; older chips are fainter; made-from lines are aqua
   curves that leave from the edge of a chip (none fan out of a folded card). On AI Research, ▾ › **Rebuild from scratch…** › Rebuild:
   the map comes back framed on its cards: titled blocks close together on a spiral, biggest in the middle, every title readable
   at that zoom, loose chips as coloured blocks on a ring around them, only the sources an answer used on the map; the minimap
   matches what you see. No beach ball at any point, with 500 things on the map: opening the Canvas, Refresh, scrolling, zooming.
   Scroll in past 50 %: the real cards and chips appear (only what is in view is built). Double-click a block: a card opens, lifts
   above its neighbours (shadow) and the camera flies in; it holds a few questions with the sources they used and what Studio
   made. Not one card of everything over a grid of sources, no scattered chips with long lines between them. **Send back:** the
   number of cards and whether their titles ring true. Rebuild again: the same map from the same journey.
8a. The map explores like the sky. **Pass:** drag the dotted floor to slide it (the floor has no edge); two-finger scroll slides;
    pinch, a mouse wheel or ⌘-scroll flies in and out around the pointer; W A S D and the arrows slide; + − 0 zoom; **F** (or the
    overview button) shows the whole map. Double-click a folded card: it opens and the camera flies into it; double-click again:
    it folds. Inspector (nothing selected) › **Cards** lists every card: click one to fly there. Select a card: the inspector lists
    what is in it with a fly-to and an open button each. The minimap bottom right shows the whole map with a box where you are;
    click anywhere on it to go there. The toolbar's buttons are icons with tooltips and nothing is cut off. Quit and relaunch: the
    map comes back where you left it. **Send back:** anything about the feel (scroll direction, speed) that is wrong.
8b. Settings › Sync must say this Mac holds its own library (if it says it is paired with a Mac that is no longer there, press **Forget the
    pairing, keep the library here** first: a paired companion runs no schedules). The inspector (nothing selected) now shows the pass's standing line (quiet seconds, last pass, why nothing was
    drawn) and **Run the away-time pass now**, which does the full pass without the wait: press it first. Then leave the Mac alone. Ten minutes of no mouse or keys (the app may be behind other windows, but open): on the maps that have two or more
    things, the strongest suggested pairs become lavender dashed **Curator** lines, at most four per map per pass, and the inspector
    (nothing selected) says "While you were away: n connections drawn". Half an hour away with a network: one gap (a question the
    notebook could not answer, else a loose question) gets a rose **Researched →** arrow to its nearest card-mate, captioned with
    what Wikipedia or arXiv said; its chip shows the same line with a lightbulb; selecting it offers "Read where it came from". One
    lookup per pass, then three hours' rest. **Pass:** the camera does not move when the lines appear; nothing stalls; Wi-Fi off
    during the half hour: the lavender lines still come, no rose line, no error anywhere. **Send back:** whether the first lavender
    pairs are sensible.
9. Drag a chip, then drag a card (its chips come along), at any zoom, in one go (zoomed out, a drag that starts on a block
   moves it; only the floor pans). **Pass:** the chip stays under the pointer the whole way, nothing else on the
   map shifts, no jump at the edge of the map. **Refresh** lays the whole map out again (your drags reset, by choice: the structure
   is always the spiral, never a row of new things under the old); the **Tidy up** button (words and icon, beside Refresh) does the same. Drag a chip's violet
   right-edge handle onto another chip: a thick violet line. Amber dots are suggestions; click one: joined.
10. On Harbor Insights' Canvas select the 01-company-history chip (on another notebook, any source chip), ask "When did the Austin move happen?" in the bar at the bottom. **Pass:** the answer chip
    lands beside it, joined by a line, and used only that source. **Review**: grade one answer Good; its review badge goes. The
    Contradictions insight exists, so a **red line** joins 01 and 02; click it: both claims in the inspector.
11. Time lens **7d** hides older threads and shows "−n"; **All** brings them back. Double-click a chip: a floating window with the real
    thing (a question shows its answer; a source reads); open four, a fifth closes the oldest; drag the title bar; **Esc** closes the
    top one. Select a chip, **Delete**: gone, and Refresh does not bring it back. Ask one more question in Ask and quit the app while
    its answer is still on screen; relaunch: the map opens where you left it and **Refresh · 1 new** adds that last question (it used
    to be lost). **Send back:** which of 8–11 did not happen, and anything that feels heavier than the old canvas.
12. Harbor Lights › **More › Constellation** (⌥⌘6). If empty it builds itself: a progress bar with a percent and a step beside it,
    no spinner. **Pass:** theme stars with rings of key-word stars and named things; the toolbar counts "N themes · M things · K key
    words · L links"; the sky turns slowly and follows light and dark. Click a theme: the camera flies to it, the inspector shows key
    words (click two › **Ask about 2** switches to the Ask view and asks the question; **Ask about this** on any star does the same), **Sources** with passage counts, **Connected themes**, **Named here**,
    and **Questions to explore** (four arrive; ↻ writes new ones). **Full view** flies home. Drag orbits all the way round; scroll flies
    in, through the middle and out the far side, back pulls out wide, the backdrop stays an even scatter; ⌥-drag slides; W A S D and
    the arrow keys move, Q and E rise and sink. **Journey** tab: recent questions with "n % sure", files read. **Send back:** the counts
    line and the four questions for one theme.

## 5. Collector and Curator (8 minutes; the http.server is up)

13. Harbor Lights › **More › Collector** (⌥⌘8) › **Setup** (the first segment; the pane opens on it until something is set up): name "Harbor watch", subject "Harbor Lights Coffee", intent "shipping
    policy and regional expansion", focus `shipping`, `Denver`, excluded `recipes`, approval **Mixed**, **Daily**. **Sources**: add
    `http://127.0.0.1:8765/pages/about.html` (**Pass:** lands under Feeds as `…/feeds/harbor-news.xml`) and
    `http://127.0.0.1:8765/pages/shipping.html` (Watched pages). Keywords `Harbor Lights Coffee`.
14. **Collect now**. **Pass:** History shows "N looked at · a added · q queued · s skipped" with the recipes item skipped; Denver and
    shipping items added or in the **Queue** with a percent and reasons ("Relevance … Trusted source … fresh"; "The model rates the
    fit n %" on anything in the 40–70 band); the keyword search adds what the web returns (offline: a problem line, nothing else
    breaks). **Approve** one: under Sources. **Dismiss** one with a reason: under "Decided lately". Change the price in
    `pages/shipping.html`, **Collect now**: one changed-page item. Run again with no edit: nothing new. **Send back:** the run lines.
15. **Research**: "cold brew coffee shelf life", **Deep research**, Start. **Pass:** the step rail runs live (a Reddit or Semantic Scholar line in orange is a note, not a failure) (Plan 3–5 sub-questions;
    Gather counts pages, then fit and quality percents; Check names disagreements or "no numbers or dates disagree"; a **Brief** with
    `###` sections and `[n]` citations matching the pages; Verify reports the citation check). **Keep as note** → under Notes. Then a
    quick **Web search** on "Harbor Lights Coffee Denver roastery": Plan and Gather only, done in under 30 s. (Offline: a problem line.)
    **Send back:** the Check line and the seconds the deep research took.
15a. A line like "Semantic Scholar is busy (too many requests); skipped this time" under a research job is a note, not a failure:
    the job still counts as done when it found pages. Nothing should ever say "Unexpected reply from the Mac".
16. Sidebar › **Curator** (⌥⌘7) › profile: name "Marlowe", voice **Executive brief**, switch one notebook OFF under "Notebooks the Curator reads", Save. **Brief** (⌥⌘B).
    **Pass:** that voice, today's added sources (the Collector's) with the point each makes, the questions asked, per notebook, the
    left-out notebook absent (the switch is absolute: Patterns, Devil's advocate, Notebook digests and `@curator` never read it either;
    its digest card says "Switched off in the Curator's profile"). **Devil's advocate** against "Harbor Lights should open more roasteries": opens with a Steelman, then
    the case against with citations. **Patterns**: a Harbor Lights ↔ Harbor Insights connection (the shipping credit) with both passages.
    **Save as note** on the brief: under Notes. `/brief`, `/research <topic>` and `/collect` in the Ask field open the right pane.
17. (What this checks: an outside agent such as Claude Code, holding an agent key, can read what happened in LocalBook through the
    MCP server's `events_since` tool and the Curator's digests through `todays_digest`; the Collector, Correspondent and Curator write
    those events, so this is the proof that the agents' work is visible from outside the app.) Terminal, with the smoke key: `curl -s -H "Authorization: Bearer <key>" -H "Content-Type: application/json" \
    -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"events_since","arguments":{}}}' http://127.0.0.1:8000/mcp`
    **Pass:** events of kinds source_added, question_asked, collected, approved … Same with `"name":"todays_digest"`: the brief's text.

## 6. The Correspondent (6 minutes; the mail server is up)

18. Sidebar › **Correspondent** (⌥⌘9) › **Inboxes** › **Your mail setup**: **IMAP account** › **Add an inbox**: `you@example.com`, IMAP
    `127.0.0.1` port `1143` (shown as 1143, no comma) TLS off, any password; SMTP `127.0.0.1` port `1025` TLS off; both toggles on; no-match forwards go to the
    waiting list. **Test**: "Signed in; 5 unread messages waiting". **Add**.
19. **Check mail now** (⌥⇧⌘M or `/mail`). **History**: "5 looked at · … · 1 forward added · … queued". **Pass**, by message (the server's
    Terminal prints each move): `02-forward` lands in **Harbor Insights** as "Shipping policy: free over $40 from December" and a reply
    `.eml` appears in `testdata/flights/mail/outbox/` ("Got it — ingested into Harbor Insights as source …"); `01-newsletter` (Denver
    roastery) is a Harbor Lights source or **Waiting** with "best match: Harbor Lights"; `05-newsletter-unrelated` (Knit Notes) is
    Waiting with a low percent, never a source; `03-personal` is moved to LocalBook/Personal on the server and nowhere in the app;
    `04-receipt` is marked read and left. **Check mail now** again: "0 looked at". **Send back:** the History line and where 01 and 05 went.
20. **Waiting**: on Knit Notes pick Harbor Lights › **Approve**: a source there, card gone. **Journal**: the preview names today's sources
    and questions; **Send now**: a second `.eml` in `mail/outbox/`. Afterwards Ctrl-C the server and delete `mail/outbox/` (git-ignored).
    Optional (3 minutes, only with a Mail.app account): **Mail on this Mac** › Add an inbox › `~/Library/Mail` › Test › Add › Check now,
    then forward yourself a message with `#harbor-lights` in the subject and check again. **Send back:** the Test line.

## 7. The People profiler (5 minutes; the http.server is up)

21. Harbor Insights › **More › People** (⌥⌘0) › **Setup**: team "Harbor leadership", **Coaching notebook** on, **Weekly**. **Team › Add a
    person**: Rosa Alvarez, CEO, Harbor Lights Coffee, tag `founder`, Personal site `http://127.0.0.1:8765/pages/rosa-alvarez.html`,
    first note "Grade 12 equivalent; runs three roasteries", **Add**. Select her › **Read pages**. **Pass:** the header walks Reading… /
    Summing up… / Adding… / Writing coaching insights…; **Overview** has About, three Experience lines, Skills, Coaching insights;
    **Activity** shows Personal site with a frequency word and four items; Harbor Insights › Sources has **Profile: Rosa Alvarez** and
    **Coaching notes: Rosa Alvarez**; Ask "What does Rosa Alvarez write about?" cites the profile. **Send back:** the frequency word.
22. **Coaching**: add a Strength "Delegates regions well" and a goal "Open Denver on time"; the goal's status menu works. In a text
    editor change `rosa-alvarez.html`: "Founder and CEO of" → "Executive Chair of", "Portland, Oregon" → "Denver, Colorado"; **Read
    pages** again. **Pass:** **Changes** lists a role and/or location change; Sources still has ONE Profile: Rosa Alvarez; the note is in
    the Coaching insights' summary. **Send back:** the Changes lines. Optional (your own account): Setup › LinkedIn **Sign in…**, then
    Read pages on a person with your LinkedIn address; **send back** whether role and posts came through.

## 8. Deep answers and the bench (6 minutes; the bench from step 1 is done by now)

23. Harbor Insights (NOT Harbor Lights: the planted disagreements live only in Harbor Insights), Ask: `/deep How many employees does Harbor Lights have, and when was it founded?` **Pass:** a step rail (Plan →
    Gather → Check → Write → Verify) with the running step pulsing; Check names 63 vs 71 and 2014 vs 2015; the answer has `###`
    sections and **Where the sources disagree** with both figures cited; Verify ends "every citation checked" or "n citations dropped".
    About a minute. Click a `[n]`: the passage opens. **Send back:** the Check lines and the Verify line.
24. Ask plainly "What is the night-shift wellness program?" **Pass:** three follow-up buttons within seconds; **Go deeper** beside Copy.
    Ask "What happens when a shipment is late, and who handles the credit?" **Pass:** both halves in one answer (5 percent credit, two
    days; regional manager and Marcus Lindqvist). `/deep What does the notebook say about the company's espresso machine suppliers?`
    **Pass:** Gather lines say "nothing in this notebook", a one-line refusal, no invented suppliers.
25. Settings › Diagnostics › **Research bench** (the Notebook picker must read Harbor Insights; it no longer falls back to the notebook on screen, and says so in orange when that notebook is missing): **Pass:** the header is green "Deep answer passes the bar"; the table shows plain vs
    deep. **Open blind sheet**: judge the 8 A/B pairs before opening the key. **Send back:** the summary rows, your 8 verdicts, the key.

## 9. The lock, FileVault and the menu bar item (8 minutes)

26. Settings › **Security** › **Lock** on, "Lock again after" **1 minute**, **Lock now**. **Pass:** a lock screen covers the window, the
    Touch ID sheet appears; cancel, **Unlock**, Touch ID. ⌘Q and reopen: locked from the first frame. Away a minute: locked again.
    **Encryption at rest**: **send back** which line you got (green FileVault on / orange with a button / grey "could not ask").
27. Close the window (⌘W). **Pass:** the menu bar shows LocalBook's own glyph (three notebooks, monochrome, right in light and dark).
    Click it: a small window with "LocalBook", one status line and a coloured dot; rows **Models**, **Sync**, **Agents**, **Keeping**;
    "n waiting for your approval" if the Correspondent or Collector queued anything (click it: the window opens on that pane).
    **Send back:** the four rows as they read.
28. In the item's **Ask** field: `What is the harbor lights handbook about?`, Return. **Pass:** the window opens on Harbor Lights with the
    answer streaming; the item's line says "Answering in “Harbor Lights”…" with a blue dot. From another notebook, ask again from the
    item: it goes to that notebook. Copy `https://en.wikipedia.org/wiki/Lighthouse`, click the item, **Paste**: "Pasting…", then the page
    is in the current notebook's sources.
29. Switch to Safari or Notes, press **⌃⌥N**: a floating panel over that app, LocalBook stays behind; type `Menu bar note from Safari`,
    choose Harbor Lights, Return: "Saved to “Harbor Lights”", the panel closes; the note is under Notes. **⌃⌥L**, a question, Return:
    LocalBook comes forward with the answer. Settings › Security › the "from any app" switch off: the keys do nothing; back on.
30. Click **Record** in the item: the glyph becomes a waveform with the clock, the line says "Recording 0:05"; say a few words; **Stop**:
    the window opens on Meetings with the write-up, the glyph returns. **Check Mail** / **Collect** / **Profiles** / **Sync** sit above
    the footer; **Open LocalBook** (⌘O), Settings, the lock and Quit are in the footer. With the lock on, lock LocalBook and click the
    item: only the header, "The agents keep working behind the lock", **Unlock**, Open and Quit; ⌃⌥L opens the lock screen.
    **Send back:** anything the old tray told you that the item still does not. Set the lock to "only at launch" afterwards if you prefer.

## 10. The model lab (3 minutes at the Mac, then one unattended run of about 5 minutes)

33. Settings › **Diagnostics**: scroll to the bottom. **Pass:** a **Developer tools** switch, off. Settings › **Models**: four segments
    (Locker · Browse · Evaluator · Hardware), no Lab. Switch Developer tools on, back to Models. **Pass:** a fifth segment, **Lab**.
34. **Lab**: "Model under test" lists only models on this Mac, each as `name · family (maker)`, the current one marked "answering now".
    "Ask the notebook questions too" on, Notebook = Harbor Insights, Questions "8 · built-in (Harbor Insights)". **Run the course**.
    **Pass:** a progress bar whose line walks Speed test → Probe: numbered-5 … boundary-refusal → Answer: each of the 8 questions →
    Done. While it runs, ask Harbor Lights something in the Ask bar: it still answers (the lab's note says questions go to the model
    under test). Do not switch models in the Locker during the run.
35. When it ends: a result card headed `model · family` with the overall percent and a letter on the right; six category rows
    (Notebook answers, Instruction following, Structured output, Quick follow-up, Needle in prose, Notebook boundary), a Speed line,
    seconds per notebook answer. **Open report**: a Markdown file with every probe's output and every answer. The run is now the
    first row under **Runs on this Mac**. **Send back:** the six category percents, the overall and letter, the Speed line, and any
    orange "problem" lines.
35a. Settings › Models › **Browse**: a shelf of cards, not a list. With no internet (on the plane): the **Picks** shelf is there
    anyway (Gemma 4 E4B first, "Answering"; then E2B, Phi-4 mini, Llama 3.2 3B, SmolLM3 3B, Mistral 7B), each card with the name,
    `maker · country`, a line on what it is for, chips (Answers / Sees pictures / Quick jobs), the weights' size and a green/orange/red
    fit badge; the only orange line reads "Hugging Face can't be reached…", never an error code. **Only what fits this Mac** hides the
    red cards. With the internet: **More from Hugging Face** fills in below the picks, only models this build can load, with a count of
    the ones found and not shown. Search `gguf`: nothing or only MLX repositories. **Send back:** the first card's badge and chips, and
    the orange line if any.
36. Only if a second model is already on this Mac (Browse needs the internet): pick it under "Model under test", **Run the course**
    again. **Pass:** Settings › Models › Locker still shows the first model as "Answering" afterwards (the lab never switches models);
    **Compare two runs** appears with A = the first run and B = the new one, a table with B − A coloured green/red, a one-line verdict;
    **Open the comparison** writes a file with the answers side by side, question by question; **Use this model** on the result card
    switches the answer model (then switch back in the Locker). **Send back:** the comparison table as it reads.
37. **Fast jobs** (same Lab page, below Compare): "Judge on" = **M2 · 16 GB**. With the model marked "answering now" selected, **Run
    fast jobs on …** (about 2 minutes: 24 routing lines, 3 follow-up cases, 3 rewrites). **Pass:** a row "Answer model alone · Gemma
    (Google) · the baseline" with routing n/24, follow-ups %, rewrites %, seconds projected onto the M2, and "x GB loaded: fits".
    **Run the decision head** (seconds, nothing loads). **Pass:** a row "Decision head" with routing n/24, "k unsure", a time in
    hundredths of a second, and a green **Passes the bar** or orange **Below the bar** with the check lines under it (✓/✗).
    Pick **Apple Foundation Model · Apple on-device (Apple) · on this Mac, nothing to load** under "Model under test" (it is in the
    list only when the caption says Apple Intelligence is on) and **Run fast jobs on Apple Foundation Model** (about a minute). **Pass:** a row "Apple Foundation Model · Apple on-device (Apple) · beside the answer model"
    with routing n/24, follow-ups %, rewrites %, "x GB loaded: fits", its own Passes/Below the bar and check lines, and the
    orange note that its memory is counted as 1.5 GB, not measured. Gemma stays "Answering" in the Locker throughout.
37a. Still with Apple Foundation Model under test and "Ask the notebook questions too" on, **Run the course** (a few minutes;
    Gemma stays loaded, Ask still works). **Pass:** a result card "Apple Foundation Model · Apple on-device (Apple)" with the six
    categories and Speed; no **Use this model** button (Apple's model cannot be the answer model); orange lines saying how many
    questions had passages dropped for Apple's 4,096-token window and the projected seconds per answer on M2 · 16 GB. Then
    **Compare two runs** with A = Gemma's run from step 35 and B = Apple's: **Send back:** the Notebook answers and Notebook
    boundary deltas, the speed line, and the dropped-passages line. No loss on those two categories is the bar for Apple
    answering anything itself. If
    Phi-4-mini or another model is on this Mac, select it and **Run fast jobs on …** too. **Open report**: the Markdown has "The bar"
    and a verdict per set-up. **Send back:** every row's line and verdict as it reads. This is the evidence; nothing in the app
    changed either way.
38. Switch Developer tools off in Diagnostics. **Pass:** the Lab segment is gone from Models; the runs are kept for next time.

## Optional: Mac-to-Mac sync (10 minutes, a second Mac with the Swift app from the same commit)

31. Hub (this Mac): Settings › **Sync** says "Not paired: this Mac holds its own library" and that it runs the agents' schedules;
    **Let a device pair with this one**. Companion: **Pair with a Mac…** › the hub › codes match › **Codes match** on the hub. **Pass:**
    the companion's sheet closes within a minute, the hub lists it with a laptop icon, the companion says "Paired with" the hub and that
    the paired Mac runs the schedules.
32. Companion: ask Harbor Insights "Who runs the Mountain region?" (answers; quit the hub's app and ask again: still answers, status
    "Mac not reachable, showing local copy"). Add a note "Written on the companion", rename the notebook "Harbor Insights 2", **Sync
    Now**: both reach the hub within one sync. Rename back on the hub; Sync Now on the companion: renamed back. Companion › Collector:
    no Collector set up (configs stay where they were made). **Send back:** anything that did not match, with the Mac it happened on.

## Optional: migration from the old app (8 minutes plus the move itself; needs the old app installed)

Added 2026-12-03 (5281b10). This is the one-click path a real user gets: the Swift app finds the old library by itself, asks, wakes the
old app in the background, moves everything under a progress picture, then shows What's New. Your Swift app already holds a copy of the
library, so first put it back to a first launch.

39. Quit the old app. In the Swift app, Settings › **Sync** › **Remove this Mac** › **Remove and delete library** (the move brings it all
    back; anything made only in the Swift app since the first sitting goes with it, so export it first if you care). Quit and relaunch
    the Swift app. **Pass:** a sheet comes up by itself: "Your LocalBook library is on this Mac", the notebook and source counts, the first
    notebook names, the old version number, two buttons. If instead it says "No earlier LocalBook library found", click **Choose the
    folder…**, pick Library › Application Support › LocalBook, and **send back** that the entitlement did not take.
40. **Not now**, quit, relaunch: no sheet. Sidebar › **Move my library here…**: the same sheet. **Migrate**. **Pass:** "Waking the LocalBook
    you had"; the old app's icon appears in the Dock with no window in front; within about a minute the sheet moves to "Moving your
    library": pages drift from the left book into the right one, the bar grows, the line names each notebook and its chunks, "n of N
    notebooks here" counts up, and notebooks appear in the sidebar as they finish. The window cannot be closed while it runs.
41. **Pass at the end:** "Everything is here" with counts for notebooks, sources, passages, texts, notes, Studio items, agent keys and
    seconds; the agent-key count matches the old app's Settings › Companions › Agent keys, and Settings › **Agents** in the Swift app lists
    them. **See what's new**: three groups (new, changed, not here yet). **Done**. Help › **What's New in LocalBook** opens it again.
42. Ask Harbor Lights a question: it answers from the moved copy. Sidebar › **Move my library here…** › **Migrate** once more: a quick pass,
    every notebook "up to date", Done within a minute. **Send back:** how long the first move took, the counts, and whether the picture
    ever stuttered or the fans came on.
43. Everything else came over: the Done screen's rows show Collectors, People set-ups, mail senders routed, "Curator profile", memories,
    findings and highlights, and videos matching what the old app had; **Collector** for a notebook that had one shows its feeds and
    keywords; **Curator** shows the old name and personality; Insights › **Findings** lists the old findings and highlights; Studio shows
    the old videos and plays one; the Canvas of a notebook with an old journey has its questions without any menu action (the Canvas ▾
    menu has no "bring the journey" item any more); Settings › **Sync** lists your iPhone under paired devices. If the old app watched
    folders, the Done screen lists them to add again under File › Watch Folder…. If the old app had a preferred notebook, the window
    opened on it. **Added 2026-12-08:** the Done screen also counts visuals, "briefing styles of yours", "Voice profile" (or "No voice
    profile to bring"), blocked senders, weekly bundles and routing rules, matching the old app. Studio of a notebook that had
    visuals shows them and opens one as the picture it was; Studio › **Make Briefing** › **Style** lists your old custom skills marked
    "· yours" above the built-in ones (Summary, Deep Dive, FAQ…); Insights › **Writing** › Style › **My voice** shows "From your voice
    profile… in the LocalBook you had"; Correspondent › **Inboxes** › **Senders** lists the blocked senders ("Blocked") and the weekly
    ones ("Weekly, Monday 8:00") from the old app, and the ⋯ menu on a waiting item can block or bundle a sender.
44. The phone: the Done screen says "Your iPhone needs one tap to follow" and this Mac is listening. On the iPhone, Settings › Mac ›
    **Pair with a Mac**, pick this Mac: the code appears on both screens; **Codes match** on the Done screen. **Pass:** the phone syncs
    from the Swift Mac within a minute, with the same notebooks. Quit the old app.
45. Pairing with the old app on this Mac: after the move, Settings › **Sync** no longer says "Paired with" the old LocalBook and the
    subtitle never says "Mac not reachable, showing local copy" once the old app is quit; the sidebar's Sync button is gone. Pair with the
    old app once more (its Sync › Let a device pair), then Settings › Sync › **Forget the pairing, keep the library here** › confirm:
    the pairing goes, every notebook stays and still answers.

## Also in this folder

STYLES-SITTING.md and DIRECTION-SITTING.md are the visuals thread's own sittings (Whiteboard, Sketch and Photo themes); run them when
that thread asks. Fixtures used above, all present: `insights-notebook/` (five files), `pages/` (about, shipping, denver, recipes,
rosa-alvarez), `feeds/`, `mail/` (five `.eml`), `research-bench.json`, `scripts/flights_smoke.sh`, `scripts/flights_mailserver.py`.
