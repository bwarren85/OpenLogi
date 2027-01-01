//! The thumb wheel's speed and its two actions, kept in step with how the
//! agent actually scrolls.
//!
//! The agent leaves the wheel to the mouse (native scrolling) while every
//! profile keeps the default actions and the speed is 1×. Any other setting
//! makes the agent take the wheel over, and when it does, its "Scroll Left"
//! and "Scroll Right" come out the other way round from the mouse's own. So
//! MXBar stores sideways scrolls mirrored whenever the agent has the wheel,
//! and reads them back mirrored, so the screen always says what the wheel
//! does. Every thumb wheel read and write goes through here.
//!
//! The agent also scrolls much more slowly than the mouse: tried on the MX
//! Master 4, its top speed is what feels like the mouse's own. So speeds are
//! fractions of native, with 1× stored as the agent's maximum whenever the
//! agent has the wheel. That also keeps a reversed wheel at 1× with the agent,
//! since the maximum isn't the agent's default.

use std::collections::BTreeMap;

use openlogi_core::app::AppProfileKey;
use openlogi_core::binding::{Action, Binding, ButtonId, default_binding};
use openlogi_core::config::{Config, ConfigKey, ThumbwheelSensitivity};

const UP: ButtonId = ButtonId::ThumbwheelScrollUp;
const DOWN: ButtonId = ButtonId::ThumbwheelScrollDown;

/// What turning the wheel up and down does.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct Pair {
    pub up: Action,
    pub down: Action,
}

impl Pair {
    /// The out-of-the-box actions: native sideways scrolling.
    fn normal() -> Self {
        Self {
            up: default_binding(UP),
            down: default_binding(DOWN),
        }
    }

    fn reversed() -> Self {
        Self::normal().mirrored()
    }

    /// Left and right swapped in both actions; anything else kept.
    fn mirrored(&self) -> Self {
        Self {
            up: mirror(&self.up),
            down: mirror(&self.down),
        }
    }

    /// Whether this scrolls the other way from normal. `None` when it isn't
    /// sideways scrolling, so there's no direction to reverse.
    pub(crate) fn is_reversed(&self) -> Option<bool> {
        if *self == Self::normal() {
            Some(false)
        } else if *self == Self::reversed() {
            Some(true)
        } else {
            None
        }
    }
}

/// Whether an app's overrides give the thumb wheel its own actions.
fn overrides_wheel(overrides: &BTreeMap<ButtonId, Action>) -> bool {
    overrides.contains_key(&UP) || overrides.contains_key(&DOWN)
}

fn mirror(action: &Action) -> Action {
    match action {
        Action::HorizontalScrollLeft => Action::HorizontalScrollRight,
        Action::HorizontalScrollRight => Action::HorizontalScrollLeft,
        other => other.clone(),
    }
}

/// The agent's speed that matches the mouse's own scrolling: its maximum.
/// Measured by feel on the MX Master 4.
const AGENT_AT_NATIVE: f32 = 100.0;

/// The slowest speed offered, as a fraction of native.
pub(crate) const SLOWEST: f32 = 0.1;

/// The thumb wheel as the screen shows it: what each profile's wheel does
/// and the speed the user chose.
#[derive(Debug, Clone, PartialEq)]
pub(crate) struct Wheel {
    /// How fast it scrolls, as a fraction of the mouse's own speed:
    /// [`SLOWEST`] to 1.
    pub speed: f32,
    pub all_apps: Pair,
    /// Apps with their own thumb wheel actions.
    pub apps: BTreeMap<String, Pair>,
}

impl Wheel {
    /// What the wheel does in `app` (or in all apps).
    pub(crate) fn pair(&self, app: Option<&str>) -> &Pair {
        app.and_then(|app| self.apps.get(app))
            .unwrap_or(&self.all_apps)
    }

    /// Make the wheel do `pair` in `app` (or in all apps).
    fn set_pair(&mut self, app: Option<&str>, pair: Pair) {
        match app {
            Some(app) => {
                self.apps.insert(app.to_owned(), pair);
            }
            None => self.all_apps = pair,
        }
    }

    /// Anything but normal sideways scrolling at full speed, which only the
    /// agent can do.
    fn needs_agent(&self) -> bool {
        self.speed < 1.0
            || std::iter::once(&self.all_apps)
                .chain(self.apps.values())
                .any(|pair| *pair != Pair::normal())
    }
}

/// The agent's setting for `speed`. Never its default, which would hand the
/// wheel back to the mouse.
fn agent_sensitivity(speed: f32) -> ThumbwheelSensitivity {
    let sensitivity =
        ThumbwheelSensitivity::from_rounded(speed.clamp(SLOWEST, 1.0) * AGENT_AT_NATIVE);
    if sensitivity == ThumbwheelSensitivity::DEFAULT {
        ThumbwheelSensitivity::from_rounded(f32::from(sensitivity.into_inner()) + 1.0)
    } else {
        sensitivity
    }
}

/// The speed the agent's `sensitivity` gives, as a fraction of native.
fn speed_of(sensitivity: ThumbwheelSensitivity) -> f32 {
    if sensitivity == ThumbwheelSensitivity::DEFAULT {
        1.0
    } else {
        f32::from(sensitivity.into_inner()) / AGENT_AT_NATIVE
    }
}

