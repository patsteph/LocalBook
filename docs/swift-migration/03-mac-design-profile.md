# 03. LocalBook for Mac: design profile (one page)

*2026-11-13, for Patrick's review (Phase 0 gate). Extends the iOS profile (`/mnt/project-files/ios-design/LocalBook-iOS-design-profile.md` merged with `ios/LocalBookLab/DESIGN.md`) to the Mac. Same goal: Speed, Simplicity, Functionality, Beauty; calm. Built on the seven traits of award-winning Mac apps in the research report, section 3.2.*

## The idea

One window, one idea: **ask a notebook**. The sidebar is the library, the middle is the conversation, everything else is one step away through the toolbar, a menu or a shortcut. The app opens in under a second with the model warming in the background and the composer live. It looks and behaves like a Mac app Apple made: system sidebar, toolbar, menus, Settings window, light and dark and the user's accent color, SF Symbols, system text styles, VoiceOver and full keyboard control. SwiftUI by default; AppKit (`NSOutlineView`, `NSTextView`, `NSTableView`) wherever selection, focus, rich text or density feel wrong, on sight, not after a debate.

## Windows

| Window | What it is | Shortcut |
|---|---|---|
| Main (any number) | Sidebar + content. Each window remembers its notebook. Tabs via the system tab bar | ⌘N new window (system), ⌘T new tab |
| Settings | Tabs: General, Sync, Models, Library, Agents, Security, Diagnostics | ⌘, |
| Source viewer | PDF, web page or note, opened from a citation or a source row; Quick Look for a peek | Space (peek), ⌘↓ (open) |
| Studio item | A briefing, quiz, flashcards, audio overview or visual in its own window when detached | ⌘⇧D detach |
| Meeting recorder | A small always-on-top panel while recording | ⌘⇧R |
| Canvas, Constellation | Their own windows (Phase 5) | from the Studio menu |

## Ask, then adjust (the interaction rule, 2026-12-01)

One rule decides every control in the app. **The first screen of anything is a field and a button.** The engine chooses; the person adjusts the result where they can see it. Five consequences:

1. **A field and a button.** A make sheet, an ask, an action: at most one text field and one primary button. No pickers, toggles or sections before the work exists.
2. **Adjust on the result.** What changes how a thing looks or how much it holds lives on the finished thing as a small bar (Draw as, Look, More Detail). The engine's choice is what you compare against.
3. **One home per choice.** A preference lives in Settings, once (voices, image model). An adjustment lives on the item, once. Nothing appears in both, and nothing appears in a make sheet.
4. **Decide, do not offer.** When we know the right answer it is not a setting: pictures are always painted at full quality, the tone note is always on, answers always stay inside the notebook, the Collector's thresholds are constants.
5. **Count the ways in.** A command is reachable in at most three ways: its place in the app, the menu bar with its shortcut, and "/" in the Ask field. Segmented controls hold two to four choices; five or more is a menu; more than about eight is the engine's choice with Draw as afterwards.

Where this came from: the Studio › Visual sheet had grown to Form (18), Detail (3), Theme (6) and a scope toggle before it drew anything, while the old app asked one thing. Things, Bear, Craft and Linear all create with one gesture and shape in place; their Settings hold defaults set once. Patrick approved the rule on 2026-12-01.

**First screen of a notebook.** A notebook that has not been asked anything shows one box in the middle of the window with its name, three things to try and a quiet Sources link, and no strip. The first question brings the conversation layout and the strip in.

## Sidebar (left, 200 to 320 pt)

Two folding groups. **Notebooks**: the desktop app's sections, each folding, with its notebooks in its order and colors (the rule the phone follows). **Agents**: what runs for you, across notebooks (Curator, Correspondent) and on the notebook on screen (Collector, People, Meetings). Nothing else: the sidebar is the hierarchy, as in Mail and Notes. Right-click gives New Note, Sync, Rename, Keep local / Sync everywhere, Delete. Drag files or URLs onto a notebook to add sources. A sync dot per notebook; "Mac not reachable, showing local copy" as one quiet line, never a modal. Search field at the top filters notebooks; ⌘⇧F finds across the selected notebook's sources.

*Revised 2026-11-29 (flight 11), after flights 3 to 7 had grown the sidebar into Library and Agents rows with a notebook picker in every pane. Patrick's review: groups must fold, everything must follow the selected notebook, and not everything belongs in one sidebar. The rule from "What it is not" applies: the map changes here first.*

## The notebook's views (a strip along the top of the content pane)

What you read or make in a notebook is a **view** of it, chosen from a strip of soft pills along the top of the content pane: Ask, Sources, Studio, Notes, Insights, Canvas, Constellation. Switching notebooks keeps the view; no pane has a notebook picker of its own. The View menu and ⌥⌘1 to ⌥⌘0 name the views and the Agents rows alike. Meetings, Collector and People left the strip for the sidebar's Agents group on 2026-12-01: they run for the notebook on screen rather than being read in it. Each thing has one home: the knowledge graph and the topics are the Constellation's (the Insights pane does not offer them), a timeline is an Insight.

## Content (middle)

