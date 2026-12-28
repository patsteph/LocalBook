# Changelog

All notable changes to LocalBook will be documented in this file.

## v3.0.0 (5) — iPhone, for the App Store

### Added
- **A sample notebook.** The welcome screen offers "No Mac nearby? Try a sample notebook": four short documents
  (what LocalBook does, pairing, notes and the Studio, and a fictional café's opening guide) so the app can be tried,
  and reviewed, without a Mac. It is only ever offered on a phone with no notebooks, it can be removed from Notebooks
  (swipe) or Settings, and once removed it never comes back. Pairing with a Mac is then one tap away in Settings or
  the Notebooks tab.
- **One notice before the model download.** The first launch says, once, that a search model (about 530 MB) and an
  answer model (about 5 GB) are downloaded to the phone before it starts; the ready bar then shows each download and
  the indexing of waiting passages.
- **Privacy policy and Support links** in Settings › Privacy, and on the welcome screen.

### Changed
- The iPhone app is version 3.0.0, like the Mac app.

## v3.0.0 (8) — Mac, after the first TestFlight round

### Added
- **Recordings as sources.** Audio and video files dropped on a notebook, or found in a watched folder, are
  transcribed on the Mac (Apple's speech model or Parakeet) with `[m:ss]` minute marks and kept with the original;
  the intake strip shows how far through the recording the recognizer is, with Stop.
- **Health.** The sidebar's status dot is a health light (green when the library, models, disk, phone link and
  backups are fine; otherwise it names the first problem, and its popover lists the rest). Settings › Library ›
  Health runs the same checks with a repair beside each (re-embed pending passages, remove orphaned passages,
  remove duplicate sources, back up now, sync now) and saves a JSON report to the Diagnostics folder.
- **Pictures inside documents.** The embedded pictures of a PDF (CoreGraphics), a slide deck or a Word file (the
  package's media) become passages of their source, at most 60 a document: the text in a picture is read with Vision
  (240 characters or more means no model call), figures and charts are described by the answer model with its
  vision tower (at most 25 a document), one at a time, after the text and never while an answer streams. The
  Sources pane counts them and offers Describe Pictures (Again); Settings › Library can run the pass over every
  source that was never looked at.
- **Version and updates.** Settings › General shows the version and build, opens What's New, and checks for updates
  (TestFlight for beta builds, the App Store otherwise). What's New also appears once after each update.

- **A web address is a source in one step.** Paste or type a link alone in the Ask field and press Return: it is
  added to the notebook instead of asked (the send button turns into a link icon). `/link` in the Ask field takes
  one or more addresses; the Sources pane has a **+** menu (files, a web page, a web search, a watched folder) and its
  empty state says that files and links can be dropped. File › Add Web Page… (⇧⌘L) and dropping a link were there
  already.
- **People sign-ins.** Bluesky (public, no sign-in) and Reddit (sign-in optional) join the platforms. "Signed in"
  is decided by the site's real session cookie, the row updates as soon as the sign-in window closes (and the window
  itself says when the sign-in took), a stale "sign in first" line in the header goes and the waiting profiles are
  read right away. The window says up front that passkeys and security keys cannot work there (Apple allows them
  only in browsers); use the password or one-time code option.
- **Browser extension, rebuilt for the Mac app and for Zen.** LocalBook Companion now runs in Chrome, Edge, Brave
  and Arc (side panel) and in Zen and Firefox (popup and sidebar), from one codebase on WXT. Right-click a page, a
  selection or a link: **Save to LocalBook** › a notebook; the panel saves the page or a selection, summarizes the
  page on screen with the Mac's own model, and asks the chosen notebook or the page, with cited sources. Settings ›
  Agents › **Browser extension › Connect a Browser…** issues the key the extension needs (Zen and Firefox give every
  install a random origin, so the Chrome-era origin check cannot recognise them; Chromium still connects by its
  pinned ID as well). New local routes `/browser/summarize` and `/browser/ask`; extension calls are audited like
  agent calls. Dropped from the old extension (no routes in this app): scrape-assist, automation, transform,
  research and Collector views. Build and Zen signing notes in `extension/README.md`.
- **iPhone: scan pages.** The Notes composer's camera button is the system document scanner (edges found,
  perspective fixed, several pages in one go). Every page's text goes in the note, page by page; the first page is
  the note's picture. Falls back to the plain camera where the scanner is not available.

### Changed
- The line under the notebook name says only what is still loading or indexing (and that answers may miss
  passages until indexing finishes). No pairing statement there, at the status dot, or in the toolbar: pairing
  lives behind the toolbar's device icon.
- What's New: recordings, pictures and health moved to "New"; "Not here yet" is multi-page scans and the old
  dashboard pages.

