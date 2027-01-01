//! Narrows the agent's inventory and the camera list to MXBar's three devices.
//!
//! Pure functions over upstream types, so the scope rules are tested without
//! an agent or hardware.

use openlogi_camera::Camera;
use openlogi_core::config::Config;
use openlogi_core::device::{
    BatteryInfo, BatteryLevel, BatteryStatus, DeviceInventory, PairedDevice,
};
use openlogi_core::hid::route::is_receiver_pid;

use crate::pointer;

/// The MX Master 4. The "for Mac" edition reports its own codename but the
/// same wireless PID (read from the real mouse; the plain one is upstream's
/// `mx-master-4-001` fixture).
const MASTER_4: Model = Model {
    codenames: &["MX Master 4 for Mac", "MX Master 4"],
    pid: 0xb042,
};

/// The MX Anywhere 3S: codename and BTLE PID from upstream's
/// `mx-anywhere-3s-001` fixture.
const ANYWHERE_3S: Model = Model {
    codenames: &["MX Anywhere 3S"],
    pid: 0xb037,
};

/// How one supported mouse is recognized in the inventory.
struct Model {
    /// Firmware codenames, the first used as the name when none is reported.
    codenames: &'static [&'static str],
    pid: u16,
}

impl Model {
    /// Whether `device` is this model. The codename decides when the firmware
    /// reported one. An offline Bolt slot may carry only its wireless PID.
    fn matches(&self, device: &PairedDevice) -> bool {
        if let Some(codename) = &device.codename {
            return self
                .codenames
                .iter()
                .any(|known| codename.eq_ignore_ascii_case(known));
        }
        let model_pids = device.model_info.iter().flat_map(|info| info.model_ids);
        device
            .wpid
            .into_iter()
            .chain(model_pids)
            .any(|pid| pid == self.pid)
    }
}

/// Which of the two supported mice.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum MouseId {
    /// The MX Master 4 for Mac.
    Master,
    /// The MX Anywhere 3S.
    Anywhere,
}

impl MouseId {
    fn model(self) -> &'static Model {
        match self {
            Self::Master => &MASTER_4,
            Self::Anywhere => &ANYWHERE_3S,
        }
    }
}

/// A supported mouse's entry in the agent's inventory, with the receiver (or
/// direct attachment) it was found under.
pub(crate) struct Located<'a> {
    pub(crate) inventory: &'a DeviceInventory,
    pub(crate) device: &'a PairedDevice,
}

/// Find `mouse` in the inventory. When it appears more than once (Bolt and
/// Bluetooth at the same time), the online entry wins.
pub(crate) fn locate(inventory: &[DeviceInventory], mouse: MouseId) -> Option<Located<'_>> {
    let model = mouse.model();
    let mut found = inventory.iter().flat_map(|entry| {
        entry
            .paired
            .iter()
            .filter(|device| model.matches(device))
            .map(move |device| Located {
                inventory: entry,
                device,
            })
    });
    let first = found.next()?;
    if first.device.online {
        return Some(first);
    }
    Some(found.find(|located| located.device.online).unwrap_or(first))
}

/// How a mouse reaches the Mac.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Transport {
    /// Through a Logi Bolt receiver.
    Bolt,
    /// Directly over Bluetooth.
    Bluetooth,
}

/// Coarse charge bucket, for when no percentage is reported.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum ChargeLevel {
    Critical,
    Low,
    Good,
    Full,
    Unknown,
}

/// Whether the battery is on power.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum PowerState {
    Discharging,
    Charging,
    Full,
    Unknown,
}

/// A mouse's last battery reading.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Battery {
    /// `0..=100`, or `None` when the mouse only reports a [`ChargeLevel`].
    pub percent: Option<u8>,
    pub level: ChargeLevel,
    pub power: PowerState,
}

/// One supported mouse as the agent sees it.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Mouse {
    pub name: String,
    pub transport: Transport,
    /// Reachable right now. An asleep or switched-away mouse keeps its entry.
    pub online: bool,
    pub battery: Option<Battery>,
    /// Moves when the mouse reports changing a setting itself (a DPI button,
    /// a SmartShift press): re-read its pointer settings.
    pub settings_revision: u64,
    /// The mouse is awake and has reported its own serial or unit id. Until
    /// then its button mappings may be read from its receiver slot's entry
    /// rather than its own, so read them again once this turns true.
    pub has_identity: bool,
}

