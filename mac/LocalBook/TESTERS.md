# LocalBook for Mac: tester notes

Thank you for testing. LocalBook keeps notebooks of your documents, notes and recordings and answers questions from
them with models that run **on your Mac**. Nothing leaves the machine except model downloads from Hugging Face
(once) and anything you ask the research agents to look up on the web.

## What you need

- A Mac with Apple silicon and **macOS 26 (Tahoe)** or later. 16 GB of memory or more; with 8 GB the app runs but
  picks smaller models and is slow.
- Roughly 10 to 15 GB of free disk for the models, and a network connection for the first launch.

## Install

1. Install **TestFlight** from the Mac App Store and open the invitation email on your Mac (or redeem the code in
   TestFlight). Click **Install**.
2. Open LocalBook from TestFlight or /Applications.
3. **First launch downloads the models** (answer model, search model, speaker and speech models, and the picture
   model on Macs with enough memory). This is automatic and shown in the window and the menu bar item; how long it
   takes depends on your connection (several gigabytes). You can make notebooks and add sources while it runs; answers
   start when the answer model is in.
4. Updating: TestFlight installs new builds by itself (it tells you in a notification). Your library stays.

## Browser extension (optional)

LocalBook Companion saves pages, selections and videos into a notebook from Chrome, Dia, Arc, Edge, Brave, Zen or
Firefox, summarizes the page on screen and asks a notebook. It is the same in every browser: the icon opens it, a button
pins it at the side. Get it from the GitHub release `extension-v…` (the `-chrome.zip` for Chromium browsers, the signed
`-firefox.xpi` for Zen and Firefox, which then updates itself), then in LocalBook open **Settings › Agents › Browser
extension › Connect a Browser…** and paste the key into the extension's settings. Install steps: `extension/README.md`.

## If you used the earlier LocalBook (the one with the browser window)

The two apps live side by side: this one installs as `LocalBook Desktop.app` (it shows as LocalBook everywhere), so the
earlier `LocalBook.app` stays where it is. Keep it installed until the move is done: when you say Migrate, LocalBook
opens it quietly in the background and it hands its library over in a minute or two, including a library it kept
encrypted (it unlocks it the way it always does). If the earlier app is gone (or is too old to hand over), Migrate reads its folder directly:
everything is copied first, in a minute or two, and the passages are then indexed for search in the background while
you use the app (the status dot in the sidebar says "Indexing…" until it is done; minutes for a few hundred sources,
longer for thousands; keep the Mac awake). The move never waits for a model download. (Builds before 6 installed as `LocalBook.app` and replaced the earlier app in place;
if that happened to you, `./build.sh --rebuild` in the old checkout brings it back.)

LocalBook notices it on first launch and asks you to point at its library folder once (the chooser opens in the right
place, Library › Application Support; click **Use This Folder** there), then offers **Migrate**. If the old app kept your
library encrypted (Settings › Security › Encryption at rest was on), the folder is empty until its disk image is opened, and the
sheet says "Your library is locked": it shows the one Terminal command that opens it, with a Copy button; paste it into Terminal,
press Return, and the sheet goes on by itself. If no offer appears, the sidebar's **Move my library here…**
opens the same sheet. Say yes: notebooks, sources, notes, Studio items, agents,
keys and settings all come over, and "What's New" shows what changed. Leave the old app installed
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

- The mail assistant files and marks messages on your mail server, so a Mail.app inbox needs an app password from your provider for that (reading works without one).
- Audio and video files dropped as sources are not transcribed yet (meetings and dictation are).
- Figures inside PDFs and slides are not described yet; their text is read.
- The picture model for visual backdrops is skipped on Macs without the memory for it; visuals are still drawn, without a painted backdrop.
