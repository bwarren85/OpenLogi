//! Logitech's renders of the two mice and where each button sits on them,
//! fetched at runtime from upstream's asset mirrors into a cache directory
//! Swift names. They are never part of the repository.
//!
//! A sync is best-effort: with no network the files already cached are used,
//! and with nothing cached the call fails and Swift draws its fallback.

use std::fs;
use std::path::{Path, PathBuf};

use openlogi_assets::http::safe_component_path;
use openlogi_assets::{AssetRegistry, BUTTONS_RENDER_FILES, DepotManifest, Metadata};

use crate::bindings::MouseControl;
use crate::devices::{self, MouseId};
use crate::{Bridge, lock};

/// The image key whose markers place the remappable buttons.
const BUTTONS_IMAGE: &str = "device_buttons_image";
const METADATA_FILE: &str = "core_metadata.json";
const MANIFEST_FILE: &str = "manifest.json";

/// A mouse's render and the controls marked on it.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct MouseArt {
    /// The render's file in the cache.
    pub image_path: String,
    /// The render's width over its height.
    pub aspect: f64,
    pub markers: Vec<ControlMarker>,
}

/// Where a control sits on the render, as fractions of its width and
/// height from the top left.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct ControlMarker {
    pub control: MouseControl,
    pub x: f64,
    pub y: f64,
}

#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum ArtError {
    #[error("No picture of this mouse is available: {message}")]
    Unavailable { message: String },
}

impl ArtError {
    fn from(error: impl std::fmt::Display) -> Self {
        Self::Unavailable {
            message: error.to_string(),
        }
    }
}

/// The asset depot and base model id of each mouse.
fn depot(mouse: MouseId) -> (&'static str, &'static str) {
    match mouse {
        MouseId::Master => ("mx_master_4", "2b042"),
        MouseId::Anywhere => ("mx_anywhere_3s", "2b037"),
    }
}

/// The control an Options+ metadata slot names, for the controls MXBar maps.
fn control_for(slot: &str) -> Option<MouseControl> {
    Some(match slot {
        "SLOT_NAME_MIDDLE_BUTTON" => MouseControl::Middle,
        "SLOT_NAME_MODESHIFT_BUTTON" => MouseControl::ModeShift,
        "SLOT_NAME_THUMBWHEEL" => MouseControl::ThumbWheel,
        "SLOT_NAME_FORWARD_BUTTON" => MouseControl::Forward,
        "SLOT_NAME_BACK_BUTTON" => MouseControl::Back,
        "SLOT_NAME_GESTURE_BUTTON" => MouseControl::GestureButton,
        "ASSIGNMENT_NAME_SHOW_RADIAL_MENU" => MouseControl::HapticPanel,
        _ => return None,
    })
}

/// Fetch whatever of `mouse`'s depot is missing or out of date. Errors are
/// for the caller to ignore when the cache already holds the files.
fn sync(root: &Path, mouse: MouseId, ext: u8) -> Result<(), ArtError> {
    let (name, model) = depot(mouse);
    let registry = AssetRegistry::load_source(None, root).map_err(ArtError::from)?;
    let entry = registry
        .index()
        .devices
        .get(name)
        .ok_or_else(|| ArtError::from("the asset index doesn't list it"))?;
    let dir = safe_component_path(root, name, "asset depot").map_err(ArtError::from)?;
    fs::create_dir_all(&dir).map_err(ArtError::from)?;
    let fetch = |file: &str| -> Result<(), ArtError> {
        let entry_file = entry
            .files
            .iter()
            .find(|candidate| candidate.name == file)
            .ok_or_else(|| ArtError::from(format!("the depot has no {file}")))?;
        registry
            .client()
            .fetch_entry_if_stale(&entry.asset_path, &dir, entry_file)
            .map(drop)
            .map_err(ArtError::from)
    };
    fetch(METADATA_FILE)?;
    fetch(MANIFEST_FILE)?;
    let manifest = DepotManifest::load_from(&dir.join(MANIFEST_FILE)).map_err(ArtError::from)?;
    let image = manifest
        .resource_for_variant(model, ext, BUTTONS_IMAGE)
        .map(str::to_owned)
        .or_else(|| {
            entry
                .preferred_file(&BUTTONS_RENDER_FILES)
                .map(str::to_owned)
        })
        .ok_or_else(|| ArtError::from("the depot has no buttons render"))?;
    fetch(&image)
}