**Ask** is the first screen. Notebook name as the window title, readiness as the subtitle ("Getting ready", "Ready", "Not paired"). Conversation runs down the middle at a 60 to 70 character measure; the composer is pinned at the bottom with Send that becomes Stop while streaming (⌘.). Real phases while waiting ("Searching Sales notebook", "Reading 6 passages", "Writing"), sources appear before the answer, text streams without reflowing earlier paragraphs, Reduce Motion drops the fade. Citations are numbered inline anchors; clicking opens the passage in a popover, double-click opens the source viewer. Under a finished answer: Copy, Share, Read aloud, answer length. The right edge holds an **inspector** (⌥⌘I) with the notebook's sources, selectable for scoping.

**Sources**, **Studio** and **Notes** are the same panes the phone has, laid out for a wide window: lists on the left of the pane, the item on the right, with multi-select, drag out to Finder, Quick Look and Share. Studio's "making it" animation and celebratory quiz results come across as they are.

## Toolbar

Left to right: sidebar toggle (system), **New Note** (the note sheet from anywhere, with a notebook picker in its corner), **Sync** with inline progress (or Pair with a Mac), inspector toggle. Sources is not a toolbar button: it is a pill in the strip once a conversation starts, and the first screen of a notebook has its own quiet Sources link (one home per choice, 2026-12-03). Customisable the system way.

## Menu bar map

| Menu | Items (shortcut) |
|---|---|
| LocalBook | About, Settings… (⌘,), Services, Hide, Quit |
| File | New Notebook… (⌘N), New Note (⇧⌘N), Add Sources… (⌘O), Add Web Page… (⇧⌘L), Watch Folder…, Close (⌘W), Export Notebook… (⇧⌘E), Print… |
| Edit | System: Undo, Redo, Cut, Copy, Paste, Select All, Find (⌘F in a source or note), Spelling, Dictation, Emoji |
| View | Show/Hide Sidebar (⌃⌘S), the notebook's views Show Sources (⌥⌘1) … Show People (⌥⌘0), Show Inspector (⌥⌘I), Enter Full Screen |
| Notebook | Ask (⌘L), Stop Answer (⌘.), Sync Now (⌘R), Pair with a Mac…, Move My Library Here…, Read Answer Aloud (⌥⌘R), Start Meeting Recording (⇧⌘R), Voice Note (⇧⌘V) |
| Studio | Briefing (⌃⌘1), Quiz (⌃⌘2), Flashcards (⌃⌘3), Audio Overview (⌃⌘4), Visual (⌃⌘5), Video Explainer, Insight ▸ (Timeline, Contradictions, Comparison, Perspectives), Writing Assistant… |
| Agents | Morning Brief, Week in Review, Discover Patterns, Collect Now, Research…, Check Mail Now, Read Profiles Now |
| Window | System: Minimize, Zoom, tabs, Bring All to Front |
| Help | LocalBook Help, Keyboard Shortcuts (⌘/), Privacy |

Three menus of our own and no disabled placeholder rows (2026-12-01): a menu says what the app does today. No action is reachable only by mouse. The shortcuts live in one table (`Shortcuts.swift`): the menu bar reads it, every button with a shortcut quotes it in its hover tooltip, and Help › Keyboard Shortcuts (⌘/) draws the whole table on one sheet.

## Keyboard map beyond the menus

↑/↓ move in lists; Return opens; Space peeks (Quick Look); ⌘1 to ⌘9 jump to the first nine notebooks; Esc stops an answer or closes a popover; Tab and Shift-Tab move focus through sidebar, conversation, composer, inspector; ⌘↩ sends from the composer when Return is set to insert a newline (General setting).

## Platform conventions we adopt

Drag and drop in (files, URLs, text onto a notebook) and out (sources, Studio items, answers as text or Markdown). Services ("Ask LocalBook about selection"). Share sheet on every item. Quick Look for sources and Studio items. Core Spotlight indexing of notebooks and sources. App Intents and a Shortcuts gallery (Ask, Start Recording, Make a Briefing). Focus-aware notifications for finished Studio items and briefings. A menu bar presence while the window is closed and Open at login exist as two switches in Settings › Security (flight 8, 2026-11-28), because Patrick asked for agents that run while the app is closed; the menu bar item is on by default. Since flight 13 (2026-12-03) the item is a small window under the app's own glyph: a health dot and one activity line, the status rows, an Ask field, New Note, Paste, Record, the agents' Now buttons, and ⌃⌥L / ⌃⌥N open a quick panel from any app. Updates via Sparkle or the App Store (Phase 4 decides).

## Look

No hard edges: cards and pills are rounded (capsules for pills, 10 to 14 pt radii for cards), filled with the system's quaternary or material fills rather than drawn with borders, and the panes meet without rules where padding will do (the strip, the sidebar's status line). Light and dark follow the system; the app sets no appearance of its own and uses no fixed colors for surfaces (the Constellation's night sky is the one deliberate dark surface).

System appearance plus the existing accent themes as a Settings choice; no custom chrome, no glass on content. System text styles; the conversation at body size with quiet headings. One motion idea (short springs, meaningful only), one tone of voice (plain, encouraging, never alarming). Empty states say the one thing to do next. Dynamic Type (Mac text size) and VoiceOver tested on the Ask screen before Phase 2 closes. The app icon is the phone's chosen "quiet fan" (C3c) in the macOS shape.

## What it is not

Not a port of the 25-panel web UI. Panels become places in this map (a sidebar item, a Settings tab, a window or an inspector), never a new top-level screen. If a feature does not fit the map, the map changes here first.
