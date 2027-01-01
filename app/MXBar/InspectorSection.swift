/// A section of the MX Brio's inspector.
enum InspectorSection: String, CaseIterable, Identifiable, Sendable {
    case frame, light, image

    var id: Self { self }

    var title: String {
        switch self {
        case .frame: "Frame"
        case .light: "Light"
        case .image: "Image"
        }
    }
}

/// Which section the inspector shows. It lasts as long as the window and is
/// never saved.
struct InspectorChoice: Equatable {
    /// What was last asked for: Frame, until something else is.
    private(set) var requested = InspectorSection.frame

    /// Without the camera, only the light's section has anything in it. The
    /// camera's settings still being read doesn't count as without.
    func effective(hasCamera: Bool) -> InspectorSection {
        hasCamera ? requested : .light
    }

    mutating func choose(_ section: InspectorSection) {
        requested = section
    }

    /// The light was edited in its section. With the camera away, that makes
    /// Light the section to come back to: the camera's return shouldn't take
    /// away what's being worked on. Otherwise the earlier section comes back.
    mutating func lightEdited(hasCamera: Bool) {
        if !hasCamera { requested = .light }
    }
}

/// What a person can change from the light's section, to tell their edits
/// from the light's own changes.
struct LightTouch: Equatable {
    var curve: LightCurve
    /// The point of the curve being edited.
    var selectedPoint: Int?
    var turnsOnWithCamera: Bool
    /// A level set by hand; `nil` for one on Auto.
    var handBrightness: Int?
    var handKelvin: Int?
    /// Not something the section changes: it tells the light going dark from
    /// a person's Use Auto.
    var isOn: Bool

    /// Whether going from `before` to this was a person's doing. The light
    /// coming on or going off isn't: it does both with the camera, and as it
    /// goes dark its levels go back to Auto with it. Nor is a point no longer
    /// selected, which follows from deleting it.
    func isEdit(since before: LightTouch) -> Bool {
        let wentDark = before.isOn && !isOn
        let levelsChanged = handBrightness != before.handBrightness || handKelvin != before.handKelvin
        return curve != before.curve
            || turnsOnWithCamera != before.turnsOnWithCamera
            || (selectedPoint != nil && selectedPoint != before.selectedPoint)
            || (levelsChanged && !wentDark)
    }
}

extension LightCurve {
    /// `selected` while its point is still on the curve. A deleted point's
    /// number can be given to another later, so a selection mustn't outlive
    /// its point.
    func selection(keeping selected: Int?) -> Int? {
        selected.flatMap { point($0) == nil ? nil : $0 }
    }
}

extension KeyLightModel {
    func touch(selectedPoint: Int?) -> LightTouch {
        var kelvin: Int?
        if case .manual(let byHand) = temperatureMode { kelvin = byHand }
        return LightTouch(curve: schedule.curve, selectedPoint: selectedPoint, turnsOnWithCamera: isAutomationOn,
                          handBrightness: brightnessMode == .manual ? brightness : nil, handKelvin: kelvin,
                          isOn: isOn)
    }
}
