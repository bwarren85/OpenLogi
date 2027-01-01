//! Scroll settings for one app: Swift applies them while that app is in
//! front and puts the normal ones back afterwards.
//!
//! The agent only varies button actions per app, so this changes the settings
//! themselves. Scroll speed and smoothing are held in the config, which is
//! saved with the app's values meanwhile. The wheel mode goes to the mouse
//! without being saved, so the agent puts the saved mode back when the mouse
//! reconnects. Swift keeps the [`NormalScroll`] it switched away from, so the
//! settings can be restored after a crash.
//!
//! Applying is absolute, never relative: it works out every setting from the
//! normal ones and the app's, and writes those that differ. Repeating it, or
//! going straight from one app to another, is safe.

use openlogi_core::config::{
    Config, ConfigKey, SMARTSHIFT_AUTO_DISENGAGE_DEFAULT, VerticalScrollSensitivity,
};
use openlogi_core::hid::smartshift::{
    SmartShiftAutoDisengage, SmartShiftMode, SmartShiftStatus, SmartShiftThreshold, TunableTorque,
};
use tarpc::context;

use crate::devices::MouseId;
use crate::pointer::{PointerError, PointerPanel, answer, scroll_sensitivity};
use crate::{Bridge, config};

/// How the main wheel turns.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum WheelMode {
    /// Clicks, and never spins freely.
    Ratchet,
    /// Clicks, and spins freely when flicked.
    SmartShift,
    /// Always spins freely.
    FreeSpin,
}

/// An app's own scroll settings. `None` keeps the normal one.
#[derive(Debug, Clone, Copy, Default, PartialEq, uniffi::Record)]
pub struct AppScroll {
    /// Scroll speed, as a speed slider position (1× at 50).
    pub speed: Option<f32>,
    pub smooth: Option<bool>,
    pub wheel: Option<WheelMode>,
}

/// The wheel's own state, exactly as the mouse holds it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct WheelState {
    pub ratchet: bool,
    /// The speed that releases the ratchet, or `None` when nothing does.
    pub threshold: Option<u8>,
    pub torque: Option<u8>,
}

/// The scroll settings to go back to when no app's own apply. `None` leaves
/// a setting as it is, unless an app sets it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct NormalScroll {
    /// The agent's scroll sensitivity, 1 to 100.
    pub sensitivity: Option<u8>,
    pub smooth: Option<bool>,
    /// `None` when the mouse has no wheel modes, or when no app has changed
    /// the mode. Applying never touches the wheel then.
    pub wheel: Option<WheelState>,
}

impl From<SmartShiftStatus> for WheelState {
    fn from(status: SmartShiftStatus) -> Self {
        Self {
            ratchet: matches!(status.mode, SmartShiftMode::Ratchet),
            threshold: status.auto_disengage.threshold().map(u8::from),
            torque: status.tunable_torque.map(u8::from),
        }
    }
}

/// The wheel status for `mode` (or the normal one), keeping the normal
/// threshold and force.
fn wheel_status(normal: WheelState, mode: Option<WheelMode>) -> SmartShiftStatus {
    let threshold = normal
        .threshold
        .and_then(|raw| SmartShiftThreshold::try_from(raw).ok());
    let normal_release = threshold.map_or(
        SmartShiftAutoDisengage::Permanent,
        SmartShiftAutoDisengage::Threshold,
    );
    let (ratchet, auto_disengage) = match mode {
        None => (normal.ratchet, normal_release),
        Some(WheelMode::Ratchet) => (true, SmartShiftAutoDisengage::Permanent),
        Some(WheelMode::SmartShift) => (
            true,
            SmartShiftAutoDisengage::Threshold(
                threshold.unwrap_or(SMARTSHIFT_AUTO_DISENGAGE_DEFAULT),
            ),
        ),
        Some(WheelMode::FreeSpin) => (false, normal_release),
    };
    SmartShiftStatus {
        mode: if ratchet {
            SmartShiftMode::Ratchet
        } else {
            SmartShiftMode::Free
        },
        auto_disengage,
        tunable_torque: normal
            .torque
            .and_then(|raw| TunableTorque::try_from(raw).ok()),
    }
}

/// The config-held settings for `app` over `normal`.
fn config_settings(
    app: &AppScroll,
    normal: NormalScroll,
) -> (Option<VerticalScrollSensitivity>, Option<bool>) {
    let normal_sensitivity = normal
        .sensitivity
        .map(|raw| VerticalScrollSensitivity::from_rounded(f32::from(raw)));
    (
        app.speed.map(scroll_sensitivity).or(normal_sensitivity),
        app.smooth.or(normal.smooth),
    )
}

fn holds(
    config: &Config,
    key: &ConfigKey,
    (sensitivity, smooth): (Option<VerticalScrollSensitivity>, Option<bool>),
) -> bool {
    sensitivity.is_none_or(|it| config.app_settings.vertical_scroll_sensitivity == it)
        && smooth.is_none_or(|it| config.device(key).smooth_wheel == it)
}

#[uniffi::export]
impl Bridge {
    /// `mouse`'s scroll settings as they are now, to go back to later. Only
    /// meaningful while no app's own settings are applied.
    ///
    /// # Errors
    /// See [`PointerError`]; the mouse has to be awake.
    pub fn normal_scroll(&self, mouse: MouseId) -> Result<NormalScroll, PointerError> {
        let config = config::read()?;
        let target = self.pointer_target(mouse, &config)?;
        if !target.online {
            return Err(PointerError::Asleep);
        }
        let client = self.agent()?;
        // A wheel without modes answers with an error: nothing to go back to.
        let wheel = answer(
            self.runtime
                .block_on(client.read_smartshift(context::current(), target.route.clone())),
        );
        let wheel = match wheel {
            Ok(status) => Some(WheelState::from(status)),
            Err(PointerError::NotConnected) => return Err(PointerError::NotConnected),
            Err(_) => None,
        };
        Ok(NormalScroll {
            sensitivity: Some(config.app_settings.vertical_scroll_sensitivity.into_inner()),
            smooth: Some(target.saved(&config).smooth_wheel),
            wheel,
        })
    }

