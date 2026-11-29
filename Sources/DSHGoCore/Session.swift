import Foundation

/// 会话持久化：Documents/sessions/<id>.json
public struct SessionRecord: Codable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var updatedAt: Date
    public var messages: [ChatMessage]

    public init(id: String = UUID().uuidString,
                title: String = "新会话",
                updatedAt: Date = Date(),
                messages: [ChatMessage] = []) {
        self.id = id
        self.title = title
        self.updatedAt = updatedAt
        self.messages = messages
    }
}

public final class SessionStore: @unchecked Sendable {
    private let dir: URL
    private let lock = NSLock()

    public init(root: URL) {
        dir = root.appendingPathComponent("sessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir,
                                                 withIntermediateDirectories: true)
    }

    public func list() -> [SessionRecord] {
        lock.lock(); defer { lock.unlock() }
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir,
                                                      includingPropertiesForKeys: nil)
        else { return [] }
        var out: [SessionRecord] = []
        for f in files where f.pathExtension == "json" {
            if let d = try? Data(contentsOf: f),
               let r = try? JSONDecoder().decode(SessionRecord.self, from: d) {
                out.append(r)
            }
        }
        return out.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func save(_ record: SessionRecord) {
        lock.lock(); defer { lock.unlock() }
        var r = record
        r.updatedAt = Date()
        guard let d = try? JSONEncoder().encode(r) else { return }
        try? d.write(to: dir.appendingPathComponent("\(r.id).json"),
                     options: .atomic)
    }

    public func delete(_ id: String) {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(
            at: dir.appendingPathComponent("\(id).json"))
    }
}
