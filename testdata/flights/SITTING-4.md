# Sitting 4: the work after 3.0.0 (7) — health, recordings, pictures, phone scans (2026-12-21)

About 30 minutes at the Mac, most of it waiting on the model, plus 5 minutes on the phone. Everything is on PR 31
(branch `claude/project-thread-oj7ne5` → dev; build number 8). **Before:** `git pull origin dev && git log --oneline -1`
(expect the merge of PR 31, CI green on e83dad0), rebuild in Xcode as a sandboxed build. Test files: `testdata/flights/pictures/`
(a 3-page PDF, a 3-slide deck and a Word note that share three pictures: a revenue bar chart, a memo that is a block of
text, a floor plan; and `harbor-talk.txt`, a short talk). **Make the recording once** in Terminal:
`say -o ~/Desktop/harbor-talk.m4a --file-format=m4af -f testdata/flights/pictures/harbor-talk.txt`
**Send back, in one message:** the step numbers that did not pass with one line each, plus the lines marked **send back**.

## A. Pairing words and the health light (5 minutes)

1. Open the app on a Mac that has a library and no pairing. **Pass:** nothing under the notebook name once models are
   loaded (while a model loads it says so, e.g. "Loading the answer model…"); no "Not paired" anywhere; the toolbar's
   right-hand device icon shows "App and device pairing" on hover and opens a menu (pair an iPhone or another Mac, follow
   another Mac's library, Sync settings).
2. Lower-left dot: **green**, hover "Healthy". Click it: the popover lists the checks (library, passages, models, disk,
   phone link, backups…) with a dot each, and **Open Health**. **Send back:** any check that is not green and its line.
3. Make it unhappy: Settings › Security, turn backups off (or point them at a folder that no longer exists) and wait up to
   two minutes, or click **Check Again** in Settings › Library › Health. **Pass:** the dot turns orange/yellow and its
   hover names the backup problem first; fix it and the dot returns to green within two minutes.
4. Settings › General › **About**: version reads 3.0.0 (8), **What's New…** opens the sheet (recordings, pictures and
   health under "New"; "Not here yet" has two items). **Check for Updates** opens TestFlight (a TestFlight build) or says
   "You have the latest version" / opens the App Store (a store build). On a Debug build it does the App Store lookup.
5. The first launch of this build on a Mac with a library shows What's New **once**; quit and relaunch: it does not.

## B. Health section and repairs (5 minutes)

6. Settings › Library › **Health**: every check listed with its detail; **Save Report…** writes
   `health-<date>.json` to the Diagnostics folder and shows it in Finder. **Send back:** the JSON (or its `checks`
   lines).
7. Drop any text file on a notebook while **the search model is still loading** right after launch (or run Settings ›
   Library › Health right after a migration): the "Passages waiting for a vector" check shows a count and **Re-embed
   now**; click it. **Pass:** the count goes to zero and the sidebar dot's hover drops the "Indexing…" line.
8. Add the same PDF twice to one notebook (two drops of `harbor-annual-review-fy24.pdf`). Check Again. **Pass:** "Duplicate
   sources: 1" with **Remove duplicates**; click it, the Sources pane shows one copy, the oldest.

## C. Recordings as sources (5 minutes plus the transcription)

9. Drop `harbor-talk.m4a` on Harbor Lights. **Pass:** the strip at the bottom reads "Transcribing harbor-talk.m4a…",
   shows a **percentage** that climbs and a **Stop** button; the bar fills. When done the source appears with kind
   "audio"; open it: the text opens with `[0:00]`, and names Rosa Alvarez, Mountain at three hundred and ten thousand,
   Austin's thirty four seats. Ask "Which region passed South for the first time?" → Mountain, citing harbor-talk.m4a.
10. Drop it again and click **Stop** at about 30 %. **Pass:** the strip turns orange with "Stopped." and no half source
    is left in the Sources pane.
11. Watched folder: Settings › Library › Watched folders › Add Folder…, pick a folder holding a copy of `harbor-talk.m4a`,
    **Scan Now**. **Pass:** the recording becomes a source of that notebook (the status line names it while it
    transcribes), the file itself is untouched. Remove the folder from watching afterwards.

## D. Pictures inside documents (10 minutes, the model does the waiting)