    /// Put `app`'s scroll settings into effect over the `normal` ones, or,
    /// with an empty `app`, go back to the normal ones. Writes only what
    /// differs. The config is written first, so [`PointerError::Asleep`] means
    /// only the wheel mode is left to do.
    ///
    /// # Errors
    /// See [`PointerError`]. Calling again finishes what's left.
    pub fn apply_app_scroll(
        &self,
        mouse: MouseId,
        app: AppScroll,
        normal: NormalScroll,
    ) -> Result<PointerPanel, PointerError> {
        let config = config::read()?;
        let target = self.pointer_target(mouse, &config)?;
        let Some(key) = target.key.clone() else {
            return Err(PointerError::no_identity());
        };
        let (sensitivity, smooth) = config_settings(&app, normal);
        if !holds(&config, &key, (sensitivity, smooth)) {
            self.saver.edit_and_wait(|config| {
                if let Some(sensitivity) = sensitivity {
                    config.app_settings.vertical_scroll_sensitivity = sensitivity;
                }
                if let Some(smooth) = smooth {
                    config.edit_device(&key, |device| device.smooth_wheel = smooth);
                }
            })?;
        }
        if let Some(wheel) = normal.wheel {
            if !target.online {
                return Err(PointerError::Asleep);
            }
            let wanted = wheel_status(wheel, app.wheel);
            let client = self.agent()?;
            self.runtime.block_on(async {
                let route = || target.route.clone();
                let now = answer(client.read_smartshift(context::current(), route()).await)?;
                if now == wanted {
                    return Ok(());
                }
                answer(
                    client
                        .set_smartshift(context::current(), route(), wanted)
                        .await,
                )
            })?;
        }
        self.pointer_panel(mouse)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key() -> ConfigKey {
        ConfigKey::legacy_model("unit:01020304")
    }

    fn wheel() -> WheelState {
        WheelState {
            ratchet: true,
            threshold: Some(200),
            torque: Some(75),
        }
    }

    fn normal() -> NormalScroll {
        NormalScroll {
            sensitivity: Some(14),
            smooth: Some(true),
            wheel: Some(wheel()),
        }
    }

    #[test]
    fn going_back_restores_the_wheel_exactly() {
        for state in [
            wheel(),
            WheelState {
                ratchet: false,
                ..wheel()
            },
            WheelState {
                threshold: None,
                torque: None,
                ..wheel()
            },
        ] {
            assert_eq!(WheelState::from(wheel_status(state, None)), state);
        }
    }

    #[test]
    fn a_ratchet_app_never_spins_freely_and_keeps_the_force() {
        let status = wheel_status(wheel(), Some(WheelMode::Ratchet));
        assert_eq!(status.mode, SmartShiftMode::Ratchet);
        assert!(status.auto_disengage.is_permanent());
        assert_eq!(status.tunable_torque.map(u8::from), Some(75));
    }

    #[test]
    fn smartshift_uses_the_normal_threshold_or_the_default_without_one() {
        let kept = wheel_status(wheel(), Some(WheelMode::SmartShift));
        assert_eq!(kept.auto_disengage.threshold().map(u8::from), Some(200));
        let permanent = WheelState {
            threshold: None,
            ..wheel()
        };
        let default = wheel_status(permanent, Some(WheelMode::SmartShift));
        assert_eq!(default.auto_disengage.threshold().map(u8::from), Some(16));
    }

    #[test]
    fn free_spin_only_changes_the_mode() {
        let status = wheel_status(wheel(), Some(WheelMode::FreeSpin));
        assert_eq!(
            WheelState::from(status),
            WheelState {
                ratchet: false,
                ..wheel()
            }
        );
    }

    #[test]
    fn an_app_changes_only_the_settings_it_has() {
        let app = AppScroll {
            speed: Some(100.0),
            ..AppScroll::default()
        };
        let (sensitivity, smooth) = config_settings(&app, normal());
        assert_eq!(sensitivity, Some(VerticalScrollSensitivity::MAX));
        assert_eq!(smooth, Some(true), "smoothing stays as it normally is");
        let app = AppScroll {
            smooth: Some(false),
            ..AppScroll::default()
        };
        let (sensitivity, smooth) = config_settings(&app, normal());
        assert_eq!(
            sensitivity.map(VerticalScrollSensitivity::into_inner),
            Some(14)
        );
        assert_eq!(smooth, Some(false));
    }

    #[test]
    fn every_sensitivity_is_restored_exactly() {
        for raw in 1..=100 {
            let normal = NormalScroll {
                sensitivity: Some(raw),
                ..normal()
            };
            let (back, _) = config_settings(&AppScroll::default(), normal);
            assert_eq!(back.map(VerticalScrollSensitivity::into_inner), Some(raw));
        }
    }

    #[test]
    fn a_config_that_already_holds_the_settings_is_not_written() {
        let mut config = Config::default();
        let wanted = config_settings(&AppScroll::default(), normal());
        assert!(!holds(&config, &key(), wanted), "smoothing differs");
        config.edit_device(&key(), |device| device.smooth_wheel = true);
        assert!(holds(&config, &key(), wanted));
        assert!(
            holds(&Config::default(), &key(), (None, None)),
            "settings already put back are left alone"
        );
    }
}
