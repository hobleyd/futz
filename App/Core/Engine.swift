import Foundation
import FutzCore

/// An error the Rust engine reported.
struct EngineError: LocalizedError {
    let code: Int?
    let message: String
    var errorDescription: String? { message }
}

/// Stands in for "no result" in `Engine.call`.
struct Nothing: Decodable {
    init() {}
    init(from decoder: Decoder) throws {}
}

/// Something that answers engine calls: the real engine, or a fake in tests.
protocol EngineCalling: Sendable {
    func call<T: Decodable>(_ method: String, _ args: [String: Any], as type: T.Type) async throws -> T
}

/// The Rust engine (core/): every call is a method name plus JSON arguments,
/// run off the main thread. The app uses `shared`; tests open their own on a
/// scratch directory.
///
/// Prefer a game's typed service (e.g. `SudokuService`) to calling this directly.
final class Engine: EngineCalling, @unchecked Sendable {
    /// Where the database lives: Application Support, which iOS keeps and
    /// backs up (saved games and stats are worth keeping).
    let dataDir: URL
    private let core: OpaquePointer?
    let openError: String?
    private let queue = DispatchQueue(label: "futz.engine", qos: .userInitiated)
    /// Told, before the call that did it returns, when a result beats your best.
    private let onRecord: (@MainActor @Sendable (Record) -> Void)?

    static let shared: Engine = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Engine(dataDir: support.appendingPathComponent("Futz", isDirectory: true)) { Celebration.shared.beat($0) }
    }()

    /// Opens an engine on `dataDir` (tests use a scratch directory).
    init(dataDir dir: URL, onRecord: (@MainActor @Sendable (Record) -> Void)? = nil) {
        self.onRecord = onRecord
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        dataDir = dir

        var error: UnsafeMutablePointer<CChar>?
        let handle = fz_open(dir.path, &error)
        if let error {
            openError = String(cString: error)
            fz_string_free(error)
        } else {
            openError = handle == nil ? "Futz couldn't open its saved games." : nil
        }
        core = handle
    }

    private struct Envelope<T: Decodable>: Decodable {
        struct Failure: Decodable {
            let code: Int?
            let message: String
        }
        let value: T
        let record: Record?
        enum Keys: String, CodingKey { case ok, error, record }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            if let failure = try c.decodeIfPresent(Failure.self, forKey: .error) {
                throw EngineError(code: failure.code, message: failure.message)
            }
            if T.self == Nothing.self {
                value = Nothing() as! T
            } else {
                value = try c.decode(T.self, forKey: .ok)
            }
            record = try c.decodeIfPresent(Record.self, forKey: .record)
        }
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    /// Calls the engine synchronously.
    private func answer<T: Decodable>(_ method: String, _ args: [String: Any], as: T.Type) throws -> Envelope<T> {
        guard let core else { throw EngineError(code: nil, message: openError ?? "engine not open") }
        let json = try JSONSerialization.data(withJSONObject: args)
        let argString = String(data: json, encoding: .utf8) ?? "{}"
        guard let out = fz_call(core, method, argString) else {
            throw EngineError(code: nil, message: "no reply from the engine")
        }
        defer { fz_string_free(out) }
        let data = Data(bytes: out, count: strlen(out))
        do {
            return try Engine.decoder.decode(Envelope<T>.self, from: data)
        } catch let e as EngineError {
            throw e
        } catch {
            throw EngineError(code: nil, message: "Couldn't read the engine's answer to \(method): \(error)")
        }
    }

    /// Calls run one after another on a serial queue, so moves land in the
    /// order they were made.
    func call<T: Decodable>(_ method: String, _ args: [String: Any], as type: T.Type) async throws -> T {
        let answer: Envelope<T> = try await withCheckedThrowingContinuation { cont in
            queue.async {
                cont.resume(with: Result { try self.answer(method, args, as: T.self) })
            }
        }
        if let record = answer.record, let onRecord { await onRecord(record) }
        return answer.value
    }
}

/// `args` with a match's `seed`, if there is one: the same seed deals the
/// same game on any phone.
func seeded(_ args: [String: Any], _ seed: UInt64?) -> [String: Any] {
    guard let seed else { return args }
    return args.merging(["seed": seed]) { _, new in new }
}
