import Foundation

/// The tables of ADR 0012: from what is here, what is there and what was last the same to what has to happen. Touches nothing.
enum SyncJudge {
    typealias Memory = SyncMemory.Entry

    /// A note as `NoteStore` holds it.
    struct Here: Equatable, Sendable {
        var text: String
        var created: Int
        var modified: Int
        var fields: [SyncField: String]
    }
    /// The two files of a note there.
    enum There: Equatable, Sendable {
        /// Something is there, but not text, or not a state.
        case unreadable
        case files(text: Text?, state: SyncRecord?)
        static let missing = There.files(text: nil, state: nil)
    }
    struct Text: Equatable, Sendable {
        /// Of the file.
        var sha: String
        /// Of the same text as this version of the app writes it.
        var asHere: String
        var body: RichText
        var attachments: [String]
    }

    enum Verdict: Equatable, Sendable {
        case nothing
        /// Something has not arrived, or cannot be read.
        case wait
        case act(Plan)
    }
    struct Plan: Equatable, Sendable {
        enum Action: Equatable, Sendable {
            /// The text here stays; it is written there if `writesText`.
            case keep
            /// The text there comes here.
            case take
            /// The text there becomes a note of its own, and ours stays.
            case split
            /// The note is not here yet.
            case arrive
            /// The note is removed for good here, and the folder has to say so.
            case mark
        }
        var action: Action
        /// What is true on both sides afterwards.
        var record: SyncRecord
        /// Fields that change here.
        var applies: [SyncField: String] = [:]
        /// Nobody has seen the text that `take` replaces: it needs a copy whatever the age of the last one.
        var keepsAlways = false
        var writesText = false
        var writesState = false
    }

    static func judge(here: Here?, there: There, memory: Memory?, now: Int) -> Verdict {
        guard case .files(let text, let state) = there else { return .wait }
        let known = Set((memory?.history ?? []) + [memory?.here, memory?.there, here?.text].compactMap { $0.map(SyncRecord.short) })
        /// The files are the two halves of one version.
        let fits = state.map { state in state.isRemoved && text == nil || text?.sha == state.text } ?? false
        if !fits, text != nil || state != nil {
            // Written again if nothing is on its way that we could cover up.
            guard isOurs(text: text, state: state, here: here, memory: memory, known: known) else { return .wait }
        }
        guard let here else { return judgeWithoutNote(text: text, state: state, fits: fits, memory: memory, known: known) }
        return judgeNote(here, text: text, state: state, fits: fits, memory: memory, now: now)
    }

    /// Two files that do not fit, or one alone. True if they are left over from texts of ours: from a crash between the two, or because
    /// a service brought back one of them. Otherwise the other half of somebody's text has not arrived.
    private static func isOurs(text: Text?, state: SyncRecord?, here: Here?, memory: Memory?, known: Set<String>) -> Bool {
        // A text that we do not know is somebody's, whatever the state says.
        if let text, !known.contains(SyncRecord.short(text.sha)) { return false }
        guard let state else { return true }
        guard text != nil else { return known.contains(SyncRecord.short(state.text)) }
        let ours = [here?.text, memory?.there].compactMap { $0 }
        if ours.contains(state.text) { return true }
        // Whoever wrote this state had our text, so theirs is the newer one and on its way. A shorter history is an old state of a
        // text that was changed and changed back.
        let isReplaced = ours.contains { state.history.contains(SyncRecord.short($0)) }
        return !isReplaced || (memory?.history.count ?? 0) > state.history.count
    }

    // MARK: No note here

    private static func judgeWithoutNote(text: Text?, state: SyncRecord?, fits: Bool, memory: Memory?, known: Set<String>) -> Verdict {
        guard text != nil || state != nil else { return .nothing }
        guard let memory, memory.isGone, let removed = memory.fields[.removed] else {
            guard fits, let state else { return .wait }
            return state.isRemoved ? .nothing : .act(arrival(state, memory))
        }
        let theirs = state?.fields[.removed]
        if state?.isRemoved == true, text == nil { return .nothing }
        // Another text is somebody's edit, and a later stamp somebody's wish to have the note back.
        if fits, let state, !state.isRemoved, !known.contains(SyncRecord.short(state.text)) || theirs?.stamp ?? .min > removed.stamp {
            return .act(arrival(state, memory))
        }
        // The same wish, half arrived.
        if let theirs, theirs.stamp > removed.stamp, theirs.json == SyncValue.no { return .wait }
        var record = state ?? SyncRecord(text: memory.there, created: memory.created, modified: memory.modified, fields: memory.fields)
        record.history = SyncRecord.merged(memory.history, record.history)
        record.fields[.removed] = theirs.map { SyncValue.later($0, removed) } ?? removed
        return .act(Plan(action: .mark, record: record, writesState: true))
    }

    private static func arrival(_ state: SyncRecord, _ memory: Memory?) -> Plan {
        var record = state
        record.history = SyncRecord.merged(memory?.history ?? [], state.history)
        return Plan(action: .arrive, record: record, applies: state.fields.mapValues(\.json))
    }

    // MARK: A note here

