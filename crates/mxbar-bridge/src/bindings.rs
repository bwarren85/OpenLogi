//! What each mouse control does, for the button-mapping screens.
//!
//! The controls each mouse offers are fixed here, one list per model, as the
//! plan asks: no generic geometry. Reads go through `openlogi-core`'s
//! effective-binding projection, and every edit through its `Config` methods,
//! so the agent dispatches exactly what the screen shows.
//!
//! Two MXBar rules live here, beside the catalog they filter: the Actions Ring
//! is never offered or written, and three controls default to Options+'s
//! setup rather than upstream's: the haptic panel opens Mission Control (not
//! the Actions Ring), the gesture button does Options+'s "Window navigation",
//! and the button behind the wheel switches the wheel mode (not DPI presets).

mod service;
#[cfg(test)]
mod tests;

use std::collections::BTreeMap;
use std::str::FromStr;

use openlogi_core::app::AppProfileKey;
use openlogi_core::binding::{
    Action, Binding, ButtonId, DragHoldBinding, GestureDirection, KeyCombo, LongPressBinding,
    WheelHoldBinding, default_binding_for,
};
use openlogi_core::bindings::button_bindings_for;
use openlogi_core::config::{Config, ConfigKey};

pub use service::BindingError;

use crate::devices::MouseId;
use crate::pointer::Target;
use crate::thumb_wheel;

/// A control on a mouse that can be given an action. The left and right
/// buttons aren't here: they always click.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum MouseControl {
    Middle,
    Back,
    Forward,
    /// The button behind the wheel (ModeShift).
    ModeShift,
    /// Turning the thumb wheel, up and down.
    ThumbWheel,
    /// The button under the thumb.
    GestureButton,
    /// The MX Master 4's haptic sense panel.
    HapticPanel,
}

/// The MX Master 4's controls, front to side.
const MASTER_CONTROLS: [MouseControl; 7] = [
    MouseControl::Middle,
    MouseControl::ModeShift,
    MouseControl::ThumbWheel,
    MouseControl::Back,
    MouseControl::Forward,
    MouseControl::GestureButton,
    MouseControl::HapticPanel,
];

/// The MX Anywhere 3S's controls, front to side. It has no thumb wheel.
const ANYWHERE_CONTROLS: [MouseControl; 4] = [
    MouseControl::Middle,
    MouseControl::ModeShift,
    MouseControl::Back,
    MouseControl::Forward,
];

impl MouseControl {
    pub(crate) fn all_on(mouse: MouseId) -> &'static [MouseControl] {
        match mouse {
            MouseId::Master => &MASTER_CONTROLS,
            MouseId::Anywhere => &ANYWHERE_CONTROLS,
        }
    }

    /// The config button behind this control. The thumb wheel has two, one
    /// per direction; this is its "up" half.
    fn button(self) -> ButtonId {
        match self {
            Self::Middle => ButtonId::MiddleClick,
            Self::Back => ButtonId::Back,
            Self::Forward => ButtonId::Forward,
            Self::ModeShift => ButtonId::DpiToggle,
            Self::ThumbWheel => ButtonId::ThumbwheelScrollUp,
            Self::GestureButton => ButtonId::GestureButton,
            Self::HapticPanel => ButtonId::HapticPanel,
        }
    }

    /// Every config button this control owns.
    fn buttons(self) -> Vec<ButtonId> {
        match self {
            Self::ThumbWheel => vec![ButtonId::ThumbwheelScrollUp, ButtonId::ThumbwheelScrollDown],
            other => vec![other.button()],
        }
    }

    /// A separate action when held. Not on the thumb wheel, which turns
    /// rather than presses.
    fn can_hold(self) -> bool {
        self != Self::ThumbWheel
    }

    fn can_gesture(self) -> bool {
        self.button().supports_gesture_mode()
    }
}

/// One action, as the screens show and pick it. `id` round-trips the exact
/// action; Swift treats it as opaque.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ActionChoice {
    pub id: String,
    pub label: String,
    /// The catalog group it's listed under.
    pub category: String,
}

