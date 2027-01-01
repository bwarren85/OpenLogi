//! The panel's operations, exported to Swift on [`Bridge`]. Each one holds
//! the camera, writes, reads back what the camera took, and saves that, so
//! the saved settings are always what the camera has.
//!
//! The calls block on USB and file I/O: Swift calls them off the main actor.

use std::num::NonZeroU32;

use openlogi_camera::{Camera, CameraState, ControlError};
use openlogi_core::config::{CameraStreamMode, Config, ConfigError, ConfigKey};

use super::hardware::{self, WriteError};
use super::{
    Auto, BUILTINS, CameraPanel, Control, ControlValue, Fov, Plan, PreviewMode, Profile, SlowLink,
    builtin, panel_rows, snapshot,
};
use crate::Bridge;
use crate::config;

/// Why a camera operation failed. The message is shown to the user.
#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum CameraError {
    #[error("The MX Brio isn't connected.")]
    NotConnected,
    #[error("The camera didn't take the change: {message}")]
    Camera { message: String },
    #[error("Couldn't save the camera settings: {message}")]
    Config { message: String },
    #[error("A profile needs a name.")]
    EmptyName,
    #[error("That name belongs to a built-in profile.")]
    ReservedName,
    #[error("There's no saved profile called “{name}”.")]
    UnknownProfile { name: String },
    #[error("That preview mode isn't valid.")]
    InvalidPreviewMode,
    #[error("There's already a profile called “{name}”.")]
    NameTaken { name: String },
}

impl From<ControlError> for CameraError {
    fn from(error: ControlError) -> Self {
        Self::Camera {
            message: error.to_string(),
        }
    }
}

impl From<WriteError> for CameraError {
    fn from(error: WriteError) -> Self {
        Self::Camera {
            message: error.to_string(),
        }
    }
}

impl From<ConfigError> for CameraError {
    fn from(error: ConfigError) -> Self {
        Self::Config {
            message: error.to_string(),
        }
    }
}

/// What a change does to the highlighted profile.
enum Selection {
    /// A profile was applied: it becomes the active one.
    Applied(String),
    /// A setting was changed by hand: a saved active profile takes the change,
    /// a built-in one stops being active (it no longer describes the camera).
    Edited,
}