/// The two supported mice. `None` means the agent doesn't know the mouse at all.
#[derive(Debug, Clone, Default, PartialEq, Eq, uniffi::Record)]
pub struct Mice {
    pub master: Option<Mouse>,
    pub anywhere: Option<Mouse>,
}

/// The MX Brio, when connected.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Brio {
    pub name: String,
    /// AVFoundation `uniqueID`, for opening the native preview.
    pub unique_id: String,
}

/// Pick MXBar's two mice out of the agent's inventory. When a mouse appears
/// more than once (Bolt and Bluetooth at the same time), the online entry wins.
#[must_use]
pub fn mice(inventory: &[DeviceInventory]) -> Mice {
    let find = |id| locate(inventory, id).map(|found| mouse(inventory, &found, id));
    Mice {
        master: find(MouseId::Master),
        anywhere: find(MouseId::Anywhere),
    }
}

fn mouse(inventory: &[DeviceInventory], found: &Located<'_>, id: MouseId) -> Mouse {
    let device = found.device;
    let model = id.model();
    let transport = if is_receiver_pid(found.inventory.receiver.product_id) {
        Transport::Bolt
    } else {
        Transport::Bluetooth
    };
    Mouse {
        name: device
            .codename
            .clone()
            .unwrap_or_else(|| model.codenames[0].to_owned()),
        transport,
        online: device.online,
        battery: device.battery.as_ref().map(battery),
        settings_revision: device.settings_revision,
        // The saved config only chooses which key a mouse gets, so an empty
        // one answers whether there is one.
        has_identity: pointer::target(inventory, id, &Config::default())
            .is_some_and(|target| target.takes_defaults()),
    }
}

fn battery(info: &BatteryInfo) -> Battery {
    Battery {
        percent: info.percentage,
        level: match info.level {
            BatteryLevel::Critical => ChargeLevel::Critical,
            BatteryLevel::Low => ChargeLevel::Low,
            BatteryLevel::Good => ChargeLevel::Good,
            BatteryLevel::Full => ChargeLevel::Full,
            BatteryLevel::Unknown => ChargeLevel::Unknown,
        },
        power: match info.status {
            BatteryStatus::Discharging => PowerState::Discharging,
            BatteryStatus::Charging | BatteryStatus::ChargingSlow => PowerState::Charging,
            BatteryStatus::Full => PowerState::Full,
            BatteryStatus::Error | BatteryStatus::Unknown => PowerState::Unknown,
        },
    }
}

/// Pick the MX Brio out of the connected Logitech cameras, by name.
#[must_use]
pub fn brio_camera(cameras: &[Camera]) -> Option<&Camera> {
    cameras
        .iter()
        .find(|camera| camera.name.to_ascii_lowercase().contains("brio"))
}

