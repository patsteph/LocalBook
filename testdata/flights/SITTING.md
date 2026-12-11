# Flights 1–9, research pipeline + visuals close-out: one sitting (2026-11-27, section L added 2026-11-28)

About 100 minutes at the Mac, plus two unattended runs (and the research bench, unattended, in section L), plus an optional 10 minutes with a second Mac (section K). Everything below is in the Swift Mac app unless it says "old app". Section L first: it moved the furniture.

**Before:** `git pull origin dev && git log --oneline -1` (expect the latest dev commit, at or after be884fc, CI green), rebuild the
Mac app in Xcode. Test files: `testdata/flights/` (this folder) and `testdata/phase3/`. Old app quit unless a step says otherwise
(both apps listen on port 8000). With the old app quit, the sidebar's status dot is orange, "Mac not reachable", and the window subtitle says "showing local copy": that is the expected state while this Mac is still paired to the old app, and everything in the sitting works from the local copy. When the old app is running, the status goes green within a few seconds even if this Mac's network address changed since pairing (the app looks the old app up again by its device id). For section G, a second Terminal: `cd testdata/flights && python3 -m http.server 8765`, left running.
For section H, a third Terminal: `python3 scripts/flights_mailserver.py testdata/flights/mail` (a throwaway IMAP + SMTP server on this Mac), left running.

Steps below that say "Sidebar › Studio / Insights / Canvas / Constellation / Collector / People" now mean the pill of that name along the top of the content pane, for the selected notebook.

## A. Unattended first (10 minutes of clicks, then walk away)

1. **Visuals close-out, old app's half** (old app running): `scripts/old_app_closeout.sh <AI Research notebook id>`.
   Writes the C4 fixture, then draws the old app's 15. Quit the old app when it finishes.
2. **Visuals close-out, Swift half**: Settings › Library › Studio visuals: FLUX.2 Klein 4B, Best: two passes, critic ON.
   Settings › Diagnostics › Visual golden set › AI Research › Draw the 15 (start after step 1 finishes). Critic OFF afterwards.
3. **Insights notebook**: New notebook "Harbor Insights", drop the five files from `testdata/flights/insights-notebook/` on it.
   Then Insights (sidebar) › pick Harbor Insights › **Timeline**, then **Knowledge graph**, then **Contradictions**, then **Topics**,
   one after another (each is a minute or two; the pane shows progress). Meanwhile do section B.

## B. Flight 1: agents reach the app (8 minutes)

4. Settings › **Agents**: status says listening on 127.0.0.1:8000. **Issue a key** named "smoke" (all notebooks ticked); copy it.
   **Send back:** nothing unless the status is not "listening".
5. Terminal: `scripts/flights_smoke.sh <key>`. **Pass:** health JSON; initialize returns a session id; tools/list names
   `list_notebooks, list_sources, search_notebook, search_notebooks, ask_notebook, …`; list_notebooks shows your notebooks;
   search_notebook returns passages; `/v1/models` lists the answer model; the completion answers; the bad key gets 401.
   **Send back:** the first line that is not that.
6. Claude Code (optional, 1 minute): paste the command from the key's row (`claude mcp add …`), ask Claude "list my LocalBook
   notebooks". Settings › Agents › **Calls** shows the call. The Jocasta/Claude Desktop `.mcpb` bridge needs no change: same port, same tools.
7. In Ask, type `@curator which notebooks mention shipping credits?` **Pass:** an answer with chips that read "notebook · file"
   from more than one notebook (Harbor Lights and Harbor Insights both have the 5 percent credit). Then ask a plain question in
   Harbor Insights: it must cite only that notebook.
8. Settings › Agents › **Memory**: Add "Patrick prefers short answers", then in Terminal re-run the smoke script and check nothing broke;
   delete the memory. Browser extension (optional): the old extension against the Swift app: its popup must show your notebooks
   and a capture of any page must land in the notebook you choose (same `/browser/*` routes, same pinned id).

## C. Flight 2: own your data (8 minutes)

9. Settings › **Security** › Choose… a folder on the Desktop. **Create a recovery phrase**, Copy, paste into a note somewhere,
   "I wrote it down". **Back up now.** **Pass:** `LocalBook-<Mac>-<stamp>.lbbackup` in the folder, status line with the file count.