#[uniffi::export]
impl Bridge {
    /// The camera panel as the Brio stands now.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn camera_panel(&self) -> Result<CameraPanel, CameraError> {
        let camera = self.connected_brio()?;
        let _camera = hardware::hold();
        let state = hardware::read_state(&camera)?;
        let fov = hardware::read_fov();
        Ok(panel(&camera, &config::read()?, &state, fov))
    }

    /// Set controls while a slider or a framing gesture is moving, without
    /// saving. Follow with [`Self::commit_control`] when it's let go.
    ///
    /// Every write seizes the camera's USB device, which can cost the stream
    /// a frame, so the values go in one batch: one seize however many there
    /// are (pan and tilt from a drag, say).
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn preview_controls(&self, values: Vec<ControlValue>) -> Result<(), CameraError> {
        let camera = self.connected_brio()?;
        let _camera = hardware::hold();
        let values: Vec<_> = values
            .into_iter()
            .map(|value| (value.control.to_camera(), value.value))
            .collect();
        openlogi_camera::apply_settings(&camera.unique_id, &[], &values)?;
        Ok(())
    }

    /// Set a control and save it.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn commit_control(&self, control: Control, value: i32) -> Result<CameraPanel, CameraError> {
        self.write(Plan {
            values: vec![(control.to_camera(), value)],
            ..Plan::default()
        })
    }

    /// Turn an automatic mode on or off and save it.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn set_auto(&self, mode: Auto, on: bool) -> Result<CameraPanel, CameraError> {
        self.write(Plan {
            autos: vec![(mode.to_camera(), on)],
            ..Plan::default()
        })
    }

    /// Set the field of view and save it.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn set_fov(&self, fov: Fov) -> Result<CameraPanel, CameraError> {
        self.write(Plan {
            fov: Some(fov),
            ..Plan::default()
        })
    }

    /// Apply a built-in or saved profile and make it the active one.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn apply_profile(&self, id: String) -> Result<CameraPanel, CameraError> {
        let camera = self.connected_brio()?;
        let _camera = hardware::hold();
        let state = hardware::read_state(&camera)?;
        let plan = if let Some(profile) = builtin(&id) {
            Plan::builtin(profile, &state)
        } else {
            let saved = config::read()?
                .device(&config_key(&camera))
                .camera_profiles
                .get(&id)
                .cloned()
                .ok_or_else(|| CameraError::UnknownProfile { name: id.clone() })?;
            Plan::saved(&saved, &state)
        };
        self.write_held(&camera, &state, plan, &Selection::Applied(id))
    }

    /// Save the camera's current settings as a profile called `name`,
    /// replacing one of that name, and make it the active one.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn save_profile(&self, name: &str) -> Result<CameraPanel, CameraError> {
        let name = profile_name(name)?;
        let camera = self.connected_brio()?;
        let _camera = hardware::hold();
        let state = hardware::read_state(&camera)?;
        let fov = hardware::read_fov();
        let current = snapshot(&state, fov);
        let key = config_key(&camera);
        let config = self.saver.edit(|config| {
            config.edit_device(&key, |device| {
                device.camera_profiles.insert(name.clone(), current.clone());
                device.camera_profile = Some(name.clone());
            });
        })?;
        Ok(panel(&camera, &config, &state, fov))
    }

    /// Rename a saved profile.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn rename_profile(&self, from: &str, to: &str) -> Result<CameraPanel, CameraError> {
        let to = profile_name(to)?;
        let camera = self.connected_brio()?;
        let key = config_key(&camera);
        let current = config::read()?;
        let profiles = &current.device(&key).camera_profiles;
        if let Some(refusal) = rename_refusal(profiles.keys(), from, &to) {
            return Err(refusal);
        }
        let config = self.saver.edit(|config| {
            config.edit_device(&key, |device| {
                let Some(saved) = device.camera_profiles.get(from).cloned() else {
                    return;
                };
                let was_active = device.camera_profile.as_deref() == Some(from);
                device.delete_camera_profile(from);
                device.camera_profiles.insert(to.clone(), saved);
                if was_active {
                    device.camera_profile = Some(to.clone());
                }
            });
        })?;
        panel_after_config(&camera, &config)
    }

    /// Delete a saved profile. The camera keeps its settings.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn delete_profile(&self, name: &str) -> Result<CameraPanel, CameraError> {
        let camera = self.connected_brio()?;
        let key = config_key(&camera);
        let config = self.saver.edit(|config| {
            // Also clears the active profile when it's this one.
            config.edit_device(&key, |device| device.delete_camera_profile(name));
        })?;
        panel_after_config(&camera, &config)
    }

    /// Remember the preview's frame size and rate. Nothing is written to the
    /// camera: the preview asks for this mode when it opens.
    ///
    /// # Errors
    /// See [`CameraError`].
    pub fn set_preview_mode(&self, mode: PreviewMode) -> Result<(), CameraError> {
        let camera = self.connected_brio()?;
        let mode = CameraStreamMode {
            width: NonZeroU32::new(mode.width).ok_or(CameraError::InvalidPreviewMode)?,
            height: NonZeroU32::new(mode.height).ok_or(CameraError::InvalidPreviewMode)?,
            fps: NonZeroU32::new(mode.fps).ok_or(CameraError::InvalidPreviewMode)?,
        };
        let key = config_key(&camera);
        self.saver.edit(|config| {
            config.edit_device(&key, |device| device.camera_stream_mode = Some(mode));
        })?;
        Ok(())
    }
}

impl Bridge {
    fn connected_brio(&self) -> Result<Camera, CameraError> {
        self.brio().ok_or(CameraError::NotConnected)
    }

    /// Write a change made by hand and save it.
    fn write(&self, plan: Plan) -> Result<CameraPanel, CameraError> {
        let camera = self.connected_brio()?;
        let _camera = hardware::hold();
        let state = hardware::read_state(&camera)?;
        self.write_held(&camera, &state, plan, &Selection::Edited)
    }

    /// Write `plan` with HDR off, read back what the camera took, and save
    /// it. The caller holds the camera.
    fn write_held(
        &self,
        camera: &Camera,
        before: &CameraState,
        plan: Plan,
        selection: &Selection,
    ) -> Result<CameraPanel, CameraError> {
        let written = hardware::apply(camera, &plan.with_hdr_off(before));
        // Save what the camera has even after a partial failure, so the saved
        // settings never claim a write that didn't land.
        let state = hardware::read_state(camera)?;
        let fov = hardware::read_fov();
        let current = snapshot(&state, fov);
        let key = config_key(camera);
        let failed = written.is_err();
        let config = self.saver.edit(|config| {
            config.edit_device(&key, |device| {
                device.camera_controls = Some(current.clone());
                match selection {
                    Selection::Applied(_) if failed => device.camera_profile = None,
                    Selection::Applied(id) => device.camera_profile = Some(id.clone()),
                    Selection::Edited => match device.camera_profile.clone() {
                        Some(active) if device.camera_profiles.contains_key(&active) => {
                            device.camera_profiles.insert(active, current.clone());
                        }
                        Some(_) => device.camera_profile = None,
                        None => {}
                    },
                }
            });
        })?;
        written?;
        Ok(panel(camera, &config, &state, fov))
    }
}

