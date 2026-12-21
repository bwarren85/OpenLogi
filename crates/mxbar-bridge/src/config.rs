//! MXBar's writes to the shared OpenLogi `config.toml`.
//!
//! Every change goes through `openlogi-core`'s own types and its
//! conflict-checked [`ConfigFile`], then the agent is told about the save with
//! `reload_saved_config_with_verdict`, the same path upstream's GUI uses.
//! Swift never reads or writes the file.

use std::sync::{Arc, Mutex, MutexGuard};

use openlogi_core::config::{Config, ConfigError, ConfigFile, ConfigRevision};
use openlogi_ipc::{AgentClient, SavedConfig};
use tarpc::context;
use tokio::runtime::Handle;

/// How many times a save that lost a race with another writer is retried on a
/// fresh load before giving up.
const SAVE_ATTEMPTS: usize = 2;

/// Read the config as it is on disk now (the defaults if there is no file).
///
/// # Errors
/// The config couldn't be found, read or parsed.
pub(crate) fn read() -> Result<Config, ConfigError> {
    ConfigFile::load_or_default().map(|(config, _)| config)
}

/// The agent connection, when there is one, shared between the observe loop
/// that owns it and the code that saves the config.
#[derive(Clone, Default)]
pub(crate) struct AgentLink(Arc<Mutex<Option<AgentClient>>>);

impl AgentLink {
    pub(crate) fn connected(&self, client: AgentClient) {
        *self.slot() = Some(client);
    }

    pub(crate) fn disconnected(&self) {
        *self.slot() = None;
    }

    pub(crate) fn client(&self) -> Option<AgentClient> {
        self.slot().clone()
    }

    fn slot(&self) -> MutexGuard<'_, Option<AgentClient>> {
        crate::lock(&self.0)
    }
}

/// Saves config changes and tells the agent about them.
#[derive(Clone)]
pub(crate) struct Saver {
    pub(crate) link: AgentLink,
    pub(crate) runtime: Handle,
}

impl Saver {
    /// Apply `change` to a fresh load of the config and save it, then have
    /// the agent reload it. A save that races another writer is retried on a
    /// fresh load. When the agent isn't connected it reads the file itself
    /// when it next starts, so nothing is lost.
    ///
    /// Returns the config as saved.
    ///
    /// # Errors
    /// The config couldn't be loaded or saved.
    pub(crate) fn edit(&self, change: impl Fn(&mut Config)) -> Result<Config, ConfigError> {
        let (config, revision) = save(change)?;
        if let Some(client) = self.link.client() {
            self.runtime.spawn(async move {
                let saved = SavedConfig {
                    revision,
                    chosen: Vec::new(),
                };
                // The verdict only matters to a GUI that shows the config's
                // contents; MXBar re-reads the file whenever it needs it.
                let _ = client
                    .reload_saved_config_with_verdict(context::current(), saved)
                    .await;
            });
        }
        Ok(config)
    }

    /// [`Self::edit`], but wait until the agent has reloaded the saved
    /// config, so what it applies from it can be read back. Called from
    /// outside the runtime.
    ///
    /// # Errors
    /// The config couldn't be loaded or saved.
    pub(crate) fn edit_and_wait(
        &self,
        change: impl Fn(&mut Config),
    ) -> Result<Config, ConfigError> {
        let (config, revision) = save(change)?;
        if let Some(client) = self.link.client() {
            let saved = SavedConfig {
                revision,
                chosen: Vec::new(),
            };
            // As in `edit`, the verdict isn't needed: the reload has happened
            // once the agent answers.
            let _ = self
                .runtime
                .block_on(client.reload_saved_config_with_verdict(context::current(), saved));
        }
        Ok(config)
    }
}

/// MXBar is the agent's menu bar presence, so the agent's own item stays off
/// (upstream shows it by default). Returns whether that was a change.
fn hide_agent_menu_bar_item(config: &mut Config) -> bool {
    let changed = config.app_settings.show_in_menu_bar;
    config.app_settings.show_in_menu_bar = false;
    changed
}

/// Save the agent's own menu bar item as off if the config has it on (as a
/// config that doesn't exist yet does). Returns the revision to have the
/// agent reload, or `None` when there was nothing to change.
fn save_agent_menu_bar_item_off() -> Result<Option<ConfigRevision>, ConfigError> {
    if !read()?.app_settings.show_in_menu_bar {
        return Ok(None);
    }
    save(|config| {
        hide_agent_menu_bar_item(config);
    })
    .map(|(_, revision)| Some(revision))
}

/// Turn the agent's own menu bar item off before the agent first runs. On a
/// new config the agent would otherwise draw it until MXBar connects, and
/// macOS 27 then ties MXBar's menu bar switch to the agent's icon
/// (`docs/plans/phase-5.md`). [`crate::Bridge::new`] calls this, and the app
/// creates the bridge before it registers the agent.
///
/// # Errors
/// The config couldn't be loaded or saved.
pub(crate) fn hide_agent_menu_bar_item_before_start() -> Result<(), ConfigError> {
    save_agent_menu_bar_item_off().map(|_| ())
}

/// Turn the agent's own menu bar item off if it's on, and have the agent
/// reload so it disappears now. Run on every connect, so a reset or
/// hand-edited config can't bring it back.
///
/// # Errors
/// The config couldn't be loaded or saved.
pub(crate) async fn keep_agent_out_of_menu_bar(client: &AgentClient) -> Result<(), ConfigError> {
    let saved = tokio::task::spawn_blocking(save_agent_menu_bar_item_off)
        .await
        .unwrap_or(Ok(None))?;
    let Some(revision) = saved else {
        return Ok(());
    };
    let saved = SavedConfig {
        revision,
        chosen: Vec::new(),
    };
    // As in `Saver::edit`, the verdict isn't needed.
    let _ = client
        .reload_saved_config_with_verdict(context::current(), saved)
        .await;
    Ok(())
}

fn save(change: impl Fn(&mut Config)) -> Result<(Config, ConfigRevision), ConfigError> {
    let mut attempt = 1;
    loop {
        let (mut config, mut file) = ConfigFile::load_or_default()?;
        change(&mut config);
        match file.save(&config) {
            Ok(()) => return Ok((config, file.revision())),
            Err(ConfigError::Conflict { .. }) if attempt < SAVE_ATTEMPTS => attempt += 1,
            Err(error) => return Err(error),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_agents_own_menu_bar_item_is_turned_off() {
        let mut config = Config::default();
        assert!(
            config.app_settings.show_in_menu_bar,
            "upstream shows it by default"
        );
        assert!(hide_agent_menu_bar_item(&mut config), "a change to save");
        assert!(!config.app_settings.show_in_menu_bar);
        assert!(
            !hide_agent_menu_bar_item(&mut config),
            "nothing to save once it's off"
        );
    }
}