/// A gesture direction.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Direction {
    Up,
    Down,
    Left,
    Right,
    /// Pressed and released without a swipe.
    Click,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct DirectionAction {
    pub direction: Direction,
    pub action: ActionChoice,
}

/// What a control does in the "All apps" profile.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Enum)]
pub enum ControlBinding {
    Single {
        action: ActionChoice,
    },
    /// One action on a press, another when held.
    TapAndHold {
        tap: ActionChoice,
        hold: ActionChoice,
    },
    /// Hold and swipe.
    Gesture {
        directions: Vec<DirectionAction>,
    },
    /// Hold to scroll sideways with the wheel; `click` on a plain press.
    WheelHold {
        click: ActionChoice,
    },
    ThumbWheel {
        up: ActionChoice,
        down: ActionChoice,
    },
}

/// One control as the mapping screen shows it.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct ControlState {
    pub control: MouseControl,
    pub binding: ControlBinding,
    /// The open app's override, when it has one. For the thumb wheel this is
    /// the "up" half; `app_override_down` is the other.
    pub app_override: Option<ActionChoice>,
    pub app_override_down: Option<ActionChoice>,
    pub can_hold: bool,
    pub can_gesture: bool,
    /// Already MXBar's default, so Reset has nothing to do.
    pub is_default: bool,
    /// For the thumb wheel, in the profile shown: whether turning it up
    /// scrolls right. `None` when it isn't set to scroll sideways at all, so
    /// there's no direction to reverse.
    pub thumb_wheel_reversed: Option<bool>,
}

/// A mouse's controls, in the "All apps" profile or one app's.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct BindingsPanel {
    pub mouse: MouseId,
    /// The app profile shown, by bundle id; `None` for all apps.
    pub app: Option<String>,
    pub controls: Vec<ControlState>,
    /// Every app with its own profile on this mouse, by bundle id.
    pub apps: Vec<String>,
}

/// Which action of a control an edit sets.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum BindingSlot {
    /// A press. In an app profile this is the only slot.
    Tap,
    /// Held past the long-press threshold. Setting "Do Nothing" removes it.
    Hold,
    Direction {
        direction: Direction,
    },
    ThumbUp,
    ThumbDown,
}

impl From<Direction> for GestureDirection {
    fn from(direction: Direction) -> Self {
        match direction {
            Direction::Up => Self::Up,
            Direction::Down => Self::Down,
            Direction::Left => Self::Left,
            Direction::Right => Self::Right,
            Direction::Click => Self::Click,
        }
    }
}

impl From<GestureDirection> for Direction {
    fn from(direction: GestureDirection) -> Self {
        match direction {
            GestureDirection::Up => Self::Up,
            GestureDirection::Down => Self::Down,
            GestureDirection::Left => Self::Left,
            GestureDirection::Right => Self::Right,
            GestureDirection::Click => Self::Click,
        }
    }
}

/// Upstream's catalog without what MXBar never offers: the Actions Ring (no
/// overlay ships), Easy-Switch (unused here) and keypad paging (no keypad).
pub(crate) fn offered(action: &Action) -> bool {
    !matches!(
        action,
        Action::ShowActionsRing
            | Action::EasySwitchChannel1
            | Action::EasySwitchChannel2
            | Action::EasySwitchChannel3
            | Action::PreviousKeypadPage
            | Action::NextKeypadPage
    )
}

/// The actions the picker lists, in upstream's catalog order.
pub(crate) fn catalog() -> Vec<ActionChoice> {
    Action::catalog()
        .iter()
        .filter(|action| offered(action))
        .map(choice)
        .collect()
}

pub(crate) fn choice(action: &Action) -> ActionChoice {
    ActionChoice {
        // An `Action` always serializes; the fallback is never reached.
        id: serde_json::to_string(action).unwrap_or_default(),
        label: action.label(),
        category: action.category().label().to_owned(),
    }
}

/// The action an `ActionChoice` id names, if MXBar offers it.
pub(crate) fn action_for(id: &str) -> Option<Action> {
    serde_json::from_str::<Action>(id)
        .ok()
        .filter(|action| offered(action) || matches!(action, Action::CustomShortcut(_)))
}

