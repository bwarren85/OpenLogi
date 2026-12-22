//! What the agent says it's allowed to do, so MXBar can name a missing
//! permission instead of blaming the hardware.

/// What MXBar Agent is allowed to do, from its latest snapshot.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct AgentPermissions {
    /// It can open the mice (Input Monitoring).
    pub input_monitoring: bool,
    /// It can remap buttons (Accessibility).
    pub accessibility: bool,
    /// It has Input Monitoring but couldn't open a device: another app
    /// (Logi Options+) holds it, or macOS needs a logout.
    pub device_blocked: bool,
}

/// Without Input Monitoring every open fails, so a failure only counts as a
/// blocked device once the grant is there.
pub(crate) fn permissions(
    input_monitoring: bool,
    accessibility: bool,
    open_failures: bool,
) -> AgentPermissions {
    AgentPermissions {
        input_monitoring,
        accessibility,
        device_blocked: input_monitoring && open_failures,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_blocked_device_needs_the_grant_first() {
        assert!(!permissions(false, true, true).device_blocked);
        assert!(permissions(true, true, true).device_blocked);
    }

    #[test]
    fn grants_pass_through() {
        let denied = permissions(false, true, false);
        assert!(!denied.input_monitoring);
        assert!(denied.accessibility);

        let granted = permissions(true, false, false);
        assert!(granted.input_monitoring);
        assert!(!granted.accessibility);
    }
}
