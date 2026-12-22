# LocalBook

**Your documents, your AI, your machine.** A private, offline alternative to cloud-based AI assistants.

[![Version](https://img.shields.io/badge/version-2.5.5-blue.svg)](https://github.com/patsteph/LocalBook/releases)
[![Platform](https://img.shields.io/badge/platform-macOS-lightgrey.svg)](https://github.com/patsteph/LocalBook)
[![Python](https://img.shields.io/badge/python-3.13-green.svg)](https://www.python.org)
[![License](https://img.shields.io/badge/license-MIT-yellow.svg)](LICENSE)

---

## What is LocalBook?

Chat with your documents using AI — completely offline and private. Upload PDFs, Word docs, web pages, or YouTube videos, then ask questions and get answers with exact citations.

- 🔒 **100% Private** — Everything runs locally on your Mac
- 📚 **Cited Answers** — AI answers from YOUR files with source citations
- 🌌 **Knowledge Constellation** — 3D visualization of concepts across documents
- 🧠 **Memory System** — AI remembers your preferences across sessions
- 🎙️ **Podcast Generator** — Turn documents into audio discussions
- 🎬 **Video Explainers** — Generate narrated slide videos from your research
- 🧩 **Browser Extension** — Research companion for web browsing
- 👥 **People Profiler** — Coaching and team management with social integration
- 🤖 **Curator Agent** — Morning briefs, weekly wrap-ups, and cross-notebook intelligence

---

## 🎉 What's New in v2.5.5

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

---

## What's New in v2.5.0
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
  and gets 22 tools over MCP (search notebooks, list a notebook's sources, read a source, the
  digest and Curator insights, research jobs, web search, events), a shared memory it reads from
  and writes to, and OpenAI-compatible speech in and out. Verified with Jocasta on a MacBook Pro.
- **Connect Claude Code, Claude Desktop or any MCP agent.** Issue an agent key in Settings ›
  Companions and paste the setup it shows; Claude Desktop gets a one-click extension. Agents
  search one notebook at a time unless you allow all of them. See [docs/MCP.md](docs/MCP.md).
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

---

## What arrived in v2.4.0
**Point LocalBook at a folder and anything that lands in it becomes a source.** Built for a user
whose audio recorder transcribes 1:1s to markdown: the recordings are now searchable, chattable,
and usable in every artifact LocalBook makes, with no step for the user after the recording ends.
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
- **OpenAlex** joins the searchable sites — ~250M scholarly works across every discipline,
  alongside arXiv, PubMed and Semantic Scholar. It works without an account; adding a free
  OpenAlex API key in Settings gives you your own daily budget rather than sharing an anonymous
  pool. Results link to the open-access PDF where one exists.
- Linked folders can **ignore filename patterns**. A tool that saves its output twice — say
  markdown plus a styled page for the browser — no longer files both, which would otherwise put
  the same document in your notebook twice. HTML from anywhere else is unaffected, and the
  exclusion is shown on the folder with a one-click way to undo it.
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
  offers them, with the changes one click away; nothing updates on its own. It also checks that an
  install actually worked rather than trusting it to say so.
- **Model sizes are now right.** A 4-bit 30B model was reported as needing 105 GB and marked
  "won't fit" on machines that run it comfortably — quantized weights were being measured as
  though they were full precision, so every compressed model looked 4–7× larger than it is.
  Sizes now match the actual download to the byte, 4-bit and 8-bit versions are told apart, and
  Mixture-of-Experts models are labelled as such with a note that all their experts stay in
  memory even though only a few are used per word.
- **Longer conversations use less memory where the model allows it.** The cache that grows as you
  chat is stored more compactly past a few thousand words. This applies to models that can support
  it — the default chat model cannot, and asking it to would have produced no answer at all, so it
  is left alone.
### Fixed
- **Models are no longer reported as far bigger than they are.** A compressed 30B model was
  measured as needing over 100 GB and marked "won't fit" on machines that run it comfortably —
  compressed weights were being sized as though uncompressed. Sizes now match the actual download,
  and the browser tells apart the 4-bit and 8-bit versions of the same model, which previously
  looked identical.
- **Image generation, which never worked in v2.3.0.** Two libraries FLUX Klein needs at runtime
  were missing from the build, so a downloaded image model produced nothing.
- **Reading text out of images and scanned pages.** The module that does it had two faults that
  would each have broken it outright: one made the file unparseable, and the other left a call
  with no matching import. Both were introduced by the same edit and neither was visible to the
  test suite, because the file is only loaded when it is first used. Every module in the backend
  is now checked for this on every test run.
- **Removing a downloaded model.** Models you have tested and decided against can be deleted from
  LLM Studio. A model in use by a role is refused rather than removed out from under the app.
### Fixed
- **Text extraction blocked the event loop.** Seventeen extractors — PDF, Office, audio, video,
  OCR — were written as asynchronous but ran synchronously, freezing the whole backend while they
  worked. Researching a topic that returned PDFs could make the app stop responding. They now run
  off the loop, which also stops large PDF uploads from stalling the interface.
- **A frozen backend could survive its own watchdog.** Health monitoring only counted consecutive
  failures, so a process answering intermittently was never restarted; it now also tracks
  sustained degradation over five minutes. A leftover backend holding the port could also make
  the next launch exit silently — startup now verifies the port is free and reports the process
  holding it.
- Post-ingest work — tagging, timeline extraction, image reading — is now applied from one place,
  so content arriving by any route gets the same treatment.

---

## What arrived in v2.3.0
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

## v1.8.0 — Studio Redesign, iPhone Scan Capture, Sidecar Lifecycle, Multi-Provider LLM

- **Studio redesigned** — one unified drawer + two slim entry bars replace the old 9-pill action bar; 6 generation types including Flash Cards. Studio documents now read like the chat (explicit markdown presentation brief).
- **iPhone Scan Capture** — Continuity Camera integrated in-process via `AVCaptureDevice` with multi-page Scan Documents sessions, portrait preview, and rotate.
- **Memory steward** — owns Ollama RAM hygiene, evicting non-essential models before each scan so the vision working set fits a 16 GB Mac.
- **Signed + notarized releases** — `release.sh` now does codesign + `notarytool` + stapler + Gatekeeper verify end-to-end (identity injected, never committed).
- **Multi-provider LLM foundation** — `llm_provider.py` routes models to Ollama or a `llama-server` sidecar (one-click Bonsai-8B swap from the Health Portal).
- **Library main view + main nav redesign** — type-grouped accordion with universal Download/export; word-button nav (Chat / Library / Constellation / Timeline / Curator) + ⌘1-⌘5 / ⌘K command palette.

---

<details>
<summary><strong>v1.6.0 – v1.6.2</strong> — Granular ingestion progress, multi-intent chat, YouTube sources</summary>

- **Granular ingestion progress** — the upload bar streams stage-by-stage (receive → detect → extract → analyze → chunk → summarize → HyDE → embed → index → tag) with an optional "Show journey" expander; per-file progress in multi-file uploads
- **Multi-intent chat** — `@collector` / `@curator` / `@research` / `@studio` handle compound requests in one message ("add this URL and set my focus to X")
- **YouTube sources** — ingest with a full-transcript summary; consistent `▶️ YOUTUBE` / `ARXIV` labels across every add path (chat, extension, feed, agent)
- **LLM Locker improvements** — smarter RAM estimation eliminates false memory rejections; per-model tuning profiles in the registry
- **Quiz enhancements** — RAG-retrieval-backed questions, five question types, instant click-to-reveal, LLM-graded open answers with partial credit
</details>

## v1.5

### Video Explainers
| Feature | Description |
|---------|-------------|
| 🎬 **Video Generation** | Generate narrated explainer videos from notebooks with auto-storyboarding |
| 🎨 **Visual Styles** | Multiple slide styles: classic, dark, whiteboard, and more |
| 🎤 **TTS Narration** | Natural voice narration via Kokoro-82M TTS (50+ voices, 9 languages) with per-chunk progress tracking |

### Feynman Learning Suite
| Feature | Description |
|---------|-------------|
| 🧠 **Feynman Curriculum** | 4-part progressive learning: Foundation → Building → First Principles → Mastery |
| 🎙️ **Teaching Podcasts** | Dedicated teacher/learner audio format (up to 45 min) |
| 📊 **Learning Visuals** | Progression flowcharts, knowledge maps, and misconception diagrams |
| 🧪 **Self-Tests** | Integrated quiz generation at multiple difficulty levels |

### Studio & Content Generation
| Feature | Description |
|---------|-------------|
| 📝 **Outline-First Documents** | Multi-step pipeline for deep dives, debates, and curricula — eliminates cutoffs and repetition |
| 🔁 **Completion Verification** | Post-generation gate ensures all required sections are present |
| 🎧 **Chain-of-Density Audio** | Running summaries between podcast sections prevent topic repetition |

### Weekly Wrap-Up & Curator
| Feature | Description |
|---------|-------------|
| 📅 **Weekly Wrap-Up** | Monday morning summary of all research activity across notebooks |
| 🔍 **Feed Page Detection** | Collector auto-detects index/listing pages and extracts article links |
| 📰 **RSS & Feed Pages** | Recurring collection from RSS feeds and content index pages |

### Chat & Rendering
| Feature | Description |
|---------|-------------|
| 💬 **Markdown Chat** | Chat messages now render full Markdown (headings, bold, lists, tables, code) with inline citations |
| 📐 **Consistent Formatting** | Unified Markdown rendering across chat, canvas, curator, and all panels |
| ⚡ **Adaptive Response Format** | Auto-detects list, table, step-by-step, and code queries for optimized formatting |

See [CHANGELOG.md](CHANGELOG.md) for full release history.

---

## Previous Releases

<details>
<summary><strong>v1.3</strong> — Flexible drawers, citation popups, collector enhancements</summary>

- Flexible drawer panels — Sources and Collector fill available space
- Citation popup portals — tooltips never clipped by sidebar overflow
- Compact chat input, reliable Studio drawer expand/collapse
- Collector: expanded frequencies (2h, 8h, twice daily, every 3 days), full Curator pipeline, frequency picker wizard
</details>

<details>
<summary><strong>v1.20</strong> — People Profiler, Curator Agent, Constellation v2, Memory v2</summary>

- People Profiler with coaching notes, goals, and social platform integration
- Curator Agent for cross-notebook intelligence, morning briefs, config inference
- Knowledge Constellation v2: dynamic zoom, concentric rings, tag-based edges, smart labels
- Parallel sub-queries, response format detection, content date extraction
- Memory v2: deep consolidation, user signals, search miss tracking, daily summaries
</details>

<details>
<summary><strong>v1.10</strong> — Visual Studio, Mermaid prewarm, metrics persistence</summary>

- AI Visual Generator with intelligent type selection and lightbox view
- Horizontal Steps template, vibrant theming for light/dark modes
- Mermaid prewarm for instant rendering, metrics persistence across restarts
- Auto-fix for malformed LLM diagram output
</details>

<details>
<summary><strong>v1.0.0</strong> — Browser Extension, Studio, RAG v2, Voice, Credentials</summary>

- LocalBook Companion browser extension (summarize, capture, chat with pages)
- Studio content generation (quizzes, visual summaries, writing assistant)
- Query Orchestrator, Parent Document Retrieval, Hybrid Search, FlashRank reranking, Corrective RAG
- Credential Locker, Site Search, Voice Input, Entity Graph, Contradiction Detection
- Snowflake Arctic Embed2 (1024-dim), Phi-4 Mini, OLMo-3 7B
</details>

<details>
<summary><strong>v0.2 – v0.6</strong> — Foundation releases</summary>

- 3D Constellation, Key Themes, persistent memory, auto-upgrade
- BERTopic topic modeling, migration manager, embedding upgrades
- Adaptive RAG, hybrid search, FlashRank reranking
</details>

---

## Requirements

| Requirement | Details |
|-------------|---------|
| **macOS** | 12.0+ (Apple Silicon required — M1/M2/M3/M4) |
| **Python** | 3.13 required |
| **RAM** | 16GB+ recommended (8GB minimum) |
| **Storage** | ~20GB for models and app |
| **Engine** | Apple MLX — runs in-process, no separate server to install or start |

### System Dependencies

The build script installs these automatically, or install manually:

```bash
brew install ffmpeg tesseract espeak-ng python@3.13 node
```

---

## Quick Start

### Option 1: One-Line Install (Recommended)

Clones the repo, builds the app, pulls the AI models, and installs to `/Applications` — one command:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/patsteph/LocalBook/master/install.sh)"
```

To upgrade an existing install, append `-- --upgrade`.

### Option 2: Download Release

1. Download `LocalBook-v2.5.5.zip` from [Releases](https://github.com/patsteph/LocalBook/releases)
2. Unzip and drag `LocalBook.app` to `/Applications`
3. Launch LocalBook — it will download required AI models on first run

### Option 3: Build from Source

**⚠️ Requires Python 3.13**

```bash
# Ensure Python 3.13 is installed
brew install python@3.13

# Clone and build
git clone https://github.com/patsteph/LocalBook.git
cd LocalBook
./build.sh
cp -r LocalBook.app /Applications/
```

Build takes ~15-20 minutes on first run (downloads models, installs dependencies).

### ⚡ Speed Up First Launch

Pre-download AI models before launching:

Models are MLX checkpoints from Hugging Face, managed in-app from **LLM Studio**. The
installer fetches them on first run; nothing is downloaded at launch, so a fresh start never
stalls behind a multi-GB pull.

| Role | Model | Size |
|---|---|---|
| Main + Vision | `mlx-community/gemma-4-e4b-it-4bit` | 4.8 GB |
| Fast | `mlx-community/Phi-4-mini-instruct-4bit` | 2.0 GB |
| Embeddings | `mlx-community/snowflake-arctic-embed-l-v2.0-bf16` | 1.1 GB |
| Image | `Runpod/FLUX.2-klein-4B-mflux-4bit` | 4.3 GB |

The Kokoro-82M TTS model (~348MB) downloads automatically on first use. If the automatic download fails (e.g. SSL certificate issues on macOS), you can download it manually:

```bash
bash backend/scripts/download_kokoro_model.sh
```

---

## Browser Extension

The **LocalBook Companion** extension saves pages, selections, links and YouTube videos into a notebook, summarizes
the page on screen, and asks a notebook, all through the LocalBook app on your Mac. One extension, the same in every
browser: Chrome, Dia, Arc, Edge and Brave (popup, pinnable as a side panel) and Zen and Firefox (popup, pinnable as a
sidebar; signed builds update themselves).

### Installation

1. Download the extension from [Releases](https://github.com/patsteph/LocalBook/releases): the `-chrome.zip` for
   Chromium browsers, the signed `-firefox.xpi` for Zen and Firefox.
2. Chrome/Dia/Arc/Edge/Brave: unzip, open the extensions page (`chrome://extensions`), enable **Developer mode**,
   **Load unpacked**, pick the folder. Zen/Firefox: open the `.xpi` and accept.
3. In LocalBook, open **Settings › Agents › Browser extension › Connect a Browser…**, copy the key, and paste it into
   the extension's settings (the gear in its panel).

### Features

- **Save** — the page, a selection, a right-clicked link, or a YouTube video, into any notebook (right-click menus too)
- **Summarize** — a Markdown summary of the page, written by the model on your Mac; save it as a source in one click
- **Ask** — ask the chosen notebook, or the page on screen; answers stay inside the notebook

> **Note:** The extension requires the LocalBook app to be running; it talks only to `127.0.0.1:8000`. Build and
> signing notes: [extension/README.md](extension/README.md).

---

## Document Support

LocalBook supports a wide range of document formats:

| Format | Extensions | Notes |
|--------|------------|-------|
| **PDF** | `.pdf` | Full text extraction |
| **Word** | `.docx` | Microsoft Word 2007+ |
| **PowerPoint** | `.pptx` | Slide text extraction |
| **Excel** | `.xlsx`, `.xls` | Spreadsheet data |
| **EPUB** | `.epub` | E-books |
| **Jupyter** | `.ipynb` | Notebooks with code/markdown |
| **Images** | `.png`, `.jpg`, `.jpeg`, `.webp` | OCR text extraction (requires Tesseract) |
| **Apple Photos** | `.heic`, `.heif` | OCR text extraction |
| **SVG** | `.svg` | Text extraction from vector graphics |
| **Video** | `.mp4`, `.mov`, `.m4v`, `.mkv` | Audio transcript extraction |
| **Audio** | `.mp3`, `.wav`, `.m4a`, `.ogg` | Speech-to-text transcription |
| **Web** | URLs | Full page capture and parsing |
| **YouTube** | URLs | Automatic transcript extraction |
| **RTF** | `.rtf` | Rich Text Format |
| **OpenDocument** | `.odt`, `.ods` | Text and spreadsheet formats |

---

## Core Features

### 💬 Chat with Documents
Ask questions about your uploaded documents. LocalBook retrieves relevant passages and generates answers with citations pointing to exact sources.

### 🌌 Knowledge Constellation
Interactive 3D visualization of concepts and entities across all your documents. See how ideas connect, discover clusters, and explore your knowledge graph.

### 🧠 Persistent Memory
LocalBook remembers facts about you, your preferences, and your research context. Memory persists across sessions and can be managed in Settings.

### 🎙️ Podcast Generation
Transform your documents into engaging audio discussions. Great for learning on the go or reviewing content in a new format.

### 📅 Timeline Extraction
Automatically extract dates and events from documents, visualized on an interactive timeline.

---

## Configuration

### In-App Settings
- **LLM Studio** — pick the model for each role (main, fast, vision, embeddings) from the
  models downloaded on this Mac. Everything runs in-process on Apple MLX.
- **API Keys** — Brave Search (for web search)
- **Memory** — View, edit, and manage AI memory

### Environment Variables (`backend/.env`)
```bash
# LLM Configuration
OLLAMA_MODEL=gemma4:e4b               # Main model (chat + native vision)
OLLAMA_FAST_MODEL=phi4-mini           # Fast responses
EMBEDDING_MODEL=snowflake-arctic-embed2  # 1024-dim embeddings

# Optional API Keys (can also set in app)
OPENAI_API_KEY=sk-...
ANTHROPIC_API_KEY=sk-ant-...
BRAVE_API_KEY=BSA...
```

---

## Data Storage

All data is stored locally in `~/Library/Application Support/LocalBook/`:

| Directory | Contents |
|-----------|----------|
| `uploads/` | Your uploaded documents |
| `lancedb/` | Vector embeddings database |
| `memory/` | AI memory (persists across updates) |
| `audio/` | Generated podcasts |
| `credentials/` | Encrypted site credentials |
| `backups/` | Pre-migration backups |

---

## Development

### Running in Development Mode

```bash
./start.sh  # Starts backend + frontend with hot-reload
```

API documentation available at http://localhost:8000/docs when running.

### Project Structure

```
LocalBook/
├── backend/           # Python FastAPI backend
│   ├── api/          # REST endpoints (29 modules)
│   ├── services/     # Core services (RAG, memory, knowledge graph)
│   ├── storage/      # Data persistence (LanceDB, file storage)
│   └── agents/       # LangGraph agent workflows
├── src/              # React TypeScript frontend
│   ├── components/   # UI components
│   └── services/     # API client services
├── extension/        # Browser extension (WXT: Chromium + Firefox/Zen)
└── src-tauri/        # Tauri desktop wrapper (Rust)
```

### Building a Release

```bash
./release.sh 1.5  # Creates versioned archives for distribution
```

---

## Upgrading

### From v1.x
Automatic upgrade. Replace the app and restart. All data is preserved.

### From v0.6.x or earlier
Documents will be re-indexed with new embeddings on first launch. This is automatic but may take a few minutes.

### From v0.1.x
Data was stored inside the app bundle. Run this **before** replacing:
```bash
curl -sL https://raw.githubusercontent.com/patsteph/LocalBook/master/migrate_data.sh | bash
```

---

## Troubleshooting

### Models Not Loading
The engine runs in-process — there is no server to start. Check which models the app can
actually see:
```bash
curl -s localhost:8000/system/model-readiness | python3 -m json.tool
```

### Models Missing
Open **LLM Studio** and download the model for the role that is missing — it lists only what
is actually present on this Mac. To see what the app thinks is missing:
```bash
curl -s localhost:8000/system/model-readiness | python3 -m json.tool
```

### Extension Not Connecting
1. Make sure LocalBook app is running
2. Check that backend is accessible at http://localhost:8000
3. Reload the extension in `chrome://extensions`

### Clean Rebuild
```bash
rm -rf src-tauri/resources/backend/ src-tauri/target/ node_modules/ backend/.venv/
./build.sh --clean
```

### OCR Not Working
```bash
brew install tesseract  # Install Tesseract for image OCR
```

---

## Privacy & Security

- **100% Local Processing** — All AI inference runs on your machine via Ollama
- **No Cloud Required** — Works completely offline after initial setup
- **No Telemetry** — Zero data collection or tracking
- **Encrypted Credentials** — Site credentials stored with Fernet encryption
- **Open Source** — Full source code available for audit

---

## License

MIT — See [LICENSE](LICENSE) file.

---

## Acknowledgments

- [Ollama](https://ollama.ai) — Local LLM runtime
- [LanceDB](https://lancedb.com) — Vector database
- [Tauri](https://tauri.app) — Desktop app framework
- [LangChain](https://langchain.com) / [LangGraph](https://langchain-ai.github.io/langgraph/) — Agent orchestration

---

**Built for privacy-conscious users who want local document AI.**

*Inspired by Google's NotebookLM, but running entirely on your machine.*
