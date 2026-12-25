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

    func testBackgroundRefreshUpdatesCache() {
        let safari = AppEntry(name: "Safari", path: "/Applications/Safari.app")
        let notes = AppEntry(name: "Notes", path: "/Applications/Notes.app")
        let published = expectation(description: "published refreshed apps")
        let publishedApps = AppBox()
        let cache = AppIndexCache(
            initial: [safari],
            loader: { [notes] },
            publish: { apps in
                publishedApps.value = apps
                published.fulfill()
            }
        )

        XCTAssertTrue(cache.refresh())
        wait(for: [published], timeout: 2)
        XCTAssertEqual(cache.snapshot(), [notes])
        XCTAssertEqual(publishedApps.value, [notes])
    }

    func testConcurrentRefreshRequestsCoalesce() {
        let started = expectation(description: "scan started")
        let published = expectation(description: "scan published")
        let release = DispatchSemaphore(value: 0)
        let state = ScanState()
        let cache = AppIndexCache(
            loader: {
                state.enter()
                started.fulfill()
                release.wait()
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
        XCTAssertEqual(state.scans, 1)
        XCTAssertEqual(state.maxConcurrent, 1)
        XCTAssertEqual(cache.snapshot().map(\.name), ["Safari"])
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
    private var stored: [AppEntry] = []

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
