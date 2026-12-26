import Foundation

/// How sync is doing, for Settings.
public enum SyncState: Equatable, Sendable {
    case upToDate
    /// So many notes have a file that has not arrived or cannot be read.
    case waiting(Int)
    /// `Sticky Notes` is not where it was, for example because a disk is not connected.
    case folderMissing
    case failed(String)
}

/// Keeps the notes of a store and those in a chosen folder the same (F-41, ADR 0012). `SyncJudge` says what to do; this does it, in an
/// order in which every text is safe on this Mac before its place is given to another one.
@MainActor
public final class SyncEngine {
    /// Why a note needs a place on the screen.
    public enum Arrival {
        case new(isOpen: Bool)
        /// The other version of this note, which stands beside it.
        case beside(Note)
    }

    private let store: NoteStore
    private let folder: SyncFolder
    private let file: URL
    /// The note is being written in, so it waits.
    public var isBusy: (UUID) -> Bool = { _ in false }
    public var place: (Arrival) -> (frame: CGRect, layer: Layer) = { _ in (CGRect(origin: .zero, size: Note.defaultSize), .desktop) }
    /// First line of a note that holds the other one of two edits.
    public var otherVersion = "Other version"
    public var onState: ((SyncState) -> Void)?
    public private(set) var state = SyncState.upToDate { didSet { if state != oldValue { onState?(state) } } }

