import CryptoKit
import Foundation
import Security

/// Phone ↔ Mac link (Phase 0 test 3, steps 2–3). Pair on `sync_port + 2` (server-auth only: the
/// 6-digit code both screens show is what authenticates the certificate), then talk on
/// `sync_port + 3` with mutual TLS pinned to exactly the certificate seen at pairing and every
/// request signed with this phone's key.
public struct PairedMac: Codable, Equatable, Sendable {
    public var deviceId: String
    public var name: String
    public var host: String
    public var syncPort: Int
    public var certDER: Data
    public var fingerprint: String
    /// Set once a signed call over mutual TLS has actually worked. Until then the Mac has only
    /// been *asked* — it still needs the user to confirm the code there.
    public var verified: Bool? = nil
}

public enum MacLinkError: LocalizedError, Sendable {
    case http(Int, String), certificateMismatch, noCertificate, notPaired, detail(String)
    public var errorDescription: String? {
        switch self {
        case .http(let c, let m): "Mac answered \(c): \(m)"
        case .certificateMismatch: "The certificate in the reply is not the one the connection used"
        case .noCertificate: "The Mac sent no certificate"
        case .notPaired: "Not paired yet"
        case .detail(let s): s
        }
    }
}

public enum MacLink {
    public static let pairPortOffset = 2          // sync_port + 2
    public static let syncPortOffset = 3
    public static let macSyncPort = 47600

    private static let storeKey = "lab.pairedMac"
    public static var paired: PairedMac? {
        get { UserDefaults.standard.data(forKey: storeKey).flatMap { try? JSONDecoder().decode(PairedMac.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: storeKey) }
    }

    /// The code both screens show: SHA-256 over the two certificate fingerprints, sorted, mod 10^6.
    /// (The Mac computes `int(sha256(lo + hi).hexdigest(), 16) % 1_000_000` over the hex strings.)
    public static func sas(_ a: String, _ b: String) -> String {
        let (lo, hi) = a < b ? (a, b) : (b, a)
        var acc = 0
        for byte in SHA256.hash(data: Data((lo + hi).utf8)) { acc = (acc * 256 + Int(byte)) % 1_000_000 }
        return String(format: "%06d", acc)
    }

    public static func fingerprint(of der: Data) -> String {
        SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    }

    public struct PairingOutcome: Sendable { public let mac: PairedMac; public let code: String }

    /// Step 2: say hello to a Mac whose pairing window is open. Nothing is pinned until the user
    /// has compared the code on both screens and the Mac side has confirmed.
    public static func requestPairing(host: String) async throws -> PairingOutcome {
        let delegate = TrustCapture(pinned: nil, identity: nil)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var req = URLRequest(url: URL(string: "https://\(host):\(macSyncPort + pairPortOffset)/pair/hello")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "device_id": PhoneIdentity.deviceId, "name": PhoneIdentity.deviceName,
            "cert_pem": try PhoneIdentity.certificatePEM(),
        ])
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw MacLinkError.http(status, String(decoding: data.prefix(200), as: UTF8.self)) }
        guard let seen = delegate.seenDER else { throw MacLinkError.noCertificate }
        let body = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        guard let pem = body["cert_pem"] as? String, let replyDER = derFromPEM(pem),
              replyDER == seen else { throw MacLinkError.certificateMismatch }
        let theirs = fingerprint(of: seen)
        let mine = fingerprint(of: SecCertificateCopyData(try PhoneIdentity.certificate()) as Data)
        let mac = PairedMac(deviceId: body["device_id"] as? String ?? "?", name: body["name"] as? String ?? "Mac",
                            host: host, syncPort: (body["sync_port"] as? Int) ?? macSyncPort + syncPortOffset,
                            certDER: seen, fingerprint: theirs)
        return PairingOutcome(mac: mac, code: sas(mine, theirs))
    }

    /// Step 3: a signed call over mutual TLS pinned to the certificate seen at pairing.
    public static func signedHello(_ mac: PairedMac) async throws -> String {
        // No client certificate: iOS's TLS stack would not complete client-certificate auth in
        // testing (-1200/-12000 after the identity was offered). The phone is authenticated by the
        // ECDSA signature on every request, which the Mac checks against the key pinned at
        // pairing; the phone authenticates the Mac by pinning its certificate.
        let delegate = TrustCapture(pinned: mac.certDER, identity: nil)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let path = "/phone/hello"
        let body = Data("{}".utf8)
        var req = URLRequest(url: URL(string: "https://\(mac.host):\(mac.syncPort)\(path)")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let headers = try PhoneIdentity.signedHeaders(method: "POST", path: path, body: body,
                                                      macDeviceId: mac.deviceId, macFingerprint: mac.fingerprint)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: req) }
        catch { throw MacLinkError.detail(describe(error, delegate.trace)) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw MacLinkError.http(status, String(decoding: data.prefix(200), as: UTF8.self)) }
        var ok = mac
        ok.verified = true
        paired = ok
        return String(decoding: data, as: UTF8.self)
    }

    /// What actually happened, for a status line: the error, its code, and the TLS challenges seen.
    public static func describe(_ error: Error, _ trace: [String]) -> String {
        let ns = error as NSError
        let t = trace.isEmpty ? "no TLS challenge reached the app" : trace.joined(separator: ", ")
        return "\(error.localizedDescription) [\(ns.domain) \(ns.code)] — \(t)"
    }

    /// Whether the paired Mac answers at all, within a few seconds: a signed hello with a short timeout. Asked before
    /// a sync or a flush of queued changes, so that away from that Mac the app knows in seconds, not after the
    /// two-minute timeout a real call allows for a slow notebook.
    public static func reachable(_ mac: PairedMac, timeout: TimeInterval = 5) async -> Bool {
        if await hello(mac, timeout: timeout) { return true }
        // The stored address is the one the Mac had when it was paired. After a new DHCP lease or a different
        // network it points at nothing (the hello times out instead of being refused), so look the Mac up again
        // by its device id, which it keeps, and remember where it is now.
        guard let found = await MacBrowser.locate(deviceId: mac.deviceId),
              found.host != mac.host || found.port != mac.syncPort else { return false }
        var moved = mac
        moved.host = found.host
        moved.syncPort = found.port
        guard await hello(moved, timeout: timeout) else { return false }
        if var stored = paired, stored.deviceId == mac.deviceId {
            stored.host = found.host; stored.syncPort = found.port
            paired = stored
        }
        SoakTrace.log("link: \(mac.name) moved from \(mac.host):\(mac.syncPort) to \(found.host):\(found.port)")
        return true
    }

    /// One signed hello: true when the Mac answered at all, even with a refusal.
    private static func hello(_ mac: PairedMac, timeout: TimeInterval) async -> Bool {
        do { _ = try await signedCall(mac, path: "/phone/hello", body: Data("{}".utf8), timeout: timeout); return true }
        catch MacLinkError.http { return true }                 // it answered, even if it did not like the hello
        catch { return false }
    }

    /// A connection-level failure (no route, refused, timed out, offline), as against a reply the Mac gave.
    public static func isUnreachable(_ error: Error) -> Bool {
        if case MacLinkError.detail(let text) = error {
            // `describe` writes "[NSURLErrorDomain <code>]"; these codes mean the Mac was not reached.
            return [-1001, -1003, -1004, -1005, -1009, -1200].contains { text.contains("[NSURLErrorDomain \($0)]") }
        }
        let e = error as NSError
        guard e.domain == NSURLErrorDomain else { return false }
        return [NSURLErrorTimedOut, NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost, NSURLErrorNetworkConnectionLost, NSURLErrorNotConnectedToInternet].contains(e.code)
    }

    /// A signed JSON call to the Mac's phone link; returns the raw response body.
    public static func signedCall(_ mac: PairedMac, path: String, json: [String: Any] = [:],
                           timeout: TimeInterval = 60) async throws -> Data {
        try await signedCall(mac, path: path, body: try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]), timeout: timeout)
    }

    /// The same call with the JSON body already serialised (what `LibraryCall` carries).
    public static func signedCall(_ mac: PairedMac, path: String, body: Data, timeout: TimeInterval = 60) async throws -> Data {
        let delegate = TrustCapture(pinned: mac.certDER, identity: nil)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var req = URLRequest(url: URL(string: "https://\(mac.host):\(mac.syncPort)\(path)")!)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let headers = try PhoneIdentity.signedHeaders(method: "POST", path: path, body: body,
                                                      macDeviceId: mac.deviceId, macFingerprint: mac.fingerprint)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: req) }
        catch { throw MacLinkError.detail(describe(error, delegate.trace)) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw MacLinkError.http(status, String(decoding: data.prefix(200), as: UTF8.self)) }
        return data
    }

    private static func derFromPEM(_ pem: String) -> Data? {
        let b64 = pem.split(separator: "\n").filter { !$0.hasPrefix("-----") }.joined()
        return Data(base64Encoded: b64)
    }
}