/// A recorded shortcut, such as "Cmd+Shift+K", as an action.
pub(crate) fn shortcut(keys: &str) -> Option<ActionChoice> {
    KeyCombo::from_str(keys)
        .ok()
        .map(|combo| choice(&Action::CustomShortcut(combo)))
}

/// The buttons whose MXBar default differs from upstream's. The agent
/// falls back to upstream's for a button with nothing stored, so MXBar
/// stores its own (see [`missing_defaults`]).
const OWN_DEFAULTS: [ButtonId; 5] = [
    ButtonId::HapticPanel,
    ButtonId::GestureButton,
    ButtonId::DpiToggle,
    ButtonId::Back,
    ButtonId::Forward,
];

/// MXBar's default for `button`: Options+'s setup where it differs from
/// upstream's, otherwise upstream's.
pub(crate) fn default_for(button: ButtonId) -> Binding {
    match button {
        ButtonId::HapticPanel => Binding::Single(Action::MissionControl),
        // Options+'s "Window navigation" preset.
        ButtonId::GestureButton => Binding::Gesture(BTreeMap::from([
            (GestureDirection::Left, Action::PreviousDesktop),
            (GestureDirection::Right, Action::NextDesktop),
            (GestureDirection::Up, Action::MissionControl),
            (GestureDirection::Down, Action::AppExpose),
            (GestureDirection::Click, Action::MissionControl),
        ])),
        // The agent always diverts this button, so its firmware wheel-mode
        // switch only happens when the binding asks for it.
        ButtonId::DpiToggle => Binding::Single(Action::ToggleSmartShift),
        // Finder and Safari ignore a plain button 4/5 click (upstream's
        // default) but both have Back and Forward menu items, which these
        // press.
        ButtonId::Back => Binding::Single(Action::BrowserBack),
        ButtonId::Forward => Binding::Single(Action::BrowserForward),
        other => default_binding_for(other),
    }
}

/// The buttons on `mouse` that `key` has never stored a binding for and
/// whose MXBar default differs from upstream's, so the agent would run
/// upstream's until MXBar writes its own.
pub(crate) fn missing_defaults(config: &Config, key: &ConfigKey, mouse: MouseId) -> Vec<ButtonId> {
    let stored = &config.device(key).bindings;
    let on_mouse: Vec<ButtonId> = MouseControl::all_on(mouse)
        .iter()
        .flat_map(|control| control.buttons())
        .collect();
    OWN_DEFAULTS
        .into_iter()
        .filter(|button| on_mouse.contains(button) && !stored.contains_key(button))
        .collect()
}

/// The defaults to save before showing `mouse`'s panel, stored under `key`.
/// A mouse that can't have them saved (see [`Target::takes_defaults`]) gets
/// them in `config` alone, so the panel still shows MXBar's.
pub(crate) fn defaults_to_save(
    config: &mut Config,
    target: &Target,
    key: &ConfigKey,
    mouse: MouseId,
) -> Vec<ButtonId> {
    let missing = missing_defaults(config, key, mouse);
    if target.takes_defaults() {
        return missing;
    }
    write_defaults(config, key, &missing);
    Vec::new()
}

/// Store MXBar's default for `button` if nothing is, before an edit that
/// would otherwise build on upstream's.
fn seed_default(config: &mut Config, key: &ConfigKey, button: ButtonId) {
    if OWN_DEFAULTS.contains(&button) && !config.device(key).bindings.contains_key(&button) {
        write_defaults(config, key, &[button]);
    }
}

/// Write MXBar's default for each of `buttons`.
pub(crate) fn write_defaults(config: &mut Config, key: &ConfigKey, buttons: &[ButtonId]) {
    config.edit_device(key, |device| {
        for &button in buttons {
            device.bindings.insert(button, default_for(button));
        }
    });
}

/// Write MXBar's defaults for every control of `targets` that has none
/// stored; `targets` pairs a mouse with its config key. Returns whether
/// anything changed.
pub(crate) fn fill_missing_defaults(config: &mut Config, targets: &[(MouseId, ConfigKey)]) -> bool {
    let mut changed = false;
    for (mouse, key) in targets {
        let missing = missing_defaults(config, key, *mouse);
        changed |= !missing.is_empty();
        write_defaults(config, key, &missing);
    }
    changed
}

