use openlogi_core::binding::{Action, Binding, ButtonId, GestureDirection, LongPressBinding};
use openlogi_core::config::Config;

use super::*;

const KEY: &str = "unit:01020304";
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
    let master = panel(&config, KEY, MouseId::Master, None);
    let anywhere = panel(&config, KEY, MouseId::Anywhere, None);
    assert_eq!(master.controls.len(), 9);
    assert_eq!(anywhere.controls.len(), 6);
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
fn the_haptic_panel_defaults_to_mission_control_and_is_written_once() {
    let mut config = Config::default();
    assert!(needs_haptic_default(&config, KEY, MouseId::Master));
    assert!(!needs_haptic_default(&config, KEY, MouseId::Anywhere));
    write_haptic_default(&mut config, KEY);
    assert!(!needs_haptic_default(&config, KEY, MouseId::Master));
    assert_eq!(
        config.stored_bindings(KEY).get(&ButtonId::HapticPanel),
        Some(&Binding::Single(Action::MissionControl))
    );
    let master = panel(&config, KEY, MouseId::Master, None);
    let haptic = state(&master, MouseControl::HapticPanel);
    assert_eq!(single(&haptic.binding), "Mission Control");
    assert!(haptic.is_default);
}

#[test]
fn an_unwritten_haptic_panel_is_not_reported_as_default() {
    // Until MXBar writes its default the agent would run the Actions Ring.
    let master = panel(&Config::default(), KEY, MouseId::Master, None);
    assert!(!state(&master, MouseControl::HapticPanel).is_default);
}

#[test]
fn resetting_the_haptic_panel_writes_mission_control_not_the_actions_ring() {
    let mut config = Config::default();
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::HapticPanel,
        BindingSlot::Tap,
        Action::Copy,
    )
    .unwrap();
    reset(&mut config, KEY, None, MouseControl::HapticPanel);
    assert_eq!(
        config.stored_bindings(KEY).get(&ButtonId::HapticPanel),
        Some(&Binding::Single(Action::MissionControl))
    );
}

#[test]
fn a_hold_action_pairs_with_the_tap_and_do_nothing_removes_it() {
    let mut config = Config::default();
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Hold,
        Action::MissionControl,
    )
    .unwrap();
    assert_eq!(
        config.stored_bindings(KEY).get(&ButtonId::MiddleClick),
        Some(&Binding::LongPress(LongPressBinding::new(
            Action::MiddleClick,
            Action::MissionControl
        )))
    );
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Tap,
        Action::Copy,
    )
    .unwrap();
    let middle = panel(&config, KEY, MouseId::Master, None);
    assert!(matches!(
        &state(&middle, MouseControl::Middle).binding,
        ControlBinding::TapAndHold { tap, hold }
            if tap.label == "Copy" && hold.label == "Mission Control"
    ));
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::Middle,
        BindingSlot::Hold,
        Action::None,
    )
    .unwrap();
    assert_eq!(
        config.stored_bindings(KEY).get(&ButtonId::MiddleClick),
        Some(&Binding::Single(Action::Copy))
    );
}

#[test]
fn the_primary_clicks_and_thumb_wheel_refuse_holds() {
    let mut config = Config::default();
    for control in [MouseControl::Left, MouseControl::Right] {
        assert_eq!(
            set_action(
                &mut config,
                KEY,
                None,
                control,
                BindingSlot::Hold,
                Action::Copy
            ),
            Err(EditRefused::NoSuchSlot)
        );
    }
    assert_eq!(
        set_action(
            &mut config,
            KEY,
            None,
            MouseControl::ThumbWheel,
            BindingSlot::Tap,
            Action::Copy
        ),
        Err(EditRefused::NoSuchSlot)
    );
}

#[test]
fn a_tap_keeps_the_wheel_hold_on_back() {
    let mut config = Config::default();
    config.set_wheel_hold(KEY, ButtonId::Back, true);
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::Back,
        BindingSlot::Tap,
        Action::BrowserBack,
    )
    .unwrap();
    let anywhere = panel(&config, KEY, MouseId::Anywhere, None);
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
        KEY,
        None,
        MouseControl::GestureButton,
        BindingSlot::Direction {
            direction: Direction::Left,
        },
        Action::PreviousDesktop,
    )
    .unwrap();
    let Some(Binding::Gesture(map)) = config
        .stored_bindings(KEY)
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
    write_haptic_default(&mut config, KEY);
    set_gesture_mode(&mut config, KEY, MouseControl::HapticPanel, true).unwrap();
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::HapticPanel,
        BindingSlot::Direction {
            direction: Direction::Right,
        },
        Action::NextDesktop,
    )
    .unwrap();
    set_gesture_mode(&mut config, KEY, MouseControl::HapticPanel, false).unwrap();
    let off = panel(&config, KEY, MouseId::Master, None);
    assert_eq!(
        single(&state(&off, MouseControl::HapticPanel).binding),
        "Mission Control"
    );
    set_gesture_mode(&mut config, KEY, MouseControl::HapticPanel, true).unwrap();
    let on = panel(&config, KEY, MouseId::Master, None);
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
            KEY,
            Some(APP),
            MouseControl::Back,
            BindingSlot::Hold,
            Action::Copy
        ),
        Err(EditRefused::OnlyTapInApps)
    );
    set_action(
        &mut config,
        KEY,
        Some(APP),
        MouseControl::Back,
        BindingSlot::Tap,
        Action::CloseTab,
    )
    .unwrap();
    let safari = panel(&config, KEY, MouseId::Anywhere, Some(APP.to_owned()));
    assert_eq!(safari.apps, vec![APP.to_owned()]);
    let back = state(&safari, MouseControl::Back);
    assert_eq!(
        back.app_override.as_ref().map(|c| c.label.as_str()),
        Some("Close Tab")
    );
    // All apps still shows the mouse's own back.
    assert_eq!(single(&back.binding), "Back (Button 4)");
    reset(&mut config, KEY, Some(APP), MouseControl::Back);
    assert!(panel(&config, KEY, MouseId::Anywhere, None).apps.is_empty());
}

#[test]
fn thumb_wheel_halves_edit_separately() {
    let mut config = Config::default();
    set_action(
        &mut config,
        KEY,
        None,
        MouseControl::ThumbWheel,
        BindingSlot::ThumbUp,
        Action::NextTab,
    )
    .unwrap();
    let master = panel(&config, KEY, MouseId::Master, None);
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
