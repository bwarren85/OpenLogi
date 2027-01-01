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
use openlogi_core::config::{Config, ConfigKey};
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
            self.saver.clone(),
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
    saver: config::Saver,
    inventory: Arc<Mutex<Vec<DeviceInventory>>>,
) {
    let mut backoff = reconnect_backoff();
    loop {
        listener.on_connection(ConnectionState::Connecting);
        match connect_as(ClientKind::Gui).await {
            Ok(client) => {
                backoff = reconnect_backoff();
                listener.on_connection(ConnectionState::Connected);
                saver.link.connected(client.clone());
                // Best effort: if the config can't be written the agent's
                // item just stays as it was.
                let _ = config::keep_agent_out_of_menu_bar(&client).await;
                report_mice(client, listener.as_ref(), &inventory, &saver).await;
                saver.link.disconnected();
                lock(&inventory).clear();
            }
            Err(error) => listener.on_connection(connection_state(&error)),
        }
        let delay = backoff.next().unwrap_or(MAX_RECONNECT_DELAY);
        tokio::time::sleep(delay).await;
    }
}

/// Report the mice and the agent's permissions whenever they change, until the
/// connection drops. A mouse that appears gets MXBar's button defaults.
async fn report_mice(
    client: AgentClient,
    listener: &dyn BridgeListener,
    inventory: &Mutex<Vec<DeviceInventory>>,
    saver: &config::Saver,
) {
    let mut observer = Observer::state(client);
    let mut last: Option<Mice> = None;
    let mut last_permissions: Option<AgentPermissions> = None;
    // The mice ready for defaults and their keys, as found without reading the
    // config.
    let mut appeared = Vec::new();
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
        // Only a change here is worth reading the config for.
        let ready = defaultable_mice(&observation.snapshot.inventory, &Config::default());
        if appeared != ready {
            appeared = ready;
            let inventory = observation.snapshot.inventory;
            let saver = saver.clone();
            // Reading and saving the config block.
            let _ = tokio::task::spawn_blocking(move || write_missing_defaults(&inventory, &saver))
                .await;
        }
    }
}

/// Each mouse that takes defaults, with the key `config` saves its settings
/// under.
fn defaultable_mice(inventory: &[DeviceInventory], config: &Config) -> Vec<(MouseId, ConfigKey)> {
    [MouseId::Master, MouseId::Anywhere]
        .into_iter()
        .filter_map(|mouse| {
            let target = pointer::target(inventory, mouse, config)?;
            if !target.takes_defaults() {
                return None;
            }
            Some((mouse, target.key?))
        })
        .collect()
}

