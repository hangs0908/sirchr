import XCTest
@testable import SirchrCore

final class AppIndexCacheTests: XCTestCase {
    func testSnapshotReturnsCacheWithoutScanning() {
        let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
        let scans = Counter()
        let cache = AppIndexCache(
            initial: [safari],
            loader: {
                scans.increment()
                return []
            },
            publish: { _ in }
        )

        XCTAssertEqual(cache.snapshot(), [safari])
        XCTAssertEqual(scans.value, 0)
    }

    func testOpenReturnsCachedSnapshotWithoutWaitingForLoader() {
        let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
        let release = DispatchSemaphore(value: 0)
        let loaderStarted = expectation(description: "background loader started")
        let cache = AppIndexCache(
            initial: [safari],
            loader: {
                loaderStarted.fulfill()
                _ = release.wait(timeout: .now() + 5)
                return []
            },
            publish: { _ in }
        )

        let started = Date()
        let opened = cache.appsForOpen()
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.5)
        XCTAssertEqual(opened, [safari])
        wait(for: [loaderStarted], timeout: 2)
        release.signal()
    }

    func testBackgroundRefreshUpdatesCache() {
        let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
        let notes = AppEntry(name: "Notes", path: "/Applications/Notes.app")
        let published = expectation(description: "published refreshed apps")
        let publishedApps = AppBox()
        let holder = CacheHolder()
        let cache = AppIndexCache(
            initial: [safari],
            loader: { [notes] },
            publish: { apps in
                XCTAssertEqual(holder.cache?.snapshot(), apps)
                publishedApps.value = apps
                published.fulfill()
            }
        )
        holder.cache = cache

        XCTAssertTrue(cache.refresh())
        wait(for: [published], timeout: 2)
        XCTAssertEqual(cache.snapshot(), [notes])
        XCTAssertEqual(publishedApps.value, [notes])
    }

    func testConcurrentRefreshRequestsCoalesce() {
        let started = expectation(description: "scan started")
        let published = expectation(description: "scans published")
        published.expectedFulfillmentCount = 2
        let release = DispatchSemaphore(value: 0)
        let state = ScanState()
        let cache = AppIndexCache(
            loader: {
                state.enter()
                if state.scans == 1 {
                    started.fulfill()
                    release.wait()
                }
                state.leave()
                return [AppEntry(name: "Safari", path: "/Applications/Safari.app")]
            },
            publish: { _ in
                published.fulfill()
            }
        )

        XCTAssertTrue(cache.refresh())
        wait(for: [started], timeout: 2)
        XCTAssertFalse(cache.refresh())
        XCTAssertFalse(cache.refresh())
        release.signal()
        wait(for: [published], timeout: 2)
        XCTAssertEqual(state.scans, 2)
        XCTAssertEqual(state.maxConcurrent, 1)
        XCTAssertEqual(cache.snapshot().map(\.name), ["Safari"])
    }

    func testRefreshDuringScanRerunsOnceAndPicksUpNewApp() {
        let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
        let notes = AppEntry(name: "Notes", path: "/Users/lume/Applications/Notes.app")
        let installed = AppBox(initial: [safari])
        let started = expectation(description: "first scan started")
        let published = expectation(description: "rerun published")
        published.expectedFulfillmentCount = 2
        let release = DispatchSemaphore(value: 0)
        let state = ScanState()
        let cache = AppIndexCache(
            initial: [safari],
            loader: {
                state.enter()
                let snapshot = installed.value
                if state.scans == 1 {
                    started.fulfill()
                    release.wait()
                }
                state.leave()
                return snapshot
            },
            publish: { _ in
                published.fulfill()
            }
        )

        XCTAssertTrue(cache.refresh())
        wait(for: [started], timeout: 2)
        installed.value = [safari, notes]
        XCTAssertFalse(cache.refresh())
        XCTAssertFalse(cache.refresh())
        release.signal()
        wait(for: [published], timeout: 2)
        XCTAssertEqual(state.scans, 2)
        XCTAssertEqual(state.maxConcurrent, 1)
        XCTAssertEqual(cache.snapshot(), [safari, notes])
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func increment() {
        lock.lock()
        current += 1
        lock.unlock()
    }
}

private final class AppBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [AppEntry]

    init(initial: [AppEntry] = []) {
        stored = initial
    }

    var value: [AppEntry] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            stored = newValue
            lock.unlock()
        }
    }
}

private final class CacheHolder: @unchecked Sendable {
    var cache: AppIndexCache?
}

private final class ScanState: @unchecked Sendable {
    private let lock = NSLock()
    private var scanCount = 0
    private var inLoader = 0
    private var peak = 0

    var scans: Int {
        lock.lock()
        defer { lock.unlock() }
        return scanCount
    }

    var maxConcurrent: Int {
        lock.lock()
        defer { lock.unlock() }
        return peak
    }

    func enter() {
        lock.lock()
        scanCount += 1
        inLoader += 1
        peak = max(peak, inLoader)
        lock.unlock()
    }

    func leave() {
        lock.lock()
        inLoader -= 1
        lock.unlock()
    }
}
