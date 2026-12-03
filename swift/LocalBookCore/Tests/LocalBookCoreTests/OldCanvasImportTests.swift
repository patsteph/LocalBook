import Foundation
import SQLite3
import Testing
@testable import LocalBookCore

/// The old app's `localbook.db` journey and canvases come over as `JourneyTurn`s and a `CanvasLayout`, once each.
@Suite struct OldCanvasImportTests {
    /// A small old-app database: two questions (one with the old dict-shaped sources list), one map with a card.
    private func makeDB() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "old-canvas-\(UUID().uuidString).db")
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE exploration_queries (id TEXT PRIMARY KEY, notebook_id TEXT, query TEXT, topics TEXT, sources_used TEXT, confidence REAL, answer_preview TEXT, timestamp TEXT);
        INSERT INTO exploration_queries VALUES ('q1', 'nb', 'When did the Austin move happen?', '["01-company-history.pdf"]', '["s1"]', 0.82, 'In 2019.', '2026-03-04T10:11:12.345678');
        INSERT INTO exploration_queries VALUES ('q2', 'nb', 'Who founded it?', '[]', '[{"source_id": "s2", "filename": "x.pdf"}]', 0, 'Rosa.', '2026-03-05T09:00:00');
        INSERT INTO exploration_queries VALUES ('q3', 'other', 'Why?', '[]', '[]', 0.5, '', '2026-03-05T09:00:00');
        CREATE TABLE canvas_nodes (id TEXT, notebook_id TEXT, x REAL, y REAL, kind TEXT, ref_type TEXT, ref_id TEXT, snapshot_json TEXT, title TEXT, z INTEGER, width REAL, height REAL, topic_id TEXT, parent_id TEXT, intent TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO canvas_nodes VALUES ('t1', 'nb', 10, 20, 'topic', 'topic', 't1', '{"type":"markdown","payload":"Moves"}', 'Moves', 0, 720, 300, NULL, NULL, NULL, '2026-03-04T10:00:00', '2026-03-04T10:00:00');
        INSERT INTO canvas_nodes VALUES ('exploration_query:q1', 'nb', 30, 60, 'chat_turn', 'exploration_query', 'q1', '{"type":"markdown","payload":"**Q:** When","metadata":{"sources":1}}', 'When did…', 1, NULL, NULL, 't1', 't1', NULL, '2026-03-04T10:11:12', NULL);
        CREATE TABLE canvas_edges (id TEXT, notebook_id TEXT, source TEXT, target TEXT, state TEXT, label TEXT, meta_json TEXT, created_at TEXT);
        INSERT INTO canvas_edges VALUES ('e1', 'nb', 'exploration_query:q1', 't1', 'user', 'mine', '{"strength": 0.9}', '2026-03-04T10:12:00');
        CREATE TABLE canvas_viewport (notebook_id TEXT PRIMARY KEY, x REAL, y REAL, zoom REAL);
        INSERT INTO canvas_viewport VALUES ('nb', 5, 6, 0.8);
        CREATE TABLE canvas_topics (id TEXT, notebook_id TEXT, title TEXT, synthesis TEXT, centroid_json TEXT, member_count INTEGER, created_at TEXT);
        INSERT INTO canvas_topics VALUES ('t1', 'nb', 'Moves', 'Where the company went.', '[0.1, 0.2]', 1, '2026-03-04T10:00:00');
        CREATE TABLE canvas_recall (notebook_id TEXT, node_id TEXT, interval_days REAL, ease REAL, reps INTEGER, next_due REAL);
        INSERT INTO canvas_recall VALUES ('nb', 'exploration_query:q1', 3, 2.6, 2, 1772000000);
        """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        return url
    }

    @Test func readsJourneyAndLayout() throws {
        let url = try makeDB()
        defer { try? FileManager.default.removeItem(at: url) }
        let read = OldCanvasImport.read(db: url)
        #expect(read.journey.keys.sorted() == ["nb", "other"])
        let turns = read.journey["nb"] ?? []
        #expect(turns.map(\.id) == ["q1", "q2"])
        #expect(turns[0].question == "When did the Austin move happen?")
        #expect(turns[0].sourcesUsed == ["s1"])
        #expect(turns[0].filenames == ["01-company-history.pdf"])
        #expect(turns[0].answerPreview == "In 2019.")
        #expect(abs(turns[0].confidence - 0.82) < 0.001)
        #expect(turns[1].sourcesUsed == ["s2"])                        // the old dict-shaped list
        #expect(turns[0].timestamp < turns[1].timestamp)
        let layout = try #require(read.layouts["nb"])
        #expect(layout.nodes.count == 2)
        #expect(layout.topicCards.map(\.id) == ["t1"])
        #expect(layout.node("exploration_query:q1")?.topicId == "t1")
        #expect(layout.node("exploration_query:q1")?.snapshot.metadata?.sources == 1)
        #expect(layout.edges.count == 1)
        #expect(layout.edges.first?.state == "user")
        #expect(layout.edges.first?.meta["strength"] == "0.9")
        #expect(abs(layout.viewport.zoom - 0.8) < 0.001)
        #expect(layout.topics.first?.summary == "Where the company went.")
        #expect(layout.topics.first?.centroid == [0.1, 0.2])
        #expect(layout.recall["exploration_query:q1"]?.repetitions == 2)
        #expect(read.layouts["other"] == nil)
    }

    @Test func bringsOnceAndOnlyWhatIsMissing() throws {
        let url = try makeDB()
        defer { try? FileManager.default.removeItem(at: url) }
        try TestFolders.withTemporaryBase("lb-old-canvas") {
            // A question asked in this app already; the old q1 is also here, so only q2 is new.
            JourneyStore.append(JourneyTurn(id: "q1", notebookId: "nb", question: "When did the Austin move happen?", answer: "In 2019.", sourcesUsed: ["s1"], filenames: []))
            let first = OldCanvasImport.bring(from: url, notebooks: ["nb"])
            #expect(first == OldCanvasImport.Brought(turns: 1, canvases: 1, notebooks: 1))
            #expect(JourneyStore.turns(notebook: "nb").map(\.id) == ["q1", "q2"])
            #expect(JourneyStore.turns(notebook: "other").isEmpty)                 // limited to the notebook asked for
            #expect(CanvasStore.load(notebook: "nb").nodes.count == 2)
            let again = OldCanvasImport.bring(from: url)
            #expect(again.turns == 1 && again.canvases == 0)                      // only the other notebook's question is new
            #expect(JourneyStore.turns(notebook: "nb").count == 2)
            _ = try #require(CanvasStore.load(notebook: "nb").node("t1"))
        }
    }

    @Test func missingDatabaseBringsNothing() {
        let url = FileManager.default.temporaryDirectory.appending(path: "nowhere-\(UUID().uuidString).db")
        #expect(OldCanvasImport.bring(from: url) == OldCanvasImport.Brought())
    }
}
