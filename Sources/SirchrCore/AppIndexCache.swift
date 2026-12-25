import Foundation

/// Cached installed-app list. Window open reads `snapshot()` and never waits on `loader`.
public final class AppIndexCache: @unchecked Sendable {
    public typealias Loader = @Sendable () -> [AppEntry]
    public typealias Publish = @Sendable ([AppEntry]) -> Void

    private let lock = NSLock()
    private var cached: [AppEntry]
    private var inFlight = false
    private let queue: DispatchQueue
    private let loader: Loader
    private let publish: Publish

    public init(
        initial: [AppEntry] = [],
        queue: DispatchQueue = DispatchQueue(label: "sirchr.app-index", qos: .userInitiated),
        loader: @escaping Loader,
        publish: @escaping Publish
    ) {
        self.cached = initial
        self.queue = queue
        self.loader = loader
        self.publish = publish
    }

    public func snapshot() -> [AppEntry] {
        lock.lock()
        defer { lock.unlock() }
        return cached
    }

    /// Starts a background scan unless one is already running. Returns whether a scan started.
    @discardableResult
    public func refresh() -> Bool {
        lock.lock()
        if inFlight {
            lock.unlock()
            return false
        }
        inFlight = true
        lock.unlock()
        queue.async { [weak self] in
            self?.runRefresh()
        }
        return true
    }

    private func runRefresh() {
        let loaded = loader()
        lock.lock()
        cached = loaded
        inFlight = false
        lock.unlock()
        publish(loaded)
    }
}
