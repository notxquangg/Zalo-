import Foundation

/// The Zalo core running inside this app (Rust, linked from libzalo_ios.a, see zalo_core.h).
/// It answers the same `/api/...` requests as the standalone server, in-process: no server needed.
final class Core: @unchecked Sendable {
    static let shared = Core()
    private var handle: UnsafeMutableRawPointer?
    private var listener: (@Sendable (String) -> Void)?
    private let lock = NSLock()

    private final class Box {
        let cont: CheckedContinuation<(Int, Data), Never>
        init(_ c: CheckedContinuation<(Int, Data), Never>) { cont = c }
    }

    /// Starts the core on first use. The saved Zalo login and message cache live in Application Support.
    private func core() -> UnsafeMutableRawPointer? {
        lock.lock(); defer { lock.unlock() }
        if handle == nil {
            let dir = URL.applicationSupportDirectory.appending(path: "zalo", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let receipts = UserDefaults.standard.object(forKey: "readReceipts") as? Bool ?? true
            handle = dir.path.withCString { zc_start($0, receipts) }
        }
        return handle
    }

    func request(_ method: String, _ path: String, body: Data? = nil, type: String = "application/json") async -> (Int, Data) {
        guard let h = core() else { return (500, Data()) }
        let payload = body ?? Data()
        return await withCheckedContinuation { cont in
            let box = Unmanaged.passRetained(Box(cont)).toOpaque()
            payload.withUnsafeBytes { raw in
                zc_request(h, method, path, type, raw.bindMemory(to: UInt8.self).baseAddress, payload.count, { ctx, status, ptr, len in
                    let b = Unmanaged<Box>.fromOpaque(ctx!).takeRetainedValue()
                    b.cont.resume(returning: (Int(status), ptr.map { Data(bytes: $0, count: len) } ?? Data()))
                }, box)
            }
        }
    }

    /// Calls `f` with the JSON of every event the core emits (new message, typing, status change, ...).
    func subscribe(_ f: @escaping @Sendable (String) -> Void) {
        guard let h = core() else { return }
        listener = f
        zc_subscribe(h, { ctx, json in
            Unmanaged<Core>.fromOpaque(ctx!).takeUnretainedValue().listener?(json.map { String(cString: $0) } ?? "")
        }, Unmanaged.passUnretained(self).toOpaque())
    }
}
