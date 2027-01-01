import Testing

/// The hold-to-scroll switch and the button map show the same setting: which
/// change makes the other read again.
struct HoldToScrollLinkTests {
    @Test func turningHoldToScrollOnOrOffReadsTheButtonsAgain() {
        #expect(HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: true))
    }

    @Test func noOtherSettingReadsTheButtons() {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: true, changesButtons: false))
    }

    @Test func aChangedButtonReadsTheSettingsOfAMouseThatHoldsToScroll() {
        #expect(HoldToScrollLink.rereadsSettings(isWrite: true, hasHoldToScroll: true))
    }

    /// The MX Master 4: its thumb wheel scrolls sideways, so there's no such
    /// switch to go stale.
    @Test func aMouseWithoutTheSettingIsNotReadAgain() {
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: true, hasHoldToScroll: false))
    }

    /// What keeps the two from setting each other off: each answers a change
    /// with a read, and a read is answered with nothing.
    @Test(arguments: [true, false])
    func aReadNeverAsksForAnother(flag: Bool) {
        #expect(!HoldToScrollLink.rereadsButtons(isWrite: false, changesButtons: flag))
        #expect(!HoldToScrollLink.rereadsSettings(isWrite: false, hasHoldToScroll: flag))
    }
}

/// The same, with the two models as the app has them and their calls answered
/// out of step.
@MainActor
struct HoldToScrollOrderTests {
    private func models(_ bridge: FakeBridge, _ mouse: MouseId = .anywhere) -> (PointerModel, ButtonsModel) {
        let pointer = PointerModel(bridge: bridge, mouse: mouse), buttons = ButtonsModel(bridge: bridge, mouse: mouse)
        HoldToScrollLink.connect(pointer, buttons)
        return (pointer, buttons)
    }

    private func settled(_ pointer: PointerModel, _ buttons: ButtonsModel) async -> Bool {
        await eventually { !pointer.isWorking && !buttons.isWorking }
    }

    /// The defect: the first read has the saved settings and is waiting for
    /// the mouse when Back is reset. Its answer still says "on".
    @Test func aButtonChangedDuringTheFirstReadIsNotOverwrittenByIt() async {
        let bridge = FakeBridge(wheelHold: WheelHoldSetting(back: true, forward: false))
        let (pointer, buttons) = models(bridge)
        let door = bridge.hold(.pointerPanel)
        pointer.refresh()
        #expect(await eventually { door.hasArrived })
        buttons.reset(.back)
        #expect(await eventually { !buttons.isWorking })
        #expect(pointer.panel == nil)
        door.open()
        #expect(await settled(pointer, buttons))
        #expect(pointer.panel?.wheelHold == WheelHoldSetting(back: false, forward: false))
        // The one owed, and no more.
        #expect(bridge.count(.pointerPanel) == 2)
    }

    /// The change may have been saved before it failed.
    @Test func aFailedChangeDuringTheFirstReadIsReadAgainToo() async {
        let bridge = FakeBridge(wheelHold: WheelHoldSetting(back: true, forward: false))
        bridge.failWrites()
        let (pointer, buttons) = models(bridge)
        let door = bridge.hold(.pointerPanel)
        pointer.refresh()
        #expect(await eventually { door.hasArrived })
        buttons.reset(.back)
        #expect(await eventually { !buttons.isWorking })
        door.open()
        #expect(await settled(pointer, buttons))
        #expect(pointer.panel?.wheelHold?.back == false)
        #expect(buttons.problem != nil)
    }

    /// The MX Master 4: no such setting, so its first read is its only one.
    @Test func aMouseWithoutTheSettingIsReadOnce() async {
        let bridge = FakeBridge()
        let (pointer, buttons) = models(bridge, .master)
        let door = bridge.hold(.pointerPanel)
        pointer.refresh()
        #expect(await eventually { door.hasArrived })
        buttons.reset(.back)
        #expect(await eventually { !buttons.isWorking })
        door.open()
        #expect(await settled(pointer, buttons))
        buttons.reset(.back)
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 1)
    }

    private static let report = Mouse(name: "MX Anywhere 3S", transport: .bluetooth, online: true, battery: nil,
                                      settingsRevision: 1, hasIdentity: true)

    /// The defect: the read owed after the first one failed. The mouse was
    /// then reported as before, which read nothing, so "on" stayed.
    @Test func aFailedCatchUpIsMadeGoodAtTheNextReport() async {
        let bridge = FakeBridge(wheelHold: WheelHoldSetting(back: true, forward: false))
        let (pointer, buttons) = models(bridge)
        let door = bridge.hold(.pointerPanel)
        pointer.seen(Self.report)
        #expect(await eventually { door.hasArrived })
        buttons.reset(.back)
        #expect(await eventually { !buttons.isWorking })
        // The first read answers; the one it's owed fails.
        let owed = bridge.hold(.pointerPanel)
        door.open()
        #expect(await eventually { owed.hasArrived })
        bridge.failReads(2)
        owed.open()
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 2)
        #expect(pointer.panel?.wheelHold?.back == true)

        // One read a report while it fails, and none of its own accord.
        pointer.seen(Self.report)
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 3)
        pointer.seen(Self.report)
        #expect(await settled(pointer, buttons))
        #expect(pointer.panel?.wheelHold?.back == false)
        // Caught up: a report with nothing new is nothing to read.
        pointer.seen(Self.report)
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 4)
    }

    /// An answer from before the change doesn't count as having caught up.
    @Test func anOlderAnswerIsNotTheOneOwed() {
        var link = HoldToScrollLink()
        let panel = FakeBridge.pointer(WheelHoldSetting(back: true, forward: false))
        let asks = link.buttonChanged(panel: panel, calls: 1)
        #expect(asks)
        let asksAgain = [link.settingsAnswered(panel: panel), link.settingsAnswered(panel: nil)]
        #expect(asksAgain == [false, false])
        #expect(link.isBehind)
        _ = link.settingsAnswered(panel: panel)
        #expect(!link.isBehind)
    }

    /// Each way round once the settings are known: one read, and it stops.
    @Test func aChangeThroughEitherReadsTheOtherOnce() async {
        let bridge = FakeBridge(wheelHold: WheelHoldSetting(back: true, forward: false))
        let (pointer, buttons) = models(bridge)
        pointer.refresh()
        #expect(await settled(pointer, buttons))
        buttons.reset(.back)
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 2)
        #expect(pointer.panel?.wheelHold?.back == false)
        #expect(bridge.count(.bindingsPanel) == 0)
        pointer.setWheelHold(.back, on: true)
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.bindingsPanel) == 1)
        #expect(bridge.count(.pointerPanel) == 2)
    }

    /// Nothing is being read, so the first read to come has the change in it.
    @Test func aChangeBeforeAnyReadOwesNothing() async {
        let bridge = FakeBridge(wheelHold: WheelHoldSetting(back: true, forward: false))
        let (pointer, buttons) = models(bridge)
        buttons.reset(.back)
        #expect(await settled(pointer, buttons))
        pointer.refresh()
        #expect(await settled(pointer, buttons))
        #expect(bridge.count(.pointerPanel) == 1)
        #expect(pointer.panel?.wheelHold?.back == false)
    }
}
