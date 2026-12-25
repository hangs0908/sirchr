import Foundation

/// Cached installed-app list. Window open reads `snapshot()` and never waits on `loader`.
public final class AppIndexCache: @unchecked Sendable {
    public typealias Loader = @Sendable () -> [AppEntry]
    public typealias Publish = @Sendable ([AppEntry]) -> Void

    private let lock = NSLock()
    private var cached: [AppEntry]
    private var inFlight = false
    private var pending = false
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

    /// Returns the cached list immediately and refreshes in the background.
    public func appsForOpen() -> [AppEntry] {
        let apps = snapshot()
        refresh()
        return apps
    }

    /// Starts a background scan unless one is already running. Returns whether a scan started.
    /// A request that arrives during a scan sets a pending rerun instead of starting a second scan.
    @discardableResult
    public func refresh() -> Bool {
        lock.lock()
        if inFlight {
            pending = true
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
        while true {
            let loaded = loader()
            lock.lock()
            cached = loaded
            let rerun = pending
            pending = false
            if !rerun {
                inFlight = false
            }
            lock.unlock()
            publish(loaded)
            if !rerun {
                return
            }
        }
    }
}
