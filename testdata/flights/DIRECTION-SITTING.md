# "Ask, then adjust": one short sitting (2026-12-01)

About 12 minutes in the Swift Mac app. **Before:** `git pull origin dev && git log --oneline -1` (expect the latest dev commit, CI green), rebuild in Xcode. Old app quit.

## A. First screen (2 minutes)

1. New notebook "Fresh" (⌘N). Select it. **Expect:** no strip along the top; the notebook's name large in the middle, one box under it, three chips to try, a quiet "Sources" link. No blue Show Sources link, no Sources button in the toolbar (top right is New Note, then Sync). Nothing else.
2. Click Sources. **Expect:** the strip appears (seven pills: Ask, Sources, Studio, Notes, Insights, Canvas, Constellation; no More) and the Sources pane shows. Drop two files from `testdata/phase3/` on the notebook. Click Ask. **Expect:** back to the one box (still no strip, nothing asked yet).
3. Type a question, Return. **Expect:** the layout changes to the conversation with the composer at the bottom and the strip above; the answer streams. Switch to another notebook and back. **Expect:** Fresh keeps the conversation layout.
   **Send back:** anything that flickers or any control showing on the first screen besides the box, the chips and Sources.

## B. Sidebar (1 minute)

4. **Expect:** two groups, **Notebooks** (your sections folded inside it, each still folding on its own) and **Agents** (Curator, Correspondent, Collector, People, Meetings). Fold Notebooks, quit, relaunch: still folded. Click Meetings, then Collector, then People. **Expect:** each opens for the notebook you had selected, the row stays highlighted, the window title stays the notebook's name. ⌥⌘3 (Show Meetings) does the same.

## C. Studio sheets (4 minutes)

5. Studio › Visual. **Expect:** the sheet is the subject field, one line under it, Cancel and Make Visual. Nothing else. Leave the subject empty, Make.
6. On the finished picture: **Draw as** (other forms), the look menu (Drawn and Painted sections), **More Detail**, Share, Copy Image. Pick a look, say Editorial. Click More Detail. **Expect:** the sheet opens straight into the making screen with no click, and a second, deeper visual lands in the list beside the first, already in Editorial (the look you last chose is the new default).
7. Studio › Quiz, Flashcards, Audio Overview, Video Explainer: open each sheet, Cancel. **Expect:** subject + Make only; the line under the subject says what will be made (ten questions, fifteen cards, five-minute conversation, six slides). Make one quiz. **Expect:** ten questions.
8. Settings › General. **Expect:** Read aloud, then **Studio voices** (two hosts and the video narrator). No Answer length, no tone toggle. The Ask bar's answer-length menu (the lines icon left of the field) still works.
   **Send back:** the number of questions in the quiz, and whether More Detail's picture came out deeper than the first.

## D. Menus, Settings, Insights, Collector (3 minutes)

9. Menu bar. **Expect:** Notebook, Studio, Agents and no Record or Insights menu. Notebook holds Start Meeting Recording and Voice Note at the bottom; Studio holds an **Insight** submenu (Timeline, Contradictions, Comparison, Perspectives) and Writing Assistant; no greyed-out Image, Canvas, Constellation, Keep Local or Sync Everywhere. Help › Keyboard Shortcuts (⌘/) shows the same grouping.
10. Insights pane. **Expect:** four cards (Timeline, Contradictions, Comparison, Perspectives); no Knowledge graph, no Topics (the Constellation is their home). An old graph or topics insight in the list still opens.
11. Settings › Library › Studio visuals. **Expect:** no Picture quality picker; the image model picker and the critic toggle remain. Maintenance: no "rewrite summaries" toggle.
12. Collector › the notebook's settings › How it decides. **Expect:** Approval and Collect only, one line of explanation; no steppers, no slider.
   **Send back:** anything you miss from the removed controls.

## E. Quick note (1 minute, added 2026-12-03)

13. Top right: **New Note** (next to Sync). Click it. **Expect:** the note sheet, with a notebook menu at the top right of the sheet showing the selected notebook. Pick another notebook, type a line, Save. **Expect:** the note lands in the notebook you picked (check its Notes view). ⇧⌘N still opens a note in the selected notebook's Notes view as before.