/// Read `mouse`'s render and markers from the cache.
fn cached(root: &Path, mouse: MouseId, ext: u8) -> Result<MouseArt, ArtError> {
    let (name, model) = depot(mouse);
    let dir = safe_component_path(root, name, "asset depot").map_err(ArtError::from)?;
    let manifest = DepotManifest::load_from(&dir.join(MANIFEST_FILE)).map_err(ArtError::from)?;
    let image = manifest
        .resource_for_variant(model, ext, BUTTONS_IMAGE)
        .unwrap_or(BUTTONS_RENDER_FILES[0]);
    let image_path: PathBuf = safe_component_path(&dir, image, "render").map_err(ArtError::from)?;
    if !image_path.is_file() {
        return Err(ArtError::from("the render isn't cached"));
    }
    let metadata = Metadata::load_from(&dir.join(METADATA_FILE)).map_err(ArtError::from)?;
    let entry = metadata
        .images
        .iter()
        .find(|image| image.key == BUTTONS_IMAGE)
        .ok_or_else(|| ArtError::from("the metadata has no button positions"))?;
    let markers = entry
        .assignments
        .iter()
        .filter_map(|assignment| {
            Some(ControlMarker {
                control: control_for(&assignment.slot_name)?,
                x: f64::from(assignment.marker.x) / 100.0,
                y: f64::from(assignment.marker.y) / 100.0,
            })
        })
        .collect();
    Ok(MouseArt {
        image_path: image_path.to_string_lossy().into_owned(),
        aspect: f64::from(entry.origin.width) / f64::from(entry.origin.height),
        markers,
    })
}

#[uniffi::export]
impl Bridge {
    /// `mouse`'s render with its buttons marked, cached under `cache_dir`.
    /// Fetches what's missing first, so call it off the main thread.
    ///
    /// # Errors
    /// Nothing is cached and the mirrors couldn't be reached.
    pub fn mouse_art(&self, mouse: MouseId, cache_dir: &str) -> Result<MouseArt, ArtError> {
        let root = Path::new(cache_dir);
        fs::create_dir_all(root).map_err(ArtError::from)?;
        // The colour of the connected mouse, when it has reported one.
        let ext = devices::locate(&lock(&self.inventory), mouse)
            .and_then(|found| {
                found
                    .device
                    .model_info
                    .as_ref()
                    .map(|info| info.extended_model_id)
            })
            .unwrap_or(0);
        let synced = sync(root, mouse, ext);
        // A failed sync explains a cache miss better than the miss does.
        cached(root, mouse, ext).map_err(|error| synced.err().unwrap_or(error))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A cache laid out as a sync leaves it, with one colour variant.
    fn cache(name: &str) -> PathBuf {
        let root = std::env::temp_dir().join(format!("mxbar-art-{name}-{}", std::process::id()));
        let dir = root.join("mx_master_4");
        fs::create_dir_all(&dir).unwrap();
        fs::write(
            dir.join(MANIFEST_FILE),
            r#"{"devices": [
                {"modelId": "2b042", "resources": [{"key": "device_buttons_image", "src": "side_core.png"}]},
                {"modelId": "2b042_ext2", "resources": [{"key": "device_buttons_image", "src": "side_ext_2.png"}]}
            ]}"#,
        )
        .unwrap();
        fs::write(
            dir.join(METADATA_FILE),
            r#"{"images": [{"key": "device_buttons_image", "origin": {"width": 636, "height": 1024},
                "assignments": [
                    {"slotName": "SLOT_NAME_MIDDLE_BUTTON", "marker": {"x": 75.5, "y": 19}},
                    {"slotName": "ASSIGNMENT_NAME_SHOW_RADIAL_MENU", "marker": {"x": 30.4, "y": 48.9}},
                    {"slotName": "SLOT_NAME_EASYSWITCH_1", "marker": {"x": 1, "y": 1}}
                ]}]}"#,
        )
        .unwrap();
        fs::write(dir.join("side_core.png"), b"png").unwrap();
        fs::write(dir.join("side_ext_2.png"), b"png").unwrap();
        root
    }

    #[test]
    fn the_cache_gives_the_render_and_the_mapped_controls() {
        let root = cache("base");
        let art = cached(&root, MouseId::Master, 0).unwrap();
        assert!(art.image_path.ends_with("side_core.png"));
        assert!((art.aspect - 636.0 / 1024.0).abs() < 1e-9);
        assert_eq!(art.markers.len(), 2, "Easy-Switch isn't a mapped control");
        assert!(
            art.markers
                .iter()
                .any(|marker| marker.control == MouseControl::HapticPanel
                    && (marker.x - 0.304).abs() < 1e-6)
        );
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn the_mouse_colour_picks_its_render() {
        let root = cache("variant");
        let art = cached(&root, MouseId::Master, 2).unwrap();
        assert!(art.image_path.ends_with("side_ext_2.png"));
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn an_empty_cache_is_an_error() {
        let root = std::env::temp_dir().join(format!("mxbar-art-empty-{}", std::process::id()));
        assert!(
            cached(&root, MouseId::Anywhere, 0).is_err(),
            "nothing cached"
        );
    }
}
