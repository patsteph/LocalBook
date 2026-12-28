# LocalBook on TestFlight

## 1. Test on the phone first (about 20 minutes)

After `git pull origin dev`, `xcodegen generate`, rebuild. On the Mac: `./build.sh --rebuild`.

**Pairing (new Secure Enclave key)**
- [ ] Open the app. It asks you to pair again (expected, once). Pair with the Mac; confirm the code on the Mac.
- [ ] Settings → About shows "Pairing key: Secure Enclave".
- [ ] Mac → Sync tab: remove the old phone entry; the new phone appears. Turn Sync on for the notebooks you want.
- [ ] Sync finishes; ask a question in a notebook; it answers with sources.

**Meetings**
- [ ] Record 2 minutes, stop. The write-up screen shows steps with ticks. Name speakers (type 2 letters of an earlier name: suggestion appears). Save is top-left. Saving shows a card with a percentage.
- [ ] Ask "what did <name> say about …" in that notebook.

**Sources**
- [ ] Notebooks tab → magnifier icon on a row. Newest first, dates shown, filter chips work, A–Z in the arrows menu, tap a source to read it.

**Studio**
- [ ] Mac-made items appear on the shelf with the right dates; audio and video download on tap.
- [ ] Long-press a phone-made item: Share, Rename, Make another version, Delete each work.

**Import**
- [ ] New note → Import → an audio file, and a video from Photos. Text appears in the note.

**Lock test (the important one)**
- [ ] Ask a question. While it says "Reading N passages…", press the side button. Unlock. Did the app survive? Settings → About → Share diagnostics and send it.
- [ ] Ask again; this time lock while the answer is streaming. Same.

## 2. App Store Connect (once)

1. developer.apple.com → Identifiers: the app's bundle id `com.patsteph.localbook.ios` exists (Xcode creates it on first archive).
2. appstoreconnect.apple.com → Apps → + New App: name LocalBook, iOS, that bundle id, primary language, SKU `localbook`.
3. Xcode: scheme **LocalBook**, destination "Any iOS Device (arm64)", Product → Archive → Distribute App → App Store Connect → Upload. Version/build numbers come from project.yml; raise the build number for each upload, in both the LocalBook and LocalBookWidgets targets (they must match).
4. App Store Connect → TestFlight: wait for "Processing" to finish, answer the export-compliance question (the app declares no non-exempt encryption).
5. **Internal testers** (up to 100 people on your App Store Connect team): add them under Users and Access, then TestFlight → Internal Testing. No Apple review.
6. **External testers** (anyone, by email or link): needs Apple's Beta App Review, usually about a day. Needs the notes below.

App Privacy answers: see `APP-STORE-PRIVACY.md`.

Test Information to enter in App Store Connect:
- Privacy policy URL: https://www.patrickjstephens.com/projects/localbook/privacy
- Support URL: https://www.patrickjstephens.com/projects/localbook/support
- Marketing/project page: https://www.patrickjstephens.com/projects/localbook
- Feedback and contact email: stephensuc@gmail.com

## 3. Notes for Apple's reviewers (paste into "App Review Information" / "Beta App Review Information")

> LocalBook searches and answers questions from the user's own notebooks, entirely on the iPhone. It is a companion to the LocalBook app for Mac, which holds the full library; the phone copies the notebooks the user chooses over the local network and keeps them in sync. No account or sign-in is needed.
>
> To review without the Mac app: on the welcome screen tap "No Mac nearby? Try a sample notebook". The app installs a small built-in notebook (four short documents) and opens the Ask tab. The first launch downloads the on-device models once (about 5.5 GB; the app says so before it starts and shows progress). Then ask, for example, "When does Harbor Lights open on Saturdays?" or "How do I pair this phone with my Mac?" and the answer is written from the sample's passages with numbered sources. The Studio tab makes a quiz or flashcards from the same notebook; the Ask tab's pencil menu records a meeting or writes a note. The sample notebook can be removed (swipe left on it in Notebooks, or Settings).
>
> Nothing is sent to a server: all models run on the device (they are downloaded once from a public model host); the only other network traffic is between the iPhone and the user's own Mac on the same Wi-Fi. The privacy policy is linked in Settings › Privacy.
>
> Microphone: used to dictate notes and record meetings the user starts. Speech recognition: transcribes those recordings on the device. Camera: photographs pages to add to a notebook. Local network: finds and syncs with the user's Mac.

A screen recording of pairing with the Mac and syncing (about 2 minutes) can be attached as well; the sample notebook is the path a reviewer can follow alone.

## 4. Build 5 (3.0.0) checklist: sample notebook, download notice, privacy link (10 minutes)

Fresh install (delete the app first) on a phone that has never had LocalBook, or on the Simulator:
- [ ] Welcome screen shows "Find my Mac", "No Mac nearby? Try a sample notebook" and a Privacy policy link.
- [ ] Tap the sample button: the one-time download notice appears (search model about 530 MB, answer model about 5 GB). Continue → the tabs open on Ask in "Welcome to LocalBook"; the ready bar shows the search download, then "Indexing your library", then the answer download.
- [ ] Ask "When does Harbor Lights open on Saturdays?" → 8:00 am to 5:00 pm, with a source from the café guide. Ask "How do I pair this phone with my Mac?" → the steps, sourced from the pairing guide.
- [ ] Notebooks tab: the sample is listed; the Sync section says "Pair with your Mac"; pull to refresh does nothing (no error).
- [ ] Settings: "Pair with your Mac" under Your Mac; Privacy policy and Support links open Safari; "Remove the sample notebook" under Sample notebook; version 3.0.0.
- [ ] Remove the sample (swipe or Settings) → Notebooks is empty; quit and relaunch → the welcome screen is back WITHOUT the sample button (removed for good). Pair with the Mac from there.
- [ ] Kill and relaunch: the download notice does not appear again.

Update from the previous build (a phone with a library): no welcome screen, no sample, no download notice; Settings shows the privacy link; version 3.0.0 (5).

## 5. Known issues to tell testers

- Locking the phone while an answer is being written stops the answer safely; ask again after unlocking.
- Editing or deleting sources that came from the Mac is not on the phone yet.
- Visuals and videos made on the phone stay on the phone.
- A meeting longer than 2 hours has not been tested.
