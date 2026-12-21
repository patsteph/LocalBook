import Foundation
import SQLite3

/// Text of a column, or "" when the column is NULL. `String(cString:)` on a NULL pointer traps, and a NULL can
/// arrive from a half-written row, an older schema, or a hand-edited database: the readers must never crash on it.
@inline(__always)
func sqliteText(_ s: OpaquePointer?, _ column: Int32) -> String {
    guard let c = sqlite3_column_text(s, column) else { return "" }
    return String(cString: c)
}

public enum SafeMath {
    /// `Int(x * 100)` traps on NaN or infinity; scores parsed from model output or divided by zero can be either.
    public static func percent<T: BinaryFloatingPoint>(_ x: T) -> Int {
        let d = Double(x)
        guard d.isFinite else { return 0 }
        return Int(max(-1_000_000, min(1_000_000, (d * 100).rounded())))
    }
}
