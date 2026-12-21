//! The MX Brio's camera panel: its standard UVC controls through
//! `openlogi-camera`, its field of view through [`crate::uvc::FieldOfView`],
//! and camera profiles stored with `openlogi-core`.
//!
//! HDR is never offered: every write ends with backlight compensation, which
//! is the Brio's HDR switch, set to off (`docs/brio-xu.md`).

mod hardware;
mod service;

use openlogi_camera::{AutoToggle, CameraControl, CameraState, ControlRange};
use openlogi_core::config::CameraControls;

pub(crate) use hardware::{BrioWatch, cameras};
pub use service::CameraError;
pub(crate) use service::reapply;

/// The key the field of view is saved under in a camera's controls, beside
/// the UVC controls `openlogi-core` keeps there. Upstream reads only the
/// control names it knows, so the extra key is ignored there.
const FOV_KEY: &str = "fov";

/// One control's value, for a live write of several at once.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct ControlValue {
    pub control: Control,
    pub value: i32,
}

/// A standard control the panel shows. Backlight compensation is missing on
/// purpose: it is the Brio's HDR switch, which MXBar only ever turns off.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Control {
    Zoom,
    Pan,
    Tilt,
    Focus,
    Exposure,
    /// Anti-flicker: off, 50 Hz, 60 Hz or auto.
    PowerLineFrequency,
    LowLightCompensation,
    Brightness,
    Contrast,
    Saturation,
    Sharpness,
    Gain,
    WhiteBalance,
    Tint,
}

impl Control {
    fn from_camera(control: CameraControl) -> Option<Self> {
        Some(match control {
            CameraControl::Zoom => Self::Zoom,
            CameraControl::Pan => Self::Pan,
            CameraControl::Tilt => Self::Tilt,
            CameraControl::Focus => Self::Focus,
            CameraControl::Exposure => Self::Exposure,
            CameraControl::PowerLineFrequency => Self::PowerLineFrequency,
            CameraControl::LowLightCompensation => Self::LowLightCompensation,
            CameraControl::Brightness => Self::Brightness,
            CameraControl::Contrast => Self::Contrast,
            CameraControl::Saturation => Self::Saturation,
            CameraControl::Sharpness => Self::Sharpness,
            CameraControl::Gain => Self::Gain,
            CameraControl::WhiteBalance => Self::WhiteBalance,
            CameraControl::Tint => Self::Tint,
            CameraControl::BacklightCompensation => return None,
        })
    }

    fn to_camera(self) -> CameraControl {
        match self {
            Self::Zoom => CameraControl::Zoom,
            Self::Pan => CameraControl::Pan,
            Self::Tilt => CameraControl::Tilt,
            Self::Focus => CameraControl::Focus,
            Self::Exposure => CameraControl::Exposure,
            Self::PowerLineFrequency => CameraControl::PowerLineFrequency,
            Self::LowLightCompensation => CameraControl::LowLightCompensation,
            Self::Brightness => CameraControl::Brightness,
            Self::Contrast => CameraControl::Contrast,
            Self::Saturation => CameraControl::Saturation,
            Self::Sharpness => CameraControl::Sharpness,
            Self::Gain => CameraControl::Gain,
            Self::WhiteBalance => CameraControl::WhiteBalance,
            Self::Tint => CameraControl::Tint,
        }
    }
}

/// An automatic mode that takes over a manual control.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Auto {
    Focus,
    Exposure,
    WhiteBalance,
}

impl Auto {
    fn from_camera(toggle: AutoToggle) -> Self {
        match toggle {
            AutoToggle::Focus => Self::Focus,
            AutoToggle::Exposure => Self::Exposure,
            AutoToggle::WhiteBalance => Self::WhiteBalance,
        }
    }

    fn to_camera(self) -> AutoToggle {
        match self {
            Self::Focus => AutoToggle::Focus,
            Self::Exposure => AutoToggle::Exposure,
            Self::WhiteBalance => AutoToggle::WhiteBalance,
        }
    }
}

/// The Brio's field-of-view presets.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Fov {
    /// 90°.
    Wide,
    /// 78°.
    Medium,
    /// 65°.
    Narrow,
}

impl Fov {
    /// The value the camera stores (unit 10, selector 5).
    fn to_byte(self) -> u8 {
        match self {
            Self::Wide => 0,
            Self::Medium => 1,
            Self::Narrow => 2,
        }
    }

    fn from_byte(value: u8) -> Option<Self> {
        match value {
            0 => Some(Self::Wide),
            1 => Some(Self::Medium),
            2 => Some(Self::Narrow),
            _ => None,
        }
    }