/// Save MXBar's button defaults for any ready mouse lacking them, so its
/// buttons don't run upstream's until its page is first opened. Errors are
/// ignored: opening that page writes them too.
fn write_missing_defaults(inventory: &[DeviceInventory], saver: &config::Saver) {
    let Ok(mut config) = config::read() else {
        return;
    };
    // The saved config decides the keys, through its record of each route.
    let targets = defaultable_mice(inventory, &config);
    if bindings::fill_missing_defaults(&mut config, &targets) {
        let _ = saver.edit(|config| {
            bindings::fill_missing_defaults(config, &targets);
        });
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
            if watch.scanned(found.as_ref().map(|c| c.unique_id.as_ref()))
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

    use openlogi_core::binding::{Action, ButtonId};
    use openlogi_core::device::{
        DeviceKind, DeviceModelInfo, DeviceTransports, PairedDevice, ReceiverInfo,
    };

    use super::*;

    /// An MX Master 4 on a Bolt receiver.
    fn master(online: bool, model_info: Option<DeviceModelInfo>) -> [DeviceInventory; 1] {
        [DeviceInventory {
            receiver: ReceiverInfo {
                name: String::new(),
                vendor_id: 0x046d,
                product_id: 0xc548,
                unique_id: Some("AABB".into()),
            },
            paired: vec![PairedDevice {
                slot: 2,
                codename: Some("MX Master 4".into()),
                wpid: Some(0xb042),
                kind: DeviceKind::Mouse,
                online,
                battery: None,
                model_info,
                capabilities: None,
                settings_revision: 0,
                hidpp10: false,
            }],
        }]
    }

    fn model(serial: Option<&str>, unit_id: [u8; 4]) -> DeviceModelInfo {
        DeviceModelInfo {
            entity_count: 1,
            serial_number: serial.map(str::to_owned),
            unit_id: unit_id.into(),
            transports: DeviceTransports::default(),
            model_ids: [0xb042, 0, 0],
            extended_model_id: 0,
        }
    }

    fn defaultable(inventory: &[DeviceInventory]) -> Vec<(MouseId, ConfigKey)> {
        defaultable_mice(inventory, &Config::default())
    }

    #[test]
    fn an_awake_identified_mouse_gets_defaults_under_its_own_key() {
        assert_eq!(
            defaultable(&master(true, Some(model(None, [1, 2, 3, 4])))),
            [(MouseId::Master, ConfigKey::legacy_model("unit:01020304"))]
        );
        assert_eq!(
            defaultable(&master(true, Some(model(Some("ABC123"), [0; 4])))),
            [(MouseId::Master, ConfigKey::legacy_model("serial:abc123"))]
        );
    }

    #[test]
    fn an_asleep_mouse_waits_for_defaults() {
        assert!(defaultable(&master(false, Some(model(None, [1, 2, 3, 4])))).is_empty());
    }

    #[test]
    fn an_unidentified_mouse_waits_for_defaults() {
        assert!(defaultable(&master(true, None)).is_empty());
        assert!(defaultable(&master(true, Some(model(None, [0; 4])))).is_empty());
        assert!(defaultable(&master(true, Some(model(Some(""), [0; 4])))).is_empty());
    }

    #[test]
    fn waking_or_identifying_a_mouse_changes_who_is_ready() {
        let ready = defaultable(&master(true, Some(model(None, [1, 2, 3, 4]))));
        assert_ne!(
            defaultable(&master(false, Some(model(None, [1, 2, 3, 4])))),
            ready
        );
        assert_ne!(defaultable(&master(true, None)), ready);
    }

    /// What opening the MX Master 4's page saves, and what it shows.
    fn opening(inventory: &[DeviceInventory]) -> (Vec<ButtonId>, BindingsPanel) {
        let mut config = Config::default();
        let target = pointer::target(inventory, MouseId::Master, &config).expect("listed");
        let key = target.key.clone().expect("a key");
        let saved = bindings::defaults_to_save(&mut config, &target, &key, MouseId::Master);
        let panel = bindings::panel(&config, &key, MouseId::Master, None);
        (saved, panel)
    }

    fn shown(panel: &BindingsPanel, control: MouseControl) -> &ControlBinding {
        &panel
            .controls
            .iter()
            .find(|state| state.control == control)
            .expect("on the mouse")
            .binding
    }

    fn assert_shows_defaults_unsaved(inventory: &[DeviceInventory]) {
        let (saved, panel) = opening(inventory);
        assert!(saved.is_empty(), "saved {saved:?}");
        assert_eq!(
            *shown(&panel, MouseControl::HapticPanel),
            ControlBinding::Single {
                action: bindings::choice(&Action::MissionControl)
            }
        );
        assert_eq!(panel.controls, panel_with_defaults_stored().controls);
    }

    /// The panel of a mouse whose defaults were saved.
    fn panel_with_defaults_stored() -> BindingsPanel {
        let mut config = Config::default();
        let key = ConfigKey::legacy_model("unit:01020304");
        bindings::fill_missing_defaults(&mut config, &[(MouseId::Master, key.clone())]);
        bindings::panel(&config, &key, MouseId::Master, None)
    }

    #[test]
    fn an_asleep_mouses_page_shows_defaults_without_saving_them() {
        assert_shows_defaults_unsaved(&master(false, Some(model(None, [1, 2, 3, 4]))));
    }

    #[test]
    fn an_unidentified_mouses_page_shows_defaults_without_saving_them() {
        assert_shows_defaults_unsaved(&master(true, None));
        assert_shows_defaults_unsaved(&master(true, Some(model(None, [0; 4]))));
    }

    #[test]
    fn an_awake_identified_mouses_page_saves_its_defaults() {
        let (saved, _) = opening(&master(true, Some(model(None, [1, 2, 3, 4]))));
        assert_eq!(
            saved,
            [
                ButtonId::HapticPanel,
                ButtonId::GestureButton,
                ButtonId::DpiToggle,
                ButtonId::Back,
                ButtonId::Forward,
            ]
        );
    }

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