    private static func judgeNote(_ here: Here, text: Text?, state: SyncRecord?, fits: Bool, memory: Memory?, now: Int) -> Verdict {
        let theirs = fits ? state : nil
        /// The text both sides had last. Without a memory, ours: if theirs replaced it, their history says so.
        let last = memory?.there ?? here.text
        let isChanged = memory.map { $0.here != here.text } ?? false
        let isEqual = theirs?.text == here.text || text?.asHere == here.text && fits
        let isSame = theirs?.text == last
        let theyKnowOurs = theirs?.history.contains(SyncRecord.short(last)) == true
        let weKnowTheirs = theirs.map { memory?.history.contains(SyncRecord.short($0.text)) == true } ?? false
        // After changing a text and changing it back each side finds the other in its history. The longer one is the newer.
        let isOld = weKnowTheirs && (!theyKnowOurs || memory!.history.count > theirs!.history.count)
        let isNewer = theyKnowOurs && !isOld
        /// Whoever deleted the note had our text before their eyes.
        let mayGo = !isChanged && (isEqual || isSame || isNewer)

        func after(_ stamp: Int) -> Int { max(now, stamp + 1) }
        func ours(_ field: SyncField, _ value: String) -> SyncValue {
            guard let memory, let known = memory.fields[field] else { return SyncValue(json: value, stamp: here.created) }
            // Changed after we knew that value, whatever the clocks say.
            return memory.fieldsHere[field] == value ? known : SyncValue(json: value, stamp: after(known.stamp))
        }

        // The mark. It stays only while the note stays in Recently Deleted.
        var removed = memory?.fields[.removed] ?? SyncValue(json: SyncValue.no, stamp: here.created)
        let wasRemoved = removed.json == SyncValue.yes
        if wasRemoved, isChanged || here.fields[.deleted] == SyncValue.null || theirs.map({ !$0.isRemoved && !isEqual && !isSame && !isOld }) ?? false {
            removed = SyncValue(json: SyncValue.no, stamp: after(removed.stamp))
        }
        if let mark = state?.fields[.removed] {
            let later = SyncValue.later(removed, mark)
            let isRefused = later.json == SyncValue.yes && removed.json == SyncValue.no && !mayGo
            removed = isRefused ? SyncValue(json: SyncValue.no, stamp: after(mark.stamp)) : later
        }
        let isRemoved = removed.json == SyncValue.yes

        var plan = Plan(action: .keep, record: SyncRecord(text: here.text, created: here.created, modified: here.modified))
        let history = memory?.history ?? []
        if isRemoved {
            plan.record.text = theirs?.text ?? last
            plan.record.history = SyncRecord.merged(history, state?.history ?? [])
        } else if let theirs, let text, isEqual || (isSame && !isChanged) {
            plan.record.text = text.sha
            plan.record.history = SyncRecord.merged(history, theirs.history)
        } else if let theirs, text != nil, isNewer, !isChanged {
            plan.action = .take
            // Their history may mean an older time when we had this text, which was changed and changed back. Without a history of our own
            // we cannot tell.
            plan.keepsAlways = history.isEmpty || weKnowTheirs || history.contains(SyncRecord.short(last))
            plan.record.text = theirs.text
            plan.record.history = SyncRecord.merged(history, theirs.history)
        } else {
            // Ours goes there. What it replaces joins the history.
            plan.writesText = true
            plan.record.history = SyncRecord.merged(state?.history ?? [], history)
            if last != here.text, isSame || !plan.record.history.contains(SyncRecord.short(last)) {
                plan.record.history.append(SyncRecord.short(last))
            }
            if let theirs, let text, !isSame, !isOld {
                // An empty one has nothing to keep.
                if !text.body.isBlank { plan.action = .split }
                plan.record.history.append(SyncRecord.short(theirs.text))
            }
            plan.record.history = Array(plan.record.history.suffix(SyncRecord.historyLimit))
        }

        // The fields, each on its own.
        plan.record.others = state?.others ?? [:]
        plan.record.absent = state?.absent ?? []
        plan.record.version = state?.version ?? 3
        plan.record.created = min(here.created, state?.created ?? here.created)
        plan.record.modified = max(here.modified, state?.modified ?? here.modified)
        for (field, value) in here.fields {
            let mine = ours(field, value)
            var winner = state?.fields[field].map { SyncValue.later(mine, $0) } ?? mine
            if field == .deleted, winner != mine, winner.json != SyncValue.null, value == SyncValue.null, !mayGo {
                winner = SyncValue(json: SyncValue.null, stamp: after(winner.stamp))
            }
            // Whoever wrote the text that we take did not know that the note is deleted here.
            if field == .deleted, plan.action == .take, winner == mine, mine.json != SyncValue.null, state?.fields[field] != mine {
                winner = SyncValue(json: SyncValue.null, stamp: after(mine.stamp))
            }
            // An earlier version of this app could not read what we know, and left a stand-in here. The mark deletes a note here only.
            let isReadAnew = field != .deleted && winner.json != value && Note.reading(winner.json, as: field) != value
            if winner.json != mine.json || isReadAnew { plan.applies[field] = winner.json }
            plan.record.fields[field] = winner
        }
        plan.record.fields[.removed] = removed
        if isRemoved, !wasRemoved { plan.applies[.removed] = SyncValue.yes }
        // It went to Recently Deleted only for the mark, and comes back with it.
        if wasRemoved, !isRemoved, let deleted = plan.record.fields[.deleted]?.json, deleted != here.fields[.deleted] { plan.applies[.deleted] = deleted }

        // The history alone is no news.
        plan.writesState = plan.writesText || theirs == nil || {
            var same = plan.record
            same.history = theirs!.history
            return same != theirs!
        }()
        return .act(plan)
    }
}