    fn from_saved(value: i32) -> Option<Self> {
        u8::try_from(value).ok().and_then(Self::from_byte)
    }
}

/// One control as the camera reports it.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ControlInfo {
    pub control: Control,
    pub min: i32,
    pub max: i32,
    pub default: i32,
    pub current: i32,
    /// The values the camera accepts, when it lists them (anti-flicker).
    /// Empty when any value from `min` to `max` works.
    pub choices: Vec<i32>,
}

/// One automatic mode as the camera reports it.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct AutoInfo {
    pub auto: Auto,
    pub on: bool,
    pub default: bool,
}

/// A profile the panel can apply.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Profile {
    /// For a built-in profile, a fixed id (`default`, `streaming`,
    /// `video_call`) for Swift to name; for a saved one, the name the user
    /// gave it.
    pub id: String,
    pub builtin: bool,
}

/// The preview's frame size and rate.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct PreviewMode {
    pub width: u32,
    pub height: u32,
    pub fps: u32,
}

/// The camera is on a slower USB link than it supports, so it offers fewer
/// preview modes than it could (the Brio sits on a monitor hub).
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct SlowLink {
    /// The link's speed now, such as "USB 2.0 (480 Mbps)".
    pub speed: String,
    /// The fastest speed the camera supports.
    pub capable: String,
}

/// Everything the camera panel shows.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct CameraPanel {
    pub controls: Vec<ControlInfo>,
    pub autos: Vec<AutoInfo>,
    /// `None` when the field of view couldn't be read.
    pub fov: Option<Fov>,
    pub profiles: Vec<Profile>,
    pub active_profile: Option<String>,
    /// The preview mode picked in the panel, if one was.
    pub preview_mode: Option<PreviewMode>,
    pub slow_link: Option<SlowLink>,
}

/// A built-in profile: targets as fractions of each control's own range, so
/// they suit whatever the camera reports. An empty list means the camera's
/// defaults throughout.
///
/// Copied from upstream's `openlogi-desktop` camera panel
/// (`features/camera/controls.rs`, MIT/Apache-2.0), which keeps them private.
struct Builtin {
    id: &'static str,
    values: &'static [(CameraControl, f64)],
}

const DEFAULT_PROFILE: &str = "default";

const BUILTINS: [Builtin; 3] = [
    Builtin {
        id: DEFAULT_PROFILE,
        values: &[],
    },
    Builtin {
        id: "streaming",
        values: &[
            (CameraControl::Brightness, 0.50),
            (CameraControl::Contrast, 0.58),
            (CameraControl::Saturation, 0.62),
            (CameraControl::Sharpness, 0.60),
        ],
    },
    Builtin {
        id: "video_call",
        values: &[
            (CameraControl::Brightness, 0.55),
            (CameraControl::Contrast, 0.52),
            (CameraControl::Saturation, 0.55),
            (CameraControl::Sharpness, 0.48),
        ],
    },
];

fn builtin(id: &str) -> Option<&'static Builtin> {
    BUILTINS.iter().find(|profile| profile.id == id)
}

/// What one write to the camera sets.
#[derive(Debug, Clone, Default, PartialEq)]
struct Plan {
    autos: Vec<(AutoToggle, bool)>,
    values: Vec<(CameraControl, i32)>,
    fov: Option<Fov>,
}

impl Plan {
    /// A built-in profile's settings for a camera in `state`. Every automatic
    /// mode engages, except in Default, which restores the camera's own
    /// defaults, the 90° field of view included. Anti-flicker and low-light
    /// compensation suit the room rather than the look, so the other
    /// profiles keep their current values.
    fn builtin(profile: &Builtin, state: &CameraState) -> Self {
        let is_default = profile.id == DEFAULT_PROFILE;
        let autos = state
            .autos
            .iter()
            .map(|(toggle, auto)| (*toggle, if is_default { auto.default } else { true }))
            .collect();
        let values = panel_controls(state)
            .filter_map(|(control, range)| {
                let keep_current = !is_default
                    && matches!(
                        control,
                        CameraControl::PowerLineFrequency | CameraControl::LowLightCompensation
                    );
                let target = profile.values.iter().find(|(c, _)| *c == control).map_or(
                    if keep_current {
                        range.current
                    } else {
                        range.default
                    },
                    |(_, fraction)| fraction_of(range, *fraction),
                );
                fit(range, target).map(|value| (control, value))
            })
            .collect();
        Self {
            autos,
            values,
            fov: is_default.then_some(Fov::Wide),
        }
    }

