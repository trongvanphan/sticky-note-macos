import Foundation
import Testing
@testable import StickyCore

private struct Random {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func below(_ count: Int) -> Int { Int(next() % UInt64(count)) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
    mutating func pick<T>(_ items: [T]) -> T? { items.isEmpty ? nil : items[below(items.count)] }
}

/// Notes in the order in which they came up. Ids are different in every run, and a seed must always do the same.
@MainActor private final class Order {
    private var numbers: [UUID: Int] = [:]
    func note(_ macs: [TestMac]) {
        let new = macs.flatMap { mac in mac.store.allIDs.filter { numbers[$0] == nil }.map { (mac.text($0)!, $0) } }
        for (_, id) in new.sorted(by: { $0.0 < $1.0 }) where numbers[id] == nil { numbers[id] = numbers.count }
    }
    func sort(_ ids: some Collection<UUID>) -> [UUID] { ids.sorted { numbers[$0]! < numbers[$1]! } }
}

/// Carries files between the folders of several Macs as badly as a real service may: late, in any order, one of a pair without the
/// other, old ones again, some taken away, and one side of a conflict.
@MainActor private final class Service {
    struct Pair: Equatable { var text: Data?, state: Data? }
    private let macs: [TestMac]
    let order = Order()
    private var cloud: [UUID: Pair] = [:]
    /// What each Mac's folder had when it was last the same as the cloud, file by file.
    private var bases: [[UUID: Pair]]
    private var log: [UUID: [Pair]] = [:]
    private var cloudImages: [String: Data] = [:]

    /// Each file goes its own way, and so does each conflict: a text of one Mac may end up beside the state of another.
    private let separates: Bool

    init(_ macs: [TestMac], separates: Bool) {
        self.macs = macs
        self.separates = separates
        bases = macs.map { _ in [:] }
    }

    func pair(_ mac: Int, _ id: UUID) -> Pair {
        Pair(text: try? Data(contentsOf: macs[mac].file(id)), state: try? Data(contentsOf: macs[mac].file(id, "json")))
    }
    func put(_ data: Data?, _ mac: Int, _ id: UUID, _ type: String) throws {
        let file = macs[mac].file(id, type)
        if let data {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file)
        } else if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    var ids: [UUID] {
        var ids = Set(cloud.keys)
        for mac in macs {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: mac.folder.appendingPathComponent("notes").path)) ?? []
            ids.formUnion(names.compactMap { UUID(uuidString: String($0.prefix(36))) })
        }
        return order.sort(ids)
    }

    /// Brings one note of one Mac up to date in both directions, or only one of its files down.
    func carry(_ mac: Int, _ id: UUID, only half: Bool? = nil, _ random: inout Random) throws {
        let local = pair(mac, id), remote = cloud[id] ?? Pair(), base = bases[mac][id] ?? Pair()
        if separates {
            if half != false { try carry(mac, id, \.text, "md", &random) }
            if half != true { try carry(mac, id, \.state, "json", &random) }
            return
        }
        let isLocal = local != base, isRemote = remote != base
        if isLocal, !isRemote || local != remote && random.chance(50) {
            cloud[id] = local
            log[id, default: []].append(local)
            bases[mac][id] = local
        } else if isRemote {
            if half != false {
                try put(remote.text, mac, id, "md")
                bases[mac][id, default: Pair()].text = remote.text
            }
            if half != true {
                try put(remote.state, mac, id, "json")
                bases[mac][id, default: Pair()].state = remote.state
            }
            if half == nil { bases[mac][id] = remote }
        }
    }

    private func carry(_ mac: Int, _ id: UUID, _ file: WritableKeyPath<Pair, Data?>, _ type: String, _ random: inout Random) throws {
        let local = pair(mac, id)[keyPath: file], remote = cloud[id]?[keyPath: file], base = bases[mac][id]?[keyPath: file]
        if local != base, remote == base || local != remote && random.chance(50) {
            cloud[id, default: Pair()][keyPath: file] = local
            log[id, default: []].append(cloud[id]!)
            bases[mac][id, default: Pair()][keyPath: file] = local
        } else if remote != base || local != base {
            try put(remote, mac, id, type)
            bases[mac][id, default: Pair()][keyPath: file] = remote
        }
    }

    private func images(_ folder: URL) -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []) }
    private func attachments(_ mac: Int) -> URL { macs[mac].folder.appendingPathComponent("attachments") }
    /// Brings some of the images up or down, or all. They are never changed, only late or lost.
    func carryImages(_ mac: Int, all: Bool, _ random: inout Random) throws {
        for name in images(attachments(mac)).subtracting(cloudImages.keys).sorted() where all || random.chance(50) {
            cloudImages[name] = try Data(contentsOf: attachments(mac).appendingPathComponent(name))
        }
        try FileManager.default.createDirectory(at: attachments(mac), withIntermediateDirectories: true)
        for name in Set(cloudImages.keys).subtracting(images(attachments(mac))).sorted() where all || random.chance(50) {
            try cloudImages[name]!.write(to: attachments(mac).appendingPathComponent(name))
        }
    }
    /// Lost in one place: on a Mac, or in its folder and the cloud.
    func loseAnImage(_ mac: Int, _ random: inout Random) throws {
        let home = macs[mac].home.appendingPathComponent("attachments")
        if random.chance(50), let name = random.pick(images(home).sorted()) {
            try FileManager.default.removeItem(at: home.appendingPathComponent(name))
        } else if let name = random.pick(images(attachments(mac)).sorted()) {
            try FileManager.default.removeItem(at: attachments(mac).appendingPathComponent(name))
            cloudImages[name] = nil
        }
    }

    func putBackAnOldPair(_ mac: Int, _ random: inout Random) throws {
        guard let id = random.pick(ids), let old = random.pick(log[id] ?? []) else { return }
        try put(old.text, mac, id, "md")
        try put(old.state, mac, id, "json")
    }
    func takeAway(_ mac: Int, _ random: inout Random) throws {
        guard let id = random.pick(ids) else { return }
        if random.chance(70) { try put(nil, mac, id, "md") }
        if random.chance(70) { try put(nil, mac, id, "json") }
    }
    var isDone: Bool { ids.allSatisfy { id in macs.indices.allSatisfy { pair($0, id) == cloud[id] ?? Pair() } } }
}

