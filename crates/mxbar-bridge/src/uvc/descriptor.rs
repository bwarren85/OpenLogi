//! Reads a UVC camera's VideoControl topology from its configuration
//! descriptor: the interface number and every entity whose controls can be
//! addressed (camera terminal, processing unit, extension units).
//!
//! Pure code over a byte slice, so it is tested without hardware.

use std::fmt;
use std::ops::RangeInclusive;

const DESC_INTERFACE: u8 = 0x04;
const DESC_CS_INTERFACE: u8 = 0x24;
const CC_VIDEO: u8 = 0x0E;
const SC_VIDEOCONTROL: u8 = 0x01;
const VC_INPUT_TERMINAL: u8 = 0x02;
const VC_PROCESSING_UNIT: u8 = 0x05;
const VC_EXTENSION_UNIT: u8 = 0x06;
const ITT_CAMERA: u16 = 0x0201;

/// The VideoControl interface and the entities inside it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VideoControl {
    /// `bInterfaceNumber`, the low byte of every control request's `wIndex`.
    pub interface: u8,
    pub entities: Vec<Entity>,
}

/// One addressable entity: its id (the high byte of `wIndex`) and kind.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Entity {
    pub id: u8,
    pub kind: EntityKind,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum EntityKind {
    /// The camera sensor's input terminal: zoom, focus, exposure, pan/tilt.
    CameraTerminal,
    /// Image processing: brightness, contrast, white balance, gain.
    ProcessingUnit,
    /// A vendor extension unit, identified by its GUID.
    Extension {
        guid: Guid,
        /// `bNumControls` as the descriptor declares it.
        declared_controls: u8,
        /// `bmControls`: bit `n` set means selector `n + 1` exists.
        control_bitmap: Vec<u8>,
    },
}

impl Entity {
    /// The selectors worth probing. Standard entities use their spec range;
    /// extension units are probed across the whole selector space, because
    /// vendors don't always declare every control in `bmControls`.
    #[must_use]
    pub fn probe_selectors(&self) -> RangeInclusive<u8> {
        match self.kind {
            // CT_SCANNING_MODE_CONTROL .. CT_REGION_OF_INTEREST_CONTROL (UVC 1.5).
            EntityKind::CameraTerminal => 0x01..=0x14,
            // PU_BACKLIGHT_COMPENSATION_CONTROL .. PU_CONTRAST_AUTO_CONTROL.
            EntityKind::ProcessingUnit => 0x01..=0x13,
            EntityKind::Extension { .. } => 0x01..=0x1F,
        }
    }

    /// Whether the descriptor declares `selector`. Standard entities are
    /// taken as declaring their whole spec range; an extension unit declares
    /// the selectors set in its `bmControls`.
    #[must_use]
    pub fn declares(&self, selector: u8) -> bool {
        match &self.kind {
            EntityKind::CameraTerminal | EntityKind::ProcessingUnit => true,
            EntityKind::Extension { control_bitmap, .. } => {
                let Some(bit) = selector.checked_sub(1) else {
                    return false;
                };
                control_bitmap
                    .get(usize::from(bit / 8))
                    .is_some_and(|byte| byte & (1 << (bit % 8)) != 0)
            }
        }
    }
}

/// A UVC GUID, stored in wire order and shown in the usual textual form
/// (the first three fields are little-endian on the wire).
#[derive(Clone, Copy, PartialEq, Eq, Hash)]
pub struct Guid(pub [u8; 16]);

impl fmt::Display for Guid {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let b = &self.0;
        write!(
            f,
            "{:02x}{:02x}{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-",
            b[3], b[2], b[1], b[0], b[5], b[4], b[7], b[6], b[8], b[9]
        )?;
        b[10..].iter().try_for_each(|byte| write!(f, "{byte:02x}"))
    }
}

impl fmt::Debug for Guid {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "Guid({self})")
    }
}