    /// A saved snapshot's settings for a camera in `state`. Automatic modes
    /// the snapshot doesn't record keep their current state; controls it
    /// doesn't record aren't written.
    fn saved(snapshot: &CameraControls, state: &CameraState) -> Self {
        let autos = state
            .autos
            .iter()
            .map(|(toggle, auto)| {
                let on = snapshot
                    .0
                    .get(toggle.name())
                    .map_or(auto.current, |value| *value != 0);
                (*toggle, on)
            })
            .collect();
        let values = panel_controls(state)
            .filter_map(|(control, range)| {
                let saved = *snapshot.0.get(control.name())?;
                fit(range, saved).map(|value| (control, value))
            })
            .collect();
        Self {
            autos,
            values,
            fov: snapshot.0.get(FOV_KEY).copied().and_then(Fov::from_saved),
        }
    }

    /// Add HDR off (backlight compensation `0`), when the camera has it.
    fn with_hdr_off(mut self, state: &CameraState) -> Self {
        let backlight = state
            .controls
            .iter()
            .find(|(control, _)| *control == CameraControl::BacklightCompensation);
        if let Some((_, range)) = backlight
            && range.supports(0)
        {
            self.values
                .retain(|(control, _)| *control != CameraControl::BacklightCompensation);
            self.values.push((CameraControl::BacklightCompensation, 0));
        }
        self
    }
}

/// The controls the panel shows, with their ranges: all but backlight
/// compensation.
fn panel_controls(state: &CameraState) -> impl Iterator<Item = (CameraControl, &ControlRange)> {
    state
        .controls
        .iter()
        .filter(|(control, _)| Control::from_camera(*control).is_some())
        .map(|(control, range)| (*control, range))
}

/// `value` brought into the control's range, or `None` if the camera lists
/// the values it accepts and this isn't one of them.
fn fit(range: &ControlRange, value: i32) -> Option<i32> {
    let value = value.clamp(range.min, range.min.max(range.max));
    range.supports(value).then_some(value)
}

/// The value `fraction` of the way from the range's minimum to its maximum.
#[expect(
    clippy::cast_possible_truncation,
    reason = "the result lies between two i32 bounds, so it fits"
)]
fn fraction_of(range: &ControlRange, fraction: f64) -> i32 {
    let span = f64::from(range.max) - f64::from(range.min);
    (f64::from(range.min) + span * fraction).round() as i32
}

/// What to save for the camera in `state` with field of view `fov`: every
/// panel control, every automatic mode, and the field of view. Backlight
/// compensation isn't saved, because HDR is forced off rather than chosen.
fn snapshot(state: &CameraState, fov: Option<Fov>) -> CameraControls {
    let mut saved = CameraControls::default();
    for (control, range) in panel_controls(state) {
        saved.0.insert(control.name().to_owned(), range.current);
    }
    for (toggle, auto) in &state.autos {
        saved
            .0
            .insert(toggle.name().to_owned(), i32::from(auto.current));
    }
    if let Some(fov) = fov {
        saved.0.insert(FOV_KEY.to_owned(), i32::from(fov.to_byte()));
    }
    saved
}

/// The camera's state as the panel shows it.
fn panel_rows(state: &CameraState) -> (Vec<ControlInfo>, Vec<AutoInfo>) {
    let controls = state
        .controls
        .iter()
        .filter_map(|(control, range)| {
            Some(ControlInfo {
                control: Control::from_camera(*control)?,
                min: range.min,
                max: range.max,
                default: range.default,
                current: range.current,
                choices: choices(range),
            })
        })
        .collect();
    let autos = state
        .autos
        .iter()
        .map(|(toggle, auto)| AutoInfo {
            auto: Auto::from_camera(*toggle),
            on: auto.current,
            default: auto.default,
        })
        .collect();
    (controls, autos)
}

fn choices(range: &ControlRange) -> Vec<i32> {
    if range.value_mask.is_none() {
        return Vec::new();
    }
    (range.min..=range.max)
        .filter(|value| range.supports(*value))
        .collect()
}

#[cfg(test)]
mod tests {
    use openlogi_camera::AutoState;
    use openlogi_core::config::Config;

    use super::*;

    fn range(min: i32, max: i32, default: i32, current: i32) -> ControlRange {
        ControlRange {
            min,
            max,
            default,
            current,
            value_mask: None,
        }
    }

    fn brio_state() -> CameraState {
        CameraState {
            controls: vec![
                (CameraControl::Zoom, range(100, 500, 100, 100)),
                (CameraControl::Brightness, range(0, 255, 128, 128)),
                (CameraControl::Contrast, range(0, 255, 128, 128)),
                (CameraControl::BacklightCompensation, range(0, 1, 0, 1)),
                (
                    CameraControl::PowerLineFrequency,
                    ControlRange {
                        value_mask: Some(0b0110),
                        ..range(0, 3, 2, 1)
                    },
                ),
            ],
            autos: vec![(
                AutoToggle::Exposure,
                AutoState {
                    current: false,
                    default: true,
                },
            )],
        }
    }

