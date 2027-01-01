//! The button-mapping calls Swift makes. Each saves through the shared config
//! and waits for the agent to reload it, so Swift calls them off the main
//! thread.

use openlogi_core::app::AppProfileKey;
use openlogi_core::config::{Config, ConfigError, ConfigKey};

use super::{
    ActionChoice, BindingSlot, BindingsPanel, EditRefused, MouseControl, action_for, catalog,
    defaults_to_save, fill_missing_defaults, panel, reset, set_action, set_gesture_mode, shortcut,
};
use crate::devices::MouseId;
use crate::{Bridge, config, lock, pointer};

/// Why a mapping call failed.
#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum BindingError {
    #[error("The agent doesn't list this mouse.")]
    NotFound,
    #[error("The mouse hasn't reported an identity to save its buttons under yet.")]
    NoIdentity,
    #[error("That action isn't available.")]
    UnknownAction,
    #[error("App profiles hold one action per button, so holds and gestures stay in All Apps.")]
    OnlyTapInApps,
    #[error("This button can't do that.")]
    NoSuchSlot,
    #[error("The button settings couldn't be saved: {message}")]
    Config { message: String },
}

impl From<ConfigError> for BindingError {
    fn from(error: ConfigError) -> Self {
        Self::Config {
            message: error.to_string(),
        }
    }
}

impl From<EditRefused> for BindingError {
    fn from(refused: EditRefused) -> Self {
        match refused {
            EditRefused::OnlyTapInApps => Self::OnlyTapInApps,
            EditRefused::NoSuchSlot => Self::NoSuchSlot,
        }
    }
}

#[uniffi::export]
impl Bridge {
    /// Every action the picker offers, in catalog order.
    #[must_use]
    pub fn action_catalog(&self) -> Vec<ActionChoice> {
        catalog()
    }

    /// The action a recorded shortcut such as "Cmd+Shift+K" runs, or `None`
    /// when it isn't one the agent can send.
    #[must_use]
    pub fn shortcut_action(&self, keys: &str) -> Option<ActionChoice> {
        shortcut(keys)
    }

    /// `mouse`'s controls, in all apps (`app` is `None`) or in one app's
    /// profile. The first read of an awake, identified mouse writes MXBar's
    /// defaults for any control that has none stored, so the agent never falls
    /// back to upstream's (such as the Actions Ring). Another mouse's panel
    /// shows the same defaults without saving them.
    ///
    /// # Errors
    /// See [`BindingError`].
    pub fn bindings_panel(
        &self,
        mouse: MouseId,
        app: Option<String>,
    ) -> Result<BindingsPanel, BindingError> {
        let mut config = config::read()?;
        let (target, key) = self.binding_target(mouse, &config)?;
        let missing = defaults_to_save(&mut config, &target, &key, mouse);
        if !missing.is_empty() {
            // Against the config as it's saved, which may hold a binding
            // stored since the read above.
            let targets = [(mouse, key.clone())];
            config = self.saver.edit_and_wait(|config| {
                fill_missing_defaults(config, &targets);
            })?;
        }
        Ok(panel(&config, &key, mouse, app))
    }

    /// Set one action of `control`.
    ///
    /// # Errors
    /// See [`BindingError`]; nothing is saved on an error.
    pub fn set_binding_action(
        &self,
        mouse: MouseId,
        app: Option<String>,
        control: MouseControl,
        slot: BindingSlot,
        action: &str,
    ) -> Result<BindingsPanel, BindingError> {
        let action = action_for(action).ok_or(BindingError::UnknownAction)?;
        self.edit_bindings(mouse, app, |config, key, app| {
            set_action(config, key, app, control, slot, action.clone())
        })
    }

    /// Make the thumb wheel scroll the other way (`reversed`) or the usual
    /// way, in all apps or in `app`'s profile, by swapping its two actions.
    ///
    /// # Errors
    /// See [`BindingError`]; nothing is saved on an error.
    pub fn set_thumb_wheel_reversed(
        &self,
        mouse: MouseId,
        app: Option<String>,
        reversed: bool,
    ) -> Result<BindingsPanel, BindingError> {
        self.edit_bindings(mouse, app, |config, key, app| {
            crate::thumb_wheel::set_reversed(config, key, app, reversed);
            Ok(())
        })
    }

    /// Turn hold-and-swipe on or off for `control`, in all apps.
    ///
    /// # Errors
    /// See [`BindingError`].
    pub fn set_gesture_mode(
        &self,
        mouse: MouseId,
        control: MouseControl,
        on: bool,
    ) -> Result<BindingsPanel, BindingError> {
        self.edit_bindings(mouse, None, |config, key, _| {
            set_gesture_mode(config, key, control, on)
        })
    }

    /// Put `control` back to MXBar's default, or in an app profile, back to
    /// following all apps.
    ///
    /// # Errors
    /// See [`BindingError`].
    pub fn reset_control(
        &self,
        mouse: MouseId,
        app: Option<String>,
        control: MouseControl,
    ) -> Result<BindingsPanel, BindingError> {
        self.edit_bindings(mouse, app, |config, key, app| {
            reset(config, key, app, control);
            Ok(())
        })
    }

    /// Delete `app`'s whole profile on `mouse`.
    ///
    /// # Errors
    /// See [`BindingError`].
    pub fn remove_app_profile(
        &self,
        mouse: MouseId,
        app: &str,
    ) -> Result<BindingsPanel, BindingError> {
        self.edit_bindings(mouse, None, |config, key, _| {
            config.edit_device(key, |device| {
                device.per_app_bindings.remove(&AppProfileKey::new(app));
            });
            Ok(())
        })
    }
}

impl Bridge {
    /// `mouse` and the key its buttons are saved under.
    fn binding_target(
        &self,
        mouse: MouseId,
        config: &Config,
    ) -> Result<(pointer::Target, ConfigKey), BindingError> {
        let inventory = lock(&self.inventory);
        let target = pointer::target(&inventory, mouse, config).ok_or(BindingError::NotFound)?;
        let key = target.key.clone().ok_or(BindingError::NoIdentity)?;
        Ok((target, key))
    }

    /// Check `change` against the config as it is, save it, wait for the
    /// agent to reload, and read the panel back.
    fn edit_bindings(
        &self,
        mouse: MouseId,
        app: Option<String>,
        change: impl Fn(&mut Config, &ConfigKey, Option<&str>) -> Result<(), EditRefused>,
    ) -> Result<BindingsPanel, BindingError> {
        let mut current = config::read()?;
        let (target, key) = self.binding_target(mouse, &current)?;
        // Refusals depend only on the control and slot, so a dry run on the
        // current config decides them before anything is written.
        change(&mut current, &key, app.as_deref())?;
        let mut saved = self.saver.edit_and_wait(|config| {
            // Checked above; a refusal can't appear between the two.
            let _ = change(config, &key, app.as_deref());
        })?;
        // For show only: an edit saves nothing but itself.
        defaults_to_save(&mut saved, &target, &key, mouse);
        Ok(panel(&saved, &key, mouse, app))
    }
}
