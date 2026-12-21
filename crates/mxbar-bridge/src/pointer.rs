//! Pointer and scrolling settings for the two mice, through the agent.
//!
//! Two kinds of setting, written the way upstream's GUI writes them:
//!
//! - **On the mouse** (DPI, pointer speed, report rate, SmartShift, press
//!   force): written through the agent, and saved to the config only once the
//!   mouse accepted it, because the mouse keeps them in RAM and the agent
//!   re-applies the saved values when it reconnects.
//! - **In the config** (scroll direction, wheel resolution, smooth scrolling,
//!   wheel hold): saved, then the agent reloads the config and applies them.
//!
//! Every write answers with the whole panel read back, so Swift shows what
//! the mouse and the agent actually hold.

mod service;

use openlogi_core::binding::ButtonId;
use openlogi_core::config::{
    Config, SMARTSHIFT_AUTO_DISENGAGE_DEFAULT, SMARTSHIFT_MIN_AUTO_DISENGAGE, ScrollResolution,
};
use openlogi_core::device::{Capabilities, DeviceInventory};
use openlogi_core::device_order::{DeviceIdentity, DeviceStableId};
use openlogi_core::hid::smartshift::{
    SmartShiftAutoDisengage, SmartShiftMode, SmartShiftStatus, SmartShiftThreshold, TunableTorque,
};
use openlogi_core::hid::{
    DeviceRoute, DpiInfo, ForceSensingInfo, PointerSpeed, ReportRateInfo, WriteError,
};

use crate::devices::{self, MouseId};

pub use service::PointerError;

/// The fastest SmartShift threshold offered, in the firmware's 0.25 turn/s
/// steps: 12.5 turns a second. Upstream's GUI offers the same band; past it
/// the ratchet barely ever releases.
const THRESHOLD_MAX: u8 = 50;

/// A mouse's DPI: the sensor's range and the saved presets.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct DpiSetting {
    pub current: u16,
    pub min: u16,
    pub max: u16,
    /// The spacing between the values the sensor accepts.
    pub step: u16,
    /// Saved quick-pick values, in the order they were added.
    pub presets: Vec<u16>,
}

/// A mouse's report rate and the rates its connection offers, in hertz.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ReportRateSetting {
    pub current: u16,
    pub supported: Vec<u16>,
}

/// The scroll wheel's SmartShift state.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct SmartShiftSetting {
    /// Ratchet (clicky) rather than free spin.
    pub ratchet: bool,
    /// In ratchet mode, switch to free spin past `threshold`; off keeps the
    /// ratchet engaged.
    pub smart: bool,
    /// The wheel speed that releases the ratchet, in 0.25 turn/s steps.
    pub threshold: u8,
    pub threshold_min: u8,
    pub threshold_max: u8,
    /// The ratchet's force in percent, when the wheel's force can be tuned.
    pub torque: Option<u8>,
}

/// The press force of a force-sensing button (the MX Master 4's haptic
/// panel), in the device's own units.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ForceSetting {
    pub current: u16,
    pub min: u16,
    pub max: u16,
    pub default: u16,
}

/// Scrolling settings held in the config.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ScrollSetting {
    /// Scroll the other way from the system direction.
    pub inverted: bool,
    /// High-resolution wheel reports, as the mouse reads back; `None` when
    /// the wheel has no resolution setting or the mouse can't be read.
    pub high_resolution: Option<bool>,
    /// Smooth the wheel's steps on the Mac.
    pub smooth: bool,
}

/// Holding Back or Forward turns the main wheel into a horizontal scroll.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct WheelHoldSetting {
    pub back: bool,
    pub forward: bool,
}

/// The button a wheel hold is set on.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum HoldButton {
    Back,
    Forward,
}

impl HoldButton {
    fn button_id(self) -> ButtonId {
        match self {
            Self::Back => ButtonId::Back,
            Self::Forward => ButtonId::Forward,
        }
    }
}

/// Everything the pointer page shows for one mouse.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct PointerPanel {
    /// Reachable now. When it isn't, the on-mouse settings are the last ones
    /// read this session (or absent), and only the config-held ones can change.
    pub online: bool,
    pub dpi: Option<DpiSetting>,
    /// Position on a 0–100 slider whose midpoint is 1× (Logi Options+'s
    /// scale); only on mice whose DPI doesn't already set the speed.
    pub pointer_speed: Option<f32>,
    pub report_rate: Option<ReportRateSetting>,
    pub smartshift: Option<SmartShiftSetting>,
    pub force: Option<ForceSetting>,
    pub scroll: ScrollSetting,
    /// Offered when the mouse can divert Back and Forward with wheel reports
    /// and has no thumb wheel of its own.
    pub wheel_hold: Option<WheelHoldSetting>,
}

/// What the on-mouse settings read as, one field per setting. `None` when
/// the mouse lacks the feature or didn't answer.
#[derive(Debug, Clone, Default, PartialEq)]
pub(crate) struct DeviceReads {
    pub(crate) dpi: Option<DpiInfo>,
    pub(crate) pointer_speed: Option<PointerSpeed>,
    pub(crate) report_rate: Option<ReportRateInfo>,
    pub(crate) smartshift: Option<SmartShiftStatus>,
    pub(crate) force: Option<ForceSensingInfo>,
    pub(crate) high_resolution: Option<bool>,
}

