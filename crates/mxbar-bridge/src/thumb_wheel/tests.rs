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

fn speed(times_normal: f32) -> ThumbwheelSensitivity {
    ThumbwheelSensitivity::from_rounded(
        f32::from(ThumbwheelSensitivity::DEFAULT.into_inner()) * times_normal,
    )
}

#[test]
fn a_fresh_wheel_is_normal_at_one_times() {
    let wheel = read(&Config::default(), KEY);
    assert_eq!(wheel.speed, ThumbwheelSensitivity::DEFAULT);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert!(wheel.apps.is_empty());
}

#[test]
fn normal_at_one_times_is_left_to_the_mouse() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, None, true);
    set_reversed(&mut config, KEY, None, false);
    assert_eq!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(
        stored(&config),
        (Action::HorizontalScrollLeft, Action::HorizontalScrollRight)
    );
}

#[test]
fn reversed_at_one_times_keeps_the_agent_on_the_wheel() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, None, true);
    // Stored as the default actions, which the agent runs mirrored once a
    // speed off 1× makes it take the wheel.
    assert_ne!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(
        stored(&config),
        (Action::HorizontalScrollLeft, Action::HorizontalScrollRight)
    );
    let wheel = read(&config, KEY);
    assert_eq!(wheel.speed, ThumbwheelSensitivity::DEFAULT);
    assert_eq!(wheel.all_apps.is_reversed(), Some(true));
}

#[test]
fn another_speed_stores_normal_mirrored_and_shows_it_normal() {
    let mut config = Config::default();
    set_speed(&mut config, KEY, speed(2.0));
    assert_eq!(config.thumbwheel_sensitivity(KEY), speed(2.0));
    assert_eq!(
        stored(&config),
        (Action::HorizontalScrollRight, Action::HorizontalScrollLeft)
    );
    let wheel = read(&config, KEY);
    assert_eq!(wheel.speed, speed(2.0));
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));

    set_reversed(&mut config, KEY, None, true);
    assert_eq!(config.thumbwheel_sensitivity(KEY), speed(2.0));
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(true));

    set_speed(&mut config, KEY, ThumbwheelSensitivity::DEFAULT);
    let wheel = read(&config, KEY);
    assert_eq!(wheel.speed, ThumbwheelSensitivity::DEFAULT);
    assert_eq!(wheel.all_apps.is_reversed(), Some(true));
}

#[test]
fn one_app_can_reverse_while_all_apps_stay_normal() {
    let mut config = Config::default();
    set_reversed(&mut config, KEY, Some(APP), true);
    let wheel = read(&config, KEY);
    assert_eq!(wheel.speed, ThumbwheelSensitivity::DEFAULT);
    assert_eq!(wheel.all_apps.is_reversed(), Some(false));
    assert_eq!(wheel.pair(Some(APP)).is_reversed(), Some(true));

    reset(&mut config, KEY, Some(APP));
    assert!(config.per_app_overrides(KEY, APP).is_none());
    assert_eq!(
        config.thumbwheel_sensitivity(KEY),
        ThumbwheelSensitivity::DEFAULT
    );
    assert_eq!(read(&config, KEY).all_apps.is_reversed(), Some(false));
}

#[test]
fn other_actions_show_as_chosen() {
    let mut config = Config::default();
    set_action(&mut config, KEY, None, true, Action::VolumeUp);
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
