//! MXBar's writes to the shared OpenLogi `config.toml`.
//!
//! Every change goes through `openlogi-core`'s own types and its
//! conflict-checked [`ConfigFile`], then the agent is told about the save with
//! `reload_saved_config_with_verdict`, the same path upstream's GUI uses.
//! Swift never reads or writes the file.

use std::sync::{Arc, Mutex, PoisonError};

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

    fn client(&self) -> Option<AgentClient> {
        self.slot().clone()
    }

    fn slot(&self) -> std::sync::MutexGuard<'_, Option<AgentClient>> {
        // Only ever replaced whole, so a panic can't leave it half-written.
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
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
