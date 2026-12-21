//! Direct UVC access to the MX Brio, for the vendor controls (HDR, field of
//! view) that `openlogi-camera` doesn't expose. Used by the `brio-xu` tool.

pub mod descriptor;
pub mod snapshot;

#[cfg(target_os = "macos")]
mod brio;
#[cfg(target_os = "macos")]
mod iokit;

#[cfg(target_os = "macos")]
pub use brio::{Brio, OpenError, Request, kind_name};
