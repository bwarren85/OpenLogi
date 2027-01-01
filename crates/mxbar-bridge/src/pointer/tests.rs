use std::sync::LazyLock;

use openlogi_core::binding::ButtonId;
use openlogi_core::config::{Config, ConfigKey};
use openlogi_core::device::Capabilities;
use openlogi_core::hid::smartshift::{
    SmartShiftAutoDisengage, SmartShiftMode, SmartShiftStatus, SmartShiftThreshold, TunableTorque,
};
use openlogi_core::hid::{DeviceRoute, Dpi, DpiCapabilities, DpiInfo, ForceSensingInfo};

use super::*;

static KEY: LazyLock<ConfigKey> = LazyLock::new(|| ConfigKey::legacy_model("unit:01020304"));

fn target(capabilities: Capabilities, online: bool) -> Target {
    Target {
        route: DeviceRoute::Bolt {
            receiver_uid: "abc".into(),
            slot: 1,
        },
        key: Some(KEY.clone()),
        capabilities,
        online,
        identified: true,
    }
}

fn status(
    mode: SmartShiftMode,
    auto: SmartShiftAutoDisengage,
    torque: Option<u8>,
) -> SmartShiftStatus {
    SmartShiftStatus {
        mode,
        auto_disengage: auto,
        tunable_torque: torque.map(|t| TunableTorque::try_from(t).unwrap()),
    }
}

fn threshold(raw: u8) -> SmartShiftAutoDisengage {
    SmartShiftAutoDisengage::Threshold(SmartShiftThreshold::try_from(raw).unwrap())
}

#[test]
fn the_panel_shows_what_the_mouse_read_and_the_saved_presets() {
    let mut config = Config::default();
    config.edit_device(&KEY, |device| {
        device.dpi_presets = vec![Dpi::from(800), Dpi::from(1600)];
        device.invert_scroll = true;
    });
    let reads = DeviceReads {
        dpi: Some(DpiInfo {
            current: Dpi::from(1000),
            capabilities: DpiCapabilities::new((200..=8000).step_by(50).collect()).unwrap(),
        }),
        smartshift: Some(status(SmartShiftMode::Ratchet, threshold(20), Some(75))),
        force: Some(ForceSensingInfo {
            changeable: true,
            default: 50,
            min: 10,
            max: 100,
            current: 40,
        }),
        high_resolution: Some(true),
        ..DeviceReads::default()
    };
    let panel = panel(&target(Capabilities::default(), true), &reads, &config);

    let dpi = panel.dpi.unwrap();
    assert_eq!(
        (dpi.current, dpi.min, dpi.max, dpi.step),
        (1000, 200, 8000, 50)
    );
    assert_eq!(dpi.presets, vec![800, 1600]);
    let smartshift = panel.smartshift.unwrap();
    assert!(smartshift.ratchet && smartshift.smart);
    assert_eq!((smartshift.threshold, smartshift.torque), (20, Some(75)));
    assert_eq!(panel.force.unwrap().current, 40);
    assert!(panel.scroll.inverted);
    assert_eq!(panel.scroll.high_resolution, Some(true));
    assert!(panel.pointer_speed.is_none() && panel.report_rate.is_none());
}

#[test]
fn a_force_the_mouse_wont_let_software_change_is_left_out() {
    let reads = DeviceReads {
        force: Some(ForceSensingInfo {
            changeable: false,
            default: 50,
            min: 10,
            max: 100,
            current: 50,
        }),
        ..DeviceReads::default()
    };
    let panel = panel(
        &target(Capabilities::default(), true),
        &reads,
        &Config::default(),
    );
    assert!(panel.force.is_none());
}

#[test]
fn an_asleep_mouse_still_shows_its_config_held_settings() {
    let mut config = Config::default();
    config.edit_device(&KEY, |device| device.smooth_wheel = true);
    let panel = panel(
        &target(Capabilities::default(), false),
        &DeviceReads::default(),
        &config,
    );
    assert!(!panel.online);
    assert!(panel.dpi.is_none());
    assert!(panel.scroll.smooth);
}

#[test]
fn wheel_hold_is_offered_only_to_a_mouse_without_a_thumb_wheel() {
    let mut config = Config::default();
    config.edit_device(&KEY, |device| device.set_wheel_hold(ButtonId::Back, true));
    let anywhere = Capabilities {
        virtual_thumbwheel: true,
        ..Capabilities::default()
    };
    let master = Capabilities {
        virtual_thumbwheel: true,
        thumbwheel: true,
        ..Capabilities::default()
    };
    let reads = DeviceReads::default();
    let hold = panel(&target(anywhere, true), &reads, &config)
        .wheel_hold
        .unwrap();
    assert!(hold.back && !hold.forward);
    assert!(
        panel(&target(master, true), &reads, &config)
            .wheel_hold
            .is_none()
    );
}

