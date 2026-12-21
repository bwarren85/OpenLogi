//! The camera I/O behind the panel: `openlogi-camera` for the standard
//! controls, [`crate::uvc::FieldOfView`] for the field of view. Every call
//! blocks, so callers run them off the async runtime and off Swift's main
//! actor.

use std::sync::{Mutex, MutexGuard, PoisonError};

use openlogi_camera::{Camera, CameraState, ControlError};

use super::{Fov, Plan};

/// Serializes this process's camera I/O: the panel's writes, the reconnect
/// re-apply and the camera scan never interleave on the device.
static CAMERA: Mutex<()> = Mutex::new(());

/// Hold the camera for a sequence of requests.
pub(super) fn hold() -> MutexGuard<'static, ()> {
    // Guards no data, so a panic elsewhere leaves nothing inconsistent.
    CAMERA.lock().unwrap_or_else(PoisonError::into_inner)
}

/// The connected Logitech cameras.
pub(crate) fn cameras() -> Vec<Camera> {
    let _camera = hold();
    openlogi_camera::enumerate_cameras()
}

pub(super) fn read_state(camera: &Camera) -> Result<CameraState, ControlError> {
    openlogi_camera::read_camera_state(&camera.unique_id)
}

/// The field of view, or `None` when it couldn't be read.
pub(super) fn read_fov() -> Option<Fov> {
    fov::read()
}

/// Why a write didn't fully land.
#[derive(Debug, thiserror::Error)]
pub(super) enum WriteError {
    #[error(transparent)]
    Controls(#[from] ControlError),
    #[error("couldn't set the field of view: {0}")]
    Fov(String),
}

/// Write `plan` to the camera: standard controls in one batch, then the
/// field of view. Carries on past a failed part so as much lands as can.
pub(super) fn apply(camera: &Camera, plan: &Plan) -> Result<(), WriteError> {
    let controls = openlogi_camera::apply_settings(&camera.unique_id, &plan.autos, &plan.values);
    let fov = plan
        .fov
        .map_or(Ok(()), |fov| fov::write(fov).map_err(WriteError::Fov));
    controls?;
    fov
}

#[cfg(target_os = "macos")]
mod fov {
    use crate::uvc::FieldOfView;

    use super::Fov;

    pub(super) fn read() -> Option<Fov> {
        let control = FieldOfView::open().ok()?;
        Fov::from_byte(control.get().ok()?)
    }

    pub(super) fn write(fov: Fov) -> Result<(), String> {
        FieldOfView::open()
            .and_then(|control| control.set(fov.to_byte()))
            .map_err(|error| error.to_string())
    }
}

#[cfg(not(target_os = "macos"))]
mod fov {
    use super::Fov;

    pub(super) fn read() -> Option<Fov> {
        None
    }

    pub(super) fn write(_fov: Fov) -> Result<(), String> {
        Err("the field of view is only reachable on macOS".to_owned())
    }
}

/// How many times the saved settings are written to a Brio that has just
/// appeared: once, and once more on the next scan if the camera wasn't ready.
const REAPPLY_ATTEMPTS: u8 = 2;

/// Decides when to re-apply the saved settings: whenever the Brio appears
/// (app start, KVM switch, replug, wake), retrying once if the write fails.
/// Holds no I/O; the scan loop feeds it what each scan found.
#[derive(Debug, Default)]
pub(crate) struct BrioWatch {
    present: Option<String>,
    attempts_left: u8,
}

impl BrioWatch {
    /// Record a scan that found the Brio with capture id `found` (`None` if
    /// it is gone). Returns whether to write the saved settings now.
    pub(crate) fn scanned(&mut self, found: Option<&str>) -> bool {
        if self.present.as_deref() != found {
            self.present = found.map(str::to_owned);
            self.attempts_left = if found.is_some() { REAPPLY_ATTEMPTS } else { 0 };
        }
        self.attempts_left > 0
    }

    /// Record how the write that [`Self::scanned`] asked for went.
    pub(crate) fn applied(&mut self, succeeded: bool) {
        self.attempts_left = if succeeded {
            0
        } else {
            self.attempts_left.saturating_sub(1)
        };
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_brio_appearing_triggers_one_write() {
        let mut watch = BrioWatch::default();
        assert!(!watch.scanned(None));
        assert!(watch.scanned(Some("brio")));
        watch.applied(true);
        assert!(!watch.scanned(Some("brio")));
    }

    #[test]
    fn a_failed_write_is_retried_once() {
        let mut watch = BrioWatch::default();
        assert!(watch.scanned(Some("brio")));
        watch.applied(false);
        assert!(watch.scanned(Some("brio")));
        watch.applied(false);
        assert!(!watch.scanned(Some("brio")));
    }

    #[test]
    fn every_return_after_leaving_writes_again() {
        let mut watch = BrioWatch::default();
        assert!(watch.scanned(Some("brio")));
        watch.applied(true);
        assert!(!watch.scanned(None));
        assert!(watch.scanned(Some("brio")));
    }

    #[test]
    fn leaving_mid_retry_cancels_it() {
        let mut watch = BrioWatch::default();
        assert!(watch.scanned(Some("brio")));
        watch.applied(false);
        assert!(!watch.scanned(None));
    }

    #[test]
    fn a_different_port_counts_as_arriving() {
        let mut watch = BrioWatch::default();
        assert!(watch.scanned(Some("port-1")));
        watch.applied(true);
        assert!(watch.scanned(Some("port-2")));
    }
}
