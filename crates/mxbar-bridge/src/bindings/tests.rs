use std::sync::LazyLock;

use openlogi_core::binding::{Action, Binding, ButtonId, GestureDirection, LongPressBinding};
use openlogi_core::config::{Config, ConfigKey};

use super::*;

static KEY: LazyLock<ConfigKey> = LazyLock::new(|| ConfigKey::legacy_model("unit:01020304"));
const APP: &str = "com.apple.Safari";

fn state(panel: &BindingsPanel, control: MouseControl) -> &ControlState {
    panel
        .controls
        .iter()
        .find(|state| state.control == control)
        .expect("listed")
}

fn single(binding: &ControlBinding) -> &str {
    match binding {
        ControlBinding::Single { action } => &action.label,
        other => panic!("expected a single action, got {other:?}"),
    }
}

fn id(action: &Action) -> String {
    choice(action).id
}

#[test]
fn each_mouse_lists_its_own_controls() {
    let config = Config::default();
    let master = panel(&config, &KEY, MouseId::Master, None);
    let anywhere = panel(&config, &KEY, MouseId::Anywhere, None);
    assert_eq!(master.controls.len(), 7);
    assert_eq!(anywhere.controls.len(), 4);
    assert!(anywhere.controls.iter().all(|state| !matches!(
        state.control,
        MouseControl::ThumbWheel | MouseControl::GestureButton | MouseControl::HapticPanel
    )));
}

#[test]
fn the_actions_ring_is_never_offered_or_accepted() {
    assert!(
        catalog()
            .iter()
            .all(|choice| choice.label != "Actions Ring")
    );
    assert_eq!(action_for(&id(&Action::ShowActionsRing)), None);
    assert_eq!(action_for(&id(&Action::EasySwitchChannel1)), None);
}

#[test]
fn options_plus_defaults_are_written_once_for_the_controls_each_mouse_has() {
    let mut config = Config::default();
    assert_eq!(
        missing_defaults(&config, &KEY, MouseId::Master),
        [
            ButtonId::HapticPanel,
            ButtonId::GestureButton,
            ButtonId::DpiToggle,
            ButtonId::Back,
            ButtonId::Forward
        ]
    );
    assert_eq!(
        missing_defaults(&config, &KEY, MouseId::Anywhere),
        [ButtonId::DpiToggle, ButtonId::Back, ButtonId::Forward]
    );
    let missing = missing_defaults(&config, &KEY, MouseId::Master);
    write_defaults(&mut config, &KEY, &missing);
    assert!(missing_defaults(&config, &KEY, MouseId::Master).is_empty());
    let stored = &config.device(&KEY).bindings;
    assert_eq!(
        stored.get(&ButtonId::HapticPanel),
        Some(&Binding::Single(Action::MissionControl))
    );
    assert_eq!(
        stored.get(&ButtonId::DpiToggle),
        Some(&Binding::Single(Action::ToggleSmartShift))
    );
    assert_eq!(
        stored.get(&ButtonId::Back),
        Some(&Binding::Single(Action::BrowserBack))
    );
    assert_eq!(
        stored.get(&ButtonId::Forward),
        Some(&Binding::Single(Action::BrowserForward))
    );
    let Some(Binding::Gesture(gestures)) = stored.get(&ButtonId::GestureButton) else {
        panic!("the gesture button should be in gesture mode");
    };
    assert_eq!(
        gestures.get(&GestureDirection::Left),
        Some(&Action::PreviousDesktop)
    );
    assert_eq!(
        gestures.get(&GestureDirection::Right),
        Some(&Action::NextDesktop)
    );
    assert_eq!(
        gestures.get(&GestureDirection::Up),
        Some(&Action::MissionControl)
    );
    assert_eq!(
        gestures.get(&GestureDirection::Down),
        Some(&Action::AppExpose)
    );
    assert_eq!(
        gestures.get(&GestureDirection::Click),
        Some(&Action::MissionControl)
    );
    let master = panel(&config, &KEY, MouseId::Master, None);
    let haptic = state(&master, MouseControl::HapticPanel);
    assert_eq!(single(&haptic.binding), "Mission Control");
    assert!(haptic.is_default);
}

