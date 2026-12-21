import CoreGraphics
import Foundation
import Testing
@testable import LocalBookCore

/// Pictures inside documents: lifting them out of a PDF, and the passages they become in the store.
@Suite("Pictures inside documents")
struct PicturesTests {
    /// pictures.pdf: page 1 places a 200×150 red/blue picture and a 20×20 one; page 2 places the same big picture
    /// again (a logo) and a 120×120 grey one. Two pictures come out: the tiny one is below the floor, the repeat
    /// counts once.
    @Test func pdfPicturesAreExtractedOnceEachAndSmallOnesSkipped() throws {
        let url = try #require(Bundle.module.url(forResource: "pictures", withExtension: "pdf", subdirectory: "Fixtures"))
        let pictures = PDFPictures.pictures(in: url)
        #expect(pictures.count == 2)
        #expect(pictures.map(\.label) == ["Page 1", "Page 2"])
        #expect(pictures.map { "\($0.width)x\($0.height)" } == ["200x150", "120x120"])
        let first = try #require(pictures.first?.cgImage)
        #expect(first.width == 200 && first.height == 150)
        // The left half is red, the right half blue: the raw samples were read in the right order.
        let pixels = try #require(first.dataProvider?.data as Data?)
        let bpr = first.bytesPerRow, bpp = first.bitsPerPixel / 8
        func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) { let i = y * bpr + x * bpp; return (pixels[i], pixels[i + 1], pixels[i + 2]) }
        #expect(pixel(10, 10).0 > 180 && pixel(10, 10).2 < 80)
        #expect(pixel(190, 140).2 > 180 && pixel(190, 140).0 < 80)
    }

    @Test func meaningfulFloorsAndStrips() {
        #expect(ExtractedPicture.meaningful(width: 100, height: 100))
        #expect(!ExtractedPicture.meaningful(width: 99, height: 400))
        #expect(!ExtractedPicture.meaningful(width: 2000, height: 150))      // a rule, aspect over 10
        #expect(ExtractedPicture.meaningful(width: 1200, height: 150))
    }

    private func freshStore() async throws -> LibraryStore {
        let url = FileManager.default.temporaryDirectory.appending(path: "pictures-\(UUID().uuidString).sqlite")
        let store = try LibraryStore(path: url)
        try await store.prepare()
        return store
    }

    /// Picture passages sit at `pictureIndex` and up: searched, counted on the source, left out of its text and its
    /// passage count; the pending list names a source until it is marked.
    @Test func picturePassagesLiveBesideTheSource() async throws {
        let store = try await freshStore()
        try await store.createNotebook(id: "nb", title: "Harbor Lights", color: nil)
        var unit = [Float16](repeating: 0, count: LibrarySync.expectedDims); unit[0] = 1
        let real = unit.withUnsafeBytes { Data($0) }
        func row(_ i: Int, _ text: String, type: String = "pdf") -> LibraryChunk {
            .init(notebookId: "nb", sourceId: "local:deck", chunkIndex: i, text: text, summary: false, filename: "deck.pdf", sourceType: type, vector: real)
        }
        try await store.addLocalSource(notebook: "nb", sourceId: "local:deck", title: "deck.pdf", format: "pdf", text: "Quarterly figures.", url: nil,
                                       chunks: [row(0, "Quarterly figures.")], file: "Sources/nb/deck.pdf")
        try await store.addLocalSource(notebook: "nb", sourceId: "local:notes", title: "notes.txt", format: "text", text: "Plain notes.", url: nil,
                                       chunks: [.init(notebookId: "nb", sourceId: "local:notes", chunkIndex: 0, text: "Plain notes.", summary: false, filename: "notes.txt", sourceType: "text", vector: real)])
        #expect(await store.picturesPending(formats: ["pdf", "pptx", "docx"]).map(\.sourceId) == ["local:deck"])

        try await store.appendPassages(notebook: "nb", sourceId: "local:deck", chunks: [
            row(LibraryStore.pictureIndex, "=== VISUAL CONTENT ===\nPage 2: [CHART] Revenue by quarter, rising lighthouse sales.", type: "picture"),
            row(LibraryStore.pictureIndex + 1, "=== VISUAL CONTENT ===\nPage 3: [IMAGE] The harbor at dusk.", type: "picture"),
        ])
        try await store.setMeta(LibraryStore.picturesKey("local:deck"), "done:2")
        #expect(await store.pictureCount(notebook: "nb", sourceId: "local:deck") == 2)
        #expect(await store.picturesPending(formats: ["pdf", "pptx", "docx"]).isEmpty)
        let info = try #require(await store.sources(notebook: "nb").first { $0.id == "local:deck" })
        #expect(info.pictures == 2)
        #expect(info.pieces == 1)
        #expect(await store.sourceText(notebook: "nb", sourceId: "local:deck") == "Quarterly figures.")
        var q = [Float](repeating: 0, count: LibrarySync.expectedDims); q[0] = 1
        let hits = try await store.search(query: q, queryText: "lighthouse sales chart", notebook: "nb")
        #expect(hits.hits.contains { $0.sourceId == "local:deck" && $0.chunkIndex == LibraryStore.pictureIndex })

        try await store.removePicturePassages(notebook: "nb", sourceId: "local:deck")
        #expect(await store.pictureCount(notebook: "nb", sourceId: "local:deck") == 0)
        try await store.setMeta(LibraryStore.picturesKey("local:deck"), "")
        #expect(await store.picturesPending(formats: ["pdf"]).map(\.sourceId) == ["local:deck"])
    }
}