10. Rename a notebook and add one note. In Settings › Security › In the folder › **Restore…** on that archive (opens with this Mac's key,
    no phrase asked) › Restore at next launch › **Quit now**. Reopen. **Pass:** the rename and the note are gone; the Security tab's
    first line says "Restored on …"; a `Restore-replaced-<stamp>` folder sits beside the library (Settings › Library › Show in Finder).
11. **Forget** the phrase; **Use a phrase I already have…** with the copied words (accepted), then once more with one word changed
    (refused with the checksum line).
12. (Optional.) **Open a backup…** › `testdata/flights/old-app-sample.lbbackup`. It asks for the phrase; paste the one in `old-app-sample.phrase.txt`.
    **Pass:** "2 files … made … on golden-device" and the line that it is from the old app and cannot be restored here (no Restore button).
    Why it matters: a backup made by the old app opens with its recovery phrase, so a tester (or you, on a new Mac) can read what is
    in an old archive and is told plainly that it is not one this app restores, instead of a cryptic failure. Skip it if you have no old archives.
13. Studio › **Audio overview** on Harbor Lights: pick two American voices (Nova and Adam), 2 segments. **Video**: narrator Lily.
    **Pass:** those voices on the result. Settings › General: turn **Keep the tone even across models** off, ask a question, on, ask again;
    both answers stay inside the notebook.

## D. Flight 3: Insights (10 minutes, the four from step 3 should be done)

Expected times on the five-file Harbor Insights notebook, from 12/01: Timeline and Topics under 30 s, Knowledge graph about a minute,
Contradictions one to two minutes (it lists every claim, then judges the look-alike pairs eight at a time), Perspectives about a minute,
Comparison about 30 s. Each one is a single model call per 10 passages, so a 300-passage notebook takes about 30 times longer than this one.

14. **Timeline**: events in order 2014 → Mar 2015 → Jun 2017 → 2019 → Q4 2021 → Aug 2022 → Feb 2023 → … → Q2 2024, each with its file;
    undated ones (if any) last. **Knowledge graph**: Rosa Alvarez the biggest dot; click it: Harbor Lights Coffee, Portland, Austin,
    Denver, Daniel Okafor, Priya Raman among the connections, with a relation phrase on the strongest.
15. **Contradictions**: the counts line, then the pairs. **Pass:** 63 vs 71 employees and 2014 vs 2015 founding are listed (high or
    medium); if 25 vs 40 percent growth is listed it is low or explained as different measures. Dismiss one, open another insight, come
    back: it stays dismissed. **Topics**: 3 to 4 named groups (history, shipping, region, wellness) with keyword chips; make Topics again:
    the same groups.
16. **Comparison**: 01-company-history vs 02-press-clipping, focus "numbers". **Pass:** employee count and founding year under
    "They differ on". **Perspectives**: topic "company growth". **Pass:** Agreed (Austin move, subscription) and Contested (headcount) filled,
    one card per source that speaks to it.
17. Ask Harbor Insights "Who runs the Mountain region?"; under the answer, **Keep as finding**. Insights › **Findings**: it is there;
    star it, add tags "people, mountain". **Writing assistant** (⌥⌘W): paste the shipping policy's first paragraph, Expand + Email,
    notebook as reference, Write, **Save as note**. **Pass:** the note under Notes.

## E. Visuals close-out judging (5 minutes, when step 2 has finished)

18. **C4**: Settings › Diagnostics › Ingestion diff › Open the fixture's folder… › `~/LocalBook/testdata/phase3/notebook` › Compare now ›
    Open report. **Send back:** the identical rate and the first three differences.
19. **C6**: Visual golden set › Show in Finder, ⌥-drag the `visual-golden-<number>` folder to the Desktop, then
    `python3 scripts/visual_golden_blind.py ~/Desktop/visual-golden-<number> ~/Documents/visual-golden`, open `blind.html`,
    pick Left / Tie / Right for the 15, Reveal. Glance at the Swift index.html: 13–15 have a painted backdrop with crisp text; critic lines sane.
    **Send back:** the Reveal summary line (bar 12 of 15), one word on the backdrops, any critic line that looks wrong.

## F. Flight 4: Canvas and Constellation (8 minutes; Harbor Insights has questions from D by now)