#[test]
fn a_permanent_ratchet_reads_as_smartshift_off_with_the_default_threshold() {
    let setting = smartshift_setting(status(
        SmartShiftMode::Ratchet,
        SmartShiftAutoDisengage::Permanent,
        None,
    ));
    assert!(setting.ratchet && !setting.smart);
    assert_eq!(setting.threshold, 16);
    assert_eq!(setting.threshold_default, 16);
    assert_eq!(setting.torque, None);
}

#[test]
fn a_threshold_outside_the_offered_band_is_shown_and_written_inside_it() {
    assert_eq!(
        smartshift_setting(status(SmartShiftMode::Ratchet, threshold(200), None)).threshold,
        50
    );
    let mut setting = smartshift_setting(status(SmartShiftMode::Ratchet, threshold(20), None));
    setting.threshold = 2;
    let written = smartshift_status(setting, None);
    assert_eq!(written.auto_disengage.threshold().map(u8::from), Some(8));
}

#[test]
fn writing_smartshift_keeps_the_wheels_torque_when_the_setting_has_none() {
    let mut setting = smartshift_setting(status(SmartShiftMode::Free, threshold(20), None));
    setting.smart = false;
    let kept = TunableTorque::try_from(60).unwrap();
    let written = smartshift_status(setting, Some(kept));
    assert_eq!(written.mode, SmartShiftMode::Free);
    assert!(written.auto_disengage.is_permanent());
    assert_eq!(written.tunable_torque, Some(kept));

    setting.torque = Some(90);
    assert_eq!(
        smartshift_status(setting, Some(kept))
            .tunable_torque
            .map(u8::from),
        Some(90)
    );
}

#[test]
fn the_speed_slider_puts_normal_speed_in_the_middle() {
    assert!((speed_position(VerticalScrollSensitivity::DEFAULT.into_inner()) - 50.0).abs() < 1e-4);
    assert!(speed_position(VerticalScrollSensitivity::MIN.into_inner()).abs() < 1e-4);
    assert!((speed_position(VerticalScrollSensitivity::MAX.into_inner()) - 100.0).abs() < 1e-4);
    assert!((speed_multiplier(50.0) - 1.0).abs() < 1e-4);
    assert!(speed_multiplier(25.0) < 1.0 && speed_multiplier(75.0) > 1.0);
}

#[test]
fn every_sensitivity_survives_the_slider_round_trip() {
    for raw in 1..=100_u8 {
        let back = scroll_sensitivity(speed_position(raw));
        assert_eq!(back.into_inner(), raw, "sensitivity {raw}");
    }
}

#[test]
fn positions_off_the_slider_clamp_to_its_ends() {
    assert_eq!(scroll_sensitivity(-10.0), VerticalScrollSensitivity::MIN);
    assert_eq!(scroll_sensitivity(250.0), VerticalScrollSensitivity::MAX);
    assert!((thumb_wheel_speed(-10.0) - crate::thumb_wheel::SLOWEST).abs() < 1e-6);
    assert!((thumb_wheel_speed(250.0) - 1.0).abs() < 1e-6);
}

#[test]
fn the_thumb_wheel_slider_ends_at_the_mouses_own_speed() {
    for position in [0.0, 25.0, 50.0, 100.0] {
        let back = thumb_wheel_position(thumb_wheel_speed(position));
        assert!((back - position).abs() < 1e-3, "position {position}");
    }
    assert!((thumb_wheel_multiplier(100.0) - 1.0).abs() < 1e-6);
}

#[test]
fn only_a_mouse_with_a_thumb_wheel_reports_its_speed() {
    let mut config = Config::default();
    crate::thumb_wheel::set_speed(&mut config, &KEY, thumb_wheel_speed(75.0));
    let with = panel(
        &target(
            Capabilities {
                thumbwheel: true,
                ..Capabilities::default()
            },
            true,
        ),
        &DeviceReads::default(),
        &config,
    );
    let without = panel(
        &target(Capabilities::default(), true),
        &DeviceReads::default(),
        &config,
    );
    assert!((with.thumb_wheel_speed.expect("has a thumb wheel") - 75.0).abs() < 1.0);
    assert_eq!(without.thumb_wheel_speed, None);
    assert!(
        (with.scroll.speed - 50.0).abs() < 1e-4,
        "scroll speed starts at normal"
    );
}