/// Parse the first VideoControl interface in a configuration descriptor.
///
/// Class-specific descriptors belong to the interface they follow, so only
/// those inside the VideoControl block are read (VideoStreaming reuses the
/// same descriptor type with different subtypes). A descriptor whose length is
/// nonsense ends the walk rather than misreading the bytes after it.
#[must_use]
pub fn parse(blob: &[u8]) -> Option<VideoControl> {
    let mut found: Option<VideoControl> = None;
    let mut inside = false;
    let mut rest = blob;
    while let [len, kind, ..] = *rest {
        let len = usize::from(len);
        if len < 2 || len > rest.len() {
            break;
        }
        let (descriptor, tail) = rest.split_at(len);
        rest = tail;

        if kind == DESC_INTERFACE {
            if found.is_some() && inside {
                // Leaving the VideoControl block: its entities are complete.
                break;
            }
            inside = matches!(
                (descriptor.get(2), descriptor.get(5), descriptor.get(6)),
                (Some(_), Some(&CC_VIDEO), Some(&SC_VIDEOCONTROL))
            );
            if inside && found.is_none() {
                found = Some(VideoControl {
                    interface: descriptor[2],
                    entities: Vec::new(),
                });
            }
        } else if kind == DESC_CS_INTERFACE
            && inside
            && let Some(control) = found.as_mut()
            && let Some(entity) = entity(descriptor)
        {
            control.entities.push(entity);
        }
    }
    found
}

/// The entity a class-specific VideoControl descriptor declares, if it is one
/// whose controls can be addressed.
fn entity(descriptor: &[u8]) -> Option<Entity> {
    let (&subtype, &id) = (descriptor.get(2)?, descriptor.get(3)?);
    let kind = match subtype {
        VC_INPUT_TERMINAL => {
            let terminal_type = u16::from_le_bytes([*descriptor.get(4)?, *descriptor.get(5)?]);
            (terminal_type == ITT_CAMERA).then_some(EntityKind::CameraTerminal)?
        }
        VC_PROCESSING_UNIT => EntityKind::ProcessingUnit,
        VC_EXTENSION_UNIT => extension(descriptor)?,
        _ => return None,
    };
    Some(Entity { id, kind })
}

