//! Logitech's renders of MXBar's devices, and where each mouse button sits on
//! its render, fetched at runtime from upstream's asset mirrors into a cache directory
//! Swift names. They are never part of the repository.
//!
//! A sync is best-effort: with no network the files already cached are used,
//! and with nothing cached the call fails and Swift draws its fallback.

use std::fs;
use std::path::{Path, PathBuf};

use openlogi_assets::http::safe_component_path;
use openlogi_assets::manifest::DepotResource;
use openlogi_assets::{
    AssetRegistry, BUTTONS_RENDER_FILES, DepotManifest, FRONT_RENDER_FILES, Metadata,
};

use crate::bindings::MouseControl;
use crate::devices::{self, MouseId};
use crate::{Bridge, lock};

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

/// A device with a render to show beside its name.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum ArtDevice {
    Master,
    Anywhere,
    Brio,
}

#[derive(Debug, uniffi::Error, thiserror::Error)]
pub enum ArtError {
    #[error("No picture of this device is available: {message}")]
    Unavailable { message: String },
}

impl ArtError {
    fn from(error: impl std::fmt::Display) -> Self {
        Self::Unavailable {
            message: error.to_string(),
        }
    }
}

/// Where a device's renders live in the asset index, and which colour.
#[derive(Debug, Clone, Copy)]
struct Depot {
    name: &'static str,
    model: &'static str,
    /// The colour variant; 0 is the depot's default.
    ext: u8,
}

impl Depot {
    fn mouse(mouse: MouseId, ext: u8) -> Self {
        let (name, model) = match mouse {
            MouseId::Master => ("mx_master_4", "2b042"),
            MouseId::Anywhere => ("mx_anywhere_3s", "2b037"),
        };
        Self { name, model, ext }
    }

    /// The MX Brio doesn't report its colour; its default is graphite.
    const BRIO: Self = Self {
        name: "mx_brio",
        model: "0944",
        ext: 0,
    };

    fn dir(self, root: &Path) -> Result<PathBuf, ArtError> {
        safe_component_path(root, self.name, "asset depot").map_err(ArtError::from)
    }

    /// The file holding the `resource` image in this colour.
    fn image(self, manifest: &DepotManifest, resource: DepotResource) -> Option<String> {
        manifest
            .resource_for_variant(self.model, self.ext, resource)
            .map(str::to_owned)
    }
}

/// A render to fetch: the manifest resource naming it, and the files to fall
/// back to when the manifest doesn't.
#[derive(Debug, Clone, Copy)]
struct Render {
    key: DepotResource,
    fallback: &'static [&'static str],
}

/// The render whose markers place the remappable buttons.
const BUTTONS_RENDER: Render = Render {
    key: DepotResource::Buttons,
    fallback: &BUTTONS_RENDER_FILES,
};

/// A mouse's top-down render.
const MOUSE_RENDER: Render = Render {
    key: DepotResource::Front,
    fallback: &FRONT_RENDER_FILES,
};

/// A camera's front-on render.
const CAMERA_RENDER: Render = Render {
    key: DepotResource::Camera,
    fallback: &[],
};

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

/// Fetch whatever of `depot`'s manifest, `render` and (if asked) hotspot
/// metadata is missing or out of date. Errors are for the caller to ignore
/// when the cache already holds the files.
fn sync(root: &Path, depot: Depot, render: Render, metadata: bool) -> Result<(), ArtError> {
    let registry = AssetRegistry::load_source(None, root).map_err(ArtError::from)?;
    let entry = registry
        .index()
        .devices
        .get(depot.name)
        .ok_or_else(|| ArtError::from("the asset index doesn't list it"))?;
    let dir = depot.dir(root)?;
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
    if metadata {
        fetch(METADATA_FILE)?;
    }
    fetch(MANIFEST_FILE)?;
    let manifest = DepotManifest::load_from(&dir.join(MANIFEST_FILE)).map_err(ArtError::from)?;
    let image = depot
        .image(&manifest, render.key)
        .or_else(|| entry.preferred_file(render.fallback).map(str::to_owned))
        .ok_or_else(|| ArtError::from("the depot has no such render"))?;
    fetch(&image)
}

/// The cached file of `depot`'s `render`.
fn cached_image(root: &Path, depot: Depot, render: Render) -> Result<PathBuf, ArtError> {
    let dir = depot.dir(root)?;
    let manifest = DepotManifest::load_from(&dir.join(MANIFEST_FILE)).map_err(ArtError::from)?;
    let candidates = depot
        .image(&manifest, render.key)
        .into_iter()
        .chain(render.fallback.iter().map(|name| (*name).to_owned()));
    for name in candidates {
        let path = safe_component_path(&dir, &name, "render").map_err(ArtError::from)?;
        if path.is_file() {
            return Ok(path);
        }
    }
    Err(ArtError::from("the render isn't cached"))
}