/// The mapping screen's view of `mouse`, for all apps or for `app`.
pub(crate) fn panel(
    config: &Config,
    key: &ConfigKey,
    mouse: MouseId,
    app: Option<String>,
) -> BindingsPanel {
    let global = button_bindings_for(config, Some(key), None, None);
    let device = config.device(key);
    let stored = &device.bindings;
    let overrides = app
        .as_deref()
        .and_then(|app| device.per_app_overrides(&AppProfileKey::new(app)));
    // The thumb wheel as it scrolls, which isn't always as it's stored.
    let wheel = thumb_wheel::read(config, key);
    let controls = MouseControl::all_on(mouse)
        .iter()
        .map(|&control| {
            if control == MouseControl::ThumbWheel {
                return thumb_wheel_state(&wheel, app.as_deref());
            }
            let button = control.button();
            let binding = global
                .get(&button)
                .cloned()
                .unwrap_or_else(|| default_for(button));
            ControlState {
                control,
                binding: project(&binding),
                app_override: overrides.and_then(|map| map.get(&button)).map(choice),
                app_override_down: None,
                can_hold: control.can_hold(),
                can_gesture: control.can_gesture(),
                is_default: is_default(control, stored),
                thumb_wheel_reversed: None,
            }
        })
        .collect();
    BindingsPanel {
        mouse,
        app,
        controls,
        apps: device
            .per_app_bindings
            .keys()
            .map(|app| app.as_str().to_owned())
            .collect(),
    }
}

/// The thumb wheel's row, from the wheel as it scrolls.
fn thumb_wheel_state(wheel: &thumb_wheel::Wheel, app: Option<&str>) -> ControlState {
    let control = MouseControl::ThumbWheel;
    let app_pair = app.and_then(|app| wheel.apps.get(app));
    ControlState {
        control,
        binding: ControlBinding::ThumbWheel {
            up: choice(&wheel.all_apps.up),
            down: choice(&wheel.all_apps.down),
        },
        app_override: app_pair.map(|pair| choice(&pair.up)),
        app_override_down: app_pair.map(|pair| choice(&pair.down)),
        can_hold: control.can_hold(),
        can_gesture: control.can_gesture(),
        is_default: wheel.all_apps.is_reversed() == Some(false),
        thumb_wheel_reversed: wheel.pair(app).is_reversed(),
    }
}

/// Whether every button of `control` stores MXBar's default (or nothing).
/// The haptic panel only counts once its default is stored: with nothing
/// stored the agent runs upstream's Actions Ring.
fn is_default(control: MouseControl, stored: &BTreeMap<ButtonId, Binding>) -> bool {
    let all_default = control.buttons().iter().all(|&button| {
        stored
            .get(&button)
            .is_none_or(|binding| *binding == default_for(button))
    });
    all_default
        && (control != MouseControl::HapticPanel || stored.contains_key(&ButtonId::HapticPanel))
}

fn project(binding: &Binding) -> ControlBinding {
    match binding {
        Binding::Single(action) => ControlBinding::Single {
            action: choice(action),
        },
        Binding::LongPress(pair) => ControlBinding::TapAndHold {
            tap: choice(pair.short()),
            hold: choice(pair.long()),
        },
        Binding::Gesture(map) => ControlBinding::Gesture {
            directions: GestureDirection::ALL
                .into_iter()
                .map(|direction| DirectionAction {
                    direction: direction.into(),
                    action: choice(map.get(&direction).unwrap_or(&Action::None)),
                })
                .collect(),
        },
        Binding::WheelHold(hold) => ControlBinding::WheelHold {
            click: choice(hold.click()),
        },
        // Emmex has no screen for drag holds and never writes one. One made
        // elsewhere shows as its click, and an edit to the click keeps the drag.
        Binding::DragHold(hold) => ControlBinding::Single {
            action: choice(hold.click()),
        },
    }
}

