//! The Rust side of MXBar: connects to the unchanged OpenLogi agent as its GUI
//! client, and pushes the state of MXBar's three devices to Swift through
//! [`BridgeListener`] callbacks.
//!
//! The agent socket follows `OPENLOGI_PROFILE`: `dev` meets the mock agent,
//! unset meets the installed agent.

mod app_scroll;
mod art;
mod bindings;
mod camera;
mod config;
mod devices;
mod health;
mod pointer;
mod thumb_wheel;
pub mod uvc;

use std::collections::HashMap;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use backon::{BackoffBuilder, ExponentialBackoff, ExponentialBuilder};
use openlogi_camera::Camera;
use openlogi_core::device::DeviceInventory;
use openlogi_ipc::client::{ConnectError, Observer, ProtocolSkew, connect_as};
use openlogi_ipc::{AgentClient, ClientKind};
use tarpc::context;
use tokio::runtime::Runtime;
use tokio::task::JoinHandle;

pub use app_scroll::{AppScroll, NormalScroll, WheelMode, WheelState};
pub use art::{ArtDevice, ArtError, ControlMarker, MouseArt};
pub use bindings::{
    ActionChoice, BindingError, BindingSlot, BindingsPanel, ControlBinding, ControlState,
    Direction, DirectionAction, MouseControl,
};
pub use camera::{
    Auto, AutoInfo, CameraError, CameraPanel, Control, ControlInfo, ControlValue, Fov, PreviewMode,
    Profile, SlowLink,
};
pub use devices::{Battery, Brio, ChargeLevel, Mice, Mouse, MouseId, PowerState, Transport};
pub use health::AgentPermissions;
pub use pointer::{
    DpiSetting, ForceSetting, HoldButton, PointerError, PointerPanel, ReportRateSetting,
    ScrollSetting, SmartShiftSetting, WheelHoldSetting, speed_multiplier, thumb_wheel_multiplier,
};

uniffi::setup_scaffolding!();

/// How often the camera list is checked for the Brio coming and going.
const CAMERA_POLL: Duration = Duration::from_secs(2);

/// The longest wait between attempts to reach the agent.
const MAX_RECONNECT_DELAY: Duration = Duration::from_secs(10);

/// Where the link to the agent stands.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Enum)]
pub enum ConnectionState {
    /// Trying to reach the agent.
    Connecting,
    /// Connected and observing.
    Connected,
    /// Nothing answers on the agent's socket: it isn't running.
    AgentNotRunning,
    /// The agent speaks an older protocol than this build of MXBar.
    AgentOutdated,
    /// The agent speaks a newer protocol: MXBar needs rebuilding against it.
    AppOutdated,
    /// Anything else, with the error for display.
    Failed { message: String },
}

/// What Swift implements to receive the bridge's updates. Called from a
/// background thread; hop to the main actor before touching UI state.
#[uniffi::export(with_foreign)]
pub trait BridgeListener: Send + Sync {
    fn on_connection(&self, state: ConnectionState);
    /// The mice as of the agent's latest snapshot. Sent only when they change.
    fn on_mice(&self, mice: Mice);
    /// The Brio appearing (`Some`) or going away (`None`). Sent only on change,
    /// after the saved camera settings have been written to a Brio that
    /// appeared.
    fn on_brio(&self, brio: Option<Brio>);
    /// The saved camera settings were written to the Brio again after the
    /// first attempt failed: re-read the camera panel.
    fn on_camera_reapplied(&self);
    /// What the agent is allowed to do. Sent on each connection's first
    /// snapshot and whenever it changes.
    fn on_permissions(&self, permissions: AgentPermissions);
}

/// The bridge's handle, owned by the app for its lifetime.
#[derive(uniffi::Object)]
pub struct Bridge {
    runtime: Runtime,
    tasks: Mutex<Vec<JoinHandle<()>>>,
    saver: config::Saver,
    /// The connected Brio, as the latest camera scan found it.
    brio: Arc<Mutex<Option<Camera>>>,
    /// The agent's latest inventory, for finding the mice.
    inventory: Arc<Mutex<Vec<DeviceInventory>>>,
    /// Each mouse's on-mouse settings as last read this session, shown while
    /// it's asleep.
    pointer_reads: Mutex<HashMap<MouseId, pointer::DeviceReads>>,
}

