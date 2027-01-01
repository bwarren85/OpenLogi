//! The pointer calls Swift makes. Each one blocks until the agent answers, so
//! Swift calls them off the main thread.

use openlogi_core::config::{Config, ConfigError, ConfigKey, ScrollResolution, SmartShift};
use openlogi_core::hid::{Dpi, PointerSpeed, ReportRate, WriteError};
use openlogi_ipc::AgentClient;
use tarpc::client::RpcError;
use tarpc::context;

use super::{
    DeviceReads, HoldButton, PointerPanel, SmartShiftSetting, Target, panel, scroll_resolution,
    smartshift_status,
};
use crate::devices::MouseId;
use crate::{Bridge, config, lock};

/// Why a pointer call failed.
#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum PointerError {
    #[error("Emmex isn't connected to Emmex Agent.")]
    NotConnected,
    #[error("The agent doesn't list this mouse.")]
    NotFound,
    #[error("The mouse is asleep or out of range. Move it to wake it, then try again.")]
    Asleep,
    #[error("{message}")]
    Device { message: String },
    #[error("The settings couldn't be saved: {message}")]
    Config { message: String },
}

impl PointerError {
    /// The mouse has nothing to save its settings under.
    pub(crate) fn no_identity() -> Self {
        Self::Config {
            message: "the mouse hasn't reported an identity to save under yet".into(),
        }
    }
}

impl From<ConfigError> for PointerError {
    fn from(error: ConfigError) -> Self {
        Self::Config {
            message: error.to_string(),
        }
    }
}

/// Flatten a call's transport and device errors.
pub(crate) fn answer<T>(
    result: Result<Result<T, WriteError>, RpcError>,
) -> Result<T, PointerError> {
    match result {
        Ok(Ok(value)) => Ok(value),
        Ok(Err(error)) => Err(PointerError::Device {
            message: error.to_string(),
        }),
        Err(_) => Err(PointerError::NotConnected),
    }
}

/// A read for the panel: `None` when the mouse lacks the feature or didn't
/// answer, so the panel leaves that setting out.
fn optional<T>(result: Result<Result<T, WriteError>, RpcError>) -> Option<T> {
    result.ok()?.ok()
}

async fn read_device(client: &AgentClient, target: &Target) -> DeviceReads {
    let caps = &target.capabilities;
    let route = || target.route.clone();
    let ctx = context::current;
    DeviceReads {
        dpi: if caps.pointer {
            optional(client.read_dpi(ctx(), route()).await)
        } else {
            None
        },
        pointer_speed: if caps.pointer_scaling {
            optional(client.read_pointer_speed(ctx(), route()).await)
        } else {
            None
        },
        report_rate: if caps.report_rate {
            optional(client.read_report_rate(ctx(), route()).await)
        } else {
            None
        },
        // No capability bit announces SmartShift: the read answers
        // `FeatureUnsupported` on a wheel without it.
        smartshift: optional(client.read_smartshift(ctx(), route()).await),
        force: if caps.force_sensing {
            optional(client.read_force_sensing(ctx(), route()).await)
        } else {
            None
        },
        high_resolution: if caps.hires_wheel {
            optional(client.read_wheel(ctx(), route()).await)
                .map(|wheel| matches!(wheel.resolution, ScrollResolution::High))
        } else {
            None
        },
    }
}

#[uniffi::export]
impl Bridge {
    /// Read `mouse`'s pointer settings. An asleep mouse answers with the
    /// on-mouse settings read earlier this session, if any.
    ///
    /// # Errors
    /// No agent, or the agent doesn't list the mouse.
    pub fn pointer_panel(&self, mouse: MouseId) -> Result<PointerPanel, PointerError> {
        let config = config::read()?;
        let target = self.pointer_target(mouse, &config)?;
        let reads = if target.online {
            let client = self.agent()?;
            let reads = self.runtime.block_on(read_device(&client, &target));
            lock(&self.pointer_reads).insert(mouse, reads.clone());
            reads
        } else {
            lock(&self.pointer_reads)
                .get(&mouse)
                .cloned()
                .unwrap_or_default()
        };
        Ok(panel(&target, &reads, &config))
    }

