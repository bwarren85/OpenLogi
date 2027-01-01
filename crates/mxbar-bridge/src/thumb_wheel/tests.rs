use openlogi_core::app::AppProfileKey;
use openlogi_core::binding::{Action, Binding};
use openlogi_core::config::{Config, ConfigKey, ThumbwheelSensitivity};

use super::*;

const APP: &str = "com.apple.Safari";

fn key() -> ConfigKey {
    ConfigKey::legacy_model("2b042")
}

fn stored(config: &Config) -> (Action, Action) {
    let bindings = &config.device(&key()).bindings;
    (
        bindings.get(&UP).map(Binding::click_action).unwrap(),
        bindings.get(&DOWN).map(Binding::click_action).unwrap(),
    )
}

fn sensitivity(config: &Config) -> u8 {
    config.thumbwheel_sensitivity(&key()).into_inner()
}

const NATIVE: (Action, Action) = (Action::HorizontalScrollLeft, Action::HorizontalScrollRight);
const MIRRORED: (Action, Action) = (Action::HorizontalScrollRight, Action::HorizontalScrollLeft);

#[test]
fn a_fresh_wheel_is_normal_at_full_speed() {
    let wheel = read(&Config::default(), &key());
    assert!((wheel.speed - 1.0).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert!(wheel.apps.is_empty());
}

#[test]
fn normal_at_full_speed_is_left_to_the_mouse() {
    let mut config = Config::default();
    set_reversed(&mut config, &key(), None, true);
    set_reversed(&mut config, &key(), None, false);
    assert_eq!(
        config.thumbwheel_sensitivity(&key()),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(stored(&config), NATIVE);
}

#[test]
fn reversed_at_full_speed_runs_the_agent_at_its_top_speed() {
    let mut config = Config::default();
    set_reversed(&mut config, &key(), None, true);
    // Stored as the default actions, which the agent runs mirrored.
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(stored(&config), NATIVE);
    let wheel = read(&config, &key());
    assert!((wheel.speed - 1.0).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(true));
}

#[test]
fn a_slower_wheel_stores_normal_mirrored_and_shows_it_normal() {
    let mut config = Config::default();
    set_speed(&mut config, &key(), 0.5);
    assert_eq!(sensitivity(&config), 50);
    assert_eq!(stored(&config), MIRRORED);
    let wheel = read(&config, &key());
    assert!((wheel.speed - 0.5).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));

    set_reversed(&mut config, &key(), None, true);
    assert_eq!(sensitivity(&config), 50);
    assert_eq!(read(&config, &key()).all_apps.is_reversed(), Some(true));

    set_speed(&mut config, &key(), 1.0);
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(read(&config, &key()).all_apps.is_reversed(), Some(true));
}

#[test]
fn the_agents_default_is_never_stored_for_it() {
    let mut config = Config::default();
    let default = f32::from(ThumbwheelSensitivity::DEFAULT.into_inner());
    set_speed(&mut config, &key(), default / AGENT_AT_NATIVE);
    assert_ne!(
        config.thumbwheel_sensitivity(&key()),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(read(&config, &key()).all_apps.is_reversed(), Some(false));
}

#[test]
fn one_app_can_reverse_while_all_apps_stay_normal() {
    let mut config = Config::default();
    set_reversed(&mut config, &key(), Some(APP), true);
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(stored(&config), MIRRORED);
    let wheel = read(&config, &key());
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert_eq!(wheel.pair(Some(APP)).is_reversed(), Some(true));

    reset(&mut config, &key(), Some(APP));
    assert!(
        config
            .device(&key())
            .per_app_overrides(&AppProfileKey::new(APP))
            .is_none()
    );
    assert_eq!(
        config.thumbwheel_sensitivity(&key()),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(stored(&config), NATIVE);
}

#[test]
fn other_actions_show_as_chosen() {
    let mut config = Config::default();
    set_action(&mut config, &key(), None, true, Action::VolumeUp);
    assert_eq!(sensitivity(&config), 100);
    let wheel = read(&config, &key());
    assert_eq!(wheel.all_apps.up, Action::VolumeUp);
    assert_eq!(wheel.all_apps.down, Action::HorizontalScrollRight);
    assert_eq!(wheel.all_apps.is_reversed(), None);

    reset(&mut config, &key(), None);
    assert_eq!(read(&config, &key()).all_apps.is_reversed(), Some(false));
    assert_eq!(
        config.thumbwheel_sensitivity(&key()),
        ThumbwheelSensitivity::DEFAULT
    );
}
