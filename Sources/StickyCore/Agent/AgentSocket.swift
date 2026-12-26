import Foundation

/// A Unix socket: programs of this user on this Mac, no network (N-21).
public enum AgentSocket {
    public struct Failure: Error, Equatable {
        public var code: Int32
        public init(code: Int32) { self.code = code }
        static var last: Failure { Failure(code: errno) }
    }

    fileprivate static func make() throws -> Int32 {
        let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard socket >= 0 else { throw Failure.last }
        _ = fcntl(socket, F_SETFD, FD_CLOEXEC)
        silence(socket)
        return socket
    }

    /// Writing to somebody who has left is an error, not the end of this process.
    fileprivate static func silence(_ socket: Int32) {
        var on: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    fileprivate static func setPatience(_ socket: Int32, _ seconds: Int) {
        var time = timeval(tv_sec: seconds, tv_usec: 0)
        for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
            setsockopt(socket, SOL_SOCKET, option, &time, socklen_t(MemoryLayout<timeval>.size))
        }
    }

    /// Calls `body` with the address of `file`. Throws ENAMETOOLONG: the system has room for 103 bytes.
    fileprivate static func withAddress(_ file: URL, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws {
        var address = sockaddr_un()
        let path = Array(file.path.utf8)
        guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { throw Failure(code: ENAMETOOLONG) }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { throw Failure.last }
    }

    /// Up to the first line break or the end. `nil` when nothing usable came in time.
    fileprivate static func readLine(_ socket: Int32, within seconds: TimeInterval) -> Data? {
        let deadline = Date().addingTimeInterval(seconds)
        var data = Data(), buffer = [UInt8](repeating: 0, count: 65_536)
        while Date() < deadline {
            let count = read(socket, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            guard count >= 0 else { return nil }
            if count == 0 { return data.isEmpty ? nil : data }
            if let end = buffer[..<count].firstIndex(of: 10) { return data + buffer[..<end] }
            data.append(contentsOf: buffer[..<count])
            // An answer is a little longer than the text in it.
            guard data.count <= 8 * AgentWire.limit else { return nil }
        }
        return nil
    }

    fileprivate static func write(_ line: Data, to socket: Int32) throws {
        let line = line + [10]
        try line.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.write(socket, bytes.baseAddress! + sent, bytes.count - sent)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { throw Failure.last }
                sent += count
            }
        }
    }

    /// Sends one line and waits for one line.
    public static func ask(_ file: URL, _ line: Data, patience: Int = 30) throws -> Data {
        let socket = try make()
        defer { close(socket) }
        setPatience(socket, patience)
        try withAddress(file) { connect(socket, $0, $1) }
        try write(line, to: socket)
        guard let answer = readLine(socket, within: TimeInterval(patience)) else { throw Failure(code: ETIMEDOUT) }
        return answer
    }
}

/// The app's end of the socket. Waits without polling, and is gone from the disk when it stops.
public final class AgentListener: Sendable {
    private let file: URL
    private let source: any DispatchSourceRead
    /// Nobody waits for somebody else who says nothing.
    private static let queue = DispatchQueue(label: "StickyNote.agent", qos: .userInitiated, attributes: .concurrent)

    /// `file` belongs to the caller: whatever socket is there is left from a crash.
    public init(_ file: URL, answer: @escaping @MainActor @Sendable (Data) -> Data) throws {
        self.file = file
        guard Self.removeLeftover(file) else { throw AgentSocket.Failure(code: EEXIST) }
        let socket = try AgentSocket.make()
        do {
            try AgentSocket.withAddress(file) { bind(socket, $0, $1) }
            guard chmod(file.path, 0o600) == 0, listen(socket, 8) == 0, fcntl(socket, F_SETFL, O_NONBLOCK) == 0 else {
                throw AgentSocket.Failure.last
            }
        } catch {
            close(socket)
            throw error
        }
        source = DispatchSource.makeReadSource(fileDescriptor: socket, queue: Self.queue)
        source.setEventHandler {
            let client = accept(socket, nil, nil)
            if client >= 0 { Self.queue.async { Self.serve(client, answer) } }
        }
        source.setCancelHandler { close(socket) }
        source.activate()
    }

    /// Whether the place is free now. What is no socket is not ours to remove.
    @discardableResult
    public static func removeLeftover(_ file: URL) -> Bool {
        var info = stat()
        guard lstat(file.path, &info) == 0 else { return true }
        guard info.st_mode & S_IFMT == S_IFSOCK else { return false }
        return unlink(file.path) == 0
    }

    private static func serve(_ client: Int32, _ answer: @escaping @MainActor @Sendable (Data) -> Data) {
        var user = uid_t.max, group = gid_t.max
        // What `accept` returns has the flags of the listening socket.
        guard getpeereid(client, &user, &group) == 0, user == getuid(), fcntl(client, F_SETFL, 0) == 0 else { return _ = close(client) }
        AgentSocket.silence(client)
        AgentSocket.setPatience(client, 5)
        guard let line = AgentSocket.readLine(client, within: 5) else { return _ = close(client) }
        Task { @MainActor in
            let answer = answer(line)
            queue.async {
                // Whoever asked may have left; there is nobody else to tell.
                try? AgentSocket.write(answer, to: client)
                close(client)
            }
        }
    }

    public func stop() {
        guard !source.isCancelled else { return }
        source.cancel()
        unlink(file.path)
    }
    deinit { stop() }
}