    /// Between a change and the pass it causes. Tests set it, so that none of them has to wait.
    var delay: @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500)) }
    var now: () -> Date = { Date() }
    /// What a pass did here or there, for tests: a quiet pass does not count.
    private(set) var changes = 0

    /// `nil` until `sync.json` was read.
    private var memory: SyncMemory?
    private var saved: SyncMemory?
    /// Removed while `memory` did not know the note.
    private var removals: [UUID: Int] = [:]
    /// SHA-256 of the text and the files it uses, until the text changes.
    private var texts: [UUID: Summary] = [:]
    /// Counts the changes of each text, so that a summary made on another thread is not taken for that of a newer text.
    private var textNumbers: [UUID: Int] = [:]
    private var timer: Task<Void, Never>?
    private var running: Task<Void, Never>?
    private var isWanted = false
    /// What changes in the store now came from another Mac.
    public private(set) var isApplying = false
    private var isStopped = false
    private var watch: FolderWatch?

    /// `chosen` is the folder the user chose; the notes are in `Sticky Notes` in it. Make it before `removeExpired`, whose removals count.
    public convenience init(store: NoteStore, chosen: URL) { self.init(store: store, chosen: chosen, coordinates: true) }

    init(store: NoteStore, chosen: URL, coordinates: Bool) {
        self.store = store
        folder = SyncFolder(chosen: chosen, coordinates: coordinates)
        file = store.home.appendingPathComponent("sync.json")
        store.observe(self) { [weak self] in self?.storeChanged($0) }
    }

    /// The folder in the chosen one.
    public nonisolated static let folderName = SyncFolder.name

    /// Makes the folder for the notes. Only when the user chooses: later a missing folder means a missing disk.
    public static func prepare(_ chosen: URL) throws {
        try FileManager.default.createDirectory(at: chosen.appendingPathComponent(SyncFolder.name), withIntermediateDirectories: true)
    }

    // MARK: When

    /// For the launch: the first pass waits like one after a change, so that the windows are there first.
    public func start() {
        guard !isStopped else { return }
        watch = FolderWatch(folder.url) { [weak self] in self?.passSoon() }
        schedule()
    }

    /// Starts at once, and starts over when a disk was connected: the old watch may be for one that is gone.
    public func look() {
        start()
        passSoon()
    }

    public func keyboardLeft() { passSoon() }

    /// For the end of the app. Starts nothing new; what is being written there is finished, if that takes no longer than a moment.
    /// A change that did not get there is found at the next launch, because it differs from `sync.json`. A removal leaves nothing to
    /// find, so it is written down now, or the files there would bring the note back.
    public func stop() {
        guard !isStopped else { return }
        end()
        folder.wait(atMost: 2)
        if memory == nil, !removals.isEmpty {
            saved = SyncFolder.load(file)
            memory = saved
        }
        for (id, time) in removals { markGone(id, time) }
        guard let memory, memory != saved else { return }
        store.flush()
        guard !store.hasUnsavedChanges else { return }
        // If this fails too, a removed note comes back and nothing is lost.
        try? SyncFolder.save(memory, to: file)
    }

    private func end() {
        isStopped = true
        timer?.cancel()
        watch = nil
    }

    /// Stops for good and forgets what was the same. Both folders stay as they are.
    public func forget() async throws {
        end()
        try await folder.forget(file)
    }

    private func storeChanged(_ change: NoteStore.Change) {
        switch change {
        case .created(let id), .body(let id): forgetSummary(id)
        case .state: break
        case .removed(let id):
            forgetSummary(id)
            if memory?.notes[id] == nil { removals[id] = now().milliseconds } else { markGone(id, now().milliseconds) }
        }
        if !isApplying { schedule() }
    }

    private func forgetSummary(_ id: UUID) {
        texts[id] = nil
        textNumbers[id, default: 0] += 1
    }

    private func markGone(_ id: UUID, _ time: Int) {
        guard var entry = memory?.notes[id], !entry.isGone else { return }
        entry.isGone = true
        entry.fields[.removed] = SyncValue(json: SyncValue.yes, stamp: max(time, (entry.fields[.removed]?.stamp ?? 0) + 1))
        memory?.notes[id] = entry
    }

    /// Counts from the first change, as saving does.
    private func schedule() {
        guard timer == nil, !isStopped else { return }
        timer = Task { [weak self, delay] in
            // Fails only when cancelled, which the next line handles.
            try? await delay()
            guard !Task.isCancelled, let self else { return }
            timer = nil
            await pass()
        }
    }

    private func passSoon() {
        guard !isStopped else { return }
        Task { [weak self] in await self?.pass() }
    }

    /// Compares everything once. One at a time; what is asked for meanwhile is one more.
    func pass() async {
        isWanted = true
        if let running { return await running.value }
        let task = Task { [weak self] in
            while let self, isWanted, !isStopped {
                isWanted = false
                await compareAll()
            }
        }
        running = task
        await task.value
        running = nil
        // Asked for after the loop had ended and before this line.
        if isWanted, !isStopped { await pass() }
    }

    // MARK: A pass

    private func compareAll() async {
        if memory == nil {
            saved = await folder.load(file)
            memory = saved
            for (id, time) in removals { markGone(id, time) }
        }
        var contents: SyncFolder.Contents
        do { contents = try await folder.scan() } catch {
            state = Self.state(error)
            // A note that was removed meanwhile must be known as such when the folder is back.
            if memory != nil { await save() }
            return
        }
        let isJoining = memory == nil
        if isJoining { memory = SyncMemory(joined: now().milliseconds) }
        var waiting = 0
        var problem: (any Error)?
        for id in await unsettled(contents) {
            guard !isStopped else { return }
            do {
                if try await !settle(id, contents.notes[id] ?? .init(), &contents.attachments, isJoining: isJoining) { waiting += 1 }
            } catch { problem = problem ?? error }
            // A Mac that joins gets hundreds of notes, and somebody may be typing.
            await Task.yield()
        }
        removals = [:]
        await save()
        state = problem.map(Self.state) ?? (waiting == 0 ? .upToDate : .waiting(waiting))
    }

    private static func state(_ error: any Error) -> SyncState {
        if case SyncFolder.Failure.folderMissing = error { return .folderMissing }
        return .failed(error.localizedDescription)
    }

    /// Never before the files that it speaks of, here and there.
    private func save() async {
        guard memory != saved, !isStopped else { return }
        // In the background as long as that is enough. Somebody who types makes new changes all the time, and those are few.
        for _ in 0..<3 where store.hasUnsavedChanges { await store.saveNow() }
        store.flush()
        // The store has told the user. Until it can save, the old file is the true one.
        guard let memory, !store.hasUnsavedChanges, !isStopped else { return }
        do {
            try await folder.save(memory, to: file)
            saved = memory
        } catch { state = Self.state(error) }
    }

    private struct Summary: Sendable {
        var sha: String
        var attachments: [String]

        init(_ body: NoteStore.Body) {
            let text = body.text
            sha = sha256(Markdown.write(text))
            attachments = text.attachments
        }
    }
    /// A note as it was when a pass began.
    private struct Look: Sendable {
        var id: UUID
        var note: Note?
        /// `nil` when `summary` is known.
        var body: NoteStore.Body?
        var summary: Summary?
        var found: SyncFolder.Found
        var memory: SyncMemory.Entry?
    }

    /// The notes for which something may have to happen. Reading, hashing and comparing all of them is done on another thread; nothing
    /// is changed because of it. A note that changes meanwhile starts a pass of its own, and `settle` judges again.
    private func unsettled(_ contents: SyncFolder.Contents) async -> [UUID] {
        let known = memory?.notes ?? [:]
        let looks = Set(store.allIDs).union(contents.notes.keys).union(known.keys).map { id in
            Look(id: id, note: store[id], body: texts[id] == nil ? store.source(of: id) : nil, summary: texts[id],
                 found: contents.notes[id] ?? .init(), memory: known[id])
        }
        let numbers = textNumbers, time = now().milliseconds, attachments = contents.attachments
        let (summaries, rest) = await Task.detached(priority: .utility) {
            var summaries: [UUID: Summary] = [:], rest: [UUID] = []
            for var look in looks {
                if let body = look.body {
                    look.summary = Summary(body)
                    summaries[look.id] = look.summary
                }
                if !Self.isSettled(look, attachments, now: time) { rest.append(look.id) }
            }
            return (summaries, rest.sorted { $0.uuidString < $1.uuidString })
        }.value
        for (id, summary) in summaries where textNumbers[id] == numbers[id] { texts[id] = summary }
        return rest
    }

    private nonisolated static func isSettled(_ look: Look, _ attachments: Set<String>, now: Int) -> Bool {
        let here = look.note.flatMap { note in look.summary.map { Self.here(note, $0) } }
        switch SyncJudge.judge(here: here, there: look.found.there, memory: look.memory, now: now) {
        // A note here always has something to say, if only that it is the same.
        case .nothing: return true
        case .wait: return false
        case .act(let plan):
            guard let here, let note = look.note, plan.action == .keep, plan.applies.isEmpty, !plan.writesText, !plan.writesState else { return false }
            return SyncMemory.Entry(plan.record, here: here.text, fieldsHere: here.fields) == look.memory
                && plan.record.created == here.created && plan.record.modified == here.modified
                && ((look.summary?.attachments ?? []) + (note.picture.map { [$0] } ?? [])).allSatisfy(attachments.contains)
        }
    }

    private nonisolated static func here(_ note: Note, _ summary: Summary) -> SyncJudge.Here {
        .init(text: summary.sha, created: note.created.milliseconds, modified: note.modified.milliseconds, fields: note.syncFields)
    }

    /// False when the note has to wait for something other than the user.
    private func settle(_ id: UUID, _ found: SyncFolder.Found, _ attachments: inout Set<String>, isJoining: Bool) async throws -> Bool {
        var found = found
        // Files or the note may change while others are fetched or written. Then it is judged again.
        for _ in 0..<5 {
            guard !isStopped else { return true }
            guard !store.isUnreadable(id) else { return false }
            guard !isBusy(id) else { return true }
            let known = memory?.notes[id]
            let here = here(id)
            if here != nil, known == nil, found.there == .missing, store.isUnused(id) { return true }
            let plan: SyncJudge.Plan
            switch SyncJudge.judge(here: here, there: found.there, memory: known, now: now().milliseconds) {
            case .nothing: return true
            case .wait: return false
            case .act(let verdict): plan = verdict
            }
            var theirs: SyncJudge.Text?
            if case .files(let text, _) = found.there { theirs = text }

            // What the texts need comes first, in both directions.
            let picture = plan.record.fields[.picture].flatMap { Self.string($0.json) }.flatMap { Markdown.isAttachmentName($0) ? $0 : nil }
            var incoming: [String] = []
            if [.take, .split, .arrive].contains(plan.action) { incoming += theirs?.attachments ?? [] }
            if plan.applies[.picture] != nil, let picture { incoming.append(picture) }
            incoming = incoming.filter { !FileManager.default.fileExists(atPath: store.imageURL($0).path) }
            guard incoming.allSatisfy(attachments.contains) else { return false }
            var outgoing: [String] = []
            if [.keep, .split].contains(plan.action), !plan.record.isRemoved {
                outgoing = ((texts[id]?.attachments ?? []) + (picture.map { [$0] } ?? [])).filter { !attachments.contains($0) && !incoming.contains($0) }
                let missing = outgoing.filter { !FileManager.default.fileExists(atPath: store.imageURL($0).path) }
                if !missing.isEmpty, plan.writesText || plan.writesState { return false }
                outgoing.removeAll(where: missing.contains)
            }
            if !incoming.isEmpty || !outgoing.isEmpty {
                for name in Set(incoming) {
                    let copy = try await folder.fetchAttachment(name)
                    defer { try? FileManager.default.removeItem(at: copy) }
                    try store.adoptAttachment(copy, name: name)
                }
                for name in Set(outgoing) {
                    try await folder.putAttachment(store.imageURL(name))
                    attachments.insert(name)
                }
                changes += 1
                continue
            }

            // From here to the first `await` nobody else changes anything on this Mac.
            guard let after = applyHere(plan, to: id, here: here, theirs: theirs, isJoining: isJoining) else { return false }
            if plan.writesState || plan.writesText {
                changes += 1
                if let newer = try await folder.write(
                    id, state: plan.record, text: plan.writesText ? store.source(of: id) : nil, removesText: plan.record.isRemoved, judged: found.seal) {
                    found = newer
                    continue
                }
            }
            if memory?.notes[id] != after { memory?.notes[id] = after }
            // Removed while its files were written.
            if store[id] == nil, let time = removals[id] { markGone(id, time) }
            return true
        }
        schedule()
        return true
    }

    private func here(_ id: UUID) -> SyncJudge.Here? {
        guard let note = store[id] else { return nil }
        if texts[id] == nil { texts[id] = store.source(of: id).map(Summary.init) }
        return texts[id].map { Self.here(note, $0) }
    }

    /// Does what the plan says for this Mac. Returns what to remember once the files there are written, or `nil` if a text could
    /// not be kept: then nothing may be written there.
    private func applyHere(
        _ plan: SyncJudge.Plan, to id: UUID, here: SyncJudge.Here?, theirs: SyncJudge.Text?, isJoining: Bool
    ) -> SyncMemory.Entry? {
        isApplying = true
        defer { isApplying = false }
        let record = plan.record
        let old = memory?.notes[id]
        var entry = SyncMemory.Entry(record, here: here?.text ?? old?.here ?? record.text, fieldsHere: old?.fieldsHere ?? [:])
        let modified = Date(milliseconds: record.modified)

        switch plan.action {
        case .mark:
            entry.isGone = true
            return entry
        case .arrive:
            guard let theirs else { return nil }
            var note = Note(id: id, created: Date(milliseconds: record.created), modified: modified)
            note.apply(plan.applies)
            // One that is older than this Mac's sync, or was here before, is not news.
            note.isOpen = !isJoining && old == nil && note.deleted == nil && record.created > memory!.joined
            (note.frame, note.layer) = place(.new(isOpen: note.isOpen))
            store.create(note, body: theirs.body)
            entry.here = theirs.asHere
            entry.fieldsHere = note.syncFields
            changes += 1
            return entry
        case .take:
            guard let theirs, store.takeBody(theirs.body, modified: modified, of: id) else { return nil }
            entry.here = theirs.asHere
            changes += 1
        case .split:
            guard let theirs, let note = store[id], keepOther(theirs.body, beside: note) else { return nil }
            changes += 1
            // This pass does not know the new note, which has to go there too.
            isWanted = true
        case .keep: break
        }

        store.update(id) { note in
            if !plan.applies.isEmpty { note.apply(plan.applies) }
            if plan.applies[.removed] != nil {
                note.deleted = note.deleted ?? record.fields[.removed].map { Date(milliseconds: $0.stamp) }
            }
            if note.deleted != nil, plan.applies[.deleted] ?? plan.applies[.removed] != nil { note.isOpen = false }
            if note.created.milliseconds != record.created { note.created = Date(milliseconds: record.created) }
            if note.modified.milliseconds != record.modified { note.modified = modified }
        }
        if !plan.applies.isEmpty { changes += 1 }
        entry.fieldsHere = store[id]?.syncFields ?? [:]

        // Writing there may fail. What has happened here is true all the same, and must not look like a person's change.
        var interim = old ?? SyncMemory.Entry(
            here: here?.text ?? "", there: here?.text ?? "", history: [], created: record.created, modified: record.modified,
            fields: (here?.fields ?? [:]).mapValues { SyncValue(json: $0, stamp: here?.created ?? 0) }, fieldsHere: here?.fields ?? [:])
        for field in plan.applies.keys {
            interim.fields[field] = record.fields[field]
            if field != .removed { interim.fieldsHere[field] = entry.fieldsHere[field] }
        }
        // Deleting because of the mark changes this field here and not there.
        if plan.applies[.removed] != nil { interim.fieldsHere[.deleted] = entry.fieldsHere[.deleted] }
        if plan.action == .take { (interim.here, interim.there, interim.history) = (entry.here, entry.there, entry.history) }
        // It is in a note of its own now: found again, it is an old text, and not a second conflict.
        if plan.action == .split, let theirs { interim.history = SyncRecord.merged(interim.history, [SyncRecord.short(theirs.sha)]) }
        if !plan.applies.isEmpty || plan.action != .keep { memory?.notes[id] = interim }
        return entry
    }

    /// False unless the disk of this Mac has it.
    private func keepOther(_ body: RichText, beside note: Note) -> Bool {
        let line = otherVersion + "\n"
        let shift = line.utf16.count
        let text = RichText(line + body.string, spans: body.spans.map { span in
            var span = span
            span.range.location += shift
            return span
        })
        let (frame, layer) = place(.beside(note))
        store.create(Note(created: now(), paper: note.paper, layer: layer, frame: frame, isOpen: note.deleted == nil,
                          fontSize: note.fontSize, pattern: note.pattern), body: text)
        store.flush()
        return !store.hasUnsavedChanges
    }

    private static func string(_ json: String) -> String? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)) as? String
    }
}
