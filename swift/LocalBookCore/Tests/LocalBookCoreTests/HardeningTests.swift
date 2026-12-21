import Testing
import Foundation
import SQLite3
@testable import LocalBookCore

/// Background jobs must degrade, never trap (build 7 crashed on a cooperative thread, 2026-12-21).
struct HardeningTests {
    @Test func percentNeverTraps() {
        #expect(SafeMath.percent(0.456) == 46)
        #expect(SafeMath.percent(0.454) == 45)
        #expect(SafeMath.percent(Float(0.7)) == 70)
        #expect(SafeMath.percent(Double.nan) == 0)
        #expect(SafeMath.percent(Double.infinity) == 0)
        #expect(SafeMath.percent(-Double.infinity) == 0)
        #expect(SafeMath.percent(1e12) == 1_000_000)
    }

    @Test func dotOfMismatchedVectorsIsZero() {
        #expect(VectorMath.dot([1, 2, 3], [1, 2]) == 0)
        #expect(VectorMath.dot([1, 2], [3, 4]) == 11)
        #expect(VectorMath.topK([1, 0], in: [[1, 0], [0, 1, 0], [0, 1]], k: 3).first == 0)
    }

    @Test func nullTextColumnReadsAsEmpty() throws {
        var db: OpaquePointer?
        #expect(sqlite3_open(":memory:", &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        var s: OpaquePointer?
        #expect(sqlite3_prepare_v2(db, "SELECT NULL, 'text'", -1, &s, nil) == SQLITE_OK)
        defer { sqlite3_finalize(s) }
        #expect(sqlite3_step(s) == SQLITE_ROW)
        #expect(sqliteText(s, 0) == "")
        #expect(sqliteText(s, 1) == "text")
    }

    @Test func duplicateKeysKeepTheFirstValue() {
        let sources = [("a", 1), ("b", 2), ("a", 3)]
        let d = Dictionary(sources, uniquingKeysWith: { a, _ in a })
        #expect(d == ["a": 1, "b": 2])
    }
}