/// An extension unit descriptor (UVC 1.1 §3.7.2.6): GUID at 4..20,
/// `bNumControls` at 20, `bNrInPins` (p) at 21, the source ids, then
/// `bControlSize` (n) and `n` bytes of `bmControls`.
fn extension(descriptor: &[u8]) -> Option<EntityKind> {
    let guid = Guid(descriptor.get(4..20)?.try_into().ok()?);
    let declared_controls = *descriptor.get(20)?;
    let pins = usize::from(*descriptor.get(21)?);
    let size_at = 22 + pins;
    let size = usize::from(*descriptor.get(size_at)?);
    let control_bitmap = descriptor.get(size_at + 1..size_at + 1 + size)?.to_vec();
    Some(EntityKind::Extension {
        guid,
        declared_controls,
        control_bitmap,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    const XU_GUID: [u8; 16] = [
        0x6a, 0xd1, 0x49, 0x2c, 0xb8, 0x32, 0x85, 0x44, 0x3e, 0xa8, 0x64, 0x3a, 0x15, 0x23, 0x62,
        0xf2,
    ];

    fn interface(number: u8, class: u8, subclass: u8) -> Vec<u8> {
        vec![9, DESC_INTERFACE, number, 0, 1, class, subclass, 0, 0]
    }

    fn camera_terminal(id: u8) -> Vec<u8> {
        vec![
            18,
            DESC_CS_INTERFACE,
            VC_INPUT_TERMINAL,
            id,
            0x01,
            0x02,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            3,
            0x0a,
            0,
            0,
        ]
    }

    fn processing_unit(id: u8) -> Vec<u8> {
        vec![
            11,
            DESC_CS_INTERFACE,
            VC_PROCESSING_UNIT,
            id,
            1,
            0,
            0,
            2,
            0x7f,
            0x17,
            0,
        ]
    }

    fn extension_unit(id: u8, bitmap: &[u8]) -> Vec<u8> {
        let mut d = vec![0, DESC_CS_INTERFACE, VC_EXTENSION_UNIT, id];
        d.extend_from_slice(&XU_GUID);
        d.extend_from_slice(&[7, 1, 3]);
        d.push(u8::try_from(bitmap.len()).unwrap());
        d.extend_from_slice(bitmap);
        d.push(0);
        d[0] = u8::try_from(d.len()).unwrap();
        d
    }

    fn config(parts: &[Vec<u8>]) -> Vec<u8> {
        let mut blob = vec![9, 0x02, 0, 0, 2, 1, 0, 0x80, 250];
        for part in parts {
            blob.extend_from_slice(part);
        }
        blob
    }

    #[test]
    fn every_addressable_entity_is_found() {
        let blob = config(&[
            interface(0, CC_VIDEO, SC_VIDEOCONTROL),
            camera_terminal(1),
            processing_unit(3),
            extension_unit(6, &[0xff, 0x01]),
        ]);

        let control = parse(&blob).expect("VideoControl interface");

        assert_eq!(control.interface, 0);
        assert_eq!(control.entities.len(), 3);
        assert_eq!(control.entities[0].kind, EntityKind::CameraTerminal);
        assert_eq!(control.entities[1].id, 3);
        assert_eq!(
            control.entities[2],
            Entity {
                id: 6,
                kind: EntityKind::Extension {
                    guid: Guid(XU_GUID),
                    declared_controls: 7,
                    control_bitmap: vec![0xff, 0x01],
                },
            }
        );
    }

    #[test]
    fn streaming_descriptors_are_not_read_as_entities() {
        // In a VideoStreaming block, subtype 0x05 is a frame descriptor, not a
        // processing unit.
        let blob = config(&[
            interface(0, CC_VIDEO, SC_VIDEOCONTROL),
            processing_unit(3),
            interface(1, CC_VIDEO, 0x02),
            processing_unit(9),
        ]);

        let control = parse(&blob).expect("VideoControl interface");

        assert_eq!(control.entities.len(), 1);
        assert_eq!(control.entities[0].id, 3);
    }

    #[test]
    fn a_non_camera_input_terminal_is_skipped() {
        let mut composite = camera_terminal(2);
        composite[4] = 0x01;
        composite[5] = 0x04;
        let blob = config(&[interface(0, CC_VIDEO, SC_VIDEOCONTROL), composite]);

        assert!(parse(&blob).expect("interface").entities.is_empty());
    }

    #[test]
    fn a_truncated_descriptor_ends_the_walk() {
        let mut blob = config(&[interface(0, CC_VIDEO, SC_VIDEOCONTROL), processing_unit(3)]);
        blob.extend_from_slice(&[40, DESC_CS_INTERFACE, VC_EXTENSION_UNIT, 6]);

        let control = parse(&blob).expect("interface");

        assert_eq!(control.entities.len(), 1);
    }

    #[test]
    fn declared_selectors_follow_the_control_bitmap() {
        let unit = Entity {
            id: 10,
            kind: EntityKind::Extension {
                guid: Guid(XU_GUID),
                declared_controls: 3,
                control_bitmap: vec![0b1000_0010, 0b0000_0001],
            },
        };

        let declared: Vec<u8> = unit
            .probe_selectors()
            .filter(|s| unit.declares(*s))
            .collect();

        assert_eq!(declared, [2, 8, 9]);
        assert!(!unit.declares(0));
    }

    #[test]
    fn standard_entities_declare_their_whole_range() {
        let unit = Entity {
            id: 3,
            kind: EntityKind::ProcessingUnit,
        };
        assert!(unit.probe_selectors().all(|s| unit.declares(s)));
    }

    #[test]
    fn a_device_without_video_control_has_no_topology() {
        let blob = config(&[interface(0, 0x03, 0x01)]);
        assert_eq!(parse(&blob), None);
    }

    #[test]
    fn guids_print_with_little_endian_leading_fields() {
        assert_eq!(
            Guid(XU_GUID).to_string(),
            "2c49d16a-32b8-4485-3ea8-643a152362f2"
        );
    }
}
