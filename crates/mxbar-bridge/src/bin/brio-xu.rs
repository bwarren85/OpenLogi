//! `brio-xu`: find the MX Brio's vendor commands by snapshotting every UVC
//! control, changing one setting in Logi Options+, and diffing.
//!
//! ```sh
//! cargo run -p mxbar-bridge --bin brio-xu -- list
//! cargo run -p mxbar-bridge --bin brio-xu -- snapshot hdr-on-1
//! cargo run -p mxbar-bridge --bin brio-xu -- diff hdr-on-1 hdr-off-1
//! cargo run -p mxbar-bridge --bin brio-xu -- set 9 2 01
//! ```
//!
//! Snapshots go to `target/brio-xu/<name>.json`. The tool refuses to run while
//! another app is using the camera.

use std::collections::BTreeSet;
use std::fs;
use std::path::PathBuf;

use anyhow::{Context as _, Result, bail, ensure};
use clap::{Parser, Subcommand};
use mxbar_bridge::uvc::snapshot::{self, Snapshot, describe_info};

#[derive(Parser)]
#[command(about = "Snapshot and diff the MX Brio's UVC controls")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// List every entity and the controls it answers, with current values.
    List,
    /// Reset the camera's USB port, recovering it from a hang without
    /// unplugging it.
    Reset,
    /// Read every control and save it as target/brio-xu/<name>.json.
    Snapshot {
        /// Letters, digits, `-` and `_`, e.g. `hdr-on-1`.
        name: String,
    },
    /// Show every field that differs between two saved snapshots.
    Diff { before: String, after: String },
    /// Write a control (SET_CUR), then read it back.
    Set {
        /// Entity (unit) id, as `list` shows it.
        unit: u8,
        /// Control selector, decimal or 0x-prefixed hex.
        #[arg(value_parser = parse_u8)]
        selector: u8,
        /// The payload as hex, e.g. `01` or `0a00`.
        value: String,
    },
}

fn main() -> Result<()> {
    match Cli::parse().command {
        Command::List => list(),
        Command::Reset => reset(),
        Command::Snapshot { name } => save_snapshot(&name),
        Command::Diff { before, after } => show_diff(&before, &after),
        Command::Set {
            unit,
            selector,
            value,
        } => set(unit, selector, &value),
    }
}

#[cfg(target_os = "macos")]
use mxbar_bridge::uvc::Request;

#[cfg(target_os = "macos")]
fn open() -> Result<mxbar_bridge::uvc::Brio> {
    Ok(mxbar_bridge::uvc::Brio::open()?)
}

#[cfg(not(target_os = "macos"))]
fn open() -> Result<std::convert::Infallible> {
    bail!("brio-xu reads the camera through IOKit and only runs on macOS")
}

/// How many hangs one snapshot recovers from before giving up.
const MAX_RECOVERIES: usize = 30;

/// Snapshot every control. When a control hangs the camera, it goes on the
/// skip list, the camera's USB port is reset, and the snapshot starts again
/// once the camera is back.
#[cfg(target_os = "macos")]
fn read_all() -> Result<Snapshot> {
    use mxbar_bridge::uvc::OpenError;

    let path = data_dir().join("skip.json");
    let mut skip: BTreeSet<(u8, u8)> = match fs::read_to_string(&path) {
        Ok(text) => serde_json::from_str(&text).context("reading the skip list")?,
        Err(_) => BTreeSet::new(),
    };
    let mut brio = open()?;
    for _ in 0..MAX_RECOVERIES {
        match brio.snapshot(&skip) {
            Err(OpenError::Hung { unit, selector }) => {
                eprintln!(
                    "unit {unit} selector {selector:#04x} hung the camera; skipping it and resetting"
                );
                skip.insert((unit, selector));
                fs::create_dir_all(data_dir())?;
                fs::write(&path, serde_json::to_string_pretty(&skip)? + "\n")?;
                brio = reset_and_reopen(brio)?;
            }
            Err(OpenError::Lost) => {
                eprintln!("the camera isn't answering; resetting it");
                brio = reset_and_reopen(brio)?;
            }
            result => return Ok(result?),
        }
    }
    bail!("gave up after {MAX_RECOVERIES} resets")
}

