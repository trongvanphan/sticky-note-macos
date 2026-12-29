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
    /// Runs before a note is written there, when a pass begins to wait. Tests change the note at this moment.
    var beforeWriting: ((UUID) -> Void)?
    /// What a pass did here or there, for tests: a quiet pass does not count.
    private(set) var changes = 0

    /// `nil` until `sync.json` was read.
    private var memory: SyncMemory?
    private var saved: SyncMemory?
    /// Removed while `memory` did not know the note.
    private var removals: [UUID: Int] = [:]
    /// Steps of repeating reminders that the app itself made in this pass, as values of the field.
    private var steps: [(id: UUID, from: String, to: String)] = []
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
        if memory == nil, !removals.isEmpty || !steps.isEmpty {
            saved = SyncFolder.load(file)
            memory = saved
        }
        catchUp()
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
        case .state(let id):
            if let old = store.steppedFrom, let from = old.syncFields[.reminder], let to = store[id]?.syncFields[.reminder] {
                steps.append((id, from, to))
                catchUp()
            }
        case .removed(let id):
            forgetSummary(id)
            removals[id] = now().milliseconds
            catchUp()
        }
        if !isApplying { schedule() }
    }

    private func forgetSummary(_ id: UUID) {
        texts[id] = nil
        textNumbers[id, default: 0] += 1
    }

    /// Brings `memory` up to what the store reported. Also after every `await` that ends with a new entry: the entry was made before it,
    /// and the store may have gone on.
    private func catchUp() {
        for (id, time) in removals where store[id] == nil { markGone(id, time) }
        // Known to be the app's own, the new time keeps the stamp of the old one. For equal stamps the later time is the greater text.
        for step in steps {
            guard var entry = memory?.notes[step.id], entry.fieldsHere[.reminder] == step.from, let known = entry.fields[.reminder] else { continue }
            entry.fieldsHere[.reminder] = step.to
            entry.fields[.reminder] = SyncValue(json: step.to, stamp: known.stamp)
            memory?.notes[step.id] = entry
        }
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
            catchUp()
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
        (removals, steps) = ([:], [])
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
        let numbers = textNumbers, filesHere = store.imageURL("x").deletingLastPathComponent(), time = now().milliseconds, attachments = contents.attachments
        let (summaries, rest) = await Task.detached(priority: .utility) {
            var summaries: [UUID: Summary] = [:], rest: [UUID] = []
            for var look in looks {
                if let body = look.body {
                    look.summary = Summary(body)
                    summaries[look.id] = look.summary
                }
                if !Self.isSettled(look, attachments, filesHere, now: time) { rest.append(look.id) }
            }
            return (summaries, rest.sorted { $0.uuidString < $1.uuidString })
        }.value
        for (id, summary) in summaries where textNumbers[id] == numbers[id] { texts[id] = summary }
        return rest
    }

    private nonisolated static func isSettled(_ look: Look, _ attachments: Set<String>, _ filesHere: URL, now: Int) -> Bool {
        let here = look.note.flatMap { note in look.summary.map { Self.here(note, $0) } }
        switch SyncJudge.judge(here: here, there: look.found.there, memory: look.memory, now: now) {
        // A note here always has something to say, if only that it is the same.
        case .nothing: return true
        case .wait: return false
        case .act(let plan):
            guard let here, let note = look.note, plan.action == .keep, plan.applies.isEmpty, !plan.writesText, !plan.writesState else { return false }
            return SyncMemory.Entry(plan.record, here: here.text, fieldsHere: here.fields) == look.memory
                && note.keeping(plan.record.others) == note
                && plan.record.created == here.created && plan.record.modified == here.modified
                && ((look.summary?.attachments ?? []) + (note.picture.map { [$0] } ?? [])).allSatisfy { name in
                    let isHere = FileManager.default.fileExists(atPath: filesHere.appendingPathComponent(name).path)
                    // On both sides, or known to be on none.
                    return attachments.contains(name) ? isHere : !isHere && plan.record.absent.contains(name)
                }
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
            let here = here(id)
            let known = memory?.notes[id]
            if here != nil, known == nil, found.there == .missing, store.isUnused(id) { return true }
            var plan: SyncJudge.Plan
            switch SyncJudge.judge(here: here, there: found.there, memory: known, now: now().milliseconds) {
            case .nothing: return true
            case .wait: return false
            case .act(let verdict): plan = verdict
            }
            // From now on the note may be removed while files are on their way, and only what is in the memory can be marked as removed.
            if known == nil, let here { memory?.notes[id] = Self.baseline(here) }
            var theirs: SyncJudge.Text?
            if case .files(let text, _) = found.there { theirs = text }

            // What the texts need comes first, in both directions.
            let picture = plan.record.fields[.picture].flatMap { Self.string($0.json) }.flatMap { Markdown.isAttachmentName($0) ? $0 : nil }
            var incoming: [String] = []
            if [.take, .split, .arrive].contains(plan.action) { incoming += theirs?.attachments ?? [] }
            if plan.applies[.picture] != nil, let picture { incoming.append(picture) }
            func isHere(_ name: String) -> Bool { FileManager.default.fileExists(atPath: store.imageURL(name).path) }
            // One that is not there is on its way, unless the Mac that wrote this note looked for it in vain too.
            var listed: Set<String> = []
            if case .files(_, let state?) = found.there { listed = Set(state.absent) }
            incoming = incoming.filter { !isHere($0) && !(listed.contains($0) && !attachments.contains($0)) }
            guard incoming.allSatisfy(attachments.contains) else { return false }
            var outgoing: [String] = []
            if [.keep, .split].contains(plan.action), !plan.record.isRemoved {
                let used = Set((texts[id]?.attachments ?? []) + (picture.map { [$0] } ?? [])).subtracting(incoming)
                outgoing = used.filter { !attachments.contains($0) && isHere($0) }
                // Lost here and still there.
                incoming += used.filter { attachments.contains($0) && !isHere($0) }
                let missing = used.filter { !attachments.contains($0) && !isHere($0) }
                // The list only grows while the text stays, or two Macs that see different files would correct each other for ever.
                if plan.writesText { plan.record.absent = missing.sorted() } else if !missing.isSubset(of: listed) {
                    plan.record.absent = missing.union(listed).sorted()
                    plan.writesState = true
                }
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
                let text = plan.writesText ? store.source(of: id) : nil
                beforeWriting?(id)
                if let newer = try await folder.write(
                    id, state: plan.record, text: text, removesText: plan.record.isRemoved, judged: found.seal) {
                    found = newer
                    continue
                }
            }
            if memory?.notes[id] != after { memory?.notes[id] = after }
            catchUp()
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
            note = note.keeping(record.others)
            // One that is older than this Mac's sync, or was here before, is not news.
            note.isOpen = !isJoining && old == nil && note.deleted == nil && record.created > memory!.joined
            (note.frame, note.layer) = place(.new(isOpen: note.isOpen))
            store.create(note, body: theirs.body)
            entry.here = theirs.asHere
            entry.fieldsHere = note.syncFields
            changes += 1
            return entry
        case .take:
            guard let theirs, store.takeBody(theirs.body, modified: modified, keepsAlways: plan.keepsAlways, of: id) else { return nil }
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
            note = note.keeping(record.others)
            if plan.applies[.removed] != nil {
                note.deleted = note.deleted ?? record.fields[.removed].map { Date(milliseconds: $0.stamp) }
            }
            if note.deleted != nil, plan.applies[.deleted] ?? plan.applies[.removed] != nil { note.isOpen = false }
            if note.created.milliseconds != record.created { note.created = Date(milliseconds: record.created) }
            if note.modified.milliseconds != record.modified { note.modified = modified }
            // In here, because the app may answer a reminder before `update` returns. That is news, and the next pass has to find it.
            entry.fieldsHere = note.syncFields
        }
        if !plan.applies.isEmpty { changes += 1 }

        // Writing there may fail. What has happened here is true all the same, and must not look like a person's change.
        guard var interim = old else { return entry }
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

    /// For a note that sync does not remember. `SyncJudge` takes it for the same as nothing.
    private static func baseline(_ here: SyncJudge.Here) -> SyncMemory.Entry {
        .init(here: here.text, there: here.text, history: [], created: here.created, modified: here.modified,
              fields: here.fields.mapValues { SyncValue(json: $0, stamp: here.created) }, fieldsHere: here.fields)
    }

    /// False unless the disk of this Mac has it. Then there is no new note either, or each pass would make one more.
    private func keepOther(_ body: RichText, beside note: Note) -> Bool {
        store.flush()
        guard !store.hasUnsavedChanges else { return false }
        let (frame, layer) = place(.beside(note))
        var new = Note(created: now(), paper: note.paper, layer: layer, frame: frame, isOpen: note.deleted == nil,
                       fontSize: note.fontSize, pattern: note.pattern)
        // A paper that only a later version has is the paper of both.
        new.others = note.others.filter { ["paper", "fontSize", "pattern"].contains($0.key) }
        let other = store.create(new, body: RichText(otherVersion).appending(body))
        store.flush()
        guard store.hasUnsavedChanges else { return true }
        store.remove(other.id)
        return false
    }

    private static func string(_ json: String) -> String? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)) as? String
    }
}