/// Failure to set the bridge up.
#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum BridgeError {
    #[error("could not start the bridge runtime: {message}")]
    Runtime { message: String },
}

#[uniffi::export]
impl Bridge {
    /// Create the bridge. Nothing connects until [`Bridge::start`]. Create it
    /// before registering the agent: it writes the setting that keeps the
    /// agent's own menu bar item from showing on the agent's first run.
    ///
    /// # Errors
    ///
    /// [`BridgeError::Runtime`] when the async runtime cannot start.
    #[uniffi::constructor]
    pub fn new() -> Result<Arc<Self>, BridgeError> {
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .thread_name("mxbar-bridge")
            .enable_all()
            .build()
            .map_err(|e| BridgeError::Runtime {
                message: e.to_string(),
            })?;
        // Best effort, like the same change on every connect.
        let _ = config::hide_agent_menu_bar_item_before_start();
        let saver = config::Saver {
            link: config::AgentLink::default(),
            runtime: runtime.handle().clone(),
        };
        Ok(Arc::new(Self {
            runtime,
            tasks: Mutex::new(Vec::new()),
            saver,
            brio: Arc::new(Mutex::new(None)),
            inventory: Arc::new(Mutex::new(Vec::new())),
            pointer_reads: Mutex::new(HashMap::new()),
        }))
    }

    /// Start observing the agent and the camera, reporting to `listener`.
    /// Starting again replaces the previous listener.
    pub fn start(&self, listener: Arc<dyn BridgeListener>) {
        self.stop();
        let agent = self.runtime.spawn(observe_agent(
            listener.clone(),
            self.saver.link.clone(),
            Arc::clone(&self.inventory),
        ));
        let camera = self
            .runtime
            .spawn(watch_brio(listener, Arc::clone(&self.brio)));
        self.tasks().extend([agent, camera]);
    }

    /// Stop observing. The listener gets no further calls.
    pub fn stop(&self) {
        for task in self.tasks().drain(..) {
            task.abort();
        }
    }

    /// Ask the agent to show macOS's Accessibility prompt for itself. Does
    /// nothing while disconnected.
    pub fn request_accessibility_prompt(&self) {
        if let Some(client) = self.saver.link.client() {
            self.runtime.spawn(async move {
                // The next snapshot says whether it was granted.
                let _ = client
                    .request_accessibility_prompt(context::current())
                    .await;
            });
        }
    }
}

impl Bridge {
    fn tasks(&self) -> MutexGuard<'_, Vec<JoinHandle<()>>> {
        lock(&self.tasks)
    }

    fn brio(&self) -> Option<Camera> {
        lock(&self.brio).clone()
    }
}

/// Lock a mutex, ignoring poisoning. For data a panic can't leave
/// half-updated: a slot only ever replaced whole, a list of task handles, or
/// no data at all.
fn lock<T>(slot: &Mutex<T>) -> MutexGuard<'_, T> {
    slot.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Drop for Bridge {
    fn drop(&mut self) {
        self.stop();
    }
}

/// Retry delays for reaching the agent: quick at first, then every 10 s.
fn reconnect_backoff() -> ExponentialBackoff {
    ExponentialBuilder::default()
        .with_min_delay(Duration::from_millis(250))
        .with_max_delay(MAX_RECONNECT_DELAY)
        .without_max_times()
        .build()
}

/// Connect, observe until the connection drops, and repeat, forever.
async fn observe_agent(
    listener: Arc<dyn BridgeListener>,
    link: config::AgentLink,
    inventory: Arc<Mutex<Vec<DeviceInventory>>>,
) {
    let mut backoff = reconnect_backoff();
    loop {
        listener.on_connection(ConnectionState::Connecting);
        match connect_as(ClientKind::Gui).await {
            Ok(client) => {
                backoff = reconnect_backoff();
                listener.on_connection(ConnectionState::Connected);
                link.connected(client.clone());
                // Best effort: if the config can't be written the agent's
                // item just stays as it was.
                let _ = config::keep_agent_out_of_menu_bar(&client).await;
                report_mice(client, listener.as_ref(), &inventory).await;
                link.disconnected();
                lock(&inventory).clear();
            }
            Err(error) => listener.on_connection(connection_state(&error)),
        }
        let delay = backoff.next().unwrap_or(MAX_RECONNECT_DELAY);
        tokio::time::sleep(delay).await;
    }
}