/// Why an edit was refused before anything was saved.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) enum EditRefused {
    /// An app profile holds one action per button: no hold or gestures.
    OnlyTapInApps,
    /// The control has no such slot.
    NoSuchSlot,
}

/// Set one action of `control`, in all apps or in `app`'s profile.
pub(crate) fn set_action(
    config: &mut Config,
    key: &ConfigKey,
    app: Option<&str>,
    control: MouseControl,
    slot: BindingSlot,
    action: Action,
) -> Result<(), EditRefused> {
    let button = match (control, slot) {
        // The thumb wheel's own rules decide how its actions are stored.
        (MouseControl::ThumbWheel, BindingSlot::ThumbUp | BindingSlot::ThumbDown) => {
            let up = matches!(slot, BindingSlot::ThumbUp);
            thumb_wheel::set_action(config, key, app, up, action);
            return Ok(());
        }
        (MouseControl::ThumbWheel, _) | (_, BindingSlot::ThumbUp | BindingSlot::ThumbDown) => {
            return Err(EditRefused::NoSuchSlot);
        }
        (control, _) => control.button(),
    };
    if let Some(app) = app {
        if matches!(slot, BindingSlot::Hold | BindingSlot::Direction { .. }) {
            return Err(EditRefused::OnlyTapInApps);
        }
        config.edit_device(key, |device| {
            device.set_per_app_binding(&AppProfileKey::new(app), button, Some(action));
        });
        return Ok(());
    }
    let current = config
        .device(key)
        .bindings
        .get(&button)
        .cloned()
        .unwrap_or_else(|| default_for(button));
    let binding = match slot {
        BindingSlot::Tap | BindingSlot::ThumbUp | BindingSlot::ThumbDown => match current {
            Binding::LongPress(pair) => {
                Binding::LongPress(LongPressBinding::new(action, pair.long().clone()))
            }
            Binding::WheelHold(_) => {
                Binding::WheelHold(WheelHoldBinding::horizontal_scroll(action))
            }
            Binding::DragHold(hold) => Binding::DragHold(DragHoldBinding::new(action, hold.drag())),
            Binding::Gesture(mut map) => {
                map.insert(GestureDirection::Click, action);
                Binding::Gesture(map)
            }
            Binding::Single(_) => Binding::Single(action),
        },
        BindingSlot::Hold => {
            if !control.can_hold() {
                return Err(EditRefused::NoSuchSlot);
            }
            let tap = current.click_action();
            if action == Action::None {
                Binding::Single(tap)
            } else {
                Binding::LongPress(LongPressBinding::new(tap, action))
            }
        }
        BindingSlot::Direction { direction } => {
            if !control.can_gesture() {
                return Err(EditRefused::NoSuchSlot);
            }
            seed_default(config, key, button);
            config.edit_device(key, |device| {
                device.set_gesture_direction(button, direction.into(), action);
            });
            return Ok(());
        }
    };
    config.edit_device(key, |device| device.bindings.insert(button, binding));
    Ok(())
}

/// Turn hold-and-swipe on or off for `control`. Turning it off keeps the
/// swipes so turning it back on restores them (upstream's own stash).
pub(crate) fn set_gesture_mode(
    config: &mut Config,
    key: &ConfigKey,
    control: MouseControl,
    on: bool,
) -> Result<(), EditRefused> {
    if !control.can_gesture() {
        return Err(EditRefused::NoSuchSlot);
    }
    seed_default(config, key, control.button());
    config.edit_device(key, |device| device.set_gesture_mode(control.button(), on));
    Ok(())
}

/// Put `control` back to MXBar's default in all apps, or drop `app`'s
/// override so the control follows all apps again.
pub(crate) fn reset(
    config: &mut Config,
    key: &ConfigKey,
    app: Option<&str>,
    control: MouseControl,
) {
    if control == MouseControl::ThumbWheel {
        thumb_wheel::reset(config, key, app);
        return;
    }
    config.edit_device(key, |device| {
        for button in control.buttons() {
            match app {
                Some(app) => device.set_per_app_binding(&AppProfileKey::new(app), button, None),
                None => {
                    device.bindings.insert(button, default_for(button));
                }
            }
        }
    });
}
