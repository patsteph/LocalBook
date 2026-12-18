import CryptoKit
import Foundation
import Testing
@testable import LocalBookCore

/// The old app's encrypted library seen from outside: the image beside an empty folder is "locked", a readable folder
/// is not, and the unlock command names the old app's Keychain item and paths exactly.
@Suite struct OldLibraryLockTests {
    private func support() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "support-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func image(_ support: URL, name: String, bytes: Int) throws {
        let bands = support.appending(path: "\(name).sparsebundle/bands", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: bands, withIntermediateDirectories: true)
        try Data(repeating: 0, count: bytes).write(to: bands.appending(path: "0"))
        try Data("plist".utf8).write(to: support.appending(path: "\(name).sparsebundle/Info.plist"))
    }

    @Test func productionFolderKeepsTheBareServiceName() {
        let production = URL(fileURLWithPath: "/Users/someone/Library/Application Support/LocalBook", isDirectory: true)
        #expect(OldLibraryLock.keychainService(for: production, production: production) == "LocalBook-keyvault")
        // The way URL spells it does not matter: a trailing slash or a relative dot are the same folder.
        let spelled = URL(fileURLWithPath: "/Users/someone/Library/Application Support/./LocalBook/")
        #expect(OldLibraryLock.keychainService(for: spelled, production: production) == "LocalBook-keyvault")
    }

    @Test func otherFoldersGetThePathDigest() throws {
        let support = try support()
        let dev = support.appending(path: "LocalBook-dev", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dev, withIntermediateDirectories: true)
        let service = OldLibraryLock.keychainService(for: dev)
        // keyvault.service_name(): f"{SERVICE_NAME}.{sha256(str(resolved))[:12]}", resolved = Path.resolve() (symlinks followed).
        let resolved = dev.resolvingSymlinksInPath().path
        let digest = SHA256.hash(data: Data(resolved.utf8)).map { String(format: "%02x", $0) }.joined().prefix(12)
        #expect(service == "LocalBook-keyvault.\(digest)")
        #expect(service.count == "LocalBook-keyvault.".count + 12)
    }

    @Test func imageBesideAnEmptyFolderIsLocked() throws {
        let support = try support()
        let folder = support.appending(path: "LocalBook", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try image(support, name: "LocalBook", bytes: 4096)
        try Data("2026-10-01T14:46:53Z".utf8).write(to: support.appending(path: "LocalBook.encryption-enabled"))

        let locked = try #require(OldLibraryLock.locked(folder: folder))
        #expect(locked.folder == folder)
        #expect(locked.image.lastPathComponent == "LocalBook.sparsebundle")
        #expect(locked.bytes == 4096 + 5)
        #expect(locked.flagged)
        #expect(!locked.isDevFolder)
        let command = locked.unlockCommand
        #expect(command.hasPrefix("security find-generic-password -s 'LocalBook-keyvault."))
        #expect(command.contains(" -a volume -w | tr -d '\\n' | hdiutil attach -stdinpass -nobrowse -mountpoint '\(folder.path)' '\(locked.image.path)'"))
    }

    @Test func aFolderThatIsStillEmptyWithoutAnImageIsNotLocked() throws {
        let support = try support()
        let folder = support.appending(path: "LocalBook", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(OldLibraryLock.locked(folder: folder) == nil)
        // A folder that does not exist at all, with no image: nothing either.
        #expect(OldLibraryLock.locked(folder: support.appending(path: "LocalBook-dev")) == nil)
    }

    @Test func aMountedOrPlainLibraryIsNotLocked() throws {
        let support = try support()
        let folder = support.appending(path: "LocalBook", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try image(support, name: "LocalBook", bytes: 10)
        try Data("sqlite".utf8).write(to: folder.appending(path: "localbook.db"))
        #expect(OldLibraryLock.locked(folder: folder) == nil)
    }

    @Test func theDevFolderHasItsOwnImageAndService() throws {
        let support = try support()
        let folder = support.appending(path: "LocalBook-dev", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try image(support, name: "LocalBook-dev", bytes: 1)
        let locked = try #require(OldLibraryLock.locked(folder: folder))
        #expect(locked.isDevFolder)
        #expect(!locked.flagged)
        #expect(locked.image.lastPathComponent == "LocalBook-dev.sparsebundle")
        #expect(locked.keychainService.hasPrefix("LocalBook-keyvault."))
    }

    @Test func shellQuotingAndSizeLine() {
        #expect(OldLibraryLock.shellQuote("it's here") == "'it'\\''s here'")
        #expect(OldLibraryLock.sizeLine(8_430_000_000).contains("GB"))
        #expect(OldLibraryLock.sizeLine(0) == "")
    }
}