/// The wheel's speed on `key`, as a fraction of native. A mouse with no key
/// has the agent's speed for every mouse.
pub(crate) fn speed(config: &Config, key: Option<&ConfigKey>) -> f32 {
    speed_of(
        key.map_or(config.app_settings.thumbwheel_sensitivity, |key| {
            config.thumbwheel_sensitivity(key)
        }),
    )
}

/// The thumb wheel on `key` as it should show.
pub(crate) fn read(config: &Config, key: &ConfigKey) -> Wheel {
    let stored = config.thumbwheel_sensitivity(key);
    let device = config.device(key);
    let global = |button: ButtonId| {
        device
            .bindings
            .get(&button)
            .map_or_else(|| default_binding(button), Binding::click_action)
    };
    let all_apps_stored = Pair {
        up: global(UP),
        down: global(DOWN),
    };
    // Mirror back what the agent runs mirrored: everything, once it has
    // the wheel in that profile.
    let shown = |pair: Pair| {
        if stored != ThumbwheelSensitivity::DEFAULT || pair != Pair::normal() {
            pair.mirrored()
        } else {
            pair
        }
    };
    let apps = device
        .per_app_bindings
        .keys()
        .filter_map(|app| {
            let overrides = device
                .per_app_overrides(app)
                .filter(|overrides| overrides_wheel(overrides))?;
            let effective = Pair {
                up: overrides
                    .get(&UP)
                    .cloned()
                    .unwrap_or_else(|| all_apps_stored.up.clone()),
                down: overrides
                    .get(&DOWN)
                    .cloned()
                    .unwrap_or_else(|| all_apps_stored.down.clone()),
            };
            Some((app.as_str().to_owned(), shown(effective)))
        })
        .collect();
    Wheel {
        speed: speed_of(stored),
        all_apps: shown(all_apps_stored),
        apps,
    }
}

/// Store `wheel` so the agent does what it shows.
pub(crate) fn write(config: &mut Config, key: &ConfigKey, wheel: &Wheel) {
    let speed = if wheel.needs_agent() {
        agent_sensitivity(wheel.speed)
    } else {
        ThumbwheelSensitivity::DEFAULT
    };
    config.set_device_thumbwheel_sensitivity(key, speed);
    let agent_always = speed != ThumbwheelSensitivity::DEFAULT;
    // The default actions at 1× stay native; everything else is the agent's,
    // stored mirrored.
    let stored = |pair: &Pair| {
        if !agent_always && *pair == Pair::normal() {
            pair.clone()
        } else {
            pair.mirrored()
        }
    };
    let all_apps = stored(&wheel.all_apps);
    config.edit_device(key, |device| {
        device.bindings.insert(UP, Binding::Single(all_apps.up));
        device.bindings.insert(DOWN, Binding::Single(all_apps.down));
        // Apps that had their own wheel and no longer do follow all apps again.
        let dropped: Vec<AppProfileKey> = device
            .per_app_bindings
            .keys()
            .filter(|app| !wheel.apps.contains_key(app.as_str()))
            .filter(|app| device.per_app_overrides(app).is_some_and(overrides_wheel))
            .cloned()
            .collect();
        for app in &dropped {
            device.set_per_app_binding(app, UP, None);
            device.set_per_app_binding(app, DOWN, None);
        }
        for (app, pair) in &wheel.apps {
            let app = AppProfileKey::new(app.as_str());
            let pair = stored(pair);
            device.set_per_app_binding(&app, UP, Some(pair.up));
            device.set_per_app_binding(&app, DOWN, Some(pair.down));
        }
    });
}

/// Change the wheel with `change`, then store it.
pub(crate) fn edit(config: &mut Config, key: &ConfigKey, change: impl FnOnce(&mut Wheel)) {
    let mut wheel = read(config, key);
    change(&mut wheel);
    write(config, key, &wheel);
}

/// Set what turning the wheel `up` (or down) does, in all apps or `app`.
pub(crate) fn set_action(
    config: &mut Config,
    key: &ConfigKey,
    app: Option<&str>,
    up: bool,
    action: Action,
) {
    edit(config, key, |wheel| {
        let mut pair = wheel.pair(app).clone();
        if up {
            pair.up = action;
        } else {
            pair.down = action;
        }
        wheel.set_pair(app, pair);
    });
}

/// Make the wheel scroll the other way (or back), in all apps or `app`.
pub(crate) fn set_reversed(
    config: &mut Config,
    key: &ConfigKey,
    app: Option<&str>,
    reversed: bool,
) {
    edit(config, key, |wheel| {
        let pair = if reversed {
            Pair::reversed()
        } else {
            Pair::normal()
        };
        wheel.set_pair(app, pair);
    });
}

/// Back to normal sideways scrolling, or for `app`, back to following all
/// apps.
pub(crate) fn reset(config: &mut Config, key: &ConfigKey, app: Option<&str>) {
    edit(config, key, |wheel| match app {
        Some(app) => {
            wheel.apps.remove(app);
        }
        None => wheel.all_apps = Pair::normal(),
    });
}

/// Set the speed the user chose, as a fraction of native.
pub(crate) fn set_speed(config: &mut Config, key: &ConfigKey, speed: f32) {
    edit(config, key, |wheel| wheel.speed = speed);
}

#[cfg(test)]
mod tests;
