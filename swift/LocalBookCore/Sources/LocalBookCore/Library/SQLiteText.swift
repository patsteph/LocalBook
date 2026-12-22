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
    /// Truncates like `Int(x * 100)`, but a value that is a whole percent to within a ten-thousandth counts as that
    /// percent (Float(0.7) * 100 is 69.99999 in Double); NaN is 0, infinities clamp to ±1,000,000.
    public static func percent<T: BinaryFloatingPoint>(_ x: T) -> Int {
        let d = Double(x)
        guard !d.isNaN else { return 0 }
        let scaled = d * 100
        let nudged = scaled + (scaled >= 0 ? 1e-4 : -1e-4)
        return Int(max(-1_000_000, min(1_000_000, nudged.rounded(.towardZero))))
    }
}
