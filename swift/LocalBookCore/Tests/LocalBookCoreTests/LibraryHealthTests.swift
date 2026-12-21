import Foundation
import Testing
@testable import LocalBookCore

/// The store-side checks behind the health light and Settings › Library › Health: the integrity check, passages
/// whose notebook is gone, sources with no passages, and the same source added twice.
@Suite("Library health checks")
struct LibraryHealthTests {
    private func freshStore() async throws -> LibraryStore {
        let url = FileManager.default.temporaryDirectory.appending(path: "health-\(UUID().uuidString).sqlite")
        let store = try LibraryStore(path: url)
        try await store.prepare()
        return store
    }

    private func row(_ src: String, _ i: Int, _ text: String) -> LibraryChunk {
        .init(notebookId: "nb", sourceId: src, chunkIndex: i, text: text, summary: false, filename: src, sourceType: "text", vector: Data())
    }

    @Test func healthyStoreReportsNothing() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        try await store.addLocalSource(notebook: "nb", sourceId: "local:a", title: "a.txt", format: "text", text: "Open 7 to 7.", url: nil,
                                       chunks: [row("local:a", 0, "Open 7 to 7.")])
        #expect(await store.quickCheck() == nil)
        #expect(await store.orphanedChunkCount() == 0)
        #expect(await store.sourcesWithoutPassages() == 0)
        #expect(await store.duplicateSources().isEmpty)
        #expect(await store.fileBytes() > 0)
    }

    /// Passages left behind by a notebook that is no longer listed are counted and then removed, nothing else.
    @Test func orphanedPassagesAreCountedAndRemoved() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        try await store.addLocalSource(notebook: "nb", sourceId: "local:a", title: "a.txt", format: "text", text: "Kept.", url: nil,
                                       chunks: [row("local:a", 0, "Kept.")])
        // A source whose notebook was never created (or was deleted underneath it).
        try await store.addLocalSource(notebook: "gone", sourceId: "local:b", title: "b.txt", format: "text", text: "Lost.", url: nil,
                                       chunks: [.init(notebookId: "gone", sourceId: "local:b", chunkIndex: 0, text: "Lost.", summary: false, filename: "b.txt", sourceType: "text", vector: Data()),
                                                .init(notebookId: "gone", sourceId: "local:b", chunkIndex: 1, text: "Lost too.", summary: false, filename: "b.txt", sourceType: "text", vector: Data())])
        #expect(await store.orphanedChunkCount() == 2)
        let removed = try await store.removeOrphanedChunks()
        #expect(removed == 2)
        #expect(await store.orphanedChunkCount() == 0)
        #expect(await store.counts().chunks == 1)
        #expect(await store.sources(notebook: "nb").count == 1)
    }

    @Test func sourcesWithoutPassagesAreCounted() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        try await store.addLocalSource(notebook: "nb", sourceId: "local:empty", title: "empty.pdf", format: "pdf", text: "", url: nil, chunks: [])
        try await store.addLocalSource(notebook: "nb", sourceId: "local:full", title: "full.txt", format: "text", text: "Words.", url: nil,
                                       chunks: [row("local:full", 0, "Words.")])
        #expect(await store.sourcesWithoutPassages() == 1)
    }

    /// The same text added twice to one notebook: the oldest copy stays, the newer one is named for removal.
    @Test func duplicateLocalSourcesKeepTheOldest() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        try await store.addLocalSource(notebook: "nb", sourceId: "local:first", title: "rules.txt", format: "text", text: "Lighthouse rules.", url: nil,
                                       chunks: [row("local:first", 0, "Lighthouse rules.")])
        try await Task.sleep(for: .milliseconds(1100))     // `created` is kept to the second
        try await store.addLocalSource(notebook: "nb", sourceId: "local:second", title: "rules (1).txt", format: "text", text: "Lighthouse rules.", url: nil,
                                       chunks: [row("local:second", 0, "Lighthouse rules.")])
        try await store.addLocalSource(notebook: "nb", sourceId: "local:other", title: "hours.txt", format: "text", text: "Open 7 to 7.", url: nil,
                                       chunks: [row("local:other", 0, "Open 7 to 7.")])
        let dupes = await store.duplicateSources()
        #expect(dupes.map(\.sourceId) == ["local:second"])
        #expect(dupes.first?.notebookId == "nb")
        #expect(dupes.first?.title == "rules (1).txt")
    }
}
