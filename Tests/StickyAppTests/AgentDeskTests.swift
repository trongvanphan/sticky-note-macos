import AppKit
import StickyCore
import Testing
@testable import StickyApp

@MainActor @Suite struct AgentDeskTests {
    private func open(_ access: AgentAccess = .full) throws -> (ReminderDesk, AgentDesk) {
        let desk = try ReminderDesk()
        desk.desk.preferences.agentAccess = access
        return (desk, AgentDesk(notes: desk.desk.notes))
    }
    private func only(_ store: NoteStore) throws -> Note { try #require(store.notes.first) }

    @Test func aNoteIsAddedInFrontAndTheKeyboardStays() throws {
        let (desk, agent) = try open(.add)
        let answer = agent.answer(.init(.add, text: "# Việc\n- [ ] **báo giá**", paper: "sky"))
        let note = try only(desk.store), window = try desk.desk.window(note.id)
        #expect(!answer.isError && answer.message == "Added note \(NoteStore.code(of: note.id)).")
        #expect(note.paper == .sky)
        #expect(Markdown.write(desk.store.body(of: note.id)).contains("- [ ] **báo giá**"))
        #expect(window.isPresented && !window.isFocused && desk.desk.isVisible(window))
    }

    @Test func aLineThatAsksSetsAReminder() throws {
        let (desk, agent) = try open(.add)
        let answer = agent.answer(.init(.add, text: "Khách A\nnhắc tôi 9h tối mai gọi khách"))
        #expect(answer.message.hasSuffix("It reminds the user 2026-12-26 21:00."), "\(answer.message)")
        #expect(desk.due(try only(desk.store).id) == "2026-12-26 21:00")
        #expect(agent.answer(.init(.add, text: "Họp 9h tối mai")).message.contains("reminds") == false)
    }

    @Test func aTimeThatCannotBeMakesNoNote() throws {
        let (desk, agent) = try open(.add)
        #expect(agent.answer(.init(.add, text: "x", when: "blue")).isError)
        #expect(agent.answer(.init(.add, text: "x", when: "hôm nay 9h sáng")).message.contains("has passed"))
        #expect(agent.answer(.init(.add, text: "x", paper: "gold")).message.contains("yellow, peach"))
        #expect(agent.answer(.init(.add, text: " \n")).isError)
        #expect(desk.store.notes.isEmpty)
    }

    @Test func addingOnlyGivesNoTextBack() throws {
        let (desk, agent) = try open(.add)
        let id = desk.note("Bí mật")
        let code = NoteStore.code(of: id)
        for action in AgentRequest.Action.allCases where ![.add, .append, .status].contains(action) {
            let answer = agent.answer(.init(action, note: code, text: "Bí", when: "9h mai", item: 1))
            #expect(answer.isError && !answer.message.contains("mật") && answer.notes == nil, "\(action)")
        }
        let answer = agent.answer(.init(.append, note: code, text: "thêm"))
        #expect(answer == AgentAnswer("Added to note \(code)."))
        #expect(desk.store.body(of: id).string == "Bí mật\nthêm")
    }

    @Test func aNumberBelowOneIsRefused() throws {
        let (desk, agent) = try open()
        let code = NoteStore.code(of: desk.note("☐ a"))
        #expect(agent.answer(.init(.list, limit: -1)).isError)
        #expect(agent.answer(.init(.tick, note: code, item: .min)).isError)
    }

    @Test func sendingBackThePersonsTextDoesNotMakeItTheAssistants() throws {
        let (desk, agent) = try open()
        let id = desk.note("Một\nhai"), code = NoteStore.code(of: id)
        #expect(!agent.answer(.init(.replace, note: code, text: "Một\nhai")).isError)
        #expect(agent.answer(.init(.replace, note: code, text: "Một\nba")).message.contains("earlier versions"))
        #expect(desk.store.revisions(of: id).contains { desk.store.revisionBody($0.id, of: id)?.string == "Một\nhai" })
        // Its own text is replaced without a copy, and it does not say otherwise.
        #expect(!agent.answer(.init(.replace, note: code, text: "bốn")).message.contains("earlier versions"))
    }

    @Test func undoReachesPastAnAssistant() throws {
        let (desk, agent) = try open()
        let id = desk.note("☐ a\n☐ b"), window = try desk.desk.window(id), code = NoteStore.code(of: id)
        window.textView.type("\nquan trọng")
        let typed = window.textView.string
        window.textView.nextEvent()
        #expect(!agent.answer(.init(.tick, note: code, item: 1)).isError)
        window.textView.nextEvent()
        #expect(!agent.answer(.init(.append, note: code, text: "**thêm**")).isError)
        #expect(Markdown.write(desk.store.body(of: id)).hasPrefix("- [x] a\n") && Markdown.write(desk.store.body(of: id)).hasSuffix("**thêm**"))
        window.textView.undo()
        window.textView.undo()
        #expect(window.textView.string == typed && desk.store.body(of: id).string == typed)
    }

    @Test func listsSearchesAndReads() throws {
        let (desk, agent) = try open()
        let milk = desk.note("Mua sữa\n☐ a\n☑ b"), deal = desk.note("Hợp đồng", due: "2026-12-27 09:00", repeats: .weekly(interval: 1))
        desk.store.delete(desk.note("Đã xoá"))
        #expect(agent.answer(.init(.list)).notes?.count == 2)
        #expect(agent.answer(.init(.list)).message.contains("\(NoteStore.code(of: milk))  Mua sữa  [1/2]"))
        #expect(agent.answer(.init(.list, limit: 1)).message.hasSuffix("1 of 2 notes."))
        #expect(agent.answer(.init(.search, text: "hop dong")).message == "\(NoteStore.code(of: deal))  Hợp đồng  (reminder 2026-12-27 09:00, weekly)")
        #expect(agent.answer(.init(.search, text: "xoá")).message == "No note has all of these words.")
        #expect(agent.answer(.init(.show, note: NoteStore.code(of: milk))).message == "Mua sữa\n- [ ] a\n- [x] b")
    }

    @Test func ticksOneItem() throws {
        let (desk, agent) = try open()
        let id = desk.note("☐ a\n☐ b"), code = NoteStore.code(of: id)
        #expect(agent.answer(.init(.tick, note: code, item: 2)).message == "Item 2 of note \(code) is ticked.")
        #expect(desk.store.body(of: id).string == "☐ a\n☑ b")
        #expect(try desk.desk.window(id).textView.string == "☐ a\n☑ b")
        #expect(agent.answer(.init(.tick, note: code, item: 3)).message.contains("has 2 items"))
    }

    @Test func whatAPersonWroteIsKeptHoweverOftenAnAssistantRewrites() throws {
        let (desk, agent) = try open()
        let id = desk.note("Của tôi"), code = NoteStore.code(of: id)
        for number in 1...25 { #expect(!agent.answer(.init(.replace, note: code, text: "Máy viết \(number)")).isError) }
        desk.store.flush()
        #expect(desk.store.revisions(of: id).contains { $0.preview == "Của tôi" })
        #expect(desk.store.body(of: id).string == "Máy viết 25")
        // A person changes it: kept again.
        desk.store.setBody(RichText("Tôi sửa"), of: id)
        _ = agent.answer(.init(.replace, note: code, text: "x"))
        #expect(desk.store.revisions(of: id).contains { $0.preview == "Tôi sửa" })
    }

    @Test func aNoteInUseOrLockedStaysAsItIs() throws {
        let (desk, agent) = try open()
        let id = desk.note("☐ a"), code = NoteStore.code(of: id), window = try desk.desk.window(id)
        let changes: [AgentRequest] = [.init(.append, note: code, text: "x"), .init(.replace, note: code, text: "x"), .init(.tick, note: code, item: 1), .init(.delete, note: code)]
        desk.desk.click(window)
        for change in changes { #expect(agent.answer(change).message.contains("typing")) }
        desk.desk.clickElsewhere()
        desk.store.update(id) { $0.isLocked = true }
        for change in changes { #expect(agent.answer(change).message.contains("locked")) }
        #expect(desk.store.body(of: id).string == "☐ a" && desk.store[id]?.deleted == nil)
    }

    @Test func deletingCanBeTakenBack() throws {
        let (desk, agent) = try open()
        let id = desk.note("a"), code = NoteStore.code(of: id)
        #expect(!agent.answer(.init(.delete, note: code)).isError)
        #expect(desk.store.deletedNotes.map(\.id) == [id])
        #expect(desk.desk.notes.strip == nil && !desk.desk.notes.canUndoDelete, "Undo is for what the user deleted")
        #expect(agent.answer(.init(.open, note: code)).message.contains("Recently Deleted"))
        #expect(desk.store.deletedNotes.map(\.id) == [id])
    }

    @Test func remindersAreSetAndTakenAway() throws {
        let (desk, agent) = try open()
        let id = desk.note("a"), code = NoteStore.code(of: id)
        #expect(agent.answer(.init(.remind, note: code, when: "9h tối mai")).message == "Note \(code) reminds the user 2026-12-26 21:00.")
        #expect(desk.due(id) == "2026-12-26 21:00")
        _ = agent.answer(.init(.remind, note: code, when: ""))
        #expect(desk.store[id]?.reminder == nil)
    }

    @Test func aCodeMeansOneNote() throws {
        let (desk, agent) = try open()
        for end in ["1", "2"] {
            desk.store.create(Note(id: try #require(UUID(uuidString: "ABCD1234-0000-0000-0000-00000000000\(end)"))), body: RichText("a"))
        }
        #expect(agent.answer(.init(.show, note: "abcd")).message.contains("Several"))
        #expect(agent.answer(.init(.show, note: "abc")).message.contains("no note"))
        #expect(agent.answer(.init(.show, note: "ffff0000")).message.contains("no note"))
    }

    @Test func theDoorIsThereOnlyWhileItMayBe() throws {
        let (desk, agent) = try open(.off)
        let door = AgentWire.socket(in: desk.store.home).path
        #expect(!FileManager.default.fileExists(atPath: door))
        #expect(agent.answer(.init(.status)).isError)
        desk.desk.preferences.agentAccess = .add
        // The folder of a test may have too long a path; the app then says so.
        #expect(FileManager.default.fileExists(atPath: door) != (agent.problem != nil))
        desk.desk.preferences.agentAccess = .off
        #expect(!FileManager.default.fileExists(atPath: door) && agent.problem == nil)
    }

    @Test func theSetupNamesTheCommand() throws {
        #expect(AgentSetup.claudeCode.text(command: "/A b/it's") == #"claude mcp add --scope user sticky-note -- '/A b/it'\''s' mcp"#)
        let json = try JSONSerialization.jsonObject(with: Data(AgentSetup.claudeDesktop.text(command: "/A b/s").utf8)) as? [String: [String: [String: Any]]]
        #expect(json?["mcpServers"]?["sticky-note"]?["command"] as? String == "/A b/s")
    }

    @Test func settingsChangeWhatIsAllowed() throws {
        try withPreferences { preferences in
            let settings = SettingsWindowController(preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in },
                                                    home: FileManager.default.temporaryDirectory, loginItem: LoginItem(status: { .notRegistered }, setEnabled: { _ in }))
            settings.pasteboard = NSPasteboard(name: .init("test." + UUID().uuidString))
            #expect(settings.agentSetup.isHidden)
            settings.agentMenu.selectItem(at: 2)
            settings.agentMenu.sendAction(settings.agentMenu.action, to: settings.agentMenu.target)
            #expect(preferences.agentAccess == .full && !settings.agentSetup.isHidden)
            settings.agentSetup.selectItem(at: 1)
            settings.agentSetup.sendAction(settings.agentSetup.action, to: settings.agentSetup.target)
            #expect(settings.pasteboard.string(forType: .string)?.hasPrefix("claude mcp add") == true)
        }
    }
}
