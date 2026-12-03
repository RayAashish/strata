import CoreServices
import Foundation

/// Live recursive directory watcher built on macOS CoreServices FSEvents.
/// Debounces rapid filesystem bursts before triggering incremental rescan notifications.
public final class FolderWatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var streamRef: FSEventStreamRef?
    private var callbackBox: CallbackBox?
    private let dispatchQueue = DispatchQueue(label: "io.github.rayaashish.strata.fsevents", qos: .utility)

    public init() {}

    deinit {
        stop()
    }

    public func start(watching roots: [URL], debounceInterval: TimeInterval = 0.45, onChange: @escaping @Sendable ([String]) -> Void) {
        stop()

        let paths = roots.map { $0.standardizedFileURL.path }.filter { !$0.isEmpty }
        guard !paths.isEmpty else { return }

        let box = CallbackBox(debounceInterval: debounceInterval, queue: dispatchQueue, onChange: onChange)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(box).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes |
            kFSEventStreamCreateFlagFileEvents |
            kFSEventStreamCreateFlagNoDefer
        )

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            fsEventsCallback,
            &context,
            paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.2,
            flags
        ) else {
            return
        }

        FSEventStreamSetDispatchQueue(stream, dispatchQueue)
        FSEventStreamStart(stream)

        lock.lock()
        self.callbackBox = box
        self.streamRef = stream
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let stream = streamRef
        let box = callbackBox
        streamRef = nil
        callbackBox = nil
        lock.unlock()

        box?.cancel()
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}

private final class CallbackBox: @unchecked Sendable {
    private let debounceInterval: TimeInterval
    private let queue: DispatchQueue
    private let onChange: @Sendable ([String]) -> Void
    private var pendingPaths: Set<String> = []
    private var workItem: DispatchWorkItem?
    private var isCancelled = false

    init(debounceInterval: TimeInterval, queue: DispatchQueue, onChange: @escaping @Sendable ([String]) -> Void) {
        self.debounceInterval = debounceInterval
        self.queue = queue
        self.onChange = onChange
    }

    func receive(paths: [String]) {
        queue.async { [weak self] in
            guard let self, !self.isCancelled else { return }
            for path in paths {
                self.pendingPaths.insert(path)
            }
            self.workItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.isCancelled else { return }
                let captured = Array(self.pendingPaths)
                self.pendingPaths.removeAll()
                if !captured.isEmpty {
                    self.onChange(captured)
                }
            }
            self.workItem = item
            self.queue.asyncAfter(deadline: .now() + self.debounceInterval, execute: item)
        }
    }

    func cancel() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isCancelled = true
            self.workItem?.cancel()
            self.workItem = nil
            self.pendingPaths.removeAll()
        }
    }
}

private let fsEventsCallback: FSEventStreamCallback = { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
    guard let info = clientCallBackInfo else { return }
    let box = Unmanaged<CallbackBox>.fromOpaque(info).takeUnretainedValue()
    let cfArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
    var changed: [String] = []
    changed.reserveCapacity(numEvents)
    for i in 0..<numEvents {
        if let rawPtr = CFArrayGetValueAtIndex(cfArray, i) {
            let cfStr = unsafeBitCast(rawPtr, to: CFString.self)
            changed.append(cfStr as String)
        }
    }
    box.receive(paths: changed)
}