12. Drop `harbor-annual-review-fy24.pdf` on a fresh notebook "Harbor Pictures". The text goes in as before. Then, within
    a minute, the Sources pane's line under the source reads "Looking for pictures…" → "Reading picture 1 of 3…" →
    "Describing picture 1 of 3…" and ends with "… · 3 pictures" in the detail line. **Pass:** three picture passages.
    **Send back:** what Settings › Library › Pictures in documents said while it ran, and whether the answer model
    "cannot look at pictures" line was shown (it should not be on this Mac).
13. Ask in Harbor Pictures: "What was Mountain's wholesale revenue in FY2024?" **Pass:** 310 (thousand dollars), citing
    the PDF; the passage shown starts with "=== VISUAL CONTENT ===" and "Page 1: [CHART]". The number is in the chart
    only; the page text says just that Mountain overtook South.
14. Ask: "When is the roaster offline for the burner service?" **Pass:** Friday 22 March 6 pm to Monday 25 March 6 am,
    from "Page 2: [TEXT IN IMAGE]" (the memo picture was read with OCR, not the model: Diagnostics' soak trace has a
    "pictures:" line with "1 described, 1 read" or similar). **Send back:** that trace line.
15. Ask: "What does the Austin floor plan show?" **Pass:** an answer mentioning the bar/espresso area, the roastery
    window and seating for 34, from "Page 3: [IMAGE]".
16. Drop `fy24-board-deck.pptx` and `operations-note-march-2024.docx` on the same notebook. **Pass:** the deck ends with
    "2 pictures" labelled Slide 2 and Slide 3 (open a passage via a question: "Slide 2: [CHART]"); the Word note ends with
    "2 pictures" labelled Picture 1 and Picture 2.
17. While a picture pass is running (drop the PDF on another notebook to start one), ask any question in Harbor Lights.
    **Pass:** the answer streams at its usual speed; the picture line pauses and continues after the answer.
18. Right-click the PDF in the Sources pane › **Describe Pictures Again**. **Pass:** the count drops and returns to 3.
    Settings › Library › Pictures in documents › **Describe Pictures in All Sources**: "Every source has been looked at."
    (or "n sources queued." on a library with older PDFs, which then run one after another).

## D2. A link as a source (2 minutes)

18a. In Harbor Lights' Ask field paste `https://en.wikipedia.org/wiki/Lighthouse` and nothing else. **Pass:** the send
    button becomes a link icon (hover "Add this page as a source"); Return adds the page (the strip at the bottom
    reads "Reading en.wikipedia.org…") and the field is empty. A sentence that contains a link still asks.
18b. Type `/link`, Return (empty): the Add a web page sheet opens. Escape. Type `/link ` then paste two addresses
    separated by a space, Return: both are added. Sources pane: the **+** menu lists Add Files…, Add Web Page…, Find
    Sources on the Web…, Watch a Folder…; on an empty notebook the pane says files or a link can be dropped.

## D3. People sign-ins and Collector chips (3 minutes)

18c. People › Setup: the Sign-ins list reads LinkedIn, X / Twitter, Instagram, Reddit (optional). **Sign in…** on
    LinkedIn with email and password: within two seconds the window's header turns green "Signed in. You can press
    Done."; press Done: the row reads "Signed in" at once, the red "LinkedIn: sign in first" line in the pane header is
    gone and the profiles that waited on it are being read. The window's note about passkeys is there. Add a person
    with a Bluesky address (`https://bsky.app/profile/…`): read without any sign-in.
18d. Collector › Setup: focus areas and keywords read as whole phrases in their bubbles, wrapping onto new lines.

## E. Phone scans (5 minutes, iPhone, same build of the iPhone app)

19. Notes › new note: the camera button reads **Scan** (document viewfinder icon). Tap it: the system scanner finds the
    page edges; scan **two pages** (any two printed pages, or the memo and the chart on the Mac's screen), Save.
    **Pass:** "2 pages scanned; the first is attached", the text has "--- Page 1 ---" and "--- Page 2 ---" with the words
    of each, the title defaults to "Scan <date>". Save the note.
20. On the Mac after the next sync: the note is in the notebook's Notes with the first page as its picture and both
    pages' text. Ask a question answered by page 2's text. **Pass:** it cites the note.

## F. Send back

- Steps that did not pass, one line each, and the **send back** lines (2, 6, 12, 14).
- Any wording in the health popover, the About row or What's New that reads wrong.