20. Ask Harbor Insights two more questions, one it cannot answer ("What is the Denver roastery's square footage?"). Sidebar › **Canvas**
    (⌥⌘5) › **Build the map**. **Pass:** a chip per question with the answer's first lines and a source count; a chip per source an
    answer used (none for a file nobody asked about); the quiz or finding from D; cards gathering related questions with a model-given
    title; the square-footage question wears the orange badge and is under **Gaps**; thin lines from sources to questions; dotted
    suggestions between related chips. The status line reads "N things on the map · M cards · …".
21. Drag a chip, drag a card (its chips move with it), **Build the map** again: both stay put. **Tidy up**: re-arranged. Shift-click two
    chips › **Connect these two**: a solid line. Select the 01-company-history chip and ask "When did the Austin move happen?" in the
    bar at the bottom. **Pass:** the answer chip lands beside it joined by a line, and the answer used only that source.
22. **Review**: Show the answer, grade one Good; the chip loses its review badge. Insights › Contradictions already exists, so the map
    shows a **red line** between 01 and 02; click it: the two claims in the inspector. **Send back:** any of 20–22 that did not happen.
23. Sidebar › **Constellation** (⌥⌘6) (the knowledge graph from step 3 feeds it; otherwise **Build the constellation**). **Pass:** coloured
    stars in 3 to 5 clusters, the biggest star of each at its centre with its name; drag to orbit, scroll to zoom; click Rosa Alvarez:
    "Connected to" lists Harbor Lights Coffee, Portland, Austin … and "Named in" lists files; **Source** › 02-press-clipping keeps only
    its stars; the legend's cluster counts add up to the stars line. **Send back:** a screenshot if it looks wrong, one word if fine.

## G. Flight 5: Curator and Collector (12 minutes; the http.server from "Before" is running)

24. Sidebar › **Collector** (⌥⌘8) with Harbor Lights selected › **Setup**: name "Harbor watch", subject "Harbor Lights Coffee", intent
    "shipping policy and regional expansion", focus areas `shipping`, `Denver`, excluded topics `recipes`, approval **Mixed**, collect
    **Daily**. › **Sources**: add `http://127.0.0.1:8765/pages/about.html` (**Pass:** it lands under Feeds as `…/feeds/harbor-news.xml`,
    not under Watched pages), add `http://127.0.0.1:8765/pages/shipping.html` (under Watched pages). Keywords: `Harbor Lights Coffee`.
25. **Collect now**. **Pass:** History shows one run "N looked at · a added · q queued · s skipped" with the recipes item among the skipped;
    the Denver roastery and shipping policy items are either added as sources (Sources pane of Harbor Lights) or in the **Queue** with a
    percent and reasons like "Relevance … Trusted source … fresh"; the keyword search adds whatever Hacker News / Reddit / Wikipedia return
    (offline: a problem line, nothing else breaks). **Approve** one queued item: it appears under Sources. **Dismiss** another with a reason:
    it shows under "Decided lately". Edit `pages/shipping.html` in a text editor (change the price), **Collect now** again: one changed-page item.
    Without an edit, a third run collects nothing new. **Send back:** the run lines and anything that did not match.
26. **Research**: "Harbor Lights Coffee Denver roastery", Web search, **Start**. **Pass:** the job shows progress then "done" with a count
    and results in the Queue with percents. Then **Deep dive** on "cold brew coffee shelf life". **Pass:** a few summarized results with a
    quality percent each (needs the internet; offline, a plain problem line).
27. Sidebar › **Curator** (⌥⌘7) › profile button: name "Marlowe", voice **Executive brief**, leave out one notebook, Save. **Brief** (or ⌥⌘B).
    **Pass:** a piece in that voice naming today's added sources (the Collector's), the questions asked and the Studio items, per notebook,
    the left-out notebook absent. **Week**: a seven-day look-back. **Patterns**: at least one connection Harbor Lights ↔ Harbor Insights
    (the shipping credit) with both passages and a percent. **Devil's advocate** against "Harbor Lights should open more roasteries":
    an argument that cites notebooks. **Digest** of Harbor Insights. **Save as note** on the brief: under Notes. **Useful** / **Dismiss** stick.