/// Report the mice and the agent's permissions whenever they change, until the
/// connection drops.
async fn report_mice(
    client: AgentClient,
    listener: &dyn BridgeListener,
    inventory: &Mutex<Vec<DeviceInventory>>,
) {
    let mut observer = Observer::state(client);
    let mut last: Option<Mice> = None;
    let mut last_permissions: Option<AgentPermissions> = None;
    // `next` errs once the connection is gone.
    while let Ok(answer) = observer.next().await {
        let Some(observation) = answer else { continue };
        // Before the mice, so a missing permission is known by the time an
        // empty list arrives.
        let status = &observation.snapshot.status;
        let permissions = health::permissions(
            status.input_monitoring_granted,
            status.accessibility_granted,
            status.hid_open_failures,
        );
        if last_permissions != Some(permissions) {
            listener.on_permissions(permissions);
            last_permissions = Some(permissions);
        }
        let mice = devices::mice(&observation.snapshot.inventory);
        lock(inventory).clone_from(&observation.snapshot.inventory);
        if last.as_ref() != Some(&mice) {
            listener.on_mice(mice.clone());
            last = Some(mice);
        }
    }
}

fn connection_state(error: &ConnectError) -> ConnectionState {
    match error {
        ConnectError::Endpoint(_) | ConnectError::Timeout => ConnectionState::AgentNotRunning,
        ConnectError::Skew(ProtocolSkew::AgentOlder { .. }) => ConnectionState::AgentOutdated,
        ConnectError::Skew(ProtocolSkew::AgentNewer { .. }) => ConnectionState::AppOutdated,
        ConnectError::Handshake(_) => ConnectionState::Failed {
            message: error.to_string(),
        },
    }
}

/// Report the Brio's presence whenever it changes (KVM switch, replug), and
/// write the saved camera settings to it each time it appears: another
/// computer on the KVM may have changed them.
async fn watch_brio(listener: Arc<dyn BridgeListener>, slot: Arc<Mutex<Option<Camera>>>) {
    let mut watch = camera::BrioWatch::default();
    let mut last: Option<Option<Brio>> = None;
    loop {
        // Enumeration goes through AVFoundation and IOKit and blocks.
        if let Ok(cameras) = tokio::task::spawn_blocking(camera::cameras).await {
            let found = devices::brio_camera(&cameras).cloned();
            lock(&slot).clone_from(&found);
            let brio = found.as_ref().map(devices::brio);
            // Swift already has this Brio, so a write now is the retry of a
            // failed one, and the panel Swift read is out of date.
            let announced = last.as_ref() == Some(&brio);
            if watch.scanned(found.as_ref().map(|c| c.unique_id.as_str()))
                && let Some(found) = found
            {
                let applied = tokio::task::spawn_blocking(move || camera::reapply(&found))
                    .await
                    .unwrap_or(false);
                watch.applied(applied);
                if applied && announced {
                    listener.on_camera_reapplied();
                }
            }
            if !announced {
                listener.on_brio(brio.clone());
                last = Some(brio);
            }
        }
        tokio::time::sleep(CAMERA_POLL).await;
    }
}

#[cfg(test)]
mod tests {
    use std::io;

    use super::*;

    #[test]
    fn an_unreachable_socket_means_the_agent_is_not_running() {
        let error = ConnectError::Endpoint(io::Error::from(io::ErrorKind::NotFound));
        assert_eq!(connection_state(&error), ConnectionState::AgentNotRunning);
        assert_eq!(
            connection_state(&ConnectError::Timeout),
            ConnectionState::AgentNotRunning
        );
    }

    #[test]
    fn protocol_skew_names_the_stale_side() {
        let older = ConnectError::Skew(ProtocolSkew::AgentOlder { agent: 1 });
        let newer = ConnectError::Skew(ProtocolSkew::AgentNewer { agent: u32::MAX });
        assert_eq!(connection_state(&older), ConnectionState::AgentOutdated);
        assert_eq!(connection_state(&newer), ConnectionState::AppOutdated);
    }
}
