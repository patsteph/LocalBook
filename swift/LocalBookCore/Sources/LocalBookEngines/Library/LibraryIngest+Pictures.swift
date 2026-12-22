import Foundation
import LocalBookCore

/// Pictures inside documents: after a PDF, slide deck or Word file has become a source, its embedded pictures are
/// looked at in the background and each becomes a passage of that source (the text in it, or the answer model's
/// description of the figure or chart). Chat comes first: the pass waits while an answer is being written, and runs
/// one picture at a time so the model is free again within seconds. The old app did this in
/// `multimodal_extractor.py` right after the text, with the same caps.
extension LibraryModel {
    /// Queue a source's pictures for describing. Safe to call for any source: formats without pictures are skipped.
    public func schedulePictures(notebook: String, sourceId: String, title: String, format: String, file: String) {
        guard PictureExtract.canRead(format: format) else { return }
        pictureQueue.append(.init(notebookId: notebook, sourceId: sourceId, title: title, format: format, file: file))
        startPictureWorker()
    }

    /// Settings › Library: look at every source whose kept original can hold pictures and was never looked at.
    /// Returns how many sources were queued.
    @discardableResult
    public func schedulePendingPictures() async -> Int {
        guard let store else { return 0 }
        let pending = await store.picturesPending(formats: PictureExtract.formats)
        let queued = Set(pictureQueue.map(\.sourceId))
        var added = 0
        for p in pending where !queued.contains(p.sourceId) && pictureWork[p.sourceId] == nil {
            pictureQueue.append(p); added += 1
        }
        if added > 0 { startPictureWorker() }
        return added
    }

    private func startPictureWorker() {
        guard pictureWorker == nil else { return }
        pictureWorker = Task(priority: .utility) { [weak self] in
            while let self, !self.pictureQueue.isEmpty {
                let item = self.pictureQueue.removeFirst()
                await self.describePictures(of: item)
            }
            self?.pictureWorker = nil
        }
    }

    /// Nothing in the queue is touched while an answer streams.
    private func waitForQuietModel() async {
        while answering { try? await Task.sleep(for: .seconds(2)) }
    }

    /// Extract, triage, describe, embed, store: one source.
    func describePictures(of item: LibraryStore.PictureCandidate) async {
        guard let store else { return }
        let url = Self.originalURL(item.file)
        let key = LibraryStore.picturesKey(item.sourceId)
        pictureWork[item.sourceId] = "Looking for pictures…"
        defer { pictureWork[item.sourceId] = nil }
        do {
            let pictures = try await Task.detached(priority: .utility) { try PictureExtract.pictures(in: url, format: item.format) }.value
            guard !pictures.isEmpty else {
                try? await store.setMeta(key, "none"); return
            }
            await waitForSearch()
            guard let engine, let tokenizer else { try? await store.setMeta(key, "skipped: search model not ready"); return }
            // The model that can look, when there is one: without it the text in pictures still comes through.
            var vision = answerModelSeesImages ? await plainAnswerModel() : nil
            var rows: [LibraryChunk] = []
            var described = 0, read = 0
            for (i, picture) in pictures.enumerated() {
                try Task.checkCancellation()
                pictureWork[item.sourceId] = "Reading picture \(i + 1) of \(pictures.count)…"
                guard let cg = picture.cgImage else { continue }
                let words = await PictureDescriber.recognizedText(cg)
                var description: PictureDescriber.Description?
                if words.count >= PictureDescriber.ocrFloor {
                    description = PictureDescriber.Description(kind: .text, text: words)
                    read += 1
                } else if let model = vision, described < PictureDescriber.maxDescribed {
                    await waitForQuietModel()
                    pictureWork[item.sourceId] = "Describing picture \(i + 1) of \(pictures.count)…"
                    do {
                        var d = try await PictureDescriber.describe(cg, label: picture.label, context: item.title, with: model)
                        if d.kind != .text, words.count >= 12, !d.text.contains(words.prefix(12)) {
                            d = .init(kind: d.kind, text: d.text + "\nText in the picture: " + words.replacingOccurrences(of: "\n", with: " "))
                        }
                        description = d.text.count >= 20 ? d : nil
                        described += 1
                    } catch {
                        SoakTrace.log("pictures: \(item.title) \(picture.label): model failed: \(error.localizedDescription)")
                        vision = nil            // one failure is enough; the rest get their text only
                    }
                } else if words.count >= 40 {
                    description = PictureDescriber.Description(kind: .text, text: words)   // short labels still worth finding
                    read += 1
                }
                guard let description else { continue }
                let passage = PictureDescriber.passage(description, label: picture.label)
                let ids = TokenRepair.spaceFallback(tokenizer.encode(text: "title: none | text: " + passage))
                let v = try await engine.embed(tokenIds: Array(ids.prefix(EmbeddingGemma2Engine.maxTokens)))
                let half = v.map { Float16($0) }
                rows.append(.init(notebookId: item.notebookId, sourceId: item.sourceId, chunkIndex: LibraryStore.pictureIndex + rows.count,
                                  text: passage, summary: false, filename: item.title, sourceType: "picture", vector: half.withUnsafeBytes { Data($0) }))
            }
            try await store.appendPassages(notebook: item.notebookId, sourceId: item.sourceId, chunks: rows)
            try? await store.setMeta(key, "done:\(rows.count)")
            SoakTrace.log("pictures: \(item.title): \(pictures.count) found, \(described) described, \(read) read, \(rows.count) passages")
            if !rows.isEmpty { await refresh() }
        } catch is CancellationError {
            // Left unmarked: the next pass picks it up again.
        } catch {
            SoakTrace.log("pictures: \(item.title) failed: \(error.localizedDescription)")
            try? await store.setMeta(key, "skipped: \(error.localizedDescription)")
        }
    }

    /// A source's picture passages, done again (Sources pane › Describe Pictures Again).
    public func redoPictures(_ source: LibraryStore.SourceInfo) async {
        guard let store, let file = source.file else { return }
        try? await store.removePicturePassages(notebook: source.notebookId, sourceId: source.id)
        try? await store.setMeta(LibraryStore.picturesKey(source.id), "")
        schedulePictures(notebook: source.notebookId, sourceId: source.id, title: source.name, format: source.type, file: file)
    }
}