    /// Set the sensor's DPI.
    ///
    /// # Errors
    /// See [`PointerError`]. A DPI the mouse changed is an error naming the
    /// value it kept; the panel then shows it.
    pub fn set_dpi(&self, mouse: MouseId, dpi: u16) -> Result<PointerPanel, PointerError> {
        let dpi = Dpi::from(dpi);
        self.write_device(
            mouse,
            |client, target| async move {
                answer(client.set_dpi(context::current(), target.route, dpi).await)
            },
            move |config, key, ()| config.edit_device(key, |device| device.dpi = Some(dpi)),
        )
    }

    /// Replace the DPI quick picks.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_dpi_presets(
        &self,
        mouse: MouseId,
        presets: Vec<u16>,
    ) -> Result<PointerPanel, PointerError> {
        let presets: Vec<Dpi> = presets.into_iter().map(Dpi::from).collect();
        self.write_config(mouse, false, move |config, key| {
            config.edit_device(key, |device| device.dpi_presets.clone_from(&presets));
        })
    }

    /// Set the pointer speed from its 0–100 slider position.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_pointer_speed(
        &self,
        mouse: MouseId,
        position: f32,
    ) -> Result<PointerPanel, PointerError> {
        let speed = PointerSpeed::from_slider(position);
        self.write_device(
            mouse,
            |client, target| async move {
                answer(
                    client
                        .set_pointer_speed(context::current(), target.route, speed)
                        .await,
                )
            },
            |config, key, kept| {
                config.edit_device(key, |device| device.pointer_speed = Some(*kept));
            },
        )
    }

    /// Set the report rate, in hertz.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_report_rate(
        &self,
        mouse: MouseId,
        hertz: u16,
    ) -> Result<PointerPanel, PointerError> {
        let rate = ReportRate::from(hertz);
        self.write_device(
            mouse,
            |client, target| async move {
                answer(
                    client
                        .set_report_rate(context::current(), target.route, rate)
                        .await,
                )
            },
            |config, key, info| {
                config.edit_device(key, |device| device.report_rate = Some(info.current));
            },
        )
    }

    /// Set the wheel's SmartShift mode, threshold and force together.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_smartshift(
        &self,
        mouse: MouseId,
        setting: SmartShiftSetting,
    ) -> Result<PointerPanel, PointerError> {
        let current = lock(&self.pointer_reads)
            .get(&mouse)
            .and_then(|reads| reads.smartshift)
            .and_then(|status| status.tunable_torque);
        let status = smartshift_status(setting, current);
        self.write_device(
            mouse,
            |client, target| async move {
                answer(
                    client
                        .set_smartshift(context::current(), target.route, status)
                        .await,
                )
            },
            move |config, key, ()| {
                config.edit_device(key, |device| {
                    device.smartshift = Some(SmartShift::from(status));
                });
            },
        )
    }

    /// Set the haptic panel's press force.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_press_force(
        &self,
        mouse: MouseId,
        force: u16,
    ) -> Result<PointerPanel, PointerError> {
        self.write_device(
            mouse,
            |client, target| async move {
                answer(
                    client
                        .set_force_sensing(context::current(), target.route, force)
                        .await,
                )
            },
            |config, key, info| {
                config.edit_device(key, |device| device.force_sensing = Some(info.current));
            },
        )
    }

    /// Scroll the other way from the system direction.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_scroll_inverted(
        &self,
        mouse: MouseId,
        inverted: bool,
    ) -> Result<PointerPanel, PointerError> {
        self.write_config(mouse, true, move |config, key| {
            config.edit_device(key, |device| device.invert_scroll = inverted);
        })
    }

    /// Switch high-resolution wheel reports on or off.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_high_resolution_scroll(
        &self,
        mouse: MouseId,
        high: bool,
    ) -> Result<PointerPanel, PointerError> {
        self.write_config(mouse, true, move |config, key| {
            config.edit_device(key, |device| {
                device.scroll_resolution = Some(scroll_resolution(high));
            });
        })
    }

    /// Smooth the wheel's steps on the Mac.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_smooth_scroll(
        &self,
        mouse: MouseId,
        smooth: bool,
    ) -> Result<PointerPanel, PointerError> {
        self.write_config(mouse, true, move |config, key| {
            config.edit_device(key, |device| device.smooth_wheel = smooth);
        })
    }

    /// How far a wheel notch scrolls, as a speed slider position (1× at 50).
    /// The agent keeps one scroll speed for every mouse.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_scroll_speed(
        &self,
        mouse: MouseId,
        position: f32,
    ) -> Result<PointerPanel, PointerError> {
        self.write_config(mouse, true, move |config, _| {
            config.app_settings.vertical_scroll_sensitivity = super::scroll_sensitivity(position);
        })
    }

    /// How fast this mouse's thumb wheel scrolls, as a thumb wheel slider
    /// position (the mouse's own speed at 100).
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_thumb_wheel_speed(
        &self,
        mouse: MouseId,
        position: f32,
    ) -> Result<PointerPanel, PointerError> {
        // Through the thumb wheel's rules: the speed decides whether the
        // agent has the wheel, which decides how its actions are stored.
        self.write_config(mouse, true, move |config, key| {
            crate::thumb_wheel::set_speed(config, key, super::thumb_wheel_speed(position));
        })
    }

    /// Make holding `button` turn the wheel into a horizontal scroll. A press
    /// without scrolling still does what the button did.
    ///
    /// # Errors
    /// See [`PointerError`].
    pub fn set_wheel_hold(
        &self,
        mouse: MouseId,
        button: HoldButton,
        on: bool,
    ) -> Result<PointerPanel, PointerError> {
        self.write_config(mouse, true, move |config, key| {
            config.edit_device(key, |device| device.set_wheel_hold(button.button_id(), on));
        })
    }
}

