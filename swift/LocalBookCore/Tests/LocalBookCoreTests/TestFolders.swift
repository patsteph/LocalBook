import Foundation
@testable import LocalBookCore

/// A temporary data folder for a test that writes through `AppFolders.base`. Swift Testing runs suites in parallel
/// and `AppFolders.base` is one global, so two such tests at once read each other's folders (the insight store
/// looked in a folder another test had just removed). One lock keeps them in turn; everything else runs beside them.
enum TestFolders {
    private static let lock = NSLock()

    static func withTemporaryBase<T>(_ name: String, _ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        let saved = AppFolders.base
        AppFolders.base = FileManager.default.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: AppFolders.base); AppFolders.base = saved }
        try? FileManager.default.createDirectory(at: AppFolders.base, withIntermediateDirectories: true)
        return try body()
    }
}