/// The panel after a change that touched only the config.
fn panel_after_config(camera: &Camera, config: &Config) -> Result<CameraPanel, CameraError> {
    let _camera = hardware::hold();
    let state = hardware::read_state(camera)?;
    Ok(panel(camera, config, &state, hardware::read_fov()))
}

/// Write the saved settings, with HDR off, to a Brio that has just appeared.
/// Nothing is saved. Returns whether everything landed.
pub(crate) fn reapply(camera: &Camera) -> bool {
    let Ok(config) = config::read() else {
        return false;
    };
    let _camera = hardware::hold();
    let Ok(state) = hardware::read_state(camera) else {
        return false;
    };
    let plan = config
        .device(&config_key(camera))
        .camera_controls
        .as_ref()
        .map_or_else(Plan::default, |saved| Plan::saved(saved, &state))
        .with_hdr_off(&state);
    hardware::apply(camera, &plan).is_ok()
}

/// The config entry `camera`'s settings are saved under.
fn config_key(camera: &Camera) -> ConfigKey {
    ConfigKey::legacy_model(camera.config_key())
}

fn panel(camera: &Camera, config: &Config, state: &CameraState, fov: Option<Fov>) -> CameraPanel {
    let saved = config.device(&config_key(camera));
    let (controls, autos) = panel_rows(state);
    let profiles = BUILTINS
        .iter()
        .map(|profile| Profile {
            id: profile.id.to_owned(),
            builtin: true,
        })
        .chain(
            saved
                .camera_profiles
                .keys()
                .cloned()
                .map(|id| Profile { id, builtin: false }),
        )
        .collect();
    CameraPanel {
        controls,
        autos,
        fov,
        profiles,
        active_profile: saved.camera_profile.clone(),
        preview_mode: saved.camera_stream_mode.map(|mode| PreviewMode {
            width: mode.width.get(),
            height: mode.height.get(),
            fps: mode.fps.get(),
        }),
        slow_link: openlogi_camera::usb_link(&camera.unique_id).and_then(|link| {
            link.faster_available().map(|capable| SlowLink {
                speed: link.speed.to_string(),
                capable: capable.to_string(),
            })
        }),
    }
}

/// A trimmed, non-empty profile name that can't be confused with a built-in
/// profile.
fn profile_name(name: &str) -> Result<String, CameraError> {
    let name = name.trim();
    if name.is_empty() {
        return Err(CameraError::EmptyName);
    }
    let as_id = name.to_lowercase().replace(' ', "_");
    if builtin(&as_id).is_some() {
        return Err(CameraError::ReservedName);
    }
    Ok(name.to_owned())
}

/// Why the saved profile `from` can't be renamed to `to`, given the saved
/// profiles' names. `None` if it can.
fn rename_refusal(
    existing: impl Iterator<Item = impl AsRef<str>>,
    from: &str,
    to: &str,
) -> Option<CameraError> {
    let (mut found, mut taken) = (false, false);
    for name in existing {
        found |= name.as_ref() == from;
        taken |= name.as_ref() == to;
    }
    if !found {
        Some(CameraError::UnknownProfile {
            name: from.to_owned(),
        })
    } else if taken && to != from {
        Some(CameraError::NameTaken {
            name: to.to_owned(),
        })
    } else {
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profile_names_are_trimmed_and_kept_apart_from_built_ins() {
        assert_eq!(profile_name("  Desk  ").expect("valid"), "Desk");
        assert!(matches!(profile_name("   "), Err(CameraError::EmptyName)));
        assert!(matches!(
            profile_name("Video call"),
            Err(CameraError::ReservedName)
        ));
        assert!(matches!(
            profile_name("default"),
            Err(CameraError::ReservedName)
        ));
    }

    #[test]
    fn renaming_onto_another_profile_is_refused() {
        let existing = ["Desk", "Night"];
        assert!(matches!(
            rename_refusal(existing.iter(), "Desk", "Night"),
            Some(CameraError::NameTaken { name }) if name == "Night"
        ));
    }

    #[test]
    fn renaming_to_the_same_name_is_allowed() {
        let existing = ["Desk", "Night"];
        assert!(rename_refusal(existing.iter(), "Desk", "Desk").is_none());
        assert!(rename_refusal(existing.iter(), "Desk", "Day").is_none());
    }

    #[test]
    fn renaming_a_missing_profile_is_refused() {
        let existing = ["Desk"];
        assert!(matches!(
            rename_refusal(existing.iter(), "Night", "Day"),
            Some(CameraError::UnknownProfile { name }) if name == "Night"
        ));
    }
}