impl Bridge {
    pub(crate) fn agent(&self) -> Result<AgentClient, PointerError> {
        self.saver.link.client().ok_or(PointerError::NotConnected)
    }

    pub(crate) fn pointer_target(
        &self,
        mouse: MouseId,
        config: &Config,
    ) -> Result<Target, PointerError> {
        let inventory = lock(&self.inventory);
        super::target(&inventory, mouse, config).ok_or(PointerError::NotFound)
    }

    /// Write an on-mouse setting, save what the mouse kept, and read the
    /// panel back. Nothing is saved when the write fails.
    fn write_device<T, F>(
        &self,
        mouse: MouseId,
        write: impl FnOnce(AgentClient, Target) -> F,
        save: impl Fn(&mut Config, &ConfigKey, &T),
    ) -> Result<PointerPanel, PointerError>
    where
        F: Future<Output = Result<T, PointerError>>,
    {
        let target = self.pointer_target(mouse, &config::read()?)?;
        if !target.online {
            return Err(PointerError::Asleep);
        }
        let client = self.agent()?;
        let key = target.key.clone();
        let kept = self.runtime.block_on(write(client, target))?;
        if let Some(key) = key {
            self.saver.edit(|config| save(config, &key, &kept))?;
        }
        self.pointer_panel(mouse)
    }

    /// Save a config-held setting and read the panel back. `applies` waits
    /// for the agent to reload the config first, for settings it applies.
    fn write_config(
        &self,
        mouse: MouseId,
        applies: bool,
        change: impl Fn(&mut Config, &ConfigKey),
    ) -> Result<PointerPanel, PointerError> {
        let target = self.pointer_target(mouse, &config::read()?)?;
        let Some(key) = target.key else {
            return Err(PointerError::no_identity());
        };
        let edit = |config: &mut Config| change(config, &key);
        if applies {
            self.saver.edit_and_wait(edit)?;
        } else {
            self.saver.edit(edit)?;
        }
        self.pointer_panel(mouse)
    }
}
