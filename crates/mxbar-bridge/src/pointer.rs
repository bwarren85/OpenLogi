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
use std::borrow::Cow;

use openlogi_core::config::{
    Config, ConfigKey, DeviceConfig, SMARTSHIFT_AUTO_DISENGAGE_DEFAULT,
    SMARTSHIFT_MIN_AUTO_DISENGAGE, ScrollResolution, VerticalScrollSensitivity,
};
use openlogi_core::device::{Capabilities, DeviceInventory, UnitId};
use openlogi_core::device_order::{DeviceIdentity, DeviceStableId, PhysicalDeviceKey};
use openlogi_core::hid::smartshift::{
    SmartShiftAutoDisengage, SmartShiftMode, SmartShiftStatus, SmartShiftThreshold, TunableTorque,
};
use openlogi_core::hid::{DeviceRoute, DpiInfo, ForceSensingInfo, PointerSpeed, ReportRateInfo};

use crate::devices::{self, MouseId};
use crate::thumb_wheel;

pub use service::PointerError;
pub(crate) use service::answer;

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
    /// The threshold OpenLogi uses when none is saved, for a reset.
    pub threshold_default: u8,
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
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct ScrollSetting {
    /// Scroll the other way from the system direction.
    pub inverted: bool,
    /// High-resolution wheel reports, as the mouse reads back; `None` when
    /// the wheel has no resolution setting or the mouse can't be read.
    pub high_resolution: Option<bool>,
    /// Smooth the wheel's steps on the Mac.
    pub smooth: bool,
    /// How far a wheel notch scrolls, as a [`speed_position`]. The agent
    /// keeps one value for every mouse.
    pub speed: f32,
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
    /// How fast the thumb wheel scrolls, as a [`thumb_wheel_position`]; only
    /// on mice with one.
    pub thumb_wheel_speed: Option<f32>,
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
    pub(crate) key: Option<ConfigKey>,
    pub(crate) capabilities: Capabilities,
    pub(crate) online: bool,
    /// The mouse's own serial or unit id has been read, so it has a key of its
    /// own rather than only its route's.
    pub(crate) identified: bool,
}

impl Target {
    /// Whether MXBar may save its button defaults for this mouse. An asleep or
    /// not yet identified one may resolve to its receiver slot's key, and
    /// settings stored there win over the mouse's own for as long as its own
    /// key holds none.
    pub(crate) fn takes_defaults(&self) -> bool {
        self.online && self.identified
    }

    /// What `config` holds for this mouse: the defaults when it has no key
    /// or nothing is saved under it.
    pub(crate) fn saved<'a>(&self, config: &'a Config) -> Cow<'a, DeviceConfig> {
        self.key.as_ref().map_or_else(
            || Cow::Owned(DeviceConfig::default()),
            |key| Cow::Borrowed(config.device(key)),
        )
    }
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
    let (serial, unit_id) = device
        .model_info
        .as_ref()
        .map_or((None, UnitId::UNKNOWN), |info| {
            (info.serial_number.as_deref(), info.unit_id)
        });
    let stable = DeviceStableId::from_parts(Some(&route), device.slot, serial, unit_id);
    let identity = DeviceIdentity::from_parts(serial, unit_id);
    let key = config
        .resolve_device_key(&stable, device.online.then_some(&identity))
        .map(PhysicalDeviceKey::into_config_key);
    let capabilities = device
        .capabilities
        .unwrap_or_else(|| Capabilities::presumed_from_kind(device.kind));
    Some(Target {
        route,
        key,
        capabilities,
        online: device.online,
        identified: identity.physical_key().is_some(),
    })
}

/// Build the panel from the mouse's reads and the config.
pub(crate) fn panel(target: &Target, reads: &DeviceReads, config: &Config) -> PointerPanel {
    let saved = target.saved(config);
    let caps = &target.capabilities;
    PointerPanel {
        online: target.online,
        dpi: reads.dpi.as_ref().map(|info| dpi_setting(info, &saved)),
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
            inverted: saved.invert_scroll,
            high_resolution: reads.high_resolution,
            smooth: saved.smooth_wheel,
            speed: speed_position(config.app_settings.vertical_scroll_sensitivity.into_inner()),
        },
        thumb_wheel_speed: caps
            .thumbwheel
            .then(|| thumb_wheel_position(thumb_wheel::speed(config, target.key.as_ref()))),
        wheel_hold: (caps.virtual_thumbwheel && !caps.thumbwheel).then(|| WheelHoldSetting {
            back: saved.is_wheel_hold(ButtonId::Back),
            forward: saved.is_wheel_hold(ButtonId::Forward),
        }),
    }
}

