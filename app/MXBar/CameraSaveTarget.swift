extension CameraPanel {
    /// The profile the camera's changes are being saved to, by the name it's
    /// shown under: the selected one, when it's one the user saved. A
    /// built-in profile and Custom take no changes.
    var saveTarget: String? {
        guard let activeProfile, let profile = profiles.first(where: { $0.id == activeProfile }),
              !profile.builtin else { return nil }
        return profile.displayName
    }

    /// Whether any profile could be saved to. The bottom bar keeps room for
    /// its line then, so choosing another profile never resizes the picture.
    var hasOwnProfiles: Bool {
        profiles.contains { !$0.builtin }
    }
}