    fn value(plan: &Plan, control: CameraControl) -> Option<i32> {
        plan.values
            .iter()
            .find(|(c, _)| *c == control)
            .map(|(_, v)| *v)
    }

    #[test]
    fn default_restores_the_camera_defaults_and_the_wide_view() {
        let plan = Plan::builtin(builtin(DEFAULT_PROFILE).expect("built in"), &brio_state());

        assert_eq!(value(&plan, CameraControl::Brightness), Some(128));
        assert_eq!(value(&plan, CameraControl::PowerLineFrequency), Some(2));
        assert_eq!(plan.autos, [(AutoToggle::Exposure, true)]);
        assert_eq!(plan.fov, Some(Fov::Wide));
    }

    #[test]
    fn a_look_profile_scales_to_the_range_and_keeps_the_room_settings() {
        let plan = Plan::builtin(builtin("streaming").expect("built in"), &brio_state());

        // 0.58 of 0–255, rounded.
        assert_eq!(value(&plan, CameraControl::Contrast), Some(148));
        assert_eq!(value(&plan, CameraControl::PowerLineFrequency), Some(1));
        assert_eq!(plan.fov, None);
    }

    #[test]
    fn no_profile_chooses_hdr() {
        let state = brio_state();
        for profile in &BUILTINS {
            let plan = Plan::builtin(profile, &state);
            assert_eq!(value(&plan, CameraControl::BacklightCompensation), None);
        }
        let mut saved = snapshot(&state, None);
        saved
            .0
            .insert(CameraControl::BacklightCompensation.name().to_owned(), 1);
        let plan = Plan::saved(&saved, &state);
        assert_eq!(value(&plan, CameraControl::BacklightCompensation), None);
    }

    #[test]
    fn every_write_turns_hdr_off() {
        let state = brio_state();
        let plan = Plan::default().with_hdr_off(&state);
        assert_eq!(value(&plan, CameraControl::BacklightCompensation), Some(0));

        let without = CameraState::default();
        assert!(Plan::default().with_hdr_off(&without).values.is_empty());
    }

    #[test]
    fn a_saved_snapshot_round_trips_with_its_field_of_view() {
        let state = brio_state();
        let saved = snapshot(&state, Some(Fov::Narrow));
        assert_eq!(saved.0.get(FOV_KEY), Some(&2));
        assert!(
            !saved
                .0
                .contains_key(CameraControl::BacklightCompensation.name())
        );

        let plan = Plan::saved(&saved, &state);
        assert_eq!(plan.fov, Some(Fov::Narrow));
        assert_eq!(value(&plan, CameraControl::Zoom), Some(100));
        assert_eq!(plan.autos, [(AutoToggle::Exposure, false)]);
    }

    #[test]
    fn saved_values_outside_what_the_camera_takes_are_fitted_or_dropped() {
        let state = brio_state();
        let mut saved = CameraControls::default();
        saved.0.insert("zoom".to_owned(), 9_000);
        saved.0.insert("power_line_frequency".to_owned(), 3);
        saved.0.insert(FOV_KEY.to_owned(), 7);

        let plan = Plan::saved(&saved, &state);

        assert_eq!(value(&plan, CameraControl::Zoom), Some(500));
        assert_eq!(value(&plan, CameraControl::PowerLineFrequency), None);
        assert_eq!(plan.fov, None);
    }

    #[test]
    fn anti_flicker_lists_its_choices() {
        let (controls, _) = panel_rows(&brio_state());
        let flicker = controls
            .iter()
            .find(|row| row.control == Control::PowerLineFrequency)
            .expect("listed");
        assert_eq!(flicker.choices, [1, 2]);
        assert!(
            controls
                .iter()
                .all(|row| row.control != Control::Zoom || row.choices.is_empty())
        );
    }

    #[test]
    fn the_field_of_view_key_survives_a_config_round_trip() {
        let key = "camera:046d:0944";
        let mut config = Config::default();
        config.set_camera_controls(key, snapshot(&brio_state(), Some(Fov::Medium)));

        let text = toml::to_string(&config).expect("serializes");
        let loaded: Config = toml::from_str(&text).expect("loads");

        let saved = loaded.camera_controls(key).expect("saved");
        assert_eq!(saved.0.get(FOV_KEY), Some(&1));
        assert_eq!(saved.0.get("brightness"), Some(&128));
    }
}