/// Handles the two TLS challenges. Pairing: accept the server certificate and remember it (the
/// code authenticates it afterwards). Sync: accept ONLY the pinned certificate, and present ours.
private final class TrustCapture: NSObject, URLSessionDelegate, @unchecked Sendable {
    let pinned: Data?
    let identity: SecIdentity?
    private let lock = NSLock()
    private var _seen: Data?
    private var _trace: [String] = []
    var seenDER: Data? { lock.lock(); defer { lock.unlock() }; return _seen }
    var trace: [String] { lock.lock(); defer { lock.unlock() }; return _trace }
    private func note(_ s: String) { lock.lock(); _trace.append(s); lock.unlock() }

    init(pinned: Data?, identity: SecIdentity?) { self.pinned = pinned; self.identity = identity }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        switch challenge.protectionSpace.authenticationMethod {
        case NSURLAuthenticationMethodServerTrust:
            note("server certificate")
            guard let trust = challenge.protectionSpace.serverTrust,
                  let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else {
                return completionHandler(.cancelAuthenticationChallenge, nil)
            }
            let der = SecCertificateCopyData(leaf) as Data
            lock.lock(); _seen = der; lock.unlock()
            if let pinned, pinned != der {
                note("server certificate DID NOT match the pinned one")
                return completionHandler(.cancelAuthenticationChallenge, nil)
            }
            completionHandler(.useCredential, URLCredential(trust: trust))
        case NSURLAuthenticationMethodClientCertificate:
            note("client certificate requested")
            guard let identity else { return completionHandler(.performDefaultHandling, nil) }
            completionHandler(.useCredential, URLCredential(identity: identity, certificates: nil, persistence: .forSession))
        default:
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