private func picture(_ name: String?, _ words: String) -> RichText {
    guard let name else { return RichText(words) }
    return RichText("\u{FFFC}\n" + words, spans: [.init(range: NSRange(location: 0, length: 1), image: name)])
}

/// Several Macs, a service that does everything it can, and people who write meanwhile. Without the repair of two files
/// that do not fit, the first six end with a note that waits for ever; the seventh ended with two Macs repairing it in turn.
/// To look for something new, with two and three Macs each: SYNC_SEEDS=1000 scripts/test.sh --filter noWord
@MainActor @Test func noWordIsLostWhateverTheServiceDoes() async throws {
    if let count = ProcessInfo.processInfo.environment["SYNC_SEEDS"].flatMap(Int.init) {
        for seed in 0..<count { for macs in 2...3 { try await run(seed: UInt64(seed * 10 + macs), macCount: macs) } }
    } else {
        for seed in [252, 503, 3392, 202, 343, 903, 1623, 12] as [UInt64] { try await run(seed: seed, macCount: Int(seed % 10)) }
    }
}

@MainActor private func run(seed: UInt64, macCount: Int) async throws {
    var random = Random(state: seed)
    let macs = try (0..<macCount).map { _ in try TestMac() }
    let service = Service(macs, separates: (seed / 10).isMultiple(of: 2))
    /// Texts that somebody wrote and nobody replaced or removed.
    var owed: Set<String> = []
    /// Texts that somebody went back to. Each side may take the other's for an old one, so an earlier version is enough.
    var reused: Set<String> = []
    /// Texts of notes that somebody deleted at any time.
    var deleted: Set<String> = []
    var number = 0
    func newText() -> String {
        number += 1
        return "chữ \(number)."
    }
    /// Without the line that sync puts in front.
    func words(_ text: String) -> String { text.split(separator: "\n").last.map(String.init) ?? "" }

    func write(_ mac: TestMac, _ id: UUID) {
        owed.remove(words(mac.text(id)!))
        // Sometimes back to a text from before, as a tick is taken away again.
        let old = random.chance(25) ? mac.earlier(id).sorted().first.map(words) : nil
        if let old { reused.insert(old) }
        let text = old ?? newText(), image = random.chance(50) ? mac.store.body(of: id).attachments.first : nil
        mac.store.setBody(picture(image, text), of: id)
        owed.insert(text)
    }
    func delete(_ mac: TestMac, _ id: UUID) {
        deleted.insert(words(mac.text(id)!))
        mac.store.delete(id, now: mac.clock)
    }
    func remove(_ mac: TestMac, _ id: UUID) {
        owed.remove(words(mac.text(id)!))
        mac.store.remove(id)
    }
    func answer(_ mac: TestMac, _ id: UUID) {
        let time = Date(timeIntervalSince1970: 1_800_000_000 + Double(random.below(9)) * 86_400)
        switch random.below(5) {
        case 0: mac.store.update(id) { ($0.reminder, $0.snoozed) = (nil, nil) }
        case 1: mac.store.update(id) { ($0.reminder, $0.snoozed) = (Reminder(due: time, recurrence: .daily), nil) }
        case 2: mac.store.update(id) { $0.snoozed = $0.reminder == nil ? nil : time + 600 }
        default: if let due = mac.store[id]?.reminder?.due { mac.store.stepReminder(of: id, to: due + 86_400) }
        }
    }
    // What a person does while a pass waits for the disk.
    for mac in macs {
        mac.engine.beforeWriting = { [unowned mac] id in
            guard random.chance(10), let note = mac.store[id] else { return }
            switch random.below(4) {
            case 0 where note.deleted == nil: write(mac, id)
            case 1: note.deleted == nil ? delete(mac, id) : remove(mac, id)
            default: answer(mac, id)
            }
        }
    }

    for _ in 0..<70 {
        let index = random.below(macCount)
        let mac = macs[index]
        mac.clock += Double(random.below(5))
        let ids = service.order.sort(mac.store.allIDs)
        switch random.below(23) {
        case 0...1:
            let text = newText()
            let image = random.chance(40) ? try mac.store.addImage(Data([1, 2, 3])) : nil
            mac.store.create(Note(created: mac.clock), body: picture(image, text))
            owed.insert(text)
        case 2...5:
            guard let id = random.pick(ids), mac.store[id]?.deleted == nil else { break }
            write(mac, id)
        case 6:
            if let id = random.pick(ids) { delete(mac, id) }
        case 7:
            if let id = random.pick(service.order.sort(mac.store.deletedNotes.map(\.id))) {
                remove(mac, id)
            }
        case 8:
            if let id = random.pick(service.order.sort(mac.store.deletedNotes.map(\.id))) { mac.store.restore(id) }
        case 9:
            if let id = random.pick(ids) { mac.store.update(id) { $0.paper = Paper.allCases[random.below(Paper.allCases.count)] } }
        case 10:
            if let id = random.pick(ids) { answer(mac, id) }
        case 11...14: await mac.sync()
        case 15: try service.putBackAnOldPair(index, &random)
        case 16: try service.takeAway(index, &random)
        case 17: try service.loseAnImage(index, &random)
        case 18...19: try service.carryImages(index, all: false, &random)
        default:
            if let id = random.pick(service.ids) { try service.carry(index, id, only: random.pick([nil, true, false])!, &random) }
        }
        service.order.note(macs)
    }

    // Everything arrives, and everybody looks until nobody has anything to say.
    for mac in macs { mac.engine.beforeWriting = nil }
    var passes = 0, isQuiet = false
    while !isQuiet, passes < 30 {
        isQuiet = true
        for index in macs.indices {
            try service.carryImages(index, all: true, &random)
            for id in service.ids { try service.carry(index, id, &random) }
            if await macs[index].sync() { isQuiet = false }
            service.order.note(macs)
        }
        if !service.isDone { isQuiet = false }
        passes += 1
    }
    #expect(isQuiet, "seed \(seed): still talking after \(passes) rounds")

    for id in Set(macs.flatMap(\.store.allIDs)) {
        // A note that is removed for good on one Mac rests in Recently Deleted on the others.
        let isMarked = service.pair(0, id).state.flatMap(SyncRecord.init(file:))?.isRemoved == true
        let states = macs.map { mac in mac.store[id].map { note in [mac.text(id)!] + note.syncFields.sorted { $0.key.rawValue < $1.key.rawValue }.map(\.value) } }
        if isMarked {
            #expect(macs.allSatisfy { $0.store[id] == nil || $0.store[id]?.deleted != nil }, "seed \(seed): marked, and not deleted")
        } else {
            #expect(Set(states).count == 1, "seed \(seed): \(id) differs: \(states)")
        }
    }
    var found: Set<String> = []
    for mac in macs {
        #expect(mac.engine.state == .upToDate, "seed \(seed): \(mac.engine.state)")
        for id in mac.store.allIDs { found.formUnion(([mac.text(id)!] + mac.earlier(id)).map(words)) }
    }
    #expect(owed.isSubset(of: found), "seed \(seed): lost \(owed.subtracting(found))")
    // Two edits give two notes: a text nobody replaced is not only in an earlier version.
    let inNotes = Set(macs.flatMap(\.texts).map(words)), unseen = owed.subtracting(reused).subtracting(inNotes)
    #expect(unseen.isEmpty, "seed \(seed): only an earlier version has \(unseen)")
    // Nor in Recently Deleted, if nobody deleted it.
    let inSight = Set(macs.flatMap { mac in mac.store.notes.map { words(mac.text($0.id)!) } })
    let vanished = owed.subtracting(reused).subtracting(deleted).subtracting(inSight)
    #expect(vanished.isEmpty, "seed \(seed): deleted by nobody: \(vanished)")
}
