import AppKit
import Testing

struct StatusMenuEntryTests {
    @Test func theMenuInOrder() {
        #expect(StatusMenuEntry.allCases.map(\.title) == ["Open Emmex", "Settings…", "Quit Emmex"])
        #expect(StatusMenuEntry.allCases.filter(\.startsGroup) == [.quit])
        #expect(StatusMenuEntry.allCases.map(\.commandKey) == [nil, ",", nil])
    }

    @Test func rightAndControlClicksAskForIt() {
        #expect(StatusMenuEntry.isAsked(by: .rightMouseUp, []))
        #expect(StatusMenuEntry.isAsked(by: .leftMouseUp, .control))
        #expect(StatusMenuEntry.isAsked(by: .leftMouseUp, [.control, .capsLock]))
    }

    @Test func otherClicksAskForThePanel() {
        #expect(!StatusMenuEntry.isAsked(by: .leftMouseUp, []))
        #expect(!StatusMenuEntry.isAsked(by: .leftMouseUp, .command))
        #expect(!StatusMenuEntry.isAsked(by: .keyDown, .control))
    }
}