/// Reset the camera's USB port and open it again once it is back.
#[cfg(target_os = "macos")]
fn reset_and_reopen(brio: mxbar_bridge::uvc::Brio) -> Result<mxbar_bridge::uvc::Brio> {
    ensure!(brio.reset(), "macOS refused to reset the camera");
    for _ in 0..40 {
        std::thread::sleep(std::time::Duration::from_millis(500));
        if let Ok(brio) = open() {
            return Ok(brio);
        }
    }
    bail!("the camera didn't come back after a reset; unplug it and plug it back in")
}

#[cfg(not(target_os = "macos"))]
fn read_all() -> Result<Snapshot> {
    match open()? {}
}

fn list() -> Result<()> {
    let reading = read_all()?;
    println!("{}", reading.camera);
    for entity in &reading.entities {
        let id = entity.guid.as_deref().unwrap_or(&entity.kind);
        println!("\nunit {} {} ({})", entity.id, entity.kind, id);
        for control in &entity.controls {
            println!(
                "  selector {:#04x}  {:<22} len {:<4} cur {}",
                control.selector,
                describe_info(control.info),
                control
                    .len
                    .map_or_else(|| "?".to_owned(), |n| n.to_string()),
                control
                    .cur
                    .clone()
                    .or_else(|| control
                        .skipped
                        .as_ref()
                        .map(|why| format!("(not read: {why})")))
                    .unwrap_or_else(|| "(refused)".to_owned()),
            );
        }
    }
    Ok(())
}

fn reset() -> Result<()> {
    #[cfg(target_os = "macos")]
    {
        ensure!(open()?.reset(), "macOS refused to reset the camera");
        println!("Reset sent. The camera reconnects in a few seconds.");
        Ok(())
    }
    #[cfg(not(target_os = "macos"))]
    {
        match open()? {}
    }
}

fn save_snapshot(name: &str) -> Result<()> {
    let path = snapshot_path(name)?;
    let reading = read_all()?;
    let controls: usize = reading.entities.iter().map(|e| e.controls.len()).sum();
    fs::create_dir_all(path.parent().context("snapshot directory")?)?;
    fs::write(&path, serde_json::to_string_pretty(&reading)? + "\n")?;
    println!(
        "Saved {controls} controls from {} to {}",
        reading.camera,
        path.display()
    );
    Ok(())
}

fn show_diff(before: &str, after: &str) -> Result<()> {
    let load = |name: &str| -> Result<Snapshot> {
        let path = snapshot_path(name)?;
        let text =
            fs::read_to_string(&path).with_context(|| format!("reading {}", path.display()))?;
        Ok(serde_json::from_str(&text)?)
    };
    let changes = snapshot::diff(&load(before)?, &load(after)?);
    if changes.is_empty() {
        println!("No differences.");
    }
    for change in &changes {
        println!("{change}");
    }
    Ok(())
}

fn set(unit: u8, selector: u8, value: &str) -> Result<()> {
    let payload = parse_hex(value)?;
    let brio = open()?;
    if let Some(len) = brio.length(unit, selector)? {
        ensure!(
            usize::from(len) == payload.len(),
            "unit {unit} selector {selector:#04x} takes {len} bytes, got {}",
            payload.len()
        );
    }
    let read = || -> Result<String> {
        let value = brio.get(unit, selector, Request::GetCur, payload.len())?;
        Ok(value.map_or_else(|| "(refused)".to_owned(), |bytes| snapshot::hex(&bytes)))
    };
    let before = read()?;
    brio.set_cur(unit, selector, &payload)?;
    println!(
        "unit {unit} selector {selector:#04x}: {before} → {}",
        read()?
    );
    Ok(())
}

/// `target/brio-xu/<name>.json` in the workspace.
fn snapshot_path(name: &str) -> Result<PathBuf> {
    ensure!(
        !name.is_empty()
            && name
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_'),
        "snapshot names use letters, digits, - and _ only"
    );
    Ok(data_dir().join(format!("{name}.json")))
}

/// `target/brio-xu` in the workspace: snapshots and the skip list.
fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../target/brio-xu")
}

fn parse_u8(text: &str) -> Result<u8, String> {
    match text.strip_prefix("0x") {
        Some(hex) => u8::from_str_radix(hex, 16),
        None => text.parse(),
    }
    .map_err(|e| e.to_string())
}

fn parse_hex(text: &str) -> Result<Vec<u8>> {
    let text = text.strip_prefix("0x").unwrap_or(text);
    if text.is_empty() || !text.len().is_multiple_of(2) {
        bail!("the value must be whole bytes of hex, e.g. 01 or 0a00");
    }
    (0..text.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&text[i..i + 2], 16).context("the value must be hex"))
        .collect()
}
