use openlogi_core::binding::{Action, Binding};
use openlogi_core::config::{Config, ThumbwheelSensitivity};

use super::*;

const KEY: &str = "2b042";
const APP: &str = "com.apple.Safari";

fn stored(config: &Config) -> (Action, Action) {
    let bindings = config.stored_bindings(KEY);
    (
        bindings.get(&UP).map(Binding::click_action).unwrap(),
        bindings.get(&DOWN).map(Binding::click_action).unwrap(),
    )
}

fn sensitivity(config: &Config) -> u8 {
    config.thumbwheel_sensitivity(KEY).into_inner()
}

const NATIVE: (Action, Action) = (Action::HorizontalScrollLeft, Action::HorizontalScrollRight);
const MIRRORED: (Action, Action) = (Action::HorizontalScrollRight, Action::HorizontalScrollLeft);

#[test]
fn a_fresh_wheel_is_normal_at_full_speed() {
    let wheel = read(&Config::default(), KEY);
    assert!((wheel.speed - 1.0).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert!(wheel.apps.is_empty());
}

#[test]
fn normal_at_full_speed_is_left_to_the_mouse() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, None, true);
    set_reversed(&mut config, KEY, None, false);
    assert_eq!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(stored(&config), NATIVE);
}

#[test]
fn reversed_at_full_speed_runs_the_agent_at_its_top_speed() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, None, true);
    // Stored as the default actions, which the agent runs mirrored.
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(stored(&config), NATIVE);
    let wheel = read(&config, KEY);
    assert!((wheel.speed - 1.0).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(true));
}

#[test]
fn a_slower_wheel_stores_normal_mirrored_and_shows_it_normal() {
    let mut config = Config::default();
    set_speed(&mut config, KEY, 0.5);
    assert_eq!(sensitivity(&config), 50);
    assert_eq!(stored(&config), MIRRORED);
    let wheel = read(&config, KEY);
    assert!((wheel.speed - 0.5).abs() < f32::EPSILON);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));

    set_reversed(&mut config, KEY, None, true);
    assert_eq!(sensitivity(&config), 50);
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(true));

    set_speed(&mut config, KEY, 1.0);
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(true));
}

#[test]
fn the_agents_default_is_never_stored_for_it() {
    let mut config = Config::default();
    let default = f32::from(ThumbwheelSensitivity::DEFAULT.into_inner());
    set_speed(&mut config, KEY, default / AGENT_AT_NATIVE);
    assert_ne!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(false));
}

#[test]
fn one_app_can_reverse_while_all_apps_stay_normal() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, Some(APP), true);
    assert_eq!(sensitivity(&config), 100);
    assert_eq!(stored(&config), MIRRORED);
    let wheel = read(&config, KEY);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert_eq!(wheel.pair(Some(APP)).is_reversed(), Some(true));

    reset(&mut config, KEY, Some(APP));
    assert!(config.per_app_overrides(KEY, APP).is_none());
    assert_eq!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(stored(&config), NATIVE);
}

#[test]
fn other_actions_show_as_chosen() {
    let mut config = Config::default();
    set_action(&mut config, KEY, None, true, Action::VolumeUp);
    assert_eq!(sensitivity(&config), 100);
    let wheel = read(&config, KEY);
    assert_eq!(wheel.all_apps.up, Action::VolumeUp);
    assert_eq!(wheel.all_apps.down, Action::HorizontalScrollRight);
    assert_eq!(wheel.all_apps.is_reversed(), None);

    reset(&mut config, KEY, None);
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(false));
    assert_eq!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
}
