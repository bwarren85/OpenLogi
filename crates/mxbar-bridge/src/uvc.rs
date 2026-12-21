//! Direct UVC access to the MX Brio, for the vendor controls (HDR, field of
//! view) that `openlogi-camera` doesn't expose: the `brio-xu` tool reaches
//! every control, the app only the field of view ([`FieldOfView`]).

pub mod descriptor;
pub mod snapshot;

#[cfg(target_os = "macos")]
mod brio;
#[cfg(target_os = "macos")]
mod iokit;

#[cfg(target_os = "macos")]
pub use brio::{Brio, FieldOfView, OpenError, Request, kind_name};