28. Terminal, with the smoke key from step 4: `curl -s -H "Authorization: Bearer <key>" -H "Content-Type: application/json" \
    -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"events_since","arguments":{}}}' http://127.0.0.1:8000/mcp`
    **Pass:** JSON events of kinds source_added, question_asked, collected, approved … Same with `"name":"todays_digest"`: the brief's text.
    `/brief`, `/research <topic>` and `/collect` in the Ask field open the right pane and run.

## H. Flight 6: the Correspondent (10 minutes; the mail server from "Before" is running; Harbor Lights and Harbor Insights exist)

29. Sidebar › **Correspondent** (⌥⌘9) › **Inboxes** › **Your mail setup**: **IMAP account** (the profile setting; Mail on this Mac is the
    other) › **Add an inbox**: email `you@example.com`, IMAP host `127.0.0.1`,
    port `1143`, **TLS off**, any app password; SMTP host `127.0.0.1`, port `1025`, **TLS off**. Both toggles on, "Forwards with no match go to"
    the waiting list. **Test**. **Pass:** "Signed in; 5 unread messages waiting". **Add**. (The server accepts any user and password;
    the real thing wants TLS on and port 993 / 465, and refuses a plain connection to anything but this Mac.)
30. **Check mail now** (or ⌥⇧⌘M, or `/mail`). The status line walks through Opening, Looking, Reading, Sorting, Adding. **History**: one run
    "5 looked at · … · 1 forward added · … queued". **Pass**, message by message (the server's Terminal prints each move):
    `02-forward` (Fwd: shipping policy `#harbor-insights`) lands in **Harbor Insights** as a source titled "Shipping policy: free over $40 from
    December", and a confirmation reply appears as `testdata/flights/mail/outbox/<stamp>.eml` reading "Got it — ingested into Harbor Insights
    as source …"; `01-newsletter` (Denver roastery) is either a new source of Harbor Lights or under **Waiting** with a percent and "best match:
    Harbor Lights" (the 75 percent line decides); `05-newsletter-unrelated` (Knit Notes) is under **Waiting** with a low percent, never a source;
    `03-personal` (Rosa's lunch) is **moved to LocalBook/Personal** on the server and nowhere in the app; `04-receipt` is marked read and left.
    The server's Terminal shows `03-personal.eml -> LocalBook/Personal`, `flags of 04-receipt.eml -> ['\\Seen']`, and the forward deleted
    (`-> [Gmail]/Trash` is only for Gmail; here it is flagged Deleted and expunged). **Check mail now** again: "0 looked at", nothing twice.
31. **Waiting**: on the Knit Notes card pick Harbor Lights in the Notebook picker › **Approve**: it becomes a source there, and the card goes.
    **Dismiss** the other (if any). The approval teaches the Correspondent: that sender now leans 25 percent toward Harbor Lights next time.
32. **Journal**: the preview "This week's letter" names today's sources (the forward, the Collector's) and the questions asked; **Send now**.
    **Pass:** a second `.eml` in `mail/outbox/` with the letter as text and HTML. (The timer sends it on its own once a week, mornings only,
    when something happened; empty weeks send nothing.)
33. **Mail on this Mac** (optional, 3 minutes, only if Mail.app has an account on this Mac): **Your mail setup** › **Mail on this Mac** › **Add an inbox** ›
    **Choose Mail folder…** › `~/Library/Mail` › if the orange line asks for it, **Open Full Disk Access settings**, tick LocalBook, come back
    › pick an inbox › **Test**: "Mail's index opens; the inbox is at message N" › **Add**, then **Check now** on that row. The first run looks
    only at mail that arrives after you added it (nothing old is read), so forward yourself one message with `#harbor-lights` in the subject
    and check again; macOS asks once to let LocalBook control Mail. **Send back:** the Test line and whether the forward landed.
    Delete that inbox afterwards (trash icon) if you do not want it polling every 8 hours.

**Send back:** the History run line from 30, which of 01 / 05 landed where, and any of 29–33 that did not happen. Ctrl-C the mail server
and delete `testdata/flights/mail/outbox/` when done (it is git-ignored).

## I. Flight 7: the People profiler (8 minutes; the http.server from "Before" is running)

34. Sidebar › **People** (⌥⌘0), notebook picker **Harbor Insights** › **Setup**: team name "Harbor leadership", **Coaching notebook** on,
    read **Weekly**. › **Team** › **Add a person**: Rosa Alvarez, role CEO, company Harbor Lights Coffee, tags `founder`, Personal site
    `http://127.0.0.1:8765/pages/rosa-alvarez.html`, first note "Grade 12 equivalent; runs three roasteries", **Add**. Select her ›
    **Read pages**. **Pass:** the header walks Reading… / Reading what… / Summing up… / Adding… / Writing coaching insights…; **Overview**
    shows About, three Experience lines, Skills and Coaching insights (strengths at least, an overall summary); **Activity** shows Personal
    site with a frequency word (the four posts are two to six weeks apart) and four items under Lately; **Pages** shows a green read with
    the fields it filled. Harbor Insights › Sources now has **Profile: Rosa Alvarez** and **Coaching notes: Rosa Alvarez**. Ask Harbor
    Insights "What does Rosa Alvarez write about?" **Pass:** the answer cites the profile. **Send back:** the Activity frequency word.
35. **Coaching**: add a note (Strength) "Delegates regions well" and a goal "Open Denver on time"; both appear, the goal's status menu
    works. **Changes** is empty (first read is the baseline). In a text editor change `rosa-alvarez.html`: "Founder and CEO of" →
    "Executive Chair of" and "Portland, Oregon" → "Denver, Colorado"; **Read pages** again. **Pass:** Changes lists a role and/or location
    change (the model reads the page, so send back the lines); Sources still has ONE Profile: Rosa Alvarez (replaced, not doubled);
    the note shows under Coaching and in the Coaching insights' summary. GitHub (optional, needs the internet): Edit… › GitHub
    `https://github.com/torvalds` › Read pages: repositories under Activity.
36. **Sign-ins** (optional, your own account): **Setup** › LinkedIn **Sign in…**, sign in, **Done**: the row says Signed in. Edit… a
    person with your own LinkedIn address › **Read pages**. **Send back:** whether role, experience and posts came through, or the
    error line. **Sign out** afterwards if you like; the cookies live only in LocalBook's own store on this Mac.

## J. Flight 8: the lock, encryption at rest, the menu bar (6 minutes)

37. Settings › **Security** › **Lock**: turn on "Ask for Touch ID or my password to open LocalBook", "Lock again after" **1 minute**.
    **Lock now**. **Pass:** the window is covered by a lock screen (nothing readable behind it), the Touch ID sheet appears; cancel it,
    press **Unlock**, use Touch ID. Quit (⌘Q) and reopen LocalBook: locked from the first frame, Touch ID opens it. Switch to another
    app for a minute and come back: locked again. Set "only at launch" afterwards if you prefer.
38. **Encryption at rest**: **Pass:** a green "FileVault is on" line (or an orange line with a System Settings button if it is off; or a
    grey "could not ask the system" line, which is the sandbox refusing `fdesetup`, so **send back** which one you got).
39. **While the window is closed**: "Keep LocalBook in the menu bar" on (default). Close the window (⌘W). **Pass:** a book icon in the
    menu bar; its menu shows the status line and **Check Mail Now** / **Collect Now** / **Read Profiles Now**; with the mail server from
    "Before" still up, **Check Mail Now** makes the server's Terminal print a poll (the window is closed the whole time); **Open LocalBook**
    brings the window back. Turn on **Open LocalBook when I log in**: System Settings › General › Login Items lists LocalBook (macOS may
    ask you to allow it there first). Turn it off again if you do not want it.

## K. Flight 9: Mac-to-Mac sync (optional, 10 minutes, needs a second Mac with the Swift app built from the same commit)

40. On this Mac (the one with the notebooks, "the hub"): Settings › **Sync**: the first section says "Not paired: this Mac holds its own
    library"; **Agent schedules** says this Mac runs them. **Let a device pair with this one**. On the second Mac ("the companion"), a
    fresh Swift app (or Settings › Sync › Remove this Mac… first): **Pair with a Mac…** › choose the hub (or type its address) › the codes
    match › **Codes match** on the hub. **Pass:** the companion's sheet closes within a minute with the first notebook, the rest keeps
    copying; the hub's paired-devices list shows the companion with a laptop icon; the companion's Settings › Sync says "Paired with"
    the hub and **Agent schedules** says the paired Mac runs them, with the toggle off.
41. On the companion: open Harbor Insights, ask "Who runs the Mountain region?" **Pass:** an answer with citations, nothing waits on the hub
    (quit the hub's app and ask again: still answers; the sidebar says "Mac not reachable, showing local copy"). Reopen the hub's app.
42. On the companion: add a note "Written on the companion" in Harbor Insights, rename the notebook "Harbor Insights 2", **Sync Now**.
    On the hub: **Pass:** the note is in Harbor Insights 2's sources and the notebook is renamed, within one sync (the hub's Settings ›
    Sync › Sync Now, or wait for the clock). Rename it back on the hub; on the companion, Sync Now: **Pass:** renamed back.
43. Schedules: on the companion, Sidebar › **Collector** › Harbor Insights shows no Collector set up (agent configs stay on the Mac that
    made them; what they bring in syncs as sources), and nothing runs on the companion's clock. Settings › Sync: turn **Run the agents'
    schedules on this Mac too** on and back off; the line under it changes each way. **Send back:** anything that did not match, with the
    Mac it happened on.

## L. Research pipeline and the agents' upgrades (15 minutes at the Mac, plus one unattended bench run; Harbor Insights exists from D)

44. **Deep answer.** In Harbor Insights, Ask: `/deep How many employees does Harbor Lights have, and when was it founded?` **Pass:** a step
    rail appears under the question (Plan → Gather → Check → Write → Verify) with the running step pulsing; under Plan the sub-questions,
    under Gather one line per sub-question with a passage count, under Check a warning line naming 63 vs 71 and 2014 vs 2015; the answer
    streams in with `###` sections and a **Where the sources disagree** part that gives both figures with citations; Verify ends with a line
    like "every citation checked" or "n citations dropped"; the status line starts "Deep answer ·" and names the disagreements. Expect
    about a minute. Then click a `[n]`: the passage opens. **Send back:** the Check lines and the Verify line.
45. **Go deeper, follow-ups, two-part questions.** Ask plainly "What is the night-shift wellness program?" **Pass:** three follow-up
    question buttons appear under the answer within a few seconds; a **Go deeper** button sits beside Copy; clicking it runs step 44's
    pipeline on the same question. Ask "What happens when a shipment is late, and who handles the credit?" **Pass:** a plain answer that
    covers both halves (5 percent credit, two days; regional manager and Marcus Lindqvist) in one go.
46. **Boundary.** `/deep What does the notebook say about the company's espresso machine suppliers?` **Pass:** the rail shows Gather lines
    "nothing in this notebook" and the one-line refusal, no sources, no invented suppliers.
47. **Research bench (unattended, about 10 minutes).** Settings › Diagnostics › **Research bench**: notebook Harbor Insights is
    preselected (8 built-in questions); **Run the bench**, walk away. **Pass:** the header turns green "Deep answer passes the bar" (deep wins
    or ties every question, catches both planted disagreements, never answers outside the notebook); the table shows plain vs deep for
    composite, fact coverage, citation accuracy, disagreements caught, unsupported claims, time. **Open blind sheet**: judge each of the 8
    A/B pairs (A, B or tie) before opening the key file beside it. **Send back:** the summary rows, your 8 blind verdicts, and the key.
48. **Research agent.** Sidebar › **Collector** › Research, Harbor Lights selected: "cold brew coffee shelf life", **Deep research**, Start.
    **Pass:** the job card shows the step rail live: Plan lists 3–5 sub-questions; Gather counts pages as each search lands, then
    "reading n of m pages…", then fit and quality percents appear on the pages one by one; Check names disagreements or "no numbers or dates
    disagree"; a **Brief** streams in with `###` sections, citations `[n]` that match the numbered pages, "Still open" and "Worth adding";
    Verify reports the citation check. **Keep as note** → under Notes of Harbor Lights as "Research: cold brew…"; the pages wait in the
    Queue with percents. Then a quick **Web search** on "Harbor Lights Coffee Denver roastery": Plan and Gather only, Check/Write/Verify
    shown as skipped, done in under 30 s. (Offline: a problem line, nothing else breaks.) **Send back:** the Check line and how long the
    deep research took (the rail shows seconds when done).
49. **The other agents, one check each.** Curator › **Devil's advocate** against "Harbor Lights should open more roasteries": the piece now
    opens with a **Steelman**, then the case against built on passages found by the risk/downside searches, a "Where the sources disagree"
    part if any, and citations. **Brief**: the per-notebook sections quote the point a new source makes, not only its title. `@curator who
    manages the Denver cafe partnership` from Harbor Lights: the best passage first whatever its notebook. Collector › **Collect now** on
    Harbor Lights (http.server running): an item in the Queue whose reasons include "The model rates the fit n %: …" if any item was in the
    40–70 % band; two feed stories with the same headline appear once. Dismiss an item, run again: a later item on the same topic carries
    "About a topic you turned down before: …". Correspondent › Check Mail Now (mail server running): a newsletter whose digest match was
    below the line but whose words sit in one notebook routes with a reason ending "… best passages are in <notebook>". People › Read now
    on Rosa: coaching insights all point at something the pages or notes say (an event "person_insights_checked" appears in `events_since`
    only if some were dropped). Studio › Briefing on Harbor Insights: status shows "Planning the sections…" first and the `##` headings
    follow one shape; Flashcards: no card carries a figure the notes do not hold. **Send back:** anything that did not match.

## L. Flight 11: the sidebar and the notebook's views (3 minutes; do this first, it changes where everything is)

44. The sidebar shows your notebooks (sections fold) and one **Agents** group with Curator and Correspondent; click the group's
    header: it folds and stays folded after a relaunch. **Pass:** nothing else is in the sidebar.
45. Select Harbor Lights. Along the top of the content: **Ask · Sources · Studio · Notes · Insights · Canvas · More**. Click Studio,
    then select Harbor Insights in the sidebar. **Pass:** you are still in Studio, now for Harbor Insights (the title changes, no
    notebook picker anywhere in the pane). ⌥⌘4 shows Insights; **More** › People shows People, and "People" appears as a pill while
    it is on screen. The toolbar's Sources button toggles between Sources and Ask.
46. Window › **Curator in New Window**: the Curator opens in its own window; the main window keeps its notebook. **Pass**, then
    close it. Look over the window in light and in dark (System Settings › Appearance): **send back** any hard line or fixed-color
    surface you still see, with the pane it is in.

## M. Flight 12: the Constellation and the Canvas at the old app's depth (10 minutes; Harbor Lights has sources and questions from A–D)

47. Harbor Lights › **Constellation** (⌥⌘6). If the sky is empty it builds itself (three or more sources; the toolbar shows a
    progress bar with a percent that moves through "Finding the themes…", "Finding the people, places and things…" and
    "Placing the stars…", no spinner). **Pass:** big stars are the
    notebook's themes, each with a tight ring of small key-word stars and named people/places/things on wider rings; the toolbar
    counts "N themes · M things · K key words · L links"; the sky turns slowly; lines join themes that share key words. Flip
    System Settings › Appearance: the sky follows light and dark. Click a theme star: the camera flies to it, the rest dims, the
    inspector shows passages/sources/connected themes, the **key words** (click two, then **Ask about 2** → the Ask pane opens
    with "Tell me about X and how it relates to Y"), **Sources** with passage counts (click one → the source window), **Connected
    themes**, **Named here** chips, and **Questions to explore** (four arrive from the model; ↻ writes new ones; click one → asks
    it). **Full view** flies home. Explore: drag orbits all the way round; scroll (or pinch) flies in, keeps going
    through the middle of the sky and out the far side, and scroll back pulls out to a wide view (the backdrop dots stay an
    even scatter the whole way); ⌥-drag slides; arrow keys or W A S D move, Q and E rise and sink. Click a named thing: its connections, sources, "In theme …". The **Journey** tab (nothing
    picked): your recent questions with "n % sure", sources read and file chips; "Explored most" lists files. Insights (⌥⌘4) no
    longer offers Topics or Knowledge graph. **Send back:** the counts line and the four questions for one theme.
48. Harbor Lights › **Canvas** (⌥⌘5), **Build the map** (or Refresh; the button says "Refresh · n new" when the journey has
    things not yet on the map). **Pass:** cards arrive **folded**, each saying what it holds with coloured kind icons and counts;
    double-click a card (or ▸) to open it; **Cards › Expand all**. Chips carry a coloured kind label (Question slate, Podcast
    green, Quiz amber, Document blue, Source slate…) and "i/n" for their place in the card; older chips are fainter; made-from
    lines are aqua with arrows; a line you draw is thick violet. Hover a chip's violet right-edge **handle**, drag it onto another
    chip: a violet line. Amber **dots** on a chip are suggestions; hover for the partner and score, click one: joined. Time lens
    **7d** hides older threads and shows "−n"; **All** brings them back; the minimap (bottom right) shows the whole map and the
    view; drag in it to look around; pinch zooms; ⤢ fits. **Double-click a chip**: a floating window with the real thing (a
    podcast chip plays; a quiz runs; a source reads; a question shows its answer and "Ask again on the map"); open four, a fifth
    closes the oldest; drag the title bar, the corner resizes, **Esc** closes the top one. Right-click a question › **Perspectives
    on this…**: a window asks each source and shows consensus and contested (not kept as an insight). Select a chip, press
    **Delete**: gone (Refresh does not bring an existing thread back; a new one still arrives). Quit and relaunch: the map opens
    where you left it, at the same zoom. **Send back:** which of these did not happen, and anything that felt heavier than the old
    canvas.

## N. Flight 13: the menu bar item (6 minutes; Harbor Lights exists; the mail server from "Before" may be up)

49. Close the window (⌘W). **Pass:** the menu bar shows LocalBook's own glyph (the fan of three notebooks, monochrome, right
    in light and dark), not a book symbol. Click it: a small window, not a menu: "LocalBook" with one line under it ("Ready", or
    what is running) and a coloured dot at the right (green ready, blue busy, orange attention, grey getting ready or locked);
    rows for **Models** (the answer model's name and state, search, the image model), **Sync** (last synced, paired devices),
    **Agents** (Collector next run, mail last checked, profiles) and **Keeping** (last backup, the local API with its key count);
    "n waiting for your approval" when the Correspondent or Collector queued something (click it: the window opens on that
    pane). **Send back:** the four rows as they read.
50. In the item's **Ask** field type `What is the harbor lights handbook about?` and press Return. **Pass:** the window opens on
    Harbor Lights with the question in its own conversation and the answer streaming; while it streams the item's line says
    "Answering in “Harbor Lights”…" and the dot is blue. Open another notebook, then ask again from the item: it goes to that
    notebook, never the other one.
51. Switch to Safari or Notes. Press **⌃⌥N**. **Pass:** a floating panel appears over the app you were in, LocalBook does not
    come forward; type `Menu bar note from Safari` (⌥Return makes a new line), choose Harbor Lights in the picker, Return:
    "Saved to “Harbor Lights”", the panel closes itself; in LocalBook › Notes the note is there with that title. Press **⌃⌥L**,
    type a question, Return: LocalBook comes forward with the answer. **Esc** closes the panel. Settings › Security › turn the
    "from any app" switch off: the keys do nothing; turn it back on.
52. Copy a web address (e.g. `https://en.wikipedia.org/wiki/Lighthouse`) in Safari, click the item, **Paste**. **Pass:** the button
    says "Pasting…", the line says "Adding to the notebook…", and the page arrives in the current notebook's sources.
53. Click **Record** in the item. **Pass:** the menu bar glyph becomes a waveform with the clock counting, the line says "Recording
    0:05"; say a few words; click **Stop 0:nn**: the window opens on Meetings showing the write-up, the glyph returns to the fan.
    **Check Mail** / **Collect** / **Profiles** / **Sync** sit above the footer and are greyed until that agent is set up;
    **Open LocalBook** (⌘O), the gear (Settings), the lock (when the lock is on) and the power symbol (Quit) are in the footer.
54. With the lock on (section J), lock LocalBook and click the item. **Pass:** only the header, "The agents keep working behind
    the lock", **Unlock**, Open and Quit; ⌃⌥L opens the lock screen instead of the panel. **Send back:** anything the old tray
    told you that the item still does not.

## What to send back, in one message

The step numbers that did not pass with what you saw (one line each), the C4 rate and three differences, the C6 Reveal line,
the Collector run lines (25), the Correspondent run line (30), the Activity frequency word and the Changes lines (34, 35), the FileVault line (38), the menu bar rows (49), the deep answer's Check and Verify lines (44), the research bench summary rows, blind verdicts and key (47), the deep research's Check line and time (48), the Constellation counts and questions and the Canvas misses (section M), and section K's lines if you ran it. Everything else is taken as passed.