#[test]
fn a_control_the_user_already_set_keeps_its_binding() {
    let mut config = Config::default();
    config.edit_device(&KEY, |device| {
        device.bindings.insert(
            ButtonId::DpiToggle,
            Binding::Single(Action::CycleDpiPresets),
        );
    });
    assert!(!missing_defaults(&config, &KEY, MouseId::Master).contains(&ButtonId::DpiToggle));
}

#[test]
fn an_unwritten_haptic_panel_is_not_reported_as_default() {
    // Until MXBar writes its default the agent would run the Actions Ring.
    let master = panel(&Config::default(), &KEY, MouseId::Master, None);
    assert!(!state(&master, MouseControl::HapticPanel).is_default);
}

#[test]
fn resetting_the_haptic_panel_writes_mission_control_not_the_actions_ring() {
    let mut config = Config::default();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::HapticPanel,
        BindingSlot::Tap,
        Action::Copy,
    )
    .unwrap();
    reset(&mut config, &KEY, None, MouseControl::HapticPanel);
    assert_eq!(
        config.device(&KEY).bindings.get(&ButtonId::HapticPanel),
        Some(&Binding::Single(Action::MissionControl))
    );
}

#[test]
fn a_hold_action_pairs_with_the_tap_and_do_nothing_removes_it() {
    let mut config = Config::default();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Hold,
        Action::MissionControl,
    )
    .unwrap();
    assert_eq!(
        config.device(&KEY).bindings.get(&ButtonId::MiddleClick),
        Some(&Binding::LongPress(LongPressBinding::new(
            Action::MiddleClick,
            Action::MissionControl
        )))
    );
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Tap,
        Action::Copy,
    )
    .unwrap();
    let middle = panel(&config, &KEY, MouseId::Master, None);
    assert!(matches!(
        &state(&middle, MouseControl::Middle).binding,
        ControlBinding::TapAndHold { tap, hold }
            if tap.label == "Copy" && hold.label == "Mission Control"
    ));
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Hold,
        Action::None,
    )
    .unwrap();
    assert_eq!(
        config.device(&KEY).bindings.get(&ButtonId::MiddleClick),
        Some(&Binding::Single(Action::Copy))
    );
}

#[test]
fn the_thumb_wheel_takes_neither_presses_nor_holds() {
    let mut config = Config::default();
    for slot in [BindingSlot::Tap, BindingSlot::Hold] {
        assert_eq!(
            set_action(
                &mut config,
                &KEY,
                None,
                MouseControl::ThumbWheel,
                slot,
                Action::Copy
            ),
            Err(EditRefused::NoSuchSlot)
        );
    }
}

#[test]
fn a_tap_keeps_the_wheel_hold_on_back() {
    let mut config = Config::default();
    config.edit_device(&KEY, |device| device.set_wheel_hold(ButtonId::Back, true));
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::Back,
        BindingSlot::Tap,
        Action::BrowserBack,
    )
    .unwrap();
    let anywhere = panel(&config, &KEY, MouseId::Anywhere, None);
    assert!(matches!(
        &state(&anywhere, MouseControl::Back).binding,
        ControlBinding::WheelHold { click } if click.label == "Browser Back"
    ));
}

#[test]
fn gesture_directions_edit_in_place() {
    let mut config = Config::default();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::GestureButton,
        BindingSlot::Direction {
            direction: Direction::Left,
        },
        Action::PreviousDesktop,
    )
    .unwrap();
    let Some(Binding::Gesture(map)) = config
        .device(&KEY)
        .bindings
        .get(&ButtonId::GestureButton)
        .cloned()
    else {
        panic!("gesture binding");
    };
    assert_eq!(
        map.get(&GestureDirection::Left),
        Some(&Action::PreviousDesktop)
    );
    assert_eq!(
        map.get(&GestureDirection::Up),
        Some(&Action::MissionControl)
    );
}