### Fixed
- **Two crashes in 3.0.0 (7).** The People schedule's first run (150 s after launch) searched a notebook whose
  passages were still waiting to be embedded after the move, and the keyword ranking numbered rows the vector
  ranking had skipped (fixed on dev as #30). A notebook whose only People read was a single person also stayed
  "due" and was re-read on every launch; a single read now counts as a run.
- **Background jobs degrade instead of trapping.** Every library reader treats a NULL text column as empty text;
  lookups keyed by name or id keep the first value on a duplicate (People, Correspondent, Insights, sync, Studio,
  Constellation, the Mac browser); vectors of mismatched length score zero; percentages shown from model-rated
  scores survive NaN.

## v3.0.0 — LocalBook for Mac, native (tester build)

**One Swift app for the Mac, no backend, no browser window.** Testers get it through TestFlight, as with the
iPhone app (`mac/LocalBook/TESTERS.md` has the notes for testers; `mac/LocalBook/RELEASE.md` the upload steps).

### Added
- **Native Mac app** (`mac/LocalBook`) built on the engine the iPhone runs (`swift/LocalBookCore`): Ask with
  per-notebook chats, Sources, Notes, Studio (Briefing, Quiz, Flashcards, Audio overview, Visuals with 17
  layouts and 6 themes, painted backdrops where memory allows), Insights, Constellation, Canvas, meeting
  recorder, the Curator, Collector, Correspondent (Mail.app or IMAP) and People agents, menu bar item,
  Touch ID lock, backups in the old format, local API and MCP server for outside agents.
- **One-click migration** from the earlier LocalBook with a What's New screen; everything comes over.
- **Mac-to-Mac and iPhone sync** from Settings › Sync; only what changed moves, in both directions.
- **Models › Browse** searches Hugging Face for answer, embedding and image models and says what fits this Mac.

### Changed
- Settings is six tabs (General, Sync, Models, Library, Agents, Security); the Diagnostics tab and the model lab
  appear only while General › Developer tools is on.
- Needed models download by themselves after launch; nothing is optional.
- For the App Store's rules: the migration asks once for the old app's library folder instead of reading it by
  itself, and the Correspondent asks Mail only to send; filing, marking and deleting run on the account's IMAP server.

### Requirements
- Apple silicon, macOS 26 or later, 16 GB of memory recommended, roughly 10 to 15 GB of disk for models.

## Unreleased

### Added
- **Connect outside agents over MCP.** Claude Code, Claude Desktop, Cursor and other MCP clients
  can search and read your notebooks through LocalBook's MCP server at `127.0.0.1:8000/mcp`.
  Settings › Companions › Agent keys shows ready-to-paste setup once a key is issued, and
  `mcp-bridge/` builds a Claude Desktop extension (`LocalBook.mcpb`) that reconnects by itself
  when LocalBook restarts. Setup: [docs/MCP.md](docs/MCP.md).
- **`search_notebook` and `list_notes`.** Search one notebook with the same retrieval as the
  chat (hybrid search, then the reranker, no model), and list a notebook's notes.

### Changed
- **One notebook at a time, unless you allow more.** Searching or asking across every notebook
  over MCP now needs the new `all_notebooks` scope on the key. Keys that already had `mcp`
  (Jocasta's) are given it once on upgrade, so they keep working as before.

### Security
- The MCP endpoint now refuses requests whose `Host` isn't this machine or whose `Origin` is
  a web page (DNS rebinding), as the MCP spec requires.

## v2.5.5 — LocalBook on your iPhone

**Your notebooks, on your phone, answered on your phone.** The new iOS app pairs with your Mac,
keeps notebooks you choose in sync (only what changed), and searches and answers questions with
a model that runs entirely on the phone. Nothing goes to a server.

### Added
- **iPhone app (TestFlight).** Ask, Notebooks, Studio, Meetings and Sources. Search is one
  notebook at a time and follows the Mac's retrieval recipe (hybrid search plus reranker); answers
  come from an on-device model that loads at launch and stays loaded. Pairing uses mutual TLS with
  a key in the phone's Secure Enclave.
- **Studio on the phone.** Briefing, Quiz, Flashcards, Audio overview (four styles, British and
  American voices) and Visuals (five layouts, 16:9 at 2K, pinch to zoom, mind-map branches open
  in place). Everything is made on the phone; documents, quizzes, cards and audio reach the Mac.
- **Meeting recorder.** Records 30 to 120 minutes, writes down the words on the phone, tells
  speakers apart, remembers names you have used, and saves a searchable transcript. Searching
  for something a person said brings the lines around it.
- **Sources browser.** Search, filter by kind, newest first, read, share; edit notes made on the
  phone that have not reached the Mac yet.
- **Safe on lock.** Generation stops the instant the screen locks, so the app no longer crashes.

### Fixed
- Re-sync duplicated sources because the library listed only 10 tables (7b679ac).
- Many sync, search and Mac-side fixes across the 200+ commits since v2.5.0; see git history.

### Requirements
- Mac: rebuild with `./build.sh --rebuild` (Python 3.13). Update every paired Mac.
- iPhone: iOS 27 beta SDK, Xcode with `xcodegen`, or the TestFlight build. The phone and Mac must
  be on the same network to pair and sync.
- Pairing keys changed: **re-pair each phone once** after upgrading.
- Turn Sync on for each notebook you want on the phone.
- The first meeting downloads Apple's speech model and a speaker model once.

### Cautions
- Pre-release iOS app: expect rough edges. TestFlight builds expire after 90 days.
- Sources that arrived from the Mac cannot be edited or deleted from the phone yet.
- Visuals and videos made on the phone stay on the phone; they are not sent to the Mac yet.
- Meetings over 2 hours are untested. Keep the app open while recording or making Studio items.
- Memory is tight (about 6 GB): answer models pause during a meeting and resume afterward.
- Never run the full backend test suite on a Mac holding your real library (Keychain prompts).

## v2.5.0 — Your Macs share one library, encrypted, and companions can use it

**Pair your Macs and they keep one library between them — directly, encrypted, with nothing in
the cloud.** The library can live in an encrypted volume that opens at login, companion agents can
search and remember through LocalBook, and podcasts, videos and speech no longer need anything
installed beside the app.

### Added
- **Encrypt your library.** A banner offers it; a three-step wizard does the rest: write down a
  24-word recovery phrase (and type three words back), back up and copy everything into an
  encrypted volume that is checked file by file, then restart onto it and remove the unencrypted
  copy with one click once every database is verified to match. The volume opens at login with
  the key in the Keychain, with no password prompts. Verified end to end on two Macs.
- **Your Macs share one library.** Pair two Macs on the same network — each lists the other by
  name, and both show the same 6-digit code to confirm — and notebooks, sources, notes, generated
  documents, podcasts and videos (the files too), memory, settings and the collector's
  configuration stay the same on every Mac. Directly between them, encrypted and authenticated,
  nothing in the cloud. The first sync is previewed before anything changes and backs the Mac up
  first; notebooks and sources you have on both are matched, not duplicated. Every sync shows its
  progress and can be stopped safely; open screens refresh when it brings something in; the same
  note edited on two Macs while apart keeps one version and saves the other as a conflict, so
  nothing is lost. A notebook deleted on one Mac is removed everywhere, files included. One Mac
  runs the scheduled collections (by default the one the others paired with) and sync brings the
  results to the rest. Verified between a Mac mini and a MacBook Pro.
- **Companions can use LocalBook.** A companion agent such as Jocasta connects with its own key
  and gets 20 tools over MCP (search notebooks, list a notebook's sources, read a source, the
  digest and Curator insights, research jobs, web search, events), a shared memory it reads from
  and writes to, and OpenAI-compatible speech in and out. Verified with Jocasta on a MacBook Pro.

- **Record a meeting from LocalBook.** The Meeting Notes card has a Record button and a running
  clock. macOS asks for the microphone on behalf of the recorder itself, the same as starting it
  from the menu bar.
- **Data Health shows the encrypted volume**: whether it is open, its size on disk, the free space
  inside it, and when it was last compacted — with a warning if it is not open or space is low.
- **Tighter Macs get a compact model setup.** On a Mac whose GPU budget can't hold separate main
  and fast models with room to spare, fast tasks share the main model — one model in memory
  instead of two. Chosen automatically; LLM Studio shows which setup is in use and lets you pick.

- **Recovery doesn't depend on one disk.** Each Mac's recovery copies of its keys are now held
  by its paired Macs and included in every backup — useless to anyone without that Mac's phrase.
  Settings › Recovery can restore another Mac's keys onto a replacement Mac, and never replaces
  this Mac's own volume key or sync identity. Data Health reminds you to check your phrase every
  90 days, and replacing the phrase warns that older backups still need the old one.
- **Companions can ask across all notebooks.** `ask_notebook` with no notebook named answers
  from every notebook and cites which notebook each point came from.

### Fixed
- **The encrypted volume survives the bad days.** Tested against the built app: the backend
  force-killed mid-write (every acknowledged write kept), the volume ejected while open, a wrong
  or missing key recovered with the phrase, and the image moved away — each ends locked and
  recoverable, never an empty library. LocalBook now also opens straight back up after a launch
  where the volume wasn't available, instead of waiting on the recovery screen.

- **Generating an image no longer pushes the Mac into swap.** The image model loaded outside the
  GPU budget; it now shares it with the chat models, makes room by unloading what is idle, and
  waits or declines rather than overcommitting. Every memory decision uses the budget after your
  reserve, not the Mac's total RAM.
- **Podcast jingles and video generation work without ffmpeg.** Both now encode inside the app, so
  a Mac without Homebrew makes podcasts with their intro and outro and renders videos with the
  same slide motion.
- **A companion's web fetch can't be steered into your network.** Pages are fetched with the
  address checked at connect time, every redirect re-checked, and shared-address ranges refused;
  `fetch_page` also returns the page text, which it never did.
- **Sync keeps its bookkeeping small.** Records of deleted items are cleared once every paired Mac
  has them, old activity logs are trimmed on every Mac alike, and resolved conflicts expire;
  Settings › Sync says when a Mac that hasn't synced in a month is holding deletes.
- **Settings and memory conflicts are readable and resolve properly.** Conflict cards name what
  conflicted ("Core memory: …", "Collector settings: …") and show the values; keeping one now saves
  and syncs it.
- **A word Kokoro didn't know silenced the whole sentence.** Names and words missing from its
  dictionary ("offsite", "Ornith") made that part of a podcast or reply come out with no audio,
  and nothing said so in the log. A bundled eSpeak NG now pronounces them, and a failed chunk is
  logged.
- **The Dock filled with bouncing icons during collections.** The web scraper started a new
  headless browser for every page; one shared browser now does the work. A built-in library
  could also start whole extra copies of the backend; it no longer can.
- **The backend could outlive the app.** After a Force Quit it kept running — and collecting — with
  no window. It now stops within seconds of the app closing, and the app no longer shuts itself
  down when it finds such a leftover backend at launch.
- **A brand-new install could lock its own database.** A one-time startup step never finished its
  write, so on a new Mac's first launch everything else that needed to save got "database is
  locked".
- **Catching up after a sync ran the fans flat out.** Indexing synced sources now makes them
  searchable first and leaves the heavier topic and entity work for when the Mac is idle, pacing
  itself while you work.
- **The voice profile never rebuilt**, and switching to a model without vision broke image tasks:
  both still named models from before the MLX switch.
- **Every Mac now runs the same embedding model.** A setting saved before the MLX switch kept one
  Mac on the 8-bit build of the embedder while another ran bf16, so the same question could find
  different passages. The old build is now retired automatically once the bf16 one is downloaded,
  the startup log names every model and any saved override, and LLM Labs shows `8bit` / `bf16` in
  model names instead of giving both builds the same name.
- **A fresh install could not make a recovery phrase.** Two packages had only ever been installed
  by hand on the development Mac, so other Macs' builds shipped without them. They are now in the
  lock file, and the build refuses to finish if any required package will not import.
- **The extension reported the wrong version.** Every release since v2.1.1 shipped an extension
  that said `2.1.1`, because the release script's version bump was wrapped in a test that had
  already been made false by hand-editing the root manifest first. The bump is now unconditional
  and asserted, and the extension re-derives its version at build time.
- **Capturing a page is now instant.** A long article could take minutes: the capture endpoint ran
  three model calls and the whole indexing pass before it answered. It now confirms as soon as the
  page is extracted and saved, and fills in chunks, tags and a summary behind the response — the
  way adding a page from the app already worked. A long page can also no longer be saved
  half-extracted.
- **An interrupted capture now really does land.** The background sweep that re-finishes a source
  left mid-processing had never been able to do so — it read a store the app stopped writing to in
  January, wrote status with the wrong arguments, and compared timestamps in two different
  time bases, so nothing was ever old enough to count as stuck.
- **Source counts update as sources arrive.** A capture into a notebook you are not looking at now
  ticks its count up within a second, with the Sources drawer open or closed, and with no notebook
  selected at all.

## v2.4.0 — Linked Folders, Companions, and honest model sizing

**Point LocalBook at a folder, and anything that lands in it becomes a source.** Built for a user
whose audio recorder transcribes 1:1s to markdown: the recordings become searchable, chattable,
and usable in every artifact LocalBook makes, with no step for the user after the recording ends.

This release also connects LocalBook to other local tools, and corrects model sizing that was
wrong by 4–7× — a compressed 30B model was reported as needing 105 GB on machines that run it
comfortably.

### Added
- **Linked folders.** Watch a directory per notebook, with a scan cadence from hourly to weekly.
  The same file is never ingested twice — an unchanged file is skipped on a stat without being
  opened, and a content hash catches one that was renamed or moved between watched folders.
  Linking asks what to do with the files already there, showing the count. LocalBook only ever
  **reads** a linked folder; it never moves, renames, edits or deletes anything in it.
- Three ways in: at notebook creation, from a notebook's right-click menu, and **Settings →
  Folders**, which lists every linked folder with what it has added and when it was last checked.
- **Smart folders.** A folder with no notebook. Recordings are analysed — who is in them, what
  they are about — and a destination is *suggested*, never applied. Nothing is filed without
  either your click or a rule you wrote; there is no confidence score at which a recording files
  itself. Approving offers "always route these", which writes a rule scoped to the people or
  topics you choose, listed in plain English with what it has actually routed, and revocable.
- Linked folders can **ignore filename patterns**. A tool that saves its output twice — say
  markdown plus a styled page for the browser — no longer files both. HTML from anywhere else is
  unaffected, and the exclusion is shown on the folder with a one-click way to undo it.
- **@collector understands folders.** Ask what folders are being watched, scan one now, what is
  waiting for review, or what rules exist.
- **Companions.** Local tools that work alongside LocalBook, installed and configured from
  **Settings → Companions**. The first is [Meeting Notes](https://github.com/kvango/Meeting-Summarizer),
  a meeting recorder that transcribes and summarises entirely on your Mac.

  Connecting one points it at the model LocalBook already has loaded, so it stops running a second
  copy of the same thing. Setting one up asks for your password **once** — LocalBook never sees it,
  the prompt is macOS's own — and builds the audio device the tool would otherwise ask you to
  assemble by hand. An optional menu-bar control can start and stop recording.

  Installers are pinned to a specific published version and checked against a fingerprint before
  they run, with a link to read that exact version first. LocalBook watches for newer versions and
  offers them, with the changes one click away; nothing updates on its own. It also verifies that
  an install actually worked rather than trusting it to say so.
- **OpenAlex** joins the searchable sites — ~250M scholarly works across every discipline,
  alongside arXiv, PubMed and Semantic Scholar. It works without an account; adding a free
  OpenAlex API key in Settings gives you your own daily budget rather than sharing an anonymous
  pool. Results link to the open-access PDF where one exists.
- **Removing a downloaded model.** Models you have tested and decided against can be deleted from
  LLM Studio. A model currently in use by a role is refused rather than removed out from under
  the app.

### Changed
- **Mixture-of-Experts models are labelled as such**, with a note that all their experts stay in
  memory even though only a few are used per word — the distinction between what a model costs
  and what it runs at.
- **Longer conversations use less memory where the model allows it.** The cache that grows as you
  chat is stored more compactly past a few thousand words. This applies only to models that can
  support it: the default chat model cannot, and asking it to would have produced no answer at
  all rather than a worse one, so it is left alone.

### Fixed
- **Model sizes were wrong by 4–7×.** A 4-bit 30B model was reported as needing 105 GB and marked
  "won't fit" on machines that run it comfortably: compressed weights were being measured as
  though they were full precision, and three separate safety margins were stacked on top. Sizes
  now match the actual download, and the browser tells apart the 4-bit and 8-bit versions of the
  same model, which previously looked identical.
- **Image generation, which never worked in v2.3.0.** Two libraries FLUX Klein needs at runtime
  were missing from the build, so a downloaded image model produced nothing.
- **Text extraction blocked the event loop.** Seventeen extractors — PDF, Office, audio, video,
  OCR — were written as asynchronous but ran synchronously, freezing the whole backend while they
  worked. Researching a topic that returned PDFs could make the app stop responding. They now run
  off the loop, which also stops large PDF uploads from stalling the interface.
- **A frozen backend could survive its own watchdog.** Health monitoring only counted consecutive
  failures, so a process answering intermittently was never restarted; it now also tracks
  sustained degradation over five minutes. A leftover backend holding the port could make the next
  launch exit silently — startup now verifies the port is free and names the process holding it.
- **Reading text out of images and scanned pages.** The module that does it had two faults that
  would each have broken it outright: one made the file unparseable, and the other left a call
  with no matching import. Both came from the same edit, and neither was visible to the test
  suite because the file is only loaded when first used. Every module in the backend is now
  checked for this on every test run.
- **The version shown at startup.** The backend carried its own hardcoded version string, which
  had drifted two releases behind what the app actually was. It now reads the version from the
  app itself.
- Post-ingest work — tagging, timeline extraction, image reading — is now applied from one place,
  so content arriving by any route gets the same treatment.

## v2.3.0 — MLX-only engine, Model Browser

**LocalBook no longer uses Ollama.** One in-process MLX engine now serves every role — chat,
vision, image generation, and embeddings — so there is no second inference server to install,
start, or keep in sync. Models are managed inside the app.

Users upgrading from v2.1.1 also receive everything from the v2.2.0 development line, which was
never tagged; its notes are kept in full below.

### Added
- **Model Browser + download manager** in LLM Studio: live Hugging Face search filtered to MLX
  models, sortable by trending / downloads / likes / recency, with a fit badge computed from the
  checkpoint's real weight size against this Mac's addressable GPU working set, a capability and
  role read (main / fast / vision / embedding / image), a model-card popup, and an in-app download
  queue.
- **Origin labelling.** Every model shows who published it and what its weights derive from, as
  two separate facts. A publisher country is claimed only for accounts we can actually identify;
  lineage is resolved from the model architecture, so a fine-tune republished under another
  account is still attributed to its base. An optional origin filter is offered. **Nothing is
  hidden and no download is blocked** — the browser shows what exists and the user decides.

### Changed
- **One model per role**, each holding an MLX checkpoint id: `main_model`, `fast_model`,
  `vision_model`, `image_model`, `embedding_model`. The paired Ollama/MLX settings and the
  per-role engine flags are gone. Preferences migrate automatically.
- The **llama-server sidecar is removed**, along with the Ollama transport, startup pre-flight,
  health checks, warmup, capability probing, and the model pulls that ran after every build.
- Startup no longer requires any model to be present, and nothing is auto-downloaded.
- EPUB books are read in **spine (reading) order** with their heading structure preserved, rather
  than in manifest order and flattened. DRM-protected files are detected and declined.

### Fixed
- **Image generation never worked in the released build.** FLUX Klein could not load, because
  two of the libraries it needs at runtime were not installed — so a downloaded image model
  produced nothing. Both are now included. Nothing had ever tested the image model, which is
  why it shipped broken.
- **HTTPS failed entirely on networks that inspect TLS.** Such a network re-signs every
  connection with its own root certificate; macOS trusts it, so Safari and the browser extension
  work, but Python verified against a bundle of public roots only and rejected all of them. The
  visible symptom was the model browser reporting "Could not reach Hugging Face" on a Mac with a
  working connection, but model downloads, the embedding checkpoint, the reranker and article
  fetching were affected the same way. TLS is now verified against the system trust store, the
  same one `curl` uses. Untrusted and expired certificates are still rejected.
- **Every evaluation run failed immediately** with `name '_mlx_embed' is not defined`. The config
  collapse removed the per-role engine setting but left one reader behind, in the gate that used
  to decide whether to probe Ollama for an embeddings endpoint. There is no second engine to
  probe now, so the gate is gone.
- **Mermaid diagrams could not be rendered to images** — the shared-browser refactor removed the
  render page but not the code reading it, so PPTX and image export raised on every diagram. The
  page is rebuilt from the vendored copy of mermaid.js, which keeps it working offline and inside
  the app bundle.
- **Bulk-approving correspondent queue items failed** — a missing type import left the request
  model unbuildable.
- **`/system/model-readiness` could report ready while the engine was dead.** The same config
  collapse orphaned a name in the engine check, and the error was swallowed by the surrounding
  `except`. This is the endpoint the troubleshooting docs reach for first.
- Diagnostic logging in the health portal referenced a logger that was never defined, so several
  repair and check paths raised instead of reporting.
- **A failed model browse said "check your connection" no matter what went wrong.** Rate limiting,
  a refused request and a rejected certificate now each say so, and the log keeps the underlying
  error rather than only its type — the two failures that matter most are indistinguishable by
  type alone.
- **The app could not launch** — a startup banner printed a setting deleted in the config
  collapse, which raised inside a background task, so the backend served HTTP but never reported
  ready and the shell restarted it every ~30s, with a clean log. Now covered by a static check
  that resolves every `settings.<attr>` against the model, including in `main.py`.
- **Bulk embedding exceeded the Metal buffer cap.** Attention is O(batch × seq²) and every
  sequence in a batch is padded to the longest, so one long document could ask for tens of GB and
  fail the whole batch. Embedding batches are now grouped by attention cost against a
  working-set-derived budget. Vectors are unchanged, so no re-indexing is required.
- The canvas silently fell back to a flat grid whenever that embedding failure occurred, because
  a failed embed reads as "no topics" and no topics reads as "use the grid". Clustering is
  restored.
- The config collapse had disabled **every** embedding call; 148 zero vectors written during that
  window were repaired.
- Model weight sizing missed multi-component diffusion layouts and `.npz`/`.bin` checkpoints, so
  downloaded models could report as absent.
- Deep-dive source quality scoring parsed LLM JSON by hand and fell back silently on any
  malformation; it now goes through the shared repair path.
- `build.sh` stages the app and swaps it atomically, restoring the previous build on failure, and
  syncs frontend dependencies before the typecheck so a pull that adds one doesn't break the
  build. `install.sh --branch <name>` now fetches the branch it is asked to track.

### Removed
- `ebooklib` (AGPL-3.0), which was shipping inside the signed app. EPUB is read with the standard
  library and `lxml`.

---

## v2.2.0 — Journey Canvas, next-gen Infographics, Quality Signals Phase 2 *(shipped as part of v2.3.0)*

> Developed as its own cycle but never tagged; released to users inside **v2.3.0**. Notes are
> preserved in full. Where these entries describe Ollama-era behaviour, see v2.3.0 above — that
> engine is gone.

The big-surface release: a living per-notebook **Journey Canvas**, a **next-generation infographic**
system (four lanes + a content-shape router + a Library home), **Quality Signals Phase 2** (the full
near-miss → incident → triage → regression-case pipe), a **Unified Schedule Viewer**, a Testing/CI
foundation, and a decoupled tag-pinned install model.

### Added — Journey Canvas (the living learning map)
- **Crawl (spatial foundation):** a per-notebook react-flow canvas surfaced as a top-level **Canvas**
  view (Map/Text toggle). New `canvas_layout` SQLite store + `/canvas` API (layout/node/edge/viewport).
  Nodes auto-**populate** from existing capture (chat journey + activity ledger) via a deterministic
  learning-vs-noise filter; node bodies render through the existing `<ArtifactRender>`. A
  **candidate-dot engine** (KG shared-entities + embedding similarity + shared-source, bounded) surfaces
  latent connections as invitations. **Time-as-tint** recency + a time-window filter; per-node
  **"supporting / differing view."**
- **Walk (the living loop):** a **unified timeline read-layer** (`GET /canvas/timeline`) merging the
  three capture stores into one newest-first, de-duped journey feed (the replay-scrubber backbone).
  **Provenance / made-from edges** — the long-dead `curator_brain.provenance` table now records what
  every generated artifact was built from (`GET /canvas/provenance/{id}` + reverse
  `/source-derivations/{source_id}`), wired into infographic / document / quiz generation. The
  **user-drawn-edge feedback loop:** a hand-drawn edge → curator event bus + a user-authored
  knowledge-graph link + a Quality Signal.
- **Round 3 — depth under the surface** *(built-app verified 2026-08-18)*: provenance rows are now
  **drawn as edges** (a pure `canvas_provenance.derive_edges` joined at populate — the rows existed
  for weeks with nothing rendering them); real source ids ride through `BuiltContext` so provenance
  no longer resolves identity by filename-matching (silently lossy for duplicate/renamed/`Unknown`
  filenames) and **video** is wired; **sequence numbers** (`3/7`) and **open-loop badges** put the
  journey's direction of travel and its unanswered questions on the nodes; topic cards show the
  **icons of what they hold**; and every thread **opens in a floating, resizable window** — podcast
  and video keep playing while you explore, documents/quizzes/visuals/infographics open sized to
  their content (infographics at 820px: the L2 design system lays out up to 5 columns).
- Canvas node ids are now **stable across populates** (`uuid5(notebook:ref_type:ref_id)`); they were
  regenerated every time, orphaning `canvas_recall` review history and elicited intents.

### Removed — Cursor Style notebooks
- The external-`.db` + `AGENTS.md`-governed notebook type is **gone** (~3,900 LOC across 13 files,
  plus `sqlglot`). Its hard analytical queries are subsumed by the general **Python tier**
  (`py_compute`), and as one of the heaviest LLM callers it was deleted ahead of the Ollama excise
  to shrink that surface. The shared spreadsheet path (xlsx/csv → typed SQLite → text-to-SQL) is
  **untouched** — `tabular_store.py` has a zero-line diff.
- A one-shot startup migration purges the residue. Orphaned `cursor:%` rows in `_tabular_catalog`
  would otherwise keep routing every aggregate question in an ex-cursor notebook into the
  structured engine, spending a model call on a phantom schema before falling back to vector RAG.
  Ex-cursor notebooks become standard notebooks; their ingested `.md` sources stay chattable.

### Added — Next-gen Infographic system
- **Four lanes** behind one `json:infographic` artifact + a **content-shape router** with an explicit
  phrasing **boost** (poster→L4, chart→L1, diagram→L2, scene→L3): **L1** annotated charts, **L2**
  structured diagrams (**10 archetypes** incl. compare_code / stepped_cards / tier_ladder / layer_stack),
  **L3** hand-drawn scenes (33-sticker library + feTurbulence roughen), **L4** Klein decorative art
  (textless + short generated title overlay).
- **One hand-authored design system** per lane (backend↔frontend byte-mirrored) with a free **restyle**
  (accent / tone incl. a Family-B **cream** deck theme / density / glow) + **anti-rut** per-generation
  on-brand style seeding. **Persistence + Library:** infographics save to a new `infographic_store` and
  appear in a Library **Infographics** section; unified `/export/artifact` → PNG/PDF.

### Added — Quality Signals Phase 2 (near-miss → regression case)
- The full pipe: an allowlist **incident scrubber** + `build_incident_context` + `escalate_to_incident`
  (queues locally) + `GET /system/version`; an opt-in, **default-OFF, preview-first** client→GitHub
  **incident emitter** (`gh`→Keychain-PAT auth, idempotent); a **daily incident-triage** GitHub Actions
  workflow (comment-only); and **field-edge → Evaluator promotion** (a recurring misroute ≥5×/≥2 days
  becomes a regression case). New emitters: cache-hit quality, quiz heavy-drop, MLX degeneration guard.

### Added — Unified Schedule Viewer + Testing/CI
- **Schedule Viewer** (Settings): see + edit everything scheduled by every agent/infra; background loops
  honor overrides via `schedule_store`; per-actor enable/disable + run-now.
- **Testing/CI foundation:** the backend `tests/` suite wired into CI + a headless **Evaluator**
  entrypoint with a regression gate.

### Fixed — Infographic (field-tested)
- Router **L1 miss** (a numeric quantity growing across a sequence now routes to a chart, not L2);
  **archetype mis-select** (an explicit "stacked layers" request no longer grabs compare_code off
  incidental content words); card/badge/tier/layer requests route to L2, not L3. **L4** overlay is a
  short generated poster title (not the raw prompt) + a 2-line clamp. **tier_ladder** redesigned (stat
  values + numbered rungs). **L3 scene** broken-image fixed (a duplicate `fill` attribute made the SVG
  invalid XML in WKWebView). The card **⋮ export** enabled for infographics/comparisons.

### Changed — install / release model
- **Installs + upgrades now pin to the latest release TAG**, not `master` HEAD (`install.sh`, Path A):
  a GitHub-API → git-tag → branch fail-safe resolution, plus a `--dev` / `--branch <name>` escape hatch
  for developers. This decouples users from the integration branch — **v2.2.0 reaches users only when it
  is tagged.**

## v2.1.1 — MLX memory-pressure fix (Ollama twin warmup)

A contained fix for a memory-pressure bug in the v2.1.0 MLX path. With all engine roles set to MLX,
the `model_warmup` service still kept the **Ollama twins** of MLX-served models resident (~4 GB on an
18 GB machine) — it only distinguished Ollama vs the llama-server sidecar, never Ollama vs in-process
MLX. So gemma (and the embedding model) loaded twice: once in MLX, once in Ollama. Ollama-default
installs are unaffected.

### Fixed

- **Warmup now honors the MLX engine flags.** `model_warmup` skips warming an Ollama model whose role
  (`main` / `fast` / `embed`) is served in-process by MLX, mirroring the llm_service runtime decision
  (`{role}_engine == "mlx"` AND `mlx_engine.available()`). Fallback-safe: if MLX is configured but
  unavailable, calls fall back to Ollama and its model is still warmed. Also reconciles the legacy
  `use_ollama_embeddings` flag with `embed_engine`. Net effect on an all-MLX box: Ollama no longer
  holds a redundant ~4 GB resident and the periodic memory-pressure log lines stop.

## v2.1.0 — Local MLX engine, Quality Signals, extension audit

The **opt-in local MLX engine** release. LocalBook can now run its models in-process on Apple
Silicon via MLX (Metal) — preferred, with automatic Ollama fallback — alongside the full post-v2.0
maintenance cycle. Everything MLX is **opt-in + fallback-safe**: with engines left on Ollama the app
behaves exactly as v2.0. Validated by long overnight soaks (18 GB, zero crashes/restarts) plus an
all-MLX roster soak.

### Added — MLX in-process engine (dual-engine, opt-in)

- **Text + vision on MLX** — main (gemma-4-e4b via mlx-vlm, streaming), fast (phi-4-mini via mlx-lm),
  structured JSON, and vision all run in-process behind per-role engine flags, each dual-engine with
  automatic Ollama fallback. Selecting an MLX model in the LLM Locker flips the engine (no `.env`
  editing) and persists across restart; no models auto-download at boot.
- **MLX-native embeddings** — the SAME `snowflake-arctic-embed-l-v2.0` at the SAME 1024-dim on MLX →
  **no re-index** (CLS-pooling verified 0.9997 cross-engine cosine). First-class Locker/Evaluator role
  on both engines; all-MLX adoption prefetches the arctic weights with a background progress chip.
- **Grammar-wired quiz + streaming degeneration guard** on the MLX path; Klein/FLUX image via mflux
  (opt-in). Kokoro TTS + whisper survive the transformers 5.x / hf-hub 1.x bump (HF blast-radius soak PASS).

### Added — Quality Signals (silent-failure observability)

A local-only ledger that records the near-misses the system already computes but used to discard —
low-confidence / fallback intent misroutes, MLX→Ollama fallbacks, empty retrieval — surfaced as a
grep-able `[signal]` log line and a recurrence-ranked **Rough Edges** panel in the Health view. The
foundation for turning daily-use edges into regression tests.

### Fixed — MLX / Evaluator honesty pass

- **Intent classification on MLX** — phi-4 emitted valid JSON then trailing prose (MLX `format=json`
  isn't grammar-clamped like Ollama's), so the classifier fell to the fallback intent and mis-routed
  agent commands. Now uses the shared `robust_json_parse`, and the MLX seam trims to the first complete
  JSON value; plus a curator few-shot to disambiguate discover-patterns vs. cross-notebook-search.
- **Evaluator engine-awareness** — preflight, Providers-used, the combo card, and per-test provenance
  now report the real engine (⚡ MLX, in-process) instead of silently showing Ollama; the drift detector
  no longer phantom-fires "model swap detected"; streaming tok/s + TTFT measure a real generation
  (bypass the answer cache) instead of a ~20 ms cache replay; the embedding-quality and instruction-
  format scorers were recalibrated to be fair (a latency micro-bench no longer gates the verdict;
  numbered-list markers matched line-anchored, not as decimal substrings). Category names + pass/
  degraded verdicts unified across all Evaluator views.

### Fixed — Browser extension v2.1 audit (five-agent sweep)

- **Automate feature repaired** — all three `/agent-browser/*` calls were 422-broken against the
  refactored backend (flat `page_html` vs. the required structured `page_context`); rebuilt to extract
  a live element list and match the current contract.
- Chat-stream **idle-timeout** (fixes a frozen spinner when the backend hangs mid-stream); **last-used
  notebook** now restored on open; per-page **session-key collision** fixed (whole-URL hash);
  stale-closure **tab listeners** (a background tab no longer wipes the active page's state); the
  **fast-poll alarm** can no longer stick at 3s after a worker respawn; empty extraction no longer
  posts a silent blank source. Plus version bump, redundant-permission trim, and INFO logging so
  extension activity is visible.

### Fixed — visuals rendered with no words (foreignObject stripped on delivery) (code-complete, awaiting built-app verify)

Skeleton-based visuals (v2 gemma-freeform + legacy templates) render 100% of their label
text inside `<foreignObject>`. The server-side SVG sanitizer listed `foreignobject` in its
drop set and decomposed the whole subtree on the way to the client — so every label was
generated correctly, stored raw in the DB, scored well by the critic (which renders the RAW
SVG in Chromium), yet arrived at the app's WKWebView as boxes/arrows with **zero text**. The
foreignObject drop is correct only for the *untrusted* quiz/flashcard path (model authors the
whole inline SVG); skeleton visuals are trusted (server structure + XML-escaped slot values).
`sanitize_svg` now takes `keep_foreignobject` — when set (trusted visual delivery) it preserves
foreignObject + its structural HTML so text survives, while still scrubbing script/iframe/
`on*` handlers/`javascript:` hrefs inside it. Quiz path keeps the default drop.

### Tabular structured Q&A — exact counts/aggregates over XLS/CSV (code-complete, awaiting built-app verify)

Spreadsheets now get a **structured query path** alongside vector RAG, so aggregate/count/list
questions return exact answers. Vector top-k can't aggregate — a 150-row sheet becomes ~188 chunks
and retrieval returns ~5, so "how many accounts are located in Dallas, Texas" (9 rows across 23
chunks) was unanswerable ("No info found"). Now those questions run as deterministic SQL.

- **Typed SQLite store at ingest** (`storage/tabular_store.py`) — each `xlsx`/`xls`/`csv` sheet loads
  into a typed table plus a catalog that records distinct values for low-cardinality text columns
  (so the model maps "Texas"→`'TX'`, "located in Dallas"→`city='Dallas'`). Read-only execution, row cap.
- **Local text-to-SQL** (`services/tabular_query.py`) — schema prompt → one local-LLM call → SQL-safety
  validation (single `SELECT` only) → execute → deterministic answer (the number comes from SQL, never
  the LLM), with the executed SQL + source as provenance.
- **Auto-routed by intent** — `source_router.structured_intent()` sends numeric/list/comparison
  questions to the structured path; lookups/semantic questions and all non-tabular sources stay on
  vector RAG unchanged; any structured-path miss falls back to vector RAG. Env kill-switch
  `LOCALBOOK_TABULAR_STRUCTURED_ENABLED=false`.
- **Additive + guarded** — no change to general RAG logic; a delete cascade drops the tables with the
  source (no orphans). Dev-box end-to-end verified 6/6 vs a known oracle (Dallas=9, SF=17, CA=45).

### Background Enrichment Worker ("Night Shift")

A presence-aware, cancellable, dose-budgeted background worker that replaces fire-and-forget
sprawl, so the CORE loop (upload→ingest→ask→answer→output) always preempts ENRICHMENT
(synthesis runs in idle gaps, like sleep consolidation). Overnight soaks validated (2026-06-25→26,
14 h; and 2026-07-06→07, ~16.5 h — zero stalls / zero restarts / NIGHT consolidation clean).

- **One worker, not fire-and-forget** (`services/enrichment_worker.py` + `enrichment_jobs.py` + `presence.py`) — every enrichment is an enqueued, coalesced job through a single presence-gated chokepoint. Tiers: DAYDREAM (short-idle, source-local) / DEEP (long-idle, corpus-global) / NIGHT (away/overnight, heavy maintenance). Cancels the in-flight job the instant a foreground op starts and re-queues it; adaptive dose budget drains backlogs across idle windows.
- **Answer cache in the streaming chat path** — repeat/near-dup questions replay instantly (`⚡ Instant answer`), notebook-scoped invalidation on ingest so a stale answer is never served.
- **Instant/daydream/deep reclassification** — ingest shrinks to chunk+embed (searchable in seconds); entities run at short-idle, corpus-global relationships + communities at long-idle/overnight.
- **Bulk-embedding flood fix** — chunk embedding batches and yields to foreground (no more 12-min embed floods starving chat).
- **Night-pass fold + consolidation-freeze crash fix** — the memory-manager tiers enqueue onto the worker (NIGHT) instead of firing on their own timer; the 6-hour consolidation's blocking cross-notebook scan offloaded to `asyncio.to_thread` (the freeze that watchdog-killed the backend 2026-06-25).
- **"Aware" layer** — `loop_monitor` logs `[loop-monitor] event loop stalled Ns` + alive tasks (sub-fatal early warning); `ArchitectureDocs/BACKGROUND_SCHEDULE.md` is the schedule of record.
- **context_builder sync-embed fix** — `_rank_sources` / `_build_chunk_context` / `expand_sources_for_flashcards` now use `encode_async` instead of the blocking `encode()` (removed a 113 s event-loop stall under Ollama saturation).
- **Phase 5b — memory-pressure gate** — `presence.memory_pressure()` (RAM-% ceiling + swap-growth delta) parks ALL background work (incl. NIGHT) while the box swaps; the fix for the per-model-cap-but-total-residency gap that thrashed the ≤18 GB box.
- **Phase 5c — community-summary per-cycle cap** (`LOCALBOOK_COMMUNITY_SUMMARY_CAP`=40) — a big notebook can no longer monopolize the phi4 lane for ~15 min; a self-re-enqueueing job finishes the remainder across later idle windows.
- **Phase 5d — fatal-freeze watchdog** (`services/loop_watchdog.py`) — `faulthandler.dump_traceback_later` re-armed by an asyncio heartbeat dumps the exact blocking stack on a freeze the loop-monitor can't log live. Diagnostics only (does not prevent).
- **Phase 5a — all background timers folded** — correspondent poller (DEEP), digest-composer (NIGHT), weekly-journal (NIGHT), and collection-scheduler (DEEP, per-notebook) keep their cadence locally but route execution through the worker. Every LLM-bearing background actor now flows through the one traffic cop.

### LLM Studio + capability-probe Locker + in-app Health + macOS tray — 2026-06-30 → 07-08 (built-app verified)

Unifies LLM management into one in-app surface and modernizes the health portal, so "pick a brain →
benchmark it → compare runs" is a single flow instead of a React modal plus a browser-only page.

- **Probe-first capability detection (Locker builds A–E)** — the Locker now *probes* each installed
  model for real capabilities (text / vision / JSON-mode / thinking) and slots roles by capability
  rather than by name-guessing, surfaces a **RAM-fit** estimate (weights + KV vs budget at the deployed
  context, √-sublinear GQA scaling so large models aren't falsely flagged "too big"), and shows a
  **live card** built from each model's own `/api/tags` metadata when there's no curated registry entry.
- **RunProfile-aware Evaluator (builds B–C)** — output-normalization filters + an auto-derived RunProfile
  so scoring is fair to any model (a small/thinking model isn't penalized for a different output shape).
- **macOS tray menu-bar companion** — a lightweight status + metrics + quick-launch companion in the
  menu bar (colored icon/orb reflecting backend health, two-line model readout, debounced status so a
  single blip doesn't flash red, auth-exempt status read).

- **LLM Studio** — the Locker modal became a tabbed **Locker · Evaluator · History** modal (`src/components/llm/`). The **Evaluator + run History moved out of the browser-only `health_portal.html` into React** (typed `/evaluator/*` client, live 2s progress polling, shared result-detail renderer for readiness / providers / feature-parity / preflight / categories, llama-server sidecar controls). The Locker gained a **"Test this combo →"** jump to the Evaluator. `health_portal.html` is now health/smoke only.
- **In-app System Health panel** (`src/components/health/`) — the health/smoke portal rebuilt as an in-app modal (status banner, system resources, token economy, collapsible check sections, issues + Repair, live console). Tray "Health Portal" + the util-menu now open it in-app; the static `health_portal.html` stays reachable as a **degraded-mode lifeboat** (via a "↗ Browser" button) for when the React app can't load.
- **Theme follows the OS** — the app now initializes light/dark from `prefers-color-scheme` and live-follows OS appearance changes (pre-paint script in `index.html` avoids the flash); the manual toggle still overrides. All surfaces (LLM Studio, Health, and the static portal) now agree with the system setting.

### Codebase simplification (S1–S3 + C5) — 2026-07-01 → 07-06 (built-app verified)

A no-functionality-loss simplification pass: ~2,500 LOC and 2 dependencies removed, every deletion grep-verified for zero callers and runtime-smoked. Aligns the tree with the doc-20 engine strategy.

- **The MLX engine seam (C1)** — `services/rag_llm.py` → `services/llm_service.py` exposing `generate_text` / `stream_text` / `generate_with_vision` / `ocr_backend`. Wave 9's MLX text port now swaps engines *inside one file*, invisible to callers. Logic byte-preserved.
- **Dead-code deletions** — the interactive-quiz backend+frontend island (renderer, endpoint, `QuizPanel`, dev HTML-fixture island), the unused `/content/generate/stream` endpoint + `generateStream`, the `visual_labels` transport, migration progress-theater.
- **Approved drops** — olmo's bespoke visual/cleanup branches (olmo still runnable on the standard paths); cloud LLM escape hatches (`call_openai`/`call_anthropic` + the `anthropic` dep); **jsPDF fully removed** — all PDF export routes through the server Playwright path (main bundle **−16% / −409 KB**, the 202 KB html2canvas chunk gone).
- **Consolidations** — ONE shared headless Chromium for svg/mermaid/slide rendering (2–3 processes → 1); `stuck_source_recovery` folded into the enrichment worker (the one background timer the Night-Shift fold missed); ONE shared `/constellation/ws` client (6 sockets → 1, ~90 LOC of duplicated reconnect logic gone).

### Studio — debate / judge document format (NEW) — 2026-07-06 (built-app verified)

A first-class multi-voice document format. Debate intent is detected in the **topic text** (not just the skill picker), so a deep_dive/briefing phrased as a debate routes to the pipeline: frame (central question + two stances + three shared **clash points**) → **The Advocate** → **The Skeptic** (rebuts the Advocate point-by-point) → **The Judge** (scores each clash point, delivers a no-fence-sitting verdict, and adds a unique perspective neither side raised). De-scaffolded persona prompts keep the structure invisible; the judge's `VERDICT:` / `UNIQUE PERSPECTIVE:` markers are harvested into headings; a magazine-style **standfirst** "fold" pass opens the piece. Charts use a **deterministic scorecard** (a small 1–5 scoring call → grouped-bar built in Python) because qualitative debates have no numbers for the generic chart path.

### Retrieval + synthesis quality — 2026-06-30 → 07-01 (built-app verified)

- **num_ctx coherence overhaul** — `ollama_service` never set `num_ctx`, so Ollama fell back to a
  ~2048-token window and truncated everything structured/visual/ingest (the quiz "1090" bug). A shared
  `compute_num_ctx` + RAM-tier-aware cap, unified across `ollama_service` + the `llm_service` seam, now
  sizes the window continuously off available RAM; `context_builder`'s budget is window-aware.
- **Corrective-CaRR** — on a high-hallucination answer the streaming retry now fetches **new** evidence
  via `_corrective_retrieval` (query variants → re-search, deduped) and rebuilds citations/context before
  the retry, instead of re-prompting the same evidence. Quality gates stay the safety floor (zero regression).
- **BM25 index cache** — `hybrid_search` no longer pulls 10k docs and re-tokenizes a fresh `BM25Okapi`
  per query; a cached, row-count-invalidated, LRU-bounded index is reused (identical ranking, no recall change).
- **chart→table extraction** — figure-bearing PDFs now also get a markdown data table (anti-hallucination
  guarded) appended to the chart's prose, so questions about chart values retrieve.
- **Living-view Constellation** — the knowledge graph renders skeleton-instant and thickens edges
  progressively as `graph-deep` jobs complete, with a "synthesizing N/M" partial-state signal.
- **`GET /system/schedule`** — read-only observability endpoint (worker queue depth, current/last job,
  presence tier, memory-pressure) wiring the enrichment worker + presence primitives.

### Structural + local-ML plugins — 2026-06-29 → 06-30 (built-app verified)

- **God-file split arc** — the four largest modules split into behavior-preserving packages via
  deterministic AST extraction (public API byte-identical): `agents/curator.py` (5755 LOC),
  `services/curator_brain.py` (3855), `api/chat.py` (5516), `agents/collector.py` (2716).
- **Apple Vision OCR activated** — the dormant Apple-Vision OCR path (document/receipt/invoice/
  slide-text/PDF-page modes) now ships in the `.app` (CoreML bundling fix); sub-second/page vs the
  Gemma fallback, offline; semantic images (charts/diagrams/photos) still route to Gemma.
- **spaCy entities** — the flaky phi4-JSON NER is replaced by deterministic spaCy NER behind the
  `entity_extractor` interface (bundled `en_core_web_sm`, off-loop, zero net dependency), removing a
  per-article LLM call and the "50%-done" knowledge-graph gap.
- **Touch ID key gate** — search/YouTube API keys gated behind a TTL'd local-auth (Touch ID / device
  password) session; clean on notarized `release.sh` builds.
- **Memory off the event loop (PB-3)** — archival/core memory + `search_chunks` embeds run via
  `asyncio.to_thread` (23 call sites) — the post-chat loop-stall source is gone.
- **Vision-model routing** — vision execution resolves to the vision-capable **main** model (gemma4,
  already resident) before the configured `granite` fallback, so machines without granite no longer 404.

### Built-app fixes — 2026-06-30 → 07-08

- **Health Portal fully broken** — the "remove duplicate LLM Locker" cleanup cut one brace too many, leaving `switchTab()` unterminated → a JS syntax error killed the whole `<script>` (no auto-run on open, dead Run button, Labs toggle revealed nothing). Restored the brace; portal is live again.
- **RAM-fit false "too big"** — the KV-cache estimate scaled *linearly* off total params (calibrated to a 14B), wildly over-counting large GQA models, so a ~20GB model read "over" on a 48GB Mac. Now scales √-sublinearly off a GQA anchor; the fit chip's tooltip surfaces the full breakdown (weights + KV vs budget @ deployed ctx) so any verdict is explainable.
- **Orphaned derived-store notebooks** — `delete_notebook` never purged `entities.json` / communities / entity-graph, so those stores accumulated deleted notebooks forever ("loaded 11 notebooks, only 2 live"). Added a per-notebook delete cascade plus a startup reconcile that drops any notebook_id not in the live list (self-heals existing orphans).
- **Chat blank-answer regression** — the bibliography-strip regex wiped answers whose lead was a `\nSources:` heading (phi4 factual path); both strip sites now never empty the answer.
- **num_ctx scales continuously with RAM** (not two buckets); the evaluator reports the true deployed context window.
- **Klein "Invalid SVG"** — `sanitize_svg` was dropping the `<image>` tag and truncating the ~1 MB base64 hero mid-stream; now `data:image/*`-only `<image>` is allowed and oversize is **rejected, never truncated** (8 MB cap). XSS posture unchanged.
- **Empty document charts** — the injection pass validated only that data *existed*, not that keys/values were plottable; added numeric coercion + single-series key remap + drop-if-unplottable + one feedback retry.
- **Unanswerable quiz question** — a backend `justify`-type with no options rendered zero answer controls; any question without ≥2 options now routes to the open-answer (LLM-graded) flow.
- **LaTeX artifacts** — `$\to$`/`\times`/etc. leaking into prose are normalized to unicode glyphs (real `$5` prices preserved).
- **`record_user_signal` TypeError** — a vestigial kwarg was silently killing curator user-capture/highlight/topic-interest learning signals.
- **article-summarize UnboundLocalError** (18GB overnight soak) — `new_summary` was read after an `if needs_batch:` block that assigns it, so a re-queued article that already had a summary crashed its summarize job; now initialized before the conditional.
- **Vision returned EMPTY on thinking-capable models** — a thinking-capable vision model spent its budget on reasoning tokens and returned no description; vision calls now force `think=False`.
- **Curator raw-JSON leak** — internal `{query,content,score}` structures were rendering literally in user-facing Curator text (devil's-advocate counterpoint, brief block); now rendered as clean prose snippets.

## v2.0.0 — Information Cortex: Universal Canvas, Correspondent, Synthesis Layer

LocalBook's largest release: an Information Cortex that turns documents and
forwarded email into a synthesizing knowledge system — one artifact/renderer
spec (Universal Canvas), an email cortex (Correspondent), and a cross-source
synthesis layer. Highlights below.

### Highlights
- **Universal Canvas** — single artifact spec + renderer registry routes markdown / strict HTML / interactive HTML (iframe sandbox) / SVG / Mermaid / Klein / `json:<kind>` through one dispatch. Mixed-medium documents interleave prose + Recharts + SVG via gemma4 `VISUAL_INTERLEAVE` injection + post-processor.
- **Correspondent (email cortex)** — IMAP poller (Gmail / Fastmail / iCloud+ / Outlook via app password), tool-less LLM classification, cross-notebook auto-routing via embedding similarity, sister-newsletter auto-subscribe through Collector queue, reply-to-ingest, outbound SMTP via `aiosmtplib`, newsletter HTML rendered in source viewer.
- **Synthesis layer** — Curator HTML morning brief with consensus detection + deep-read auto-trigger, interactive HTML artifacts (iframe `sandbox="allow-scripts"` + postMessage), cross-source perspectives view (consensus vs contested), per-notebook dashboards, entity-anchored topic deep-dives, source-graph entity proposals, weekly auto-journal via SMTP.
- **Correspondent Tier 2 (all 10 capabilities)** — per-article extraction + summary + RAG indexing, hot/cold clusters via embedding agglomeration, deep-read with newsletter context, cross-notebook entity tagging at ingest, per-newsletter scorecard, RFC 2369 List-Unsubscribe one-click POST with two-step confirmation, frequency tuner, smart digest grouping, effectiveness dashboard, routing histogram with auto/manual/queued series.
- **Gemma4 flip** — `ollama_model` default switched from `olmo-3:7b-instruct` to `gemma4:e4b`. Native vision absorbs the vision slot on 16 GB Macs.

---

<!-- Everything above this rule feeds the README "What's New" (synced by
     release.sh). The detailed per-phase breakdown below is CHANGELOG-only. -->

### Phase 14 — Article Depth (2026-06-10)

The final pre-tag block. Until Phase 14, each newsletter was treated as
one source — a 12-article TLDR contributed a single signal to the
cortex. Phase 14 turns each content article into a first-class citizen
across entities, sections, brain events, and the consensus detector.

- **P14.A — Article skip classifier** (`backend/services/article_classifier.py`) — single phi4-mini JSON call per article returns `{kind ∈ content/sponsor/ad/jobs/navigation, reason, confidence}`. Three new columns on `articles`: `kind`, `kind_reason`, `kind_confidence`. Non-content articles stay in the DB (audit trail) but are skipped by the summary / embed / RAG-index / entity / sectioning / event-emission passes. Idempotent — `_summarize_articles_background` skips already-classified articles via the `confidence > 0` check. `list_recent` / `list_by_sender` / `list_with_embeddings` default to content-only with an `include_non_content` opt-in. Article-rag indexer adds a defense-in-depth kind gate. **Fixture-validated**: 5/5 of TLDR-style sample articles classified correctly at 0.95–1.00 confidence.
- **P14.B — Per-article entity extraction → notebook KG** (`backend/services/correspondent_processor.py:_summarize_articles_background`) — each content article runs `entity_extractor.extract_from_text` independently using the article's synthetic `art-{uuid}` source_id, with title + summary + body[:2500] as input (LLM-clean summary informs the input, not just noisy body). The newsletter-level entity extraction in `ingest_newsletter` + `ingest_forward` skips when ≥2 articles were extracted (per-article passes own it; avoids double-counting). Source cascade-delete extended in `source_store.py` so per-article entities are cleaned up when the parent newsletter is removed. **Fixture-validated**: 10 entities landed on a 3-article fixture, all correctly tied to article `art-` IDs (`person: Eric Glyman`, `company: Ramp/DoorDash/Shopify/Stripe`, …).
- **P14.C — Per-article curator brain events** (`backend/services/correspondent_processor.py`, `services/consensus_detector.py`, `services/weekly_journal.py`) — each content article emits an `article_ingested` event via `event_bus.emit_now` with the same payload shape as `source_ingested` (so `consensus_detector._coerce_event` works unchanged). Parent `source_ingested` for the wrapping newsletter omits the summary when ≥2 articles were extracted — the brain's dispatch handlers (mark_notebook_dirty / mental-model trigger / stance scoring / anticipatory drafts) still fire once per newsletter while consensus + journal skip the parent and only count per-article events. `consensus_detector.detect_consensus` now consumes both action types; `weekly_journal.compose_journal_html` reads them separately so the headline can frame "N articles from your newsletters plus M other sources" instead of the old "N new sources" understatement. Also fixed in-memory dict mirror bug — `a["summary"]` / `a["topic_tags"]` now propagate after the summary pass so downstream passes see new values. **Fixture-validated**: 2/3 events emitted on a 3-article fixture (sponsor correctly skipped), summaries populated, synthetic source_ids correct.
- **P14.D — Per-article notebook section assignment** (`backend/services/article_sectioner.py`, `backend/storage/article_section_store.py`) — new `article_sections` table (notebook-scoped, distinct from the global left-nav `notebook_sections`). Three new `articles` columns: `section_id`, `section_proposal`, `section_confidence`. Single phi4-mini JSON call per content article: picks an existing section by id OR proposes a new section name (short noun phrase). Three paths: existing match + confidence ≥ 0.40 → assign + increment count; new proposal + confidence ≥ 0.85 → auto-create (idempotent on name → prevents sprawl from LLM hiccups) + assign; otherwise store proposal text for later review. Validates `match_existing_id` against the real ID list (LLM hallucination guard). The `article_ingested` event payload carries `section_id` so consensus + journal can group by section. **Fixture-validated**: 2 sections auto-created on a 4-article fixture ("AI Accounting", "Claude Innovations"), both at 0.90 confidence — clean noun-phrase names, no sentence fragments.
- **P14.F — `reprocess articles` chat intent + `intelligence_processed` flag** (`backend/storage/article_store.py`, `backend/api/chat.py`) — `@correspondent reprocess articles` (also matches `refresh articles`, `reclassify articles`, `rerun phase 14`) walks every email/forward source sequentially and pushes existing articles through the Phase 14 pipeline. New `intelligence_processed` column on articles; flips to 1 after successful classify→summary→entity→section→event sequence so re-runs skip already-flagged articles cleanly. Embed pass also gates on existing embedding to save tokens on backfill. Lets users adopt Phase 14 on their historical data without re-ingesting.
- **P14.G — `re-extract all` chat intent** (`backend/api/chat.py`) — one-time backfill: walks every email/forward source, re-runs `extract_articles` with current heuristics, replaces article rows only when new extraction yields MORE articles than current count. Cascade-cleans old `art-` RAG chunks + entity associations before replacing. cnt=0 sources also covered (matches backfill behavior). Single-article-by-structure newsletters (Hustle, personal blogs) stay at 1; multi-section newsletters split.
- **P14.G.2 — Bucketed re-extract diagnostic** — re-extract reply now surfaces the full Correspondent source distribution: 0-article (needs backfill), 1-article (will re-attempt), ≥2-article (already split). Points at the right command for each bucket so users don't have to guess.
- **P14.H / H.2 / H.3 — Backend stability under load** — three layered concurrency fixes after observed crashes during reprocess + IMAP collisions:
  - **P14.H**: `_ARTICLE_PIPELINE_LOCK` + status singleton in `chat.py` covering reprocess + reextract handlers — fast-fail "already running" reply when user fires a second batch.
  - **P14.H.2**: lock moved INSIDE `_summarize_articles_background` itself so every entry point (chat reprocess, chat reextract, IMAP poll fan-out, batch backfill, single-source backfill) serializes through the same FIFO `_PROCESSOR_LOCK`. Closes the IMAP-burst race that was the real crash root cause.
  - **P14.H.3**: per-model semaphores in `ollama_service.py` (gemma4=1 concurrent, phi4-mini=2, embed=4). Caps Ollama queue depth so background fan-out (curator brain, mental_model_inference, etc.) can't collapse it. Also fixed per-article entity extraction from `asyncio.create_task` (fire-and-forget escaped the lock) → `await` (stays inside lock window).
- **P14.RES — Resilience pass (event dedup + IMAP cap + startup defer + background jobs)** —
  - Removed duplicate `source_ingested` emits from `correspondent_processor.ingest_newsletter`/`ingest_forward` — `source_store.create()` already emits as actor='system' and the @correspondent emit was doubling every brain dispatch (mental_model + stance + anticipatory_draft) per newsletter.
  - IMAP per-cycle batch cap of 5 emails (`agents/correspondent.py`) — bursts no longer fan out dozens of background article-processing tasks. Excess queues for next poll cycle.
  - `memory_manager` scheduler sleeps 5 minutes after startup before first iteration — was firing Tier 3 gemma4 work immediately on backend boot, competing with IMAP catch-up.
  - `reprocess articles` + `re-extract all` chat handlers now spawn `asyncio.create_task(_run_*_bg)` and return immediately. Chat connection closes within 1s; work proceeds under the lock. Status visible via `pipeline status` intent. Fixes the "3-min HTTP hang then WebView reload" symptom that looked like a backend crash.
- **P14.MEM — Move background gemma4 callers to phi4-mini** (`backend/services/correspondent_processor.py`) — `classify_email` and link classification flipped to `ollama_fast_model`. IMAP was hitting gemma4 on every newsletter via `classify_email`, keeping the 9.6 GB model pinned in memory permanently via warmup pings. With these flips, gemma4 only loads when user actually chats; idle Ollama footprint drops from ~14 GB to ~4 GB on 18 GB Macs. Gemma4 evicts naturally after 10 min idle.
- **P14.DX — `diagnose extraction` chat intent** (`backend/services/article_extraction_diagnostic.py`) — read-only analyzer. Walks every email/forward source, runs each heuristic independently, captures HTML/text structural markers, classifies each source as "split correctly" / "probable misfire" / "probable genuine single-article". Writes a JSON report to `~/Library/Application Support/LocalBook/diagnostics/article-extraction-<ts>.json`. Chat reply summarizes; full per-source detail in the JSON. **Data-driven extraction improvements depend on running this first.**
- **P14.EXT — Marker-based header split + HTML→text fallback** (`backend/services/article_extractor.py`, `backend/api/chat.py`) — diagnostic revealed TLDR-style newsletters (6 H1s wrapped in nested `<div class="container"><div class="text-block">`) returned 0 from the old sibling-walk headers heuristic, falling back to text_separators (2 articles instead of 6). Rewritten as marker-based: inserts unique boundary string before each target header (prefers H1, falls back to H2/H3), serializes the soup, splits on the marker. Works for both flat and nested layouts. Also added HTML→text fallback in `extract_articles` for Beehiiv-style sources with empty `body_text` but intact HTML. `re-extract all` updated to walk every source and replace only when new extraction yields MORE articles than current count. **Fixture-validated**: TLDR-shape 2→6, Beehiiv-shape 1→4. **User-verified**: fresh IMAP ingests of TLDR newsletters now produce 5-6 articles each.
- **P14.CHATCACHE — Per-notebook chat cache moved to sessionStorage** (`src/components/ChatInterface.tsx`) — user reported chat history vanishing when switching notebooks and returning. Root cause: the old `useRef<Map>` cache lived on the ChatInterface component instance. Different notebooks have different saved canvas layouts in localStorage (single leaf vs split, different leaf IDs), causing React to unmount/remount CanvasPanel on switch and wiping the ref. Cache now lives in `sessionStorage` under key `lb_chat_cache_v1` — survives any remount, auto-clears on app close. Three effects: save outgoing on notebook switch, restore on first mount, continuously persist on every message change.
- **P14.BATCH — Combine classify + summarize + section into one phi4-mini call** (`backend/services/article_batch_processor.py`, `backend/services/article_sectioner.py`, `backend/services/correspondent_processor.py`) — per-article LLM cost was 3 separate phi4-mini calls × ~30s each = ~90s per content article. Combined into ONE phi4-mini JSON call returning `{kind, kind_confidence, summary, topic_tags, match_existing_id, proposed_new_section, section_confidence}`. For non-content articles, the LLM is instructed to leave summary/section fields null, so we still get the kind decision in one call. `_summarize_articles_background_unlocked` rewritten to use the batch when `needs_batch` (no kind classification yet OR no summary). `assign_section` refactored: `apply_section_verdict` extracted as pure persistence so the batch can apply its own verdict without a second LLM call. Standalone `assign_section` retained as fallback. **3x speedup on the per-article pipeline.** **Fixture-validated**: single phi4-mini call returned all four decisions correctly on a Ramp newsletter — kind=content (0.95), section matched existing "AI Accounting" id at 1.0 conf.

### Polish + bug fixes (Q-batch, 2026-06-10)
- **Q1 — Article titles** — Newsletter article cards were saving paragraph fragments / chrome / URLs / HTML soup as titles for ~90% of articles. Five iterations landed at the right architecture: the LLM-written summary's first sentence IS the title. Backend refresh handler + ingest pass + frontend renderer all prefer the summary unconditionally when summary is non-HTML non-chrome prose. Strict body-extraction gate is now the fallback. User-verified: 49/80 cards cleaned in the refresh run.
- **Q2 — `refresh_titles` chat intent** — `@correspondent refresh titles` walks every article through the new logic. Handles `refresh titles / fix article titles / rebuild titles`.
- **Q3 — Entity denylist expansion** — locations + newsletter chrome ("Sign Up", "View Online", country names) filtered at read-time so existing noisy rows clear without a purge.
- **Q4 — Cluster fence rendering** — `whats_hot deep` + `cluster_deep_read` replies prefix the `json-correspondent-hot-clusters` fence with `\n\n`.
- **Q5 — Sender-diversity gate** — Deep-read CTA threshold relaxed from `≥3` to `≥2` unique senders.
- **Q6 — Manual approves logged to routing telemetry** — `approve_queued` records `decision_verb='manual_route'` + `bias_applied='user-override'`. Histogram gained a third "manual approve" series.
- **Q7 — Dashboard empty states** — Per-tile fallback copy ("populates after next poll", "learns from your manual approves") + 5-bullet "why some tiles show —" explainer with `@correspondent sync now` trigger.
- **Article click 404 fix** — `ChatInterface.tsx` listener was throwing away the `notebookId` from `lb:openSource` events; cross-notebook cluster clicks now open the article's actual notebook.

### Process / docs
- **Session housekeeping rules** added to `CLAUDE.md` — STATUS.md / capability docs / CHANGELOG / READFIRST memory are first-class deliverables, updated as milestones land, not at release-tag time.

### Known gaps — closed by Phase 14 above
*(Phase 14 was originally listed here as gating the tag; all four items shipped and are now logged under Phase 14.)*

### Pre-tag punch list (small, not blocking)
- `pip-compile` regen of `requirements.txt` for new deps (`imap-tools`, `mail-parser`, `aiosmtplib`).
- Weekly journal toggle checkbox in `CorrespondentSettings.tsx`.
- Version bumps in `package.json` / `tauri.conf.json` / `Cargo.toml` / `README.md`.

### Deferred to post-v2.0
- **F. Always-on synthesizer sidebar** — needs a new real-time UI surface; conscious scope cut.
- Nightly cluster recompute scheduler, per-notebook entity denylist UI, Settings UI for unsubscribe blocklist, persistent entity watchlist.

---

## v1.8.0 — Studio UI Redesign, iPhone Scan Capture, Sidecar Lifecycle, Multi-Provider LLM

### Highlights
- **Studio redesigned** — One unified drawer + two slim entry bars (chat-area slim strip + LeftNav rainbow) replaces the old 9-pill ActionBar and tabbed Studio panel. 6 generation types including Cards (Flash Cards).
- **Studio documents now read like the chat** — Explicit markdown presentation brief (headers, bold, lists, tables, scan-ability) added to every doc generation prompt.
- **iPhone Scan Capture** — Continuity Camera fully integrated in-process via `AVCaptureDevice` + multi-page Scan Documents sessions. Portrait preview by default, rotate button, Return-to-capture.
- **Memory steward** — New module that owns Ollama RAM hygiene, evicts non-essential models before each scan so the vision working set fits a 16 GB box.
- **Signed + notarized releases** — `release.sh` now does codesign + `xcrun notarytool` + stapler + Gatekeeper verify end-to-end with safe identity injection (never committed).
- **Multi-provider LLM foundation** — New `services/llm_provider.py` routes models to Ollama or `llama_server`; Ollama↔OpenAI translator covers generate + chat + streaming.
- **Sidecar lifecycle + one-click swap** — `SidecarManager` spawns `llama-server` as a child process with health polling + graceful shutdown. Bonsai-8B is selectable from the Health Portal Locker.
- **Library main view** — New type-grouped accordion + universal Download per kind. Per-item PDF / PPTX export menu on canvas cards.
- **Main nav redesign** — Word-button strip (Chat / Library / Constellation / Timeline / Curator) + ⌘1-⌘5 / ⌘K command palette + pulse-on-change.
- **Voice Profile robust to LLM shape drift** — Settings → Voice no longer crashes when the LLM that builds the profile returns an object where the UI expected a string (React #31).

---

### Studio UI redesign — chat-area slim bar, LeftNav rainbow, canvas-contained drawer
- **`src/components/studio/StudioLauncher.tsx` + `StudioDrawer.tsx`** — Replaced the 1437-line `ChatActionBar` 9-pill row, the inline per-type popovers, and the tabbed `Studio.tsx` panel with one unified drawer + two slim entry bars. Chat-area variant is a near-flush `⌃ Studio ⌃` strip above the chat input; LeftNav variant has a rainbow accent line (animates during generation) + STUDIO label + 5 tab icons. Drawer mounts inside `CanvasPanel` with `absolute` positioning so it overlays only the canvas — LeftNav and top nav stay interactive.
- **6th drawer type: Cards (Flash Cards)** — Layers icon, fuchsia accent. Per-type config: count slider, difficulty, tutor gender, tutor accent (us/uk), autoplay toggle, include-visuals toggle. Drops a `flashcards` canvas item; `FlashcardsCanvasTile` self-generates the deck on mount.
- **Audio: "Accent" → "Accent / Language"** — Dropdown contains real languages, not just US/UK accents. Restored Hindi (regression from earlier rewrite), added German. Extracted to a shared `ACCENT_LANGUAGE_OPTIONS` constant.
- **Video: Accent/Language + Narrator gender** — Previously hardcoded `accent: 'us'` with no UI for narrator gender. Both controls now in the drawer, persisted to localStorage.
- **Per-item export menu on canvas cards** — `⋯` menu in the expanded header of `document` / `note` / `chat-response` cards: Download PDF (`contentService.downloadAsPDF`, layout='clean') and Export to Slides (dispatches `openExportModal`). Replaces the old standalone PPTX + PDF pills with a contextual affordance.
- **`createFlashcardsDeck` listener restored in `App.tsx`** — Silent regression: `FlashcardsCanvasTile` dispatches this event for gap-analysis "Quiz me on this" follow-on decks, but the listener died with `ChatActionBar`. New listener mounted next to `lb:openLibraryItem`.
- **Library main view (`src/components/Library.tsx` + `quiz_store.py` + `visual_store.py`)** — Type-grouped accordion, click-to-open canvas tombstones, universal Download per kind.
- **Main nav redesign (`src/components/layout/MainNav.tsx`)** — Replaced view-selector dropdown with word-button strip (Chat | Library | Constellation | Timeline | Curator). Added ⌘1-⌘5 / ⌘[ / ⌘K shortcuts, command palette, subtle pulse-on-change.
- **Save-as-Note refactor** — Collapsed the parallel Findings surface into Sources/Notes with a one-time migration so saved items are visible + RAG-indexed.

### Studio document output quality — explicit markdown presentation brief
- **`backend/services/output_templates.py`** — Added `PRESENTATION_QUALITY` constant: ~13-line brief covering `##` / `###` headers, `**bold**` for key terms, `*italics*` sparingly, lists for 3+ enumerated items, tables for side-by-side comparisons, blockquotes for sourced quotes, `---` between major sections only, `` `inline code` `` for literals, short paragraphs, one-line takeaway-then-evidence section openings, no preamble lede, scan-test. Injected into `build_document_prompt` (both template + no-template paths) — covers every `DOCUMENT_TEMPLATES` doc type automatically.
- **`backend/api/content.py`** — Imported `PRESENTATION_QUALITY` and injected into both custom-skill fallback paths (streaming + non-streaming). Root cause: chat-side `rag_generation.py` has had an explicit `PRESENTATION QUALITY` block for a while, which is why chat answers read like well-formatted docs; Studio's prompt builder was missing the equivalent so flat-prose-with-no-headings became the failure mode. 7B models reliably follow EXPLICIT format instructions; they unreliably infer them from voice exemplars.

### Voice Profile defensive coercion — fix React #31 from LLM shape drift
- **`src/components/settings/VoiceProfileSection.tsx`** — Settings → Voice was crashing on one of three machines because the LLM that builds the profile (`phi4-mini` in `voice_engine.py`) produced an object (e.g. `{"vocabulary": {"type": "academic"}}`) where the UI expected a string. `json.loads()`-only validation let it through; React refused to render the object. Frontend now types every field as `unknown`, coerces via `renderField()` (strings pass, objects `JSON.stringify`, nullish → fallback) and `renderInterests()` (flattens any shape into `string[]`, peels common object keys: `name` / `topic` / `interest` / `label`). UI is robust to any backend shape.

### Sprint 9.10 — Vision pipeline reliability (memory steward + working vision default)
- **Diagnosed silent capture failure** — Captures uploaded from the QR-flow iPhone page were getting stuck at "processing" with `ollama ps` never showing the vision model. Root cause was twofold: (a) `ibm/granite3.3-vision:2b` reliably segfaults the Ollama 0.23 llama-runner on Apple Silicon (same fault address `0x18c0a25e8` every call → it's a model-runner / model-file bug, not OOM), and (b) when running the original `granite3.2-vision` flow alongside `olmo-3:7b-instruct + phi4-mini + snowflake-arctic-embed2` the runner did legitimately OOM because the working set exceeds ~13 GB.
- **`backend/services/memory_steward.py`** — New module that owns Ollama RAM hygiene. Three coroutines: `loaded_ollama_models()` (queries `/api/ps`), `unload_ollama_model()` (POST `/api/generate` with `keep_alive: 0`), and `free_for_pipeline(keep, *, reason)` which evicts everything outside the caller-supplied keep set. Tolerant of the `:latest` tag (so config-style names match Ollama's reported names), guarded by an `asyncio.Lock`, all errors swallowed-and-logged so a memory-mgmt failure never breaks the scan pipeline.
- **`backend/services/scan_pipeline.py`** — `classify_and_ocr` now calls `free_for_pipeline({vision, DOC_CLEANUP_MODEL, PHOTO_ENRICH_MODEL, embedding_model})` once at the top, before the first vision call. Effect on the typical 16 GB box: the chat main model (~6 GB) gets evicted, leaving comfortable room for vision (~4-5 GB). Working set is computed dynamically via the new `_ocr_working_set()` helper so a future config where main IS the vision model (e.g. `gemma4:e4b`) collapses to a single-model resident state with zero churn.
- **`backend/config.py`** — Default `vision_model` switched from `ibm/granite3.3-vision:2b` to `granite3.2-vision:2b` (3.5 GB, `/api/generate` API, the official Ollama-team build). Diagnosis: the IBM 3.3 community tag reliably crashes the Ollama 0.23 llama-runner on first inference (same fault address every call → upstream model-file bug, not OOM). Verified granite 3.2 returns proper vision descriptions in 5 s end-to-end with the full chat working set resident. With the default `olmo-3:7b-instruct` main model, `memory_steward` evicts olmo (~6.3 GB) before each scan so the OCR working set (vision 3.5 GB + phi4-mini cleanup 3.1 GB + embed 1.1 GB ≈ 7.7 GB) sits well under a 16 GB ceiling. Tradeoff: one-time ~3-5 s reload of olmo on the user's next chat after a scan. The IBM Granite 3.3 entries stay in the registry so users can opt back in once the upstream Ollama bug is fixed.
- **`src/components/ScanQRBadge.tsx`** — `page_error` events now stash `event.error` in a `lastError` state, auto-expand the dropdown, and render a red `AlertCircle` banner with the actual backend message. When the error contains "model runner" we add a one-liner hint pointing the user at closing other Ollama-using apps. Replaces the previous behaviour where the QR badge would just show a small red counter and the user had no idea what failed.
- **`src/components/ScanQRBadge.tsx` — `PageStatus.error?: string`** added so per-page errors can be surfaced later in the page-grid view if we want.

### Sprint 7 — Continuity Camera sidecar
- **`src-tauri/tools/continuity-camera/`** — New Swift CLI sidecar (`ContinuityCamera.swift`) that captures one image from a paired iPhone and returns the path as JSON. After two dead Apple API paths on macOS 26 Tahoe (`NSPerformService "Capture.ImportImage"` removed; `ICDeviceBrowser` no longer enumerates Continuity iPhones — confirmed via `pbs -dump_services` and Image Capture.app), settled on **AVCaptureDevice `.continuityCamera`** as the only public path that works.
- **Tauri wiring** — `tauri.conf.json` registers the sidecar as `externalBin`; `lib.rs` exposes `trigger_continuity_camera` command that spawns it and parses JSON. `Info.plist` declares `NSCameraUsageDescription`.
- **Entitlements / signing** — `com.apple.security.device.camera` on the sidecar; dual-mode `build.sh` signs with Developer ID when available, adhoc otherwise. Deployment target bumped to macOS 14 (required for `.continuityCamera`).
- **Tahoe Info.plist compliance** — `NSCameraUseContinuityCameraDeviceType` added to the main app's `Info.plist` and embedded into the sidecar binary via `-sectcreate __TEXT __info_plist` (without this key, AVCaptureDevice silently returns zero Continuity iPhones on macOS 14+). New `ContinuityCamera-Info.plist` carries the bundle id, usage description, and the opt-in key for the sidecar.

### Sprint 9.1 — Continuity Camera moved in-process (sidecar deleted)
- **Why the sidecar had to go** — Even with the right `importFromDeviceIdentifier` placeholder and a correctly-installed `NSServicesMenuRequestor`, the Swift sidecar would auto-populate the AppKit menu with iPhone capture items but tapping one did nothing: the captured image data never reached our `readSelection:`. Root cause: macOS's pasteboard-services routing keys off Launch Services-registered `.app` bundles, and a single-file adhoc-signed sidecar binary isn't registered as one. LocalBook.app *is* registered, so the only reliable fix is hosting the responder inside LocalBook itself.
- **`src-tauri/src/continuity.rs`** — New module (~480 lines) implementing the full Insert-from-iPhone flow in Rust via `objc2 0.6` + `objc2-app-kit 0.3`. Defines `LBContinuityResponder` (an `NSResponder` subclass conforming to `NSServicesMenuRequestor`), installs it into the main window's responder chain (between `contentView` and the window), pops an `NSMenu` containing the magic `NSMenuItem` placeholder, and bridges back to tokio via a `oneshot::channel` with a 3-minute capture budget.
- **`src-tauri/src/lib.rs`** — `trigger_continuity_camera` is now a thin wrapper around `continuity::trigger(app)`; the legacy `camera_id` / `include_non_continuity` params are accepted-and-ignored so the frontend doesn't need to change. `tauri_plugin_shell::process::CommandEvent` import dropped.
- **Sidecar fully removed** — Deleted `src-tauri/tools/continuity-camera/` (Swift source, build script, entitlements, Info.plist), both pre-built `src-tauri/binaries/continuity-camera-*-apple-darwin` binaries, the `externalBin` entry in `src-tauri/tauri.conf.json`, the Step-2 sidecar build in `build.sh`, and the matching initial-install + rebuild blocks in `install.sh`. `release.sh` comment updated. Net effect: one fewer signed binary to ship, one fewer entitlements file to maintain, zero IPC.
- **Bonus bug fixes** — The old "10 dismissals to close" bug (recursive auto-repop on menu cancel) is gone; cancel now just resolves the oneshot once and restores the responder chain. Multi-page Scan Documents from the iPhone returns N image paths in a single command response, which `RichNoteEditor.runInlineOcr` already handles via `/scan/ocr-batch`.
- **New deps (macOS-only)** — `objc2 = "0.6"`, `objc2-app-kit = "0.3"`, `objc2-foundation = "0.3"` added to `Cargo.toml` under `[target.'cfg(target_os = "macos")'.dependencies]`. All three were already in the transitive graph via `window-vibrancy 0.6` so the lockfile barely changes.

### Sprint 9.9b — Continuity Camera UX pass (rotation + keyboard)
- **Portrait preview by default** — iPhone sensor streams landscape natively; 9.9's window displayed the video sideways when users held the phone the way most people actually do for doc capture. Capture window is now portrait-shaped (540×780) and both the preview layer connection and the photo output connection call `setVideoRotationAngle(90)` via the AVCaptureConnection modern rotation API, so the saved JPEG is oriented correctly too.
- **Rotate button** — A `Rotate` button on the left of the button row cycles `0° → 90° → 180° → 270° → 0°`. Applies to both the preview and the photo output in one shot, so turning the phone sideways for a long whiteboard works without editing the file after the fact.
- **Return/Enter captures** — Capture button is now the window's default button; pressing Return fires it. No reaching for the mouse.
- **Diagnostic logs** — Rotation support/failure (`isVideoRotationAngleSupported`) is now logged per connection so users can see if their Continuity device refuses a given angle.

### Sprint 9.9 — Continuity Camera pivot to AVCaptureDevice (the right architecture)
- **Why we pivoted** — Eight sprints chasing `NSMenuItemImportFromDeviceIdentifier` proved Apple's menu-substitution machinery only fires from the menu-bar tracking loop. The "right" way for a button-driven Tauri app is the same mechanism browsers use via `getUserMedia`: enumerate the iPhone as an external camera (`AVCaptureDeviceTypeContinuityCamera`) and drive the capture session ourselves.
- **`src-tauri/src/continuity.rs`** — Full rewrite (~650 lines). Discovers Continuity Camera devices via `AVCaptureDeviceDiscoverySession`, builds an `AVCaptureSession` with `AVCapturePhotoOutput`, and shows a native 720×540 NSWindow centred on screen with `AVCaptureVideoPreviewLayer` (live iPhone feed) plus `Capture` and `Cancel` buttons. `LBCaptureController` (NSObject subclass) owns the window/session and handles button actions; `LBCapturePhotoDelegate` (AVCapturePhotoCaptureDelegate) writes the resulting JPEG to `~/Library/.../scans/continuity/` via `NSData.writeToFile:atomically:` and hops back to the main thread via `performSelectorOnMainThread:` to close the window and send on the existing oneshot channel.
- **`src-tauri/Cargo.toml`** — Added `objc2-av-foundation`, `objc2-core-media`, `objc2-quartz-core` (all 0.3); trimmed AppKit features to the new UI surface (`NSButton`, `NSColor`, `NSScreen`, `NSTextField`); dropped `NSMenu*`, `NSResponder`, `NSPasteboard*`, `NSEvent` features that the menu approach required.
- **`src/components/RichNoteEditor.tsx`** — Toast now reads "Opening capture window… frame the page on your iPhone, then click Capture." matching the new programmatic flow.
- **Sprints 9.1–9.8 retired** — `LBContinuityResponder`, `NSServicesMenuRequestor` impl, menu placeholder injection, services-type registration, all gone. The `trigger_continuity_camera` Tauri command surface is unchanged so the JS frontend keeps working without edits.

### Sprint 9.8 — Continuity Camera: Edit menu integration (dead-end, see 9.9)
- **Root cause of Sprints 9.1–9.7 failures** — `importFromDeviceIdentifier` substitution ONLY fires during the menu-bar tracking loop (user physically clicks a menu bar item). `popUpContextMenu`, `sendEvent`, and standalone `popUpMenuPositioningItem` never trigger it. Every native macOS app (TextEdit, Notes, Pages, Keynote, Finder) uses the menu bar.
- **`src-tauri/src/continuity.rs`** — Injects the placeholder into the Edit menu bar submenu (matching TextEdit/Notes pattern). No more programmatic popups. Registers image return types (`public.tiff`, `public.png`, `public.jpeg`, `com.adobe.pdf`, `public.file-url`) with services system. Responder stays as `firstResponder` awaiting `readSelectionFromPasteboard`. (Replaced in 9.9.)
- **`src/components/RichNoteEditor.tsx`** — Toast updated to direct user: "Click Edit in the menu bar, then choose your device under Import from iPhone or iPad." (Replaced in 9.9.)

### Sprint 9.3 — Continuity Camera identifier fix (menu was greyed-out)
- **Root cause** — The placeholder menu item's identifier was hardcoded as the literal string `"NSMenuItemImportFromDeviceIdentifier"`, but the actual runtime value of the AppKit extern constant is an opaque string that does NOT equal the symbol name. AppKit never recognised the placeholder → Continuity Camera substitution never engaged → menu showed a greyed-out "Insert from iPhone" label with no device submenu.
- **`src-tauri/src/continuity.rs`** — Now imports the real `NSMenuItemImportFromDeviceIdentifier` constant from `objc2-app-kit`. Also broadened `validRequestor` to return `self` for ANY non-nil returnType when sendType is nil (covers Take Photo images, Scan Documents PDFs, and Add Sketch). Added diagnostic log of the actual identifier value.

### Sprint 9 — iPhone-side capture + inline OCR insertion
- **iPhone owns the capture experience** — `src-tauri/tools/continuity-camera/ContinuityCamera.swift` rewritten on top of Apple's documented `NSMenuItem.importFromDeviceIdentifier` flow. The Mac shows a tiny "Connecting to iPhone…" launcher; AppKit auto-pops a contextual menu populated with iPhone-side capture modes (Take Photo, Scan Documents, Add Sketch); the user picks once and then drives the rest from their iPhone screen — shutter, framing, multi-page batching all happen there. Multi-page Scan Documents returns N images in a single sidecar invocation. Replaces the old AVCaptureDevice live-preview window. Two non-obvious correctness requirements kept biting us before this stuck: (1) the menu must contain an `NSMenuItem` whose `identifier` is `NSMenuItem.importFromDeviceIdentifier` — AppKit *replaces* this placeholder with iPhone items at open time, so an empty menu silently falls back to generic Services items that never reach the iPhone; (2) the receiving `NSResponder` (an `NSView` subclass conforming to `NSServicesMenuRequestor`) must be the key window's `firstResponder`, otherwise AppKit's responder-chain walk never hits our `validRequestor`.
- **Frontend collapsed to one menu entry** — The Mac-side scan menu used to expose two iPhone variants (Scan Documents / Take Photo). Now a single "📱 Insert from iPhone…" entry; the iPhone screen makes the same choice with a much better UI.
- **Inline OCR → open note** — Captures and file-picker scans now OCR through the new `POST /scan/ocr-batch` endpoint (`backend/api/scan.py`) and append the merged markdown into the *currently-open* note at the cursor position via `editor.getTextCursorPosition()`, instead of forking a separate scan note. Backend pipeline refactored: `services/scan_pipeline.py` extracted `_ocr_pages_and_merge()` shared core, added `process_batch_inline()` returning `{merged_text, page_texts, total_pages, chars}`.
- **Frontend consolidation** — `RichNoteEditor.runInlineOcr()` is now the single source of truth used by the file picker, single-shot Continuity capture, and the multi-page session-finish handler. `ScanSessionPanel` gained an optional `processBatch` prop so its progress bar drives the same pipeline. `scanService.ocrBatchWithProgress()` shares the SSE reader with `processBatchWithProgress` via a typed helper.
- **Dead code removed** — `CameraPickerModal.tsx` deleted (AppKit now picks the iPhone). Tauri command `list_continuity_cameras` and the `ContinuityCameraInfo` Rust struct removed from `src-tauri/src/lib.rs`. The legacy `--camera` / `--include-non-continuity` sidecar flags are accepted-and-ignored for backward compat. The old `--list` mode stays — still useful for diagnostics.

### Sprint 8 — Multi-page scan sessions
- **`src/components/ScanSessionPanel.tsx`** — Thumbnail grid with reorder/delete/retry, drives the batch flow from the note editor.
- **`src/services/scanSession.ts`** — Versioned `localStorage` persistence so a session survives reload.
- **`src/services/scanService.ts`** — SSE client mirroring `uploadWithProgress` for per-page progress.
- **Backend `POST /scan/process-batch`** — New SSE endpoint in `backend/api/scan.py` + `process_batch` in `scan_pipeline.py`. Merges pages with `--- PAGE N ---` markers. Fixed duplicate-class bug and a broken `ws_manager` import (→ `broadcast_update`) picked up along the way.

### Signing + notarization pipeline
- **`release.sh`** — Pre-flight checks for `APPLE_SIGNING_IDENTITY` / `APPLE_TEAM_ID`; dynamically injects the signing identity into `tauri.conf.json` at build time (never committed); adds notarization (`xcrun notarytool submit --keychain-profile localbook-notary`) + stapling + Gatekeeper verify. Old standalone `scripts/build-signed-release.sh` removed.
- **`backend/build_backend.sh`** — Dual-mode: Developer ID + hardened runtime + entitlements when the env var is set, adhoc fallback otherwise. Signs the PyInstaller bundle and every nested binary.
- **`build.sh` / `install.sh`** — Both now invoke the sidecar build before `npm run tauri build` so end-user installs produce a working (adhoc-signed) sidecar without requiring a Developer Program membership.
- **Build robustness** — `install.sh`'s rebuild path was missing the sidecar build entirely (it was only in the initial-install branch), and Tauri build failures were being coerced to warnings, masking sidecar problems. Both paths now build the sidecar, both unmute its stderr, and both fail loudly with a clear pointer to the manual recovery command. `build.sh` and `install.sh` now also hard-fail with a clear message if `src-tauri/binaries/continuity-camera-*` are missing before invoking `tauri build`. Fixed a pre-existing latent bug where `install.sh`'s rebuild error path called a nonexistent `error` helper (real helper is `fail`).
- **Skip DMG in dev/install builds** — `build.sh` and `install.sh` now pass `--bundles app` to `tauri build`. Tauri's `bundle_dmg.sh` uses AppleScript to set DMG window metadata and fails on machines without Automation permission. End-user installs only need the `.app`; `release.sh` continues to build the full DMG for notarized distribution.
- **`.gitignore`** — Blocks `.signing.env`, certificates, provisioning profiles, notarization zips, and sidecar build outputs from ever reaching the repo.

### Sprint 8 follow-up bug fixes
- **Scan button no longer overlapped by close-X** — `RichNoteEditor` header row now reserves `pr-10` so the parent's absolute-positioned close button (`top-3 right-3`) doesn't sit on top of the Scan button.
- **Scan session no longer leaks across notes** — `ScanSessionState` now carries `noteId`; `loadSession(noteId)` filters by it. Schema bumped to `v2` (legacy `v1` payloads are dropped on first read). Symptom was: any abandoned scan session resurrected itself on every freshly-created `+Note`, even when the user just wanted to type a manual note.
- **Sidecar: strict Continuity-only selection + richer diagnostics** — Removed the silent fallback to `devices.first` that let stranded virtual cameras (mmhmm, OBS, etc.) hijack the session. Discovery now also enumerates `.builtInWideAngleCamera` purely for diagnostics, prints every camera with manufacturer / modelID / uniqueID to stderr, and the failure path returns a multi-line checklist that varies based on whether AVFoundation saw 0 cameras (permission / Info.plist issue) vs. saw cameras but no Continuity device (Continuity itself off, or stale DAL plugin to remove from `/Library/CoreMediaIO/Plug-Ins/DAL/`).

### Curator + sources fixes
- **Weekly-wrap single-flight** — `CuratorAgent.generate_weekly_wrap_up()` (and `generate_morning_brief()`) are now wrapped in async lock + 5-minute / 90-second cache. Symptom was: a long, populated wrap the user was reading would get clobbered by a near-empty second wrap from a concurrent caller (chat intent + UI poll, or scheduler + manual). The save endpoint also gained a guardrail that refuses to overwrite a same-day wrap with non-empty narrative using one whose narrative is empty.
- **Source move-between-notebooks rewrite** — Old endpoint hard-failed with "Source has no content to re-index" for any source whose text lived in LanceDB but not `source.content` (web captures, collector items, sources processed via background path). New endpoint: (1) preserves *every* metadata field (tags, url, author, dates, notes, web/collector provenance, content_date) instead of dropping all but type/format/content; (2) verifies target notebook exists; (3) treats empty-content sources as a metadata-only move with `status=needs_reindex` instead of erroring; (4) if re-ingest fails after the move, returns 200 with a `reindex_error` field so the source ends up in the target notebook with `status=failed` instead of being lost altogether; (5) uses `INSERT OR REPLACE` to flip `notebook_id` atomically — no window where the row exists in both notebooks or neither.
- **Source organization (NotebookLM-style sort)** — New sort dropdown above each notebook's source list, persisted to `localStorage` (`localbook.sourcesList.sort`). Modes: Recently added (default), Oldest first, Title A→Z, Title Z→A, By type (groups note / collected / format), Largest first. Implemented client-side in `SourcesList.tsx` so it's instant; backend already returned `created_at` so no server change was needed beyond surfacing the field on the `Source` TS type.
- **Continuity Camera: per-machine camera picker** — When more than one camera is available (paired iPhone + iPad + built-in FaceTime + leftover virtual cams), the user can now pick which one to scan with. New sidecar `--list` mode enumerates every device AVFoundation sees as JSON; new `--camera <uniqueID>` flag forces a specific device; new `--include-non-continuity` flag lets a built-in / external camera be used as a fallback when no iPhone is around. New Tauri command `list_continuity_cameras` and an updated `trigger_continuity_camera(camera_id, include_non_continuity)`. New React `CameraPickerModal` with iconography per device type, a "Remember this choice" toggle, and persistence to `localStorage` (`localbook.continuityCamera.preferredId`) so subsequent scans skip the picker. Strict iPhone-only behaviour is preserved when no camera is explicitly chosen — virtual / built-in cams are still excluded by default.

### Sidecar process management
- **`services/sidecar_manager.py`** — New `SidecarManager` singleton that spawns `llama-server` as a child process, polls `/health` until ready (45 s default timeout), and terminates cleanly on shutdown (SIGTERM → SIGKILL fallback). Layered config: env vars → `user_preferences.json → sidecar` → built-in defaults (binary at `~/src/llama.cpp/build/bin/llama-server` or PATH, model at `~/.localbook/models/bonsai/Bonsai-8B-Q1_0.gguf`, port 8090).
- **Binary + model auto-discovery** — Checks source-built llama.cpp location first (needed for Q1_0 since Homebrew's formula lags), falls back to `/opt/homebrew/bin/llama-server`, then `PATH`.
- **Foreign-process detection** — If the configured port already answers `/health`, the manager adopts the existing sidecar rather than refusing to start. Status API reports `owned: false` so the UI can disable the Stop button for sidecars launched outside the backend.
- **FastAPI lifespan integration** — Auto-starts the sidecar in a background task when the active `main_model` or `fast_model` is a `llama_server`-provider model (or `sidecar.auto_start=true` in prefs); stops it during graceful shutdown. Never blocks backend boot — spawn failures are logged, not fatal.

### One-click swap from Locker / LLMSelector
- **`LLMLocker.analyze_swap()`** — Dropped the Phase 1 `LOCALBOOK_ALLOW_SIDECAR_SWAP` env gate. Sidecar models are now first-class swap targets. Retained a fast `/health` pre-check so a ghost request can't silently swap to a dead backend.
- **`POST /evaluator/swap`** — When the target is a sidecar model, auto-invokes `sidecar_manager.ensure_started()` with a 45 s timeout, invalidates the provider health cache, and only then executes the swap. User flow becomes: click **Use** → sidecar warms up → model becomes active → evaluator picks it up from `config.settings`.
- **`LLMSelector`** (frontend) — Removed the Phase 1 "Labs"/disabled state. Sidecar models are selectable; ⚗ Sidecar badge remains so users know what they're picking. Button tooltip explains the 10–20 s warmup on first use.

### Lifecycle control surface
- **`GET /evaluator/sidecar/status`** — Reports `running`, `owned`, `healthy`, `pid`, `uptime_seconds`, `binary_path`, `model_path`, `model_exists`, `port`, `last_error`.
- **`POST /evaluator/sidecar/start`** — Ensures the sidecar is up (blocks up to 45 s). Returns 503 with structured error detail if Metal init / model load fails.
- **`POST /evaluator/sidecar/stop`** — Graceful SIGTERM, 5 s grace, then SIGKILL. Idempotent. Skipped if the process is foreign (not owned by us).

### Health Portal Locker UI
- **Sidecar status card** — New compact card above the Locker grid. Status dot (green / yellow / grey), model filename, uptime, `owned` vs `external process` label. Start/Stop buttons wired to the lifecycle endpoints. Refreshes the locker model list after any state change so Bonsai becomes selectable / de-selectable in sync.
- **Stop button gating** — Disabled with tooltip for foreign sidecars (launched via `scripts/start_bonsai_sidecar.sh` instead of the backend) so the UI never claims power it doesn't have.

### Tests
- `python3 -m services.llm_provider` now also validates `SidecarManager.resolve_config()` and `.status()` without spawning a subprocess, keeping the smoke suite hermetic.

### What Phase 2 delivers end-to-end
The user story `Bonsai benchmark in five clicks` now works:

1. Open Health Portal → **Locker** tab → Bonsai appears in **Main Reasoning Models** (if sidecar healthy) or greyed (if stopped).
2. Click **Start** on the Sidecar status card → llama-server spins up in ~10–20 s.
3. Click **Set as Main** on Bonsai → backend confirms sidecar health, swaps `settings.ollama_model`.
4. Switch to **Evaluator** tab → click **Run** → benchmark runs against Bonsai via the translator built in Phase 1.
5. (Optional) **Save Current as Default** → next boot auto-spawns the sidecar before the first request.

### Deliberately **not** in Phase 2
- Memory/perf metrics in the sidecar status card (planned for Phase 3 dedicated tab).
- Model picker in the sidecar card (Phase 1 registers exactly one sidecar model — Bonsai; picker only matters once there are multiple).
- Evaluator per-run model override (today you must swap first; a future "run with" dropdown would let you benchmark without touching the active config).

### Foundation for non-Ollama backends (multi-provider LLM)
- **`services/llm_provider.py`** — New routing layer with a `Provider` enum (`ollama`, `llama_server`), a `ProviderRoute` dataclass, async/sync health checks with a 10-second TTL cache, and an Ollama↔OpenAI payload translator covering generate + chat, streaming + non-streaming, token usage, and stop sequences. Unknown models fall back to the Ollama route byte-for-byte, so existing behavior is preserved.
- **`ModelInfo.provider`** — New registry field on entries in `known_models.json` (default `"ollama"`). Entries can now be tagged `"provider": "llama_server"` to route them through a locally running sidecar that speaks the OpenAI chat API.
- **`model_registry.refresh_installed_status()`** — Ollama models still checked via `/api/tags`; sidecar models are now marked installed iff the llama-server `/health` endpoint returns 200.

### Call sites threaded through the resolver
- **`services/ollama_service.py`** — `generate`, `chat`, and `stream_generate` now resolve the provider first; Ollama-backed models keep the existing `/api/generate` / `/api/chat` paths, sidecar-backed models translate to `/v1/chat/completions` with streaming SSE parsed back into Ollama-shape dicts so existing callers read `response["message"]["content"]` / `response["response"]` unchanged.
- **`services/rag_llm.stream_ollama()`** — Same routing; token-economy metrics and stop sequences work on either path.
- **`services/model_warmup.py`** — Skips Ollama keep-alive pings for models served by a sidecar (llama-server is always resident).

### Bonsai-8B registry entry
- Added `bonsai-8b` to `known_models.json` (8B params, 1-bit Q1_0 GGUF, 1.16 GB disk, 4 GB RAM min, Apache-2.0, US-origin, `"provider": "llama_server"`). Tagged `experimental` and `sidecar` so it's clearly distinguishable in the UI.

### Evaluator + settings APIs
- **`GET /evaluator/providers`** — New endpoint reporting per-provider health (`ollama`, `llama_server`) with base URL and live status.
- **`GET /settings/ollama/models`** — Now appends registered sidecar models to the returned list when the sidecar `/health` probe succeeds; each row carries a `provider` field for the UI. Uncached response shape is backward-compatible.

### Safety — Phase 1 keeps sidecar models inert in the user UI
- **`LLMLocker.analyze_swap()`** — Rejects any swap to a `llama_server`-provider model unless `LOCALBOOK_ALLOW_SIDECAR_SWAP=1` is set in the environment. When allowed, a live sidecar `/health` check is required before the swap proceeds. Phase 2 (Labs toggle) will flip this gate under UI control.
- **`LLMSelector`** (frontend) — Sidecar models now render with a ⚗ **Sidecar** badge; the Use button shows as disabled "Labs" with a Phase 2 tooltip. Ollama models are unchanged.

### Developer tooling
- **`backend/scripts/start_bonsai_sidecar.sh`** — Convenience launcher. Prefers a source-built `llama-server` at `~/src/llama.cpp/build/bin/llama-server` (needed for Q1_0 since Homebrew's formula lags), falls back to PATH. Supports `--bg` for background mode with logs under `/tmp/bonsai-server.{log,err}`. Reads `BONSAI_MODEL_PATH`, `BONSAI_PORT`, `BONSAI_CTX_SIZE`, `BONSAI_NGL` for overrides.
- **Smoke tests** — `python3 -m services.llm_provider` runs in-memory assertions for the resolver fallback, provider enum parsing, and all four translator functions (generate/chat × stream/non-stream). No pytest dependency introduced.

### Architectural intent
Phase 1 delivers infrastructure only. No user-visible behavior changes on the default Ollama path. Bonsai-8B is wired end-to-end so the Evaluator can benchmark it, but the Locker UI keeps it gated pending Phase 2's Labs toggle + automated sidecar lifecycle.

---

## v1.6.2

### Upload Experience
- **Granular Ingestion Progress** — The file upload progress bar now streams stage-by-stage updates instead of jumping from 0% to 100%; users see the full RAG journey as it happens (receive → detect format → extract text → analyze → chunk → summarize → HyDE questions → embed → index → tag)
- **"Show journey" Expander** — Optional checklist view reveals every stage with a plain-English description of what's happening and why (e.g. "HyDE questions — generating synthetic questions each chunk answers to boost recall at query time")
- **Per-File Progress** — Each file in a multi-file upload gets its own progress bar, stage label, and completion state; overall bar averages across all files
- **New SSE Endpoint** `POST /sources/upload/stream` — Backward-compatible addition; the existing `POST /sources/upload` is unchanged so agent tools, browser extension captures, and direct API callers are unaffected
- **Reusable ProgressReporter** — New `backend/services/progress_reporter.py` threads optional progress events through `document_processor.process()` and `rag_engine.ingest_document()` with a zero-cost no-op fallback for existing callers

---

## v1.6.1

### Chat Agents
- **Multi-Intent Messages** — `@collector`, `@curator`, `@research`, and `@studio` can now handle compound requests in a single message (e.g. "add this URL and set my focus to X"); the classifier decomposes the message and each action runs in sequence
- **Smarter Compound Routing** — Messages like "scrape this video, add the channel, collect daily" now correctly subscribe to the channel, schedule daily collection, and ingest the video in one turn
- **Schedule Keyword Fallback** — "daily", "hourly", and "weekly" in a message are honored even when the LLM classifier doesn't extract them into params

### Sources
- **Consistent YouTube / arXiv Labels** — YouTube videos and arXiv papers now display as `▶️ YOUTUBE` / `ARXIV` regardless of how they were added (chat, browser extension capture, feed-page article, or agent tool); previously some paths mislabeled them as generic `WEB`
- **Full Ingest Pipeline for Chat Adds** — Sources added via `@collector` now run the same pipeline as direct captures, including auto-tagging, content-date extraction, and `document_captured` event logging

---

## v1.6.0

- **YouTube Sources** — YouTube videos now ingest with a full-transcript summary for better retrieval and display as `▶️ YOUTUBE` throughout the app
- **LLM Locker Improvements** — Smarter RAM estimation eliminates false memory rejections; per-model tuning profiles added to the registry
- **Labs Toggle** — Experimental features (LLM Evaluator, Locker) now live behind a toggle in the Health Portal
- **Release Pipeline** — Version badge, download links, and CHANGELOG are all auto-updated on each release
- **Quiz Enhancements** — Studio quizzes now use RAG chunk retrieval for higher-quality questions drawn from the full document corpus; five question types supported (Multiple Choice, True/False, Fill in the Blank, Short Answer, Spot the Error) selectable before generation; choice questions reveal instantly on click with A/B/C/D prefixes matching the Feynman curriculum experience; open-ended answers graded by LLM with partial credit and feedback

---

## v1.5.2

### Audio Processor
- **Main Model Narration** — Video narration now uses the main model instead of phi4-mini for richer spoken language
- **Sentence-Count Guidance** — Replaced explicit word count targets with sentence-count guidance

### Adaptive Collection
- **Stagnation Detection** — Detects when a notebook's collection hasn't found new content in 5+ days (mild → moderate → plateau tiers)
- **Auto-Expand Search** — Automatically widens search queries, lowers confidence floor, and seeds from cross-notebook shared entities
- **Collection Tombstone** — Prominent banner surfaces pending approval items and expansion mode status
- **Morning Brief Integration** — Stagnation status appears in morning briefs and Curator chat
- **Plateau Frequency Reduction** — After 15+ days of stagnation, collection frequency is automatically halved
- **Rejection Reason Tracking** — Collection history now records why items were rejected
- **Auto-Expand Toggle** — Per-notebook toggle to enable/disable adaptive expansion

---

## v1.5

### Video Explainers
- **Video Generation** — Generate narrated explainer videos from notebooks with auto-storyboarding
- **Visual Styles** — Multiple slide styles: classic, dark, whiteboard, and more
- **TTS Narration** — Natural voice narration via Kokoro-82M TTS (50+ voices, 9 languages)

### Feynman Learning Suite
- **Feynman Curriculum** — 4-part progressive learning: Foundation → Building → First Principles → Mastery
- **Teaching Podcasts** — Dedicated teacher/learner audio format (up to 45 min)
- **Learning Visuals** — Progression flowcharts, knowledge maps, and misconception diagrams
- **Self-Tests** — Integrated quiz generation at multiple difficulty levels

### Studio & Content Generation
- **Outline-First Documents** — Multi-step pipeline for deep dives, debates, and curricula
- **Completion Verification** — Post-generation gate ensures all required sections are present
- **Chain-of-Density Audio** — Running summaries between podcast sections prevent topic repetition

### Weekly Wrap-Up & Curator
- **Weekly Wrap-Up** — Monday morning summary of all research activity across notebooks
- **Feed Page Detection** — Collector auto-detects index/listing pages and extracts article links
- **RSS & Feed Pages** — Recurring collection from RSS feeds and content index pages

### Chat & Rendering
- **Markdown Chat** — Chat messages now render full Markdown with inline citations
- **Consistent Formatting** — Unified Markdown rendering across chat, canvas, curator, and all panels
- **Adaptive Response Format** — Auto-detects list, table, step-by-step, and code queries

---

## v1.3

- Flexible drawer panels — Sources and Collector fill available space
- Citation popup portals — tooltips never clipped by sidebar overflow
- Compact chat input, reliable Studio drawer expand/collapse
- Collector: expanded frequencies (2h, 8h, twice daily, every 3 days), full Curator pipeline, frequency picker wizard

---

## v1.20

- People Profiler with coaching notes, goals, and social platform integration
- Curator Agent for cross-notebook intelligence, morning briefs, config inference
- Knowledge Constellation v2: dynamic zoom, concentric rings, tag-based edges, smart labels
- Parallel sub-queries, response format detection, content date extraction
- Memory v2: deep consolidation, user signals, search miss tracking, daily summaries

---

## v1.10

- AI Visual Generator with intelligent type selection and lightbox view
- Horizontal Steps template, vibrant theming for light/dark modes
- Mermaid prewarm for instant rendering, metrics persistence across restarts
- Auto-fix for malformed LLM diagram output

---

## [1.0.3] - 2025-01-14

### ✨ New Features

#### Visual Studio Enhancements
- **AI Visual Generator** — Intelligent visual type selection with 3 options to choose from
- **Horizontal Steps Template** — New simple left-to-right step sequence visualization
- **Lightbox View** — Click any diagram to view full-size in a modal overlay
- **Vibrant Theming** — New color palette that works beautifully in light and dark modes
- **Smart Regeneration** — Clear UX hint to edit input and regenerate visuals

#### Performance & Reliability
- **Mermaid Prewarm** — Renderer preloads on app start for instant diagram generation
- **Metrics Persistence** — Query stats (24h count, avg latency) now persist across restarts
- **Graceful Shutdown** — Metrics auto-save when backend stops

### 🔧 Improvements

- **Mermaid Code Cleaning** — Auto-fix malformed LLM output (single-line code, markdown fences)
- **Template Diversity** — Visual generator ensures different diagram types in options
- **Export in Lightbox** — Copy/PNG/SVG buttons available in expanded view

### 🐛 Bug Fixes

- Fixed Mermaid rendering failures from LLM outputting single-line code
- Fixed query stats resetting to 0 after every rebuild
- Fixed visual panel not stripping citation markers from chat content

---

## [1.0.2] - 2025-01-12

### 🔧 Improvements
- Health portal smoke screen enhancements
- Reranker and main model health check repairs
- Console auto-load with countdown timer
- FlashRank reranker persistent cache fix

---

## [1.0.1] - 2025-01-10

### 🔧 Improvements
- Web multimodal capture implementation
- Notebook list UI fixes (star and source count)
- "Create Visual from this" button in chat

---

## [1.0.0] - 2025-01-09

### 🎉 First Stable Release

LocalBook v1.0.0 represents our first production-ready release with a complete feature set for private, offline document AI.

### ✨ New Features

#### Browser Extension: LocalBook Companion
- **Side Panel Interface** — Browse the web with AI assistance always available
- **Page Summarization** — One-click summaries with key points and concepts
- **Chat with Page Context** — Ask questions about any webpage you're viewing
- **Quick Capture** — Save pages directly to your notebooks
- **Web Search Integration** — Research topics with AI-powered search

#### Quiz & Visual Generation (Studio)
- **AI Quiz Generator** — Create quizzes from your notebook content with customizable difficulty
- **Topic Focus** — Generate quizzes or visuals focused on specific topics
- **Visual Summaries** — Create Mermaid diagrams, timelines, and concept maps

#### Voice & Audio
- **Voice Input** — Dictate questions using speech-to-text
- **Podcast Generation** — Turn documents into audio discussions (enhanced)

#### Credential Locker
- **Secure Storage** — Encrypted storage for site credentials
- **Auto-fill Support** — Credentials available for authenticated content capture

#### Site Search
- **Deep Site Search** — Search across entire websites, not just single pages
- **Crawl Management** — Control depth and scope of site indexing

### 🔧 Improvements

#### RAG Engine v2
- **Query Orchestrator** — Complex queries auto-decompose into sub-questions
- **Parent Document Retrieval** — Retrieves surrounding context for better answers
- **Hybrid Search** — Vector + BM25 keyword search combined
- **FlashRank Reranking** — Cross-encoder reranking for better retrieval
- **Corrective RAG** — Query reformulation when initial retrieval fails

#### Knowledge Graph
- **Entity Extraction** — Automatic extraction of people, organizations, metrics
- **Relationship Mapping** — Track connections between entities across documents
- **3D Constellation** — Interactive visualization of your knowledge network

#### Memory System
- **Persistent Memory** — AI remembers facts about you across sessions
- **Memory Management** — View, edit, and delete stored memories
- **Context-Aware Responses** — Personalized answers based on your history

#### Performance
- **Snowflake Arctic Embed2** — Upgraded to 1024-dim frontier embeddings
- **Phi-4 Mini** — Faster responses with Microsoft's latest small model
- **OLMo-3 7B** — Main reasoning model with 64K context window

### 📦 Document Support

Full support for:
- PDF, Word (.docx), PowerPoint (.pptx), Excel (.xlsx)
- EPUB, Jupyter Notebooks (.ipynb)
- Images with OCR (requires Tesseract)
- YouTube videos (transcript extraction)
- Web pages and entire websites
- RTF, ODT (OpenDocument)

### 🔒 Privacy

- **100% Local** — All processing on your machine
- **No Cloud Required** — Works completely offline
- **No Telemetry** — Zero data collection

### 🛠️ Technical

- Built with Tauri 2.0 (Rust + React)
- Python FastAPI backend bundled via PyInstaller
- LanceDB for vector storage
- Ollama for local LLM inference

---

## [0.6.x] - Previous Releases

### [0.6.6]
- Bug fixes for document processing
- Improved error handling

### [0.6.5]
- Query Orchestrator for complex queries
- Parent Document Retrieval
- Entity Graph tracking

### [0.6.0]
- Migration Manager for seamless upgrades
- Snowflake embeddings upgrade
- Phi-4 Mini integration

### [0.5.x]
- Adaptive RAG with two-tier model routing
- Hybrid search (Vector + BM25)
- FlashRank reranking
- Improved prompt engineering

### [0.2.x - 0.4.x]
- Initial public releases
- Core RAG functionality
- Basic document support

---

## Upgrade Notes

### From v0.6.x
Automatic upgrade. Just replace the app and restart.

### From v0.5.x or earlier
Documents will be re-indexed with new embeddings on first launch. This is automatic but may take a few minutes depending on notebook size.

### From v0.1.x
Data was stored inside the app bundle. Run the migration script BEFORE replacing the app:
```bash
curl -sL https://raw.githubusercontent.com/patsteph/LocalBook/master/migrate_data.sh | bash
```
