import CryptoKit
import Foundation

/// The old app's encrypted library: when "Encryption at rest" was on, the LocalBook that came before kept its whole
/// folder inside an APFS-encrypted disk image (`LocalBook.sparsebundle`, beside the folder) that it mounted at the
/// folder on every launch, with a key it kept in the login Keychain. With that app gone, nothing mounts the image, so
/// the folder is empty and the library is locked.
///
/// This app cannot open the image itself: a sandboxed app may not drive the disk-image daemon (`hdiutil` fails with
/// "Device not configured"), and a sandboxed app may not read another app's Keychain item either. The one honest way
/// is the command the old app ran, typed once in Terminal by the person; this type recognises the locked state and
/// writes that command for them. Pure functions, tested in LocalBookCoreTests.
public enum OldLibraryLock {
    /// A locked library: the image beside an empty mount folder.
    public struct Locked: Sendable, Equatable {
        /// The folder the image mounts at (the old app's data folder, e.g. `…/Application Support/LocalBook`).
        public let folder: URL
        /// The disk image (`<folder name>.sparsebundle`, beside the folder).
        public let image: URL
        /// The image's size on disk (its bands), for the sheet.
        public let bytes: Int64
        /// Whether the old app's `.encryption-enabled` flag is beside it (it is, unless the flag was lost).
        public let flagged: Bool
        public var isDevFolder: Bool { folder.lastPathComponent.hasSuffix("-dev") }
        /// The Keychain service the old app kept the volume key under (`keyvault.service_name()`).
        public var keychainService: String { OldLibraryLock.keychainService(for: folder) }
        /// The Terminal command that unlocks it, exactly as the old app did it.
        public var unlockCommand: String { OldLibraryLock.unlockCommand(image: image, mountPoint: folder, service: keychainService) }

        public init(folder: URL, image: URL, bytes: Int64, flagged: Bool) {
            self.folder = folder; self.image = image; self.bytes = bytes; self.flagged = flagged
        }
    }

    /// The old app's Keychain service name (`backend/services/keyvault.py`, `SERVICE_NAME`).
    public static let keychainServiceBase = "LocalBook-keyvault"
    /// The account of the volume key under that service.
    public static let keychainAccount = "volume"

    /// The old app's production data folder: `~/Library/Application Support/LocalBook` in the real home folder, never
    /// this app's sandbox container.
    public static var productionFolder: URL {
        let home = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appending(path: "Library/Application Support/LocalBook", directoryHint: .isDirectory)
    }

    /// The image that belongs to a data folder: beside it, named after it (`volume_service.image_path()`).
    public static func image(for folder: URL) -> URL {
        folder.deletingLastPathComponent().appending(path: folder.lastPathComponent + ".sparsebundle", directoryHint: .isDirectory)
    }

    /// The old app's "encryption is on" flag, beside the folder (`config.encryption_flag_path`).
    public static func flag(for folder: URL) -> URL {
        folder.deletingLastPathComponent().appending(path: folder.lastPathComponent + ".encryption-enabled")
    }

    /// Is this folder's library locked inside its image? Yes when the image is there and the folder holds no library
    /// (no `localbook.db`): the image is not mounted. Nil when there is no image, or the folder is readable as a library
    /// (mounted, or never encrypted). Needs read access to the folder's parent (the sandbox: the person chose it).
    public static func locked(folder: URL) -> Locked? {
        let fm = FileManager.default
        let image = image(for: folder)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: image.path, isDirectory: &isDir), isDir.boolValue else { return nil }
        if fm.isReadableFile(atPath: folder.appending(path: "localbook.db").path) { return nil }      // mounted, or plain
        return Locked(folder: folder, image: image, bytes: size(of: image), flagged: fm.fileExists(atPath: flag(for: folder).path))
    }

    /// `keyvault.service_name()`: the production folder keeps the bare name; any other data folder gets the name plus
    /// the first 12 hex digits of the SHA-256 of its resolved path (so a dev or test install never reads production's keys).
    public static func keychainService(for folder: URL, production: URL = productionFolder) -> String {
        let resolved = folder.resolvingSymlinksInPath().standardizedFileURL.path
        if resolved == production.resolvingSymlinksInPath().standardizedFileURL.path { return keychainServiceBase }
        let digest = SHA256.hash(data: Data(resolved.utf8)).map { String(format: "%02x", $0) }.joined()
        return keychainServiceBase + "." + String(digest.prefix(12))
    }

    /// `security find-generic-password -w | hdiutil attach -stdinpass -nobrowse -mountpoint <folder> <image>`: the exact
    /// attach the old app's launcher ran (`src-tauri/src/lib.rs`, `volume_service.attach`). `-stdinpass` reads the
    /// key from the pipe, so no password dialog; `tr` drops the newline `security` prints after it.
    public static func unlockCommand(image: URL, mountPoint: URL, service: String) -> String {
        "security find-generic-password -s \(shellQuote(service)) -a \(keychainAccount) -w | tr -d '\\n' | "
        + "hdiutil attach -stdinpass -nobrowse -mountpoint \(shellQuote(mountPoint.path)) \(shellQuote(image.path))"
    }

    static func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Bytes on disk under a folder (a sparsebundle is a folder of band files). 0 when nothing could be read: the
    /// sandbox may let the folder be seen without letting its contents be listed (Patrick's Mac, 2026-12-18).
    static func size(of folder: URL) -> Int64 {
        var total: Int64 = 0
        let fm = FileManager.default
        if let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: [], errorHandler: { _, _ in true }) {
            for case let url as URL in e {
                if let v = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true { total += Int64(v.fileSize ?? 0) }
            }
        }
        if total == 0, let paths = try? fm.subpathsOfDirectory(atPath: folder.path) {
            for p in paths {
                if let a = try? fm.attributesOfItem(atPath: folder.appending(path: p).path), a[.type] as? FileAttributeType == .typeRegular {
                    total += (a[.size] as? Int64) ?? Int64((a[.size] as? Int) ?? 0)
                }
            }
        }
        return total
    }

    /// "8.4 GB" for the sheet; empty when the size could not be read.
    public static func sizeLine(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let f = ByteCountFormatter(); f.countStyle = .file; f.allowedUnits = [.useGB, .useMB]; f.includesActualByteCount = false
        return f.string(fromByteCount: bytes)
    }
}