#[test]
fn the_haptic_panel_can_take_gestures_and_give_them_back() {
    let mut config = Config::default();
    write_defaults(&mut config, &KEY, &[ButtonId::HapticPanel]);
    set_gesture_mode(&mut config, &KEY, MouseControl::HapticPanel, true).unwrap();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::HapticPanel,
        BindingSlot::Direction {
            direction: Direction::Right,
        },
        Action::NextDesktop,
    )
    .unwrap();
    set_gesture_mode(&mut config, &KEY, MouseControl::HapticPanel, false).unwrap();
    let off = panel(&config, &KEY, MouseId::Master, None);
    assert_eq!(
        single(&state(&off, MouseControl::HapticPanel).binding),
        "Mission Control"
    );
    set_gesture_mode(&mut config, &KEY, MouseControl::HapticPanel, true).unwrap();
    let on = panel(&config, &KEY, MouseId::Master, None);
    let ControlBinding::Gesture { directions } = &state(&on, MouseControl::HapticPanel).binding
    else {
        panic!("gesture mode");
    };
    assert!(
        directions.iter().any(
            |entry| entry.direction == Direction::Right && entry.action.label == "Next Desktop"
        )
    );
}

#[test]
fn app_profiles_take_taps_only_and_reset_back_to_all_apps() {
    let mut config = Config::default();
    assert_eq!(
        set_action(
            &mut config,
            &KEY,
            Some(APP),
            MouseControl::Back,
            BindingSlot::Hold,
            Action::Copy
        ),
        Err(EditRefused::OnlyTapInApps)
    );
    set_action(
        &mut config,
        &KEY,
        Some(APP),
        MouseControl::Back,
        BindingSlot::Tap,
        Action::CloseTab,
    )
    .unwrap();
    let safari = panel(&config, &KEY, MouseId::Anywhere, Some(APP.to_owned()));
    assert_eq!(safari.apps, vec![APP.to_owned()]);
    let back = state(&safari, MouseControl::Back);
    assert_eq!(
        back.app_override.as_ref().map(|c| c.label.as_str()),
        Some("Close Tab")
    );
    // All apps still shows the mouse's own back.
    assert_eq!(single(&back.binding), "Back (Button 4)");
    reset(&mut config, &KEY, Some(APP), MouseControl::Back);
    assert!(
        panel(&config, &KEY, MouseId::Anywhere, None)
            .apps
            .is_empty()
    );
}

#[test]
fn thumb_wheel_halves_edit_separately() {
    let mut config = Config::default();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::ThumbWheel,
        BindingSlot::ThumbUp,
        Action::NextTab,
    )
    .unwrap();
    let master = panel(&config, &KEY, MouseId::Master, None);
    assert!(matches!(
        &state(&master, MouseControl::ThumbWheel).binding,
        ControlBinding::ThumbWheel { up, down } if up.label == "Next Tab" && down.label == "Scroll Right"
    ));
    assert!(!state(&master, MouseControl::ThumbWheel).is_default);
}

#[test]
fn a_recorded_shortcut_round_trips_through_its_id() {
    let choice = shortcut("Cmd+Shift+K").expect("parses");
    assert!(matches!(
        action_for(&choice.id),
        Some(Action::CustomShortcut(_))
    ));
    assert_eq!(shortcut("not a shortcut"), None);
}

#[test]
fn the_panel_shows_the_thumb_wheel_as_it_scrolls() {
    let mut config = Config::default();
    let thumb = |config: &Config, app: Option<&str>| {
        state(
            &panel(config, &KEY, MouseId::Master, app.map(str::to_owned)),
            MouseControl::ThumbWheel,
        )
        .clone()
    };
    assert_eq!(thumb(&config, None).thumb_wheel_reversed, Some(false));
    assert!(thumb(&config, None).is_default);
    crate::thumb_wheel::set_reversed(&mut config, &KEY, None, true);
    let reversed = thumb(&config, None);
    assert_eq!(reversed.thumb_wheel_reversed, Some(true));
    assert!(!reversed.is_default);
    let ControlBinding::ThumbWheel { up, down } = reversed.binding else {
        panic!("the thumb wheel shows a pair");
    };
    assert_eq!(up.label, "Scroll Right");
    assert_eq!(down.label, "Scroll Left");
    reset(&mut config, &KEY, None, MouseControl::ThumbWheel);
    assert_eq!(thumb(&config, None).thumb_wheel_reversed, Some(false));
}

