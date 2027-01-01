import Foundation

/// Settings for one test, kept in memory: nothing is written to the Mac's
/// preferences, where a named suite leaves a file behind for every test.
final class TestStore: UserDefaults {
    private var values: [String: Any] = [:]
    private var writes: [String: Int] = [:]
    private let lock = NSLock()

    /// How many times `key` has been written.
    func writes(of key: String) -> Int { lock.withLock { writes[key, default: 0] } }

    init() {
        // Never read or written: every access the app makes is answered here.
        super.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? {
        lock.withLock { values[defaultName] }
    }

    override func data(forKey defaultName: String) -> Data? {
        object(forKey: defaultName) as? Data
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        lock.withLock {
            values[defaultName] = value
            writes[defaultName, default: 0] += 1
        }
    }

    override func removeObject(forKey defaultName: String) {
        lock.withLock { values[defaultName] = nil }
    }
}