/// The MX Brio as Swift sees it.
#[must_use]
pub fn brio(camera: &Camera) -> Brio {
    Brio {
        name: camera.name.clone(),
        unique_id: camera.unique_id.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use openlogi_core::device::{DeviceKind, DeviceModelInfo, DeviceTransports, ReceiverInfo};
    use openlogi_core::hid::route::DIRECT_DEVICE_INDEX;

    use super::*;

    const BOLT_RECEIVER: u16 = 0xc548;

    fn receiver(product_id: u16) -> ReceiverInfo {
        ReceiverInfo {
            name: String::new(),
            vendor_id: 0x046d,
            product_id,
            unique_id: None,
        }
    }

    fn device(codename: Option<&str>, wpid: Option<u16>, online: bool) -> PairedDevice {
        PairedDevice {
            slot: 1,
            codename: codename.map(str::to_owned),
            wpid,
            kind: DeviceKind::Mouse,
            online,
            battery: online.then_some(BatteryInfo {
                percentage: Some(64),
                level: BatteryLevel::Good,
                status: BatteryStatus::ChargingSlow,
            }),
            model_info: None,
            capabilities: None,
            settings_revision: 0,
            hidpp10: false,
        }
    }

    fn entry(product_id: u16, paired: Vec<PairedDevice>) -> DeviceInventory {
        DeviceInventory {
            receiver: receiver(product_id),
            paired,
        }
    }

    #[test]
    fn both_mice_are_found_on_their_own_transports() {
        let inventory = [
            entry(
                BOLT_RECEIVER,
                vec![device(Some("MX Master 4"), Some(0xb042), true)],
            ),
            entry(0xb037, vec![device(Some("MX Anywhere 3S"), None, true)]),
        ];

        let mice = mice(&inventory);

        let master = mice.master.expect("MX Master 4");
        assert_eq!(master.transport, Transport::Bolt);
        assert_eq!(
            master.battery,
            Some(Battery {
                percent: Some(64),
                level: ChargeLevel::Good,
                power: PowerState::Charging,
            })
        );
        assert_eq!(
            mice.anywhere.expect("MX Anywhere 3S").transport,
            Transport::Bluetooth
        );
    }

    #[test]
    fn the_mac_edition_of_the_master_4_is_recognized() {
        let inventory = [entry(
            BOLT_RECEIVER,
            vec![device(Some("MX Master 4 for Mac"), Some(0xb042), true)],
        )];

        let master = mice(&inventory).master.expect("MX Master 4 for Mac");

        assert_eq!(master.name, "MX Master 4 for Mac");
        assert!(master.online);
    }

    #[test]
    fn other_devices_are_ignored() {
        let inventory = [entry(
            BOLT_RECEIVER,
            vec![
                device(Some("MX Master 3S"), Some(0xb034), true),
                device(Some("MX Keys S"), Some(0xb378), true),
            ],
        )];

        assert_eq!(mice(&inventory), Mice::default());
    }

    #[test]
    fn an_offline_slot_without_a_codename_is_matched_by_wpid() {
        let inventory = [entry(
            BOLT_RECEIVER,
            vec![device(None, Some(0xb042), false)],
        )];

        let master = mice(&inventory).master.expect("matched by wpid");

        assert_eq!(master.name, "MX Master 4 for Mac");
        assert!(!master.online);
        assert_eq!(master.battery, None);
    }

    #[test]
    fn a_codename_overrides_a_colliding_pid() {
        let inventory = [entry(
            BOLT_RECEIVER,
            vec![device(Some("MX Keys"), Some(0xb042), true)],
        )];

        assert_eq!(mice(&inventory).master, None);
    }

    #[test]
    fn the_online_entry_wins_over_an_offline_duplicate() {
        let inventory = [
            entry(
                BOLT_RECEIVER,
                vec![device(Some("MX Anywhere 3S"), None, false)],
            ),
            entry(0xb037, vec![device(Some("MX Anywhere 3S"), None, true)]),
        ];

        let anywhere = mice(&inventory).anywhere.expect("MX Anywhere 3S");

        assert!(anywhere.online);
        assert_eq!(anywhere.transport, Transport::Bluetooth);
    }

    /// A Bluetooth Anywhere 3S, keyed only by what the mouse says about itself.
    fn direct_anywhere(model_info: Option<DeviceModelInfo>) -> DeviceInventory {
        let mut anywhere = device(Some("MX Anywhere 3S"), None, true);
        anywhere.slot = DIRECT_DEVICE_INDEX;
        anywhere.model_info = model_info;
        entry(0xb037, vec![anywhere])
    }

    fn model_info() -> DeviceModelInfo {
        DeviceModelInfo {
            entity_count: 1,
            serial_number: None,
            unit_id: [1, 2, 3, 4].into(),
            transports: DeviceTransports::default(),
            model_ids: [0xb037, 0, 0],
            extended_model_id: 0,
        }
    }

    #[test]
    fn an_unidentified_mouse_has_no_identity() {
        let inventory = [direct_anywhere(None)];

        let mouse = mice(&inventory).anywhere.expect("MX Anywhere 3S");

        assert!(!mouse.has_identity);
    }

    #[test]
    fn an_awake_identified_mouse_has_an_identity() {
        let inventory = [direct_anywhere(Some(model_info()))];

        let mouse = mice(&inventory).anywhere.expect("MX Anywhere 3S");

        assert!(mouse.has_identity);
    }

    #[test]
    fn a_bolt_mouse_has_an_identity_only_when_awake_and_identified() {
        let has_identity = |online, info| {
            let mut master = device(Some("MX Master 4"), Some(0xb042), online);
            master.model_info = info;
            let mut inventory = [entry(BOLT_RECEIVER, vec![master])];
            inventory[0].receiver.unique_id = Some("receiver".to_owned().into());
            mice(&inventory).master.expect("MX Master 4").has_identity
        };

        assert!(has_identity(true, Some(model_info())));
        // Either way it still resolves to its receiver slot's key.
        assert!(!has_identity(false, Some(model_info())));
        assert!(!has_identity(true, None));
    }

    #[test]
    fn an_empty_inventory_has_no_mice() {
        assert_eq!(mice(&[]), Mice::default());
    }
}
