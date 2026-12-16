import Foundation
import SQLite3
import Testing
@testable import LocalBookCore

/// The old app's folder read without the old app: notebooks in the desktop's order, sources with their text, notes,
/// the tag cloud and the Studio items, from a small `localbook.db`.
@Suite struct OldFolderReadTests {
    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "old-folder-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder.appending(path: "generated/audio"), withIntermediateDirectories: true)
        try Data("RIFF".utf8).write(to: folder.appending(path: "generated/audio/a1.wav"))
        let url = folder.appending(path: "localbook.db")
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE notebook_sections (id TEXT, name TEXT, collapsed INTEGER, sort_order INTEGER, created_at TEXT);
        INSERT INTO notebook_sections VALUES ('sec1', 'Work', 1, 0, '2026-01-01');
        CREATE TABLE notebooks (id TEXT PRIMARY KEY, title TEXT, section_id TEXT, color TEXT, created_at TEXT);
        INSERT INTO notebooks VALUES ('nb-old', 'Harbor Lights', NULL, 'blue', '2026-01-01T00:00:00');
        INSERT INTO notebooks VALUES ('nb-new', 'Harbor Insights', NULL, NULL, '2026-02-01T00:00:00');
        INSERT INTO notebooks VALUES ('nb-work', 'Budgets', 'sec1', NULL, '2026-03-01T00:00:00');
        CREATE TABLE sources (id TEXT PRIMARY KEY, notebook_id TEXT, filename TEXT, content TEXT, url TEXT, format TEXT, type TEXT, created_at TEXT, tags TEXT);
        INSERT INTO sources VALUES ('s1', 'nb-old', 'handbook.pdf', 'Welcome to Harbor Lights.', '', 'pdf', 'pdf', '2026-01-02T00:00:00', '["staff","coffee"]');
        INSERT INTO sources VALUES ('s2', 'nb-old', 'page', 'A web page.', 'https://example.com', '', 'web', '2026-01-03T00:00:00', '["coffee"]');
        INSERT INTO sources VALUES ('s3', 'nb-old', 'empty.docx', NULL, NULL, 'docx', 'docx', '2026-01-04T00:00:00', NULL);
        CREATE TABLE canvas_notes (id TEXT, notebook_id TEXT, title TEXT, content_markdown TEXT, source_type TEXT, note_type TEXT, tags TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO canvas_notes VALUES ('n1', 'nb-old', '', 'First line of the note\nmore', 'typed', 'note', '[]', '2026-01-05', '2026-01-05');
        INSERT INTO canvas_notes VALUES ('n2', 'nb-old', '', '', 'typed', 'note', '[]', '2026-01-05', '2026-01-06');
        CREATE TABLE content_generations (content_id TEXT, notebook_id TEXT, skill_name TEXT, topic TEXT, content TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO content_generations VALUES ('d1', 'nb-old', 'Briefing', 'Opening hours', '# Hours', '2026-01-06T10:00:00.123456', '2026-01-06');
        INSERT INTO content_generations VALUES ('d2', 'nb-other', 'Briefing', 'x', 'y', '2026-01-06', '2026-01-06');
        CREATE TABLE quiz_generations (quiz_id TEXT, notebook_id TEXT, topic TEXT, questions_json TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO quiz_generations VALUES ('q1', 'nb-old', 'Coffee', '[{"question":"Open on Sundays?","question_type":"true_false","options":[],"answer":"True","explanation":"Yes"},{"question":"Which bean?","options":["Arabica","Robusta"],"answer":"Robusta"},{"question":"Essay?","options":[],"answer":"long"}]', '2026-01-07', '2026-01-07');
        CREATE TABLE visual_generations (visual_id TEXT, notebook_id TEXT, title TEXT, topic TEXT, svg_markup TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO visual_generations VALUES ('v1', 'nb-old', '', 'Map', '<svg></svg>', '2026-01-08', '2026-01-08');
        INSERT INTO visual_generations VALUES ('v2', 'nb-old', 'No picture', 'Map', '', '2026-01-08', '2026-01-08');
        CREATE TABLE audio_generations (audio_id TEXT, notebook_id TEXT, topic TEXT, script TEXT, duration_seconds REAL, audio_file_path TEXT, status TEXT, created_at TEXT, updated_at TEXT);
        INSERT INTO audio_generations VALUES ('a1', 'nb-old', 'Hours', 'Ana: Hello.\nBen: Hi.', 12.5, '/Users/someone/Library/Application Support/LocalBook/generated/audio/a1.wav', 'completed', '2026-01-09', '2026-01-09');
        INSERT INTO audio_generations VALUES ('a2', 'nb-old', 'Lost', '', 3, '/nowhere/a2.wav', 'completed', '2026-01-09', '2026-01-09');
        CREATE TABLE video_generations (video_id TEXT, notebook_id TEXT, topic TEXT, duration_seconds REAL, video_file_path TEXT, status TEXT, created_at TEXT, updated_at TEXT);
        """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        return folder
    }

    @Test func notebooksInDesktopOrder() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let books = OldFolderRead.notebooks(db: folder.appending(path: "localbook.db"))
        #expect(books.map(\.id) == ["nb-new", "nb-old", "nb-work"])      // unsectioned newest first, then the section
        #expect(books[1].color == "blue")
        #expect(books[2].section == "Work" && books[2].collapsed)
    }

    @Test func sourcesNotesAndTopics() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let db = folder.appending(path: "localbook.db")
        let sources = OldFolderRead.sources(db: db, notebook: "nb-old")
        #expect(sources.map(\.id) == ["s1", "s2", "s3"])
        #expect(sources[0].format == "pdf" && sources[0].tags == ["staff", "coffee"])
        #expect(sources[1].format == "web" && sources[1].url == "https://example.com")
        #expect(sources[2].text.isEmpty)
        let notes = OldFolderRead.notes(db: db, notebook: "nb-old")
        #expect(notes.count == 1 && notes[0].title == "First line of the note")
        let cloud = OldFolderRead.topics(sources: sources)
        #expect(cloud.topics.map(\.name) == ["coffee", "staff"] && cloud.topics[0].sources == 2 && cloud.untagged == 1)
    }

    @Test func studioItemsWithFiles() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let items = OldFolderRead.studio(db: folder.appending(path: "localbook.db"), folder: folder, notebooks: ["nb-old"])
        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.item.id, $0) })
        #expect(Set(byId.keys) == ["d1", "q1", "v1", "a1"])            // other notebook, empty visual and missing file left out
        #expect(byId["d1"]?.item.title == "Briefing: Opening hours" && byId["d1"]?.item.kind == .doc)
        let quiz = try JSONDecoder().decode([StudioQuestion].self, from: Data((byId["q1"]?.item.body ?? "").utf8))
        #expect(quiz.count == 2 && quiz[0].choices == ["True", "False"] && quiz[0].answer == 0 && quiz[1].answer == 1)
        #expect(byId["v1"]?.item.title == "Visual: Map")
        #expect(byId["a1"]?.file?.lastPathComponent == "a1.wav" && byId["a1"]?.item.mediaFile == "a1.wav")
        let script = try JSONDecoder().decode(AudioScript.self, from: Data((byId["a1"]?.item.body ?? "").utf8))
        #expect(script.lines.count == 2 && script.duration == 12.5)
    }
}