/// Read a mouse's buttons render and markers from the cache.
fn cached(root: &Path, depot: Depot) -> Result<MouseArt, ArtError> {
    let image_path = cached_image(root, depot, BUTTONS_RENDER)?;
    let metadata =
        Metadata::load_from(&depot.dir(root)?.join(METADATA_FILE)).map_err(ArtError::from)?;
    let entry = metadata
        .images
        .iter()
        .find(|image| image.key == BUTTONS_RENDER.key.as_str())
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
    let canvas = entry
        .origin
        .ok_or_else(|| ArtError::from("the metadata has no canvas size"))?;
    Ok(MouseArt {
        image_path: image_path.to_string_lossy().into_owned(),
        aspect: f64::from(canvas.width) / f64::from(canvas.height),
        markers,
    })
}

/// Sync, then read from the cache; a failed sync explains a cache miss
/// better than the miss does.
fn synced<T>(
    root: &Path,
    sync: impl FnOnce() -> Result<(), ArtError>,
    read: impl FnOnce() -> Result<T, ArtError>,
) -> Result<T, ArtError> {
    fs::create_dir_all(root).map_err(ArtError::from)?;
    let synced = sync();
    read().map_err(|error| synced.err().unwrap_or(error))
}

impl Bridge {
    /// The depot of `mouse` in the colour it reports, or the default colour
    /// until it has reported one.
    fn mouse_depot(&self, mouse: MouseId) -> Depot {
        let ext = devices::locate(&lock(&self.inventory), mouse)
            .and_then(|found| {
                found
                    .device
                    .model_info
                    .as_ref()
                    .map(|info| info.extended_model_id)
            })
            .unwrap_or(0);
        Depot::mouse(mouse, ext)
    }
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
        let depot = self.mouse_depot(mouse);
        synced(
            root,
            || sync(root, depot, BUTTONS_RENDER, true),
            || cached(root, depot),
        )
    }

    /// The file of `device`'s main render, cached under `cache_dir`: a
    /// mouse seen from above, the camera from the front. Fetches what's
    /// missing first, so call it off the main thread.
    ///
    /// # Errors
    /// Nothing is cached and the mirrors couldn't be reached.
    pub fn device_image(&self, device: ArtDevice, cache_dir: &str) -> Result<String, ArtError> {
        let root = Path::new(cache_dir);
        let (depot, render) = match device {
            ArtDevice::Master => (self.mouse_depot(MouseId::Master), MOUSE_RENDER),
            ArtDevice::Anywhere => (self.mouse_depot(MouseId::Anywhere), MOUSE_RENDER),
            ArtDevice::Brio => (Depot::BRIO, CAMERA_RENDER),
        };
        synced(
            root,
            || sync(root, depot, render, false),
            || cached_image(root, depot, render),
        )
        .map(|path| path.to_string_lossy().into_owned())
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
        let art = cached(&root, Depot::mouse(MouseId::Master, 0)).unwrap();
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
        let art = cached(&root, Depot::mouse(MouseId::Master, 2)).unwrap();
        assert!(art.image_path.ends_with("side_ext_2.png"));
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn the_brio_shows_its_default_colour() {
        let root = std::env::temp_dir().join(format!("mxbar-art-brio-{}", std::process::id()));
        let dir = root.join("mx_brio");
        fs::create_dir_all(&dir).unwrap();
        fs::write(
            dir.join(MANIFEST_FILE),
            r#"{"devices": [
                {"modelId": "0944", "resources": [{"key": "device_camera_image", "src": "front_ext_1.png"}]},
                {"modelId": "0944_ext7", "resources": [{"key": "device_camera_image", "src": "front_ext_7.png"}]}
            ]}"#,
        )
        .unwrap();
        fs::write(dir.join("front_ext_1.png"), b"png").unwrap();
        let path = cached_image(&root, Depot::BRIO, CAMERA_RENDER).unwrap();
        assert!(path.ends_with("front_ext_1.png"));
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn an_empty_cache_is_an_error() {
        let root = std::env::temp_dir().join(format!("mxbar-art-empty-{}", std::process::id()));
        assert!(
            cached(&root, Depot::mouse(MouseId::Anywhere, 0)).is_err(),
            "nothing cached"
        );
    }
}
