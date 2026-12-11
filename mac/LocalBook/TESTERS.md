# LocalBook for Mac: tester notes

Thank you for testing. LocalBook keeps notebooks of your documents, notes and recordings and answers questions from
them with models that run **on your Mac**. Nothing leaves the machine except model downloads from Hugging Face
(once) and anything you ask the research agents to look up on the web.

## What you need

- A Mac with Apple silicon and **macOS 26 (Tahoe)** or later. 16 GB of memory or more; with 8 GB the app runs but
  picks smaller models and is slow.
- Roughly 10 to 15 GB of free disk for the models, and a network connection for the first launch.

## Install

1. Download `LocalBook-<version>-<build>.zip` from the GitHub release and double-click it. Drag **LocalBook.app**
   to /Applications.
2. Open it. The first time, macOS says it checked the app and asks you to confirm; click **Open**. The build is
   signed and notarized by Apple, so there is nothing to allow in System Settings. If you see "damaged" or
   "cannot be opened", the download is incomplete: delete it and download again.
3. **First launch downloads the models** (answer model, search model, speaker and speech models, and the picture
   model on Macs with enough memory). This is automatic and shown in the window and the menu bar item; how long it
   takes depends on your connection (several gigabytes). You can make notebooks and add sources while it runs; answers
   start when the answer model is in.
4. Updating: quit LocalBook, replace the app in /Applications with the new one, open it. Your library stays.

## If you used the earlier LocalBook (the one with the browser window)

LocalBook finds its library on first launch and offers **Migrate**. Say yes: notebooks, sources, notes, Studio
items, agents, keys and settings all come over, and "What's New" shows what changed. Leave the old app installed
until you are happy; the new one never writes to its files. Quit the old app before you let Claude or another
agent connect, since both answer on the same local port.

## Please try

- Make a notebook, drop in a few PDFs, Word files or web pages, ask questions; check the citations.
- Studio: a Briefing, a Quiz, an Audio overview and a Visual from the same notebook.
- Record a short meeting (menu bar item, or the Notebook menu).
- Settings › Sync to pair an iPhone or a second Mac if you have one.
- Quit and reopen: your chats, notebooks and settings should be exactly as you left them.

## Reporting a problem

Say what you did, what you expected, and what happened; a screenshot helps. If the app froze or crashed:

- Settings › General › turn on **Developer tools**, then Settings › **Diagnostics › Logs › Show in Finder** and
  attach the trace file.
- For a crash, attach the newest `LocalBook-*.ips` from Console.app › Crash Reports.
- Your Mac's model and memory (Apple menu › About This Mac).

Send it to stephensuc@gmail.com or open an issue on the GitHub repository.

## Known limits in this build

- No automatic update check yet; new builds are announced as GitHub releases.
- Audio and video files dropped as sources are not transcribed yet (meetings and dictation are).
- Figures inside PDFs and slides are not described yet; their text is read.
- The picture model for visual backdrops is skipped on Macs without the memory for it; visuals are still drawn, without a painted backdrop.
