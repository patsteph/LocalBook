# iPhone 3.0.0 (5) sitting: sample notebook, download notice, privacy link (about 15 minutes)

The checklist is section 4 of `ios/LocalBookLab/TESTFLIGHT.md`; this file is the same list for the testing folder.
**Before:** `git pull origin dev && git log --oneline -1` (expect the merge of the iPhone 3.0.0 PR, CI green), then
`cd ios/LocalBookLab && xcodegen generate`, scheme LocalBook. **Send back, in one message:** the step numbers that did
not pass with one line each.

## A. Fresh phone (delete the app first, or use the Simulator)

1. Welcome screen shows "Find my Mac", "No Mac nearby? Try a sample notebook" and a Privacy policy link.
2. Tap the sample button. **Pass:** the download notice appears once (search model about 530 MB, answer model about
   5 GB). Continue → the tabs open on Ask, notebook "Welcome to LocalBook".
3. The ready bar shows, in turn: the search model download, "Indexing your library: n of n passages", the answer model
   download. A question typed early is queued and sent when ready.
4. Ask "When does Harbor Lights open on Saturdays?" **Pass:** 8:00 am to 5:00 pm, source from the café guide.
5. Ask "How do I pair this phone with my Mac?" **Pass:** the five steps, source from the pairing guide.
6. Ask "What is the capital of France?" **Pass:** the notebook's "nothing about that here" line, no sources.
7. Notebooks tab: the sample is listed with its four sources (magnifier); the Sync section says "Pair with your Mac";
   pull to refresh does nothing and shows no error.
8. Settings: "Pair with your Mac" under Your Mac; Privacy policy and Support open in Safari; "Remove the sample
   notebook" under Sample notebook; About shows version 3.0.0.
9. Studio: make a quiz from the sample. **Pass:** questions about the café or the app.
10. Remove the sample (swipe left on it, or Settings). **Pass:** Notebooks is empty; quit and relaunch → the welcome
    screen is back WITHOUT the sample button. Kill and relaunch again: no download notice either.
11. Pair with the Mac from the welcome screen as before; sync; ask in a real notebook.

## B. Update path (your phone, which has a library)

12. Install over the previous build. **Pass:** no welcome screen, no sample notebook, no download notice; Settings ›
    Privacy has the two links; About shows 3.0.0.
13. Settings › Remove this Mac and delete the library → the welcome screen returns and offers the sample (the library
    was deleted by choice, the sample was not removed on its own). Pair again afterwards.
