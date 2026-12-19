import Foundation
import Testing
@testable import LocalBookCore

/// Copy first, index after: a source stored with EMPTY vectors is listed, counted and readable at once, its passages
/// wait in `emptyVectors()`, the search matrix skips them rather than choking, and `setVector` takes them out of the
/// queue one by one.
@Suite("Passages stored before the search model is here")
struct PendingVectorsTests {
    private func freshStore() async throws -> LibraryStore {
        let url = FileManager.default.temporaryDirectory.appending(path: "pending-\(UUID().uuidString).sqlite")
        let store = try LibraryStore(path: url)
        try await store.prepare()
        return store
    }

    private func chunk(_ i: Int, _ text: String, vector: Data = Data()) -> LibraryChunk {
        .init(notebookId: "nb", sourceId: "local:old-1", chunkIndex: i, text: text, summary: false, filename: "handbook.pdf", sourceType: "pdf", vector: vector)
    }

    @Test func emptyVectorsAreQueuedAndThenFilled() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        try await store.addLocalSource(notebook: "nb", sourceId: "local:old-1", title: "handbook.pdf", format: "pdf", text: "Welcome. Hours.", url: nil,
                                       chunks: [chunk(0, "Welcome to Harbor Lights."), chunk(1, "Open 7 to 7.")])
        let queued = await store.emptyVectors()
        #expect(queued.count == 2)
        #expect(queued.map(\.chunkIndex).sorted() == [0, 1])
        // The indexer pages the queue and counts it without loading any text.
        #expect(await store.emptyVectorCount() == 2)
        #expect(await store.emptyVectors(limit: 1).count == 1)
        #expect(await store.counts().chunks == 2)
        #expect(await store.sourceHashes(notebook: "nb")["local:old-1"] != nil)

        // The matrix built for search holds only rows with a real vector: none yet, and no crash.
        let empty = Data(repeating: 0, count: LibrarySync.expectedDims * 2)
        var unit = [Float16](repeating: 0, count: LibrarySync.expectedDims); unit[0] = 1
        let real = unit.withUnsafeBytes { Data($0) }
        try await store.setVector(notebook: "nb", sourceId: "local:old-1", chunkIndex: 0, vector: real)
        let left = await store.emptyVectors()
        #expect(left.map(\.chunkIndex) == [1])
        // A zero vector counts as empty too (a write that never finished).
        try await store.setVector(notebook: "nb", sourceId: "local:old-1", chunkIndex: 1, vector: empty)
        #expect(await store.emptyVectors().count == 1)
        try await store.setVector(notebook: "nb", sourceId: "local:old-1", chunkIndex: 1, vector: real)
        #expect(await store.emptyVectors().isEmpty)
    }

    @Test func tokenBudgetFallbackSplitsWithoutATokenizer() {
        let long = String(repeating: "word ", count: 3000)
        let pieces = TokenBudget.enforce([long], count: TokenBudget.fallbackCount)
        #expect(pieces.count > 1)
        #expect(pieces.allSatisfy { TokenBudget.fallbackCount($0) <= TokenBudget.budget })
    }
}