/// The agent's scroll sensitivities run 1 to 100 with 1× at 14, so a plain
/// slider over them would put normal speed near its left end. MXBar's speed
/// sliders run 0 to 100 with 1× in the middle: the left half covers 1 to 14,
/// the right half 14 to 100. Both sensitivities share the scale.
const SPEED_MIN: u8 = VerticalScrollSensitivity::MIN.into_inner();
const SPEED_NORMAL: u8 = VerticalScrollSensitivity::DEFAULT.into_inner();
const SPEED_MAX: u8 = VerticalScrollSensitivity::MAX.into_inner();

/// Where a sensitivity sits on a speed slider.
pub(crate) fn speed_position(sensitivity: u8) -> f32 {
    let (value, min, normal, max) = (
        f32::from(sensitivity),
        f32::from(SPEED_MIN),
        f32::from(SPEED_NORMAL),
        f32::from(SPEED_MAX),
    );
    if value <= normal {
        (value - min) / (normal - min) * 50.0
    } else {
        50.0 + (value - normal) / (max - normal) * 50.0
    }
}

/// The sensitivity a speed slider position stands for, before rounding.
fn speed_sensitivity(position: f32) -> f32 {
    let position = position.clamp(0.0, 100.0);
    let (min, normal, max) = (
        f32::from(SPEED_MIN),
        f32::from(SPEED_NORMAL),
        f32::from(SPEED_MAX),
    );
    if position <= 50.0 {
        min + position / 50.0 * (normal - min)
    } else {
        normal + (position - 50.0) / 50.0 * (max - normal)
    }
}

/// The agent's scroll sensitivity for a speed slider position.
pub(crate) fn scroll_sensitivity(position: f32) -> VerticalScrollSensitivity {
    VerticalScrollSensitivity::from_rounded(speed_sensitivity(position))
}

/// The thumb wheel slider runs from [`thumb_wheel::SLOWEST`] of the mouse's
/// own speed at 0 to its own speed at 100: the agent can't go faster.
pub(crate) fn thumb_wheel_speed(position: f32) -> f32 {
    let slowest = thumb_wheel::SLOWEST;
    slowest + position.clamp(0.0, 100.0) / 100.0 * (1.0 - slowest)
}

/// Where a thumb wheel speed sits on its slider.
pub(crate) fn thumb_wheel_position(speed: f32) -> f32 {
    let slowest = thumb_wheel::SLOWEST;
    ((speed - slowest) / (1.0 - slowest) * 100.0).clamp(0.0, 100.0)
}

/// How many times the mouse's own speed a thumb wheel slider position
/// scrolls at: 1 at the right end.
#[uniffi::export]
#[must_use]
pub fn thumb_wheel_multiplier(position: f32) -> f32 {
    thumb_wheel_speed(position)
}

/// How many times normal speed a speed slider position scrolls at, after
/// the agent's rounding: 1 in the middle.
#[uniffi::export]
#[must_use]
pub fn speed_multiplier(position: f32) -> f32 {
    f32::from(scroll_sensitivity(position)) / f32::from(SPEED_NORMAL)
}

fn dpi_setting(info: &DpiInfo, saved: &DeviceConfig) -> DpiSetting {
    let caps = &info.capabilities;
    DpiSetting {
        current: info.current.into(),
        min: caps.min().into(),
        max: caps.max().into(),
        step: caps.step_hint().into(),
        presets: saved.dpi_presets.iter().copied().map(Into::into).collect(),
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
        threshold_default: u8::from(SMARTSHIFT_AUTO_DISENGAGE_DEFAULT),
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

#[cfg(test)]
mod tests;
