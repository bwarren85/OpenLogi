//! Creating the bridge on a Mac with no config yet.
#![expect(
    clippy::tests_outside_test_module,
    reason = "integration tests are their own crate"
)]

use std::process::Command;

use mxbar_bridge::Bridge;
use openlogi_core::config::Config;

/// Set in the child process that creates the bridge.
const CHILD: &str = "MXBAR_TEST_NEW_CONFIG_CHILD";

/// The agent's own menu bar item is off before the agent can first run. The
/// bridge is created in a child process, so the config folder can be set for
/// it alone and the real config is never touched.
#[test]
fn a_new_config_starts_with_the_agents_menu_bar_item_off() {
    if std::env::var_os(CHILD).is_some() {
        Bridge::new().expect("the bridge starts");
        return;
    }
    let home = std::env::temp_dir().join(format!("mxbar-new-config-{}", std::process::id()));
    std::fs::create_dir_all(&home).expect("a temporary config folder");
    let status = Command::new(std::env::current_exe().expect("this test's path"))
        .args([
            "--exact",
            "a_new_config_starts_with_the_agents_menu_bar_item_off",
        ])
        .env(CHILD, "1")
        .env("XDG_CONFIG_HOME", &home)
        .status()
        .expect("the child process runs");
    let written = std::fs::read_dir(&home)
        .expect("the config folder")
        .filter_map(Result::ok)
        .map(|folder| folder.path().join("config.toml"))
        .find(|path| path.exists());
    let config = written.map(|path| Config::load_from_path(&path).expect("a readable config"));
    std::fs::remove_dir_all(&home).expect("the temporary folder is removed");
    assert!(status.success(), "creating the bridge failed");
    let config = config.expect("the bridge wrote a config");
    assert!(!config.app_settings.show_in_menu_bar);
}