#[test]
fn an_app_can_reverse_the_thumb_wheel_on_its_own() {
    let mut config = Config::default();
    crate::thumb_wheel::set_reversed(&mut config, &KEY, Some("com.apple.Safari"), true);
    let in_app = panel(
        &config,
        &KEY,
        MouseId::Master,
        Some("com.apple.Safari".to_owned()),
    );
    let wheel = state(&in_app, MouseControl::ThumbWheel);
    assert_eq!(wheel.thumb_wheel_reversed, Some(true));
    assert_eq!(
        wheel.app_override.as_ref().map(|c| c.label.as_str()),
        Some("Scroll Right")
    );
    let everywhere = panel(&config, &KEY, MouseId::Master, None);
    assert_eq!(
        state(&everywhere, MouseControl::ThumbWheel).thumb_wheel_reversed,
        Some(false)
    );
}

#[test]
fn a_thumb_wheel_that_does_something_else_has_no_direction_to_reverse() {
    let mut config = Config::default();
    set_action(
        &mut config,
        &KEY,
        None,
        MouseControl::ThumbWheel,
        BindingSlot::ThumbUp,
        Action::VolumeUp,
    )
    .unwrap();
    let master = panel(&config, &KEY, MouseId::Master, None);
    assert_eq!(
        state(&master, MouseControl::ThumbWheel).thumb_wheel_reversed,
        None
    );
    assert_eq!(
        state(&master, MouseControl::Middle).thumb_wheel_reversed,
        None
    );
}

fn master_target() -> [(MouseId, ConfigKey); 1] {
    [(MouseId::Master, KEY.clone())]
}

#[test]
fn a_new_mouse_gets_mxbars_defaults() {
    let mut config = Config::default();
    assert!(fill_missing_defaults(&mut config, &master_target()));
    assert_eq!(
        config.device(&KEY).bindings.get(&ButtonId::HapticPanel),
        Some(&Binding::Single(Action::MissionControl))
    );
}

#[test]
fn defaults_are_written_once() {
    let mut config = Config::default();
    assert!(fill_missing_defaults(&mut config, &master_target()));
    assert!(!fill_missing_defaults(&mut config, &master_target()));
}

#[test]
fn stored_bindings_are_kept() {
    let mut config = Config::default();
    let chosen = Binding::Single(Action::Copy);
    config.edit_device(&KEY, |device| {
        device
            .bindings
            .insert(ButtonId::HapticPanel, chosen.clone());
    });
    assert!(fill_missing_defaults(&mut config, &master_target()));
    assert_eq!(
        config.device(&KEY).bindings.get(&ButtonId::HapticPanel),
        Some(&chosen)
    );
}

#[test]
fn gesture_edits_with_nothing_stored_start_from_mxbars_defaults() {
    let button = ButtonId::GestureButton;
    let mut seeded = Config::default();
    write_defaults(&mut seeded, &KEY, &[button]);
    let control = MouseControl::GestureButton;

    let edit = |config: &mut Config| {
        let slot = BindingSlot::Direction {
            direction: Direction::Up,
        };
        set_action(config, &KEY, None, control, slot, Action::Copy).unwrap();
    };
    let toggle = |config: &mut Config| {
        set_gesture_mode(config, &KEY, control, false).unwrap();
        set_gesture_mode(config, &KEY, control, true).unwrap();
    };
    for change in [&edit as &dyn Fn(&mut Config), &toggle] {
        let mut unstored = Config::default();
        let mut stored = seeded.clone();
        change(&mut unstored);
        change(&mut stored);
        assert_eq!(
            unstored.device(&KEY).bindings.get(&button),
            stored.device(&KEY).bindings.get(&button)
        );
    }
}