/// Where to reach one mouse and where its settings are saved.
#[derive(Debug, Clone)]
pub(crate) struct Target {
    pub(crate) route: DeviceRoute,
    /// The config entry its settings live under, or `None` when the mouse
    /// reported no identity worth saving under (nothing is then saved).
    pub(crate) key: Option<String>,
    pub(crate) capabilities: Capabilities,
    pub(crate) online: bool,
}

/// Find `mouse` and resolve its route and config key, the way the agent and
/// upstream's GUI resolve them.
pub(crate) fn target(
    inventory: &[DeviceInventory],
    mouse: MouseId,
    config: &Config,
) -> Option<Target> {
    let found = devices::locate(inventory, mouse)?;
    let device = found.device;
    let route = DeviceRoute::for_slot(found.inventory, device.slot)?;
    let (serial, unit_id) = device.model_info.as_ref().map_or((None, [0; 4]), |info| {
        (info.serial_number.as_deref(), info.unit_id)
    });
    let stable = DeviceStableId::from_parts(Some(&route), device.slot, serial, unit_id);
    let identity = DeviceIdentity::from_parts(serial, unit_id);
    let key = config
        .resolve_device_key(&stable, device.online.then_some(&identity))
        .map(openlogi_core::device_order::PhysicalDeviceKey::into_string);
    let capabilities = device
        .capabilities
        .unwrap_or_else(|| Capabilities::presumed_from_kind(device.kind));
    Some(Target {
        route,
        key,
        capabilities,
        online: device.online,
    })
}

/// Build the panel from the mouse's reads and the config.
pub(crate) fn panel(target: &Target, reads: &DeviceReads, config: &Config) -> PointerPanel {
    let key = target.key.as_deref().unwrap_or_default();
    let caps = &target.capabilities;
    PointerPanel {
        online: target.online,
        dpi: reads
            .dpi
            .as_ref()
            .map(|info| dpi_setting(info, config, key)),
        pointer_speed: reads.pointer_speed.map(PointerSpeed::slider_position),
        report_rate: reads.report_rate.as_ref().map(|info| ReportRateSetting {
            current: info.current.into(),
            supported: info.supported.iter().map(|&rate| rate.into()).collect(),
        }),
        smartshift: reads.smartshift.map(smartshift_setting),
        force: reads
            .force
            .filter(|info| info.changeable)
            .map(|info| ForceSetting {
                current: info.current,
                min: info.min,
                max: info.max,
                default: info.default,
            }),
        scroll: ScrollSetting {
            inverted: config.invert_scroll(key),
            high_resolution: reads.high_resolution,
            smooth: config.smooth_wheel(key),
        },
        wheel_hold: (caps.virtual_thumbwheel && !caps.thumbwheel).then(|| WheelHoldSetting {
            back: config.is_wheel_hold(key, ButtonId::Back),
            forward: config.is_wheel_hold(key, ButtonId::Forward),
        }),
    }
}

fn dpi_setting(info: &DpiInfo, config: &Config, key: &str) -> DpiSetting {
    let caps = &info.capabilities;
    DpiSetting {
        current: info.current.into(),
        min: caps.min().into(),
        max: caps.max().into(),
        step: caps.step_hint().into(),
        presets: config
            .dpi_presets(key)
            .into_iter()
            .map(Into::into)
            .collect(),
    }
}

fn smartshift_setting(status: SmartShiftStatus) -> SmartShiftSetting {
    let threshold = status
        .auto_disengage
        .threshold()
        .unwrap_or(SMARTSHIFT_AUTO_DISENGAGE_DEFAULT);
    let min = u8::from(SMARTSHIFT_MIN_AUTO_DISENGAGE);
    SmartShiftSetting {
        ratchet: matches!(status.mode, SmartShiftMode::Ratchet),
        smart: !status.auto_disengage.is_permanent(),
        threshold: u8::from(threshold).clamp(min, THRESHOLD_MAX),
        threshold_min: min,
        threshold_max: THRESHOLD_MAX,
        torque: status.tunable_torque.map(u8::from),
    }
}

/// The SmartShift status to write for `setting`. The threshold is kept inside
/// the band the config can save; the torque the mouse has is kept when the
/// setting has none.
pub(crate) fn smartshift_status(
    setting: SmartShiftSetting,
    current: Option<TunableTorque>,
) -> SmartShiftStatus {
    let threshold = SmartShiftThreshold::try_from(
        setting
            .threshold
            .clamp(u8::from(SMARTSHIFT_MIN_AUTO_DISENGAGE), THRESHOLD_MAX),
    )
    .unwrap_or(SMARTSHIFT_AUTO_DISENGAGE_DEFAULT);
    SmartShiftStatus {
        mode: if setting.ratchet {
            SmartShiftMode::Ratchet
        } else {
            SmartShiftMode::Free
        },
        auto_disengage: if setting.smart {
            SmartShiftAutoDisengage::Threshold(threshold)
        } else {
            SmartShiftAutoDisengage::Permanent
        },
        tunable_torque: setting
            .torque
            .and_then(|torque| TunableTorque::try_from(torque.clamp(1, 100)).ok())
            .or(current),
    }
}

/// The wheel resolution to save for the high-resolution switch.
pub(crate) fn scroll_resolution(high: bool) -> ScrollResolution {
    if high {
        ScrollResolution::High
    } else {
        ScrollResolution::Low
    }
}

/// Whether a failed read means the mouse simply lacks the feature, so the
/// panel leaves that setting out rather than reporting a problem.
pub(crate) fn lacks_feature(error: &WriteError) -> bool {
    matches!(
        error,
        WriteError::FeatureUnsupported { .. } | WriteError::EmptyDpiList
    )
}

#[cfg(test)]
mod tests;
