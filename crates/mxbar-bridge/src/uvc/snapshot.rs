//! A saved reading of every UVC control the Brio answers, and the difference
//! between two readings. Byte values are stored as lowercase hex strings so a
//! snapshot is readable and diffable as plain JSON.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::{self, Write as _};

use serde::{Deserialize, Serialize};

/// Every control reading taken in one pass. Holds no serial numbers.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Snapshot {
    pub camera: String,
    /// Seconds since the Unix epoch.
    pub taken_unix: u64,
    pub entities: Vec<EntityReading>,
}

/// One entity's controls.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EntityReading {
    pub id: u8,
    /// `camera_terminal`, `processing_unit`, or `extension`.
    pub kind: String,
    /// The extension unit's GUID; `None` for standard entities.
    pub guid: Option<String>,
    pub controls: Vec<ControlReading>,
}

/// What one control answered. A request the camera refused is `None`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ControlReading {
    pub selector: u8,
    /// GET_INFO capability bits (see [`describe_info`]).
    pub info: u8,
    pub len: Option<u16>,
    pub cur: Option<String>,
    pub min: Option<String>,
    pub max: Option<String>,
    pub def: Option<String>,
    pub res: Option<String>,
    /// Why the values weren't read, when they weren't.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub skipped: Option<String>,
}

/// Bytes as lowercase hex, two digits each.
#[must_use]
pub fn hex(bytes: &[u8]) -> String {
    bytes.iter().fold(String::new(), |mut out, byte| {
        let _ = write!(out, "{byte:02x}");
        out
    })
}

/// GET_INFO capability bits, spelled out: `GET`, `SET`, `disabled`,
/// `autoupdate`, `async`.
#[must_use]
pub fn describe_info(info: u8) -> String {
    const BITS: [(u8, &str); 5] = [
        (0x01, "GET"),
        (0x02, "SET"),
        (0x04, "disabled"),
        (0x08, "autoupdate"),
        (0x10, "async"),
    ];
    let names: Vec<_> = BITS
        .iter()
        .filter(|(bit, _)| info & bit != 0)
        .map(|(_, name)| *name)
        .collect();
    names.join("|")
}

/// One field of one control that differs between two snapshots.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Change {
    pub entity: String,
    pub selector: u8,
    pub field: &'static str,
    pub before: Option<String>,
    pub after: Option<String>,
}

impl fmt::Display for Change {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let show = |value: &Option<String>| value.clone().unwrap_or_else(|| "—".to_owned());
        write!(
            f,
            "{} selector {:#04x} {}: {} → {}",
            self.entity,
            self.selector,
            self.field,
            show(&self.before),
            show(&self.after)
        )
    }
}

/// Every field that differs between `before` and `after`, in entity and
/// selector order. A control present in only one snapshot shows as all of
/// its fields appearing or disappearing.
#[must_use]
pub fn diff(before: &Snapshot, after: &Snapshot) -> Vec<Change> {
    let (old, new) = (index(before), index(after));
    let keys: BTreeSet<_> = old.keys().chain(new.keys()).copied().collect();
    let absent = ControlReading::default();

    let mut changes = Vec::new();
    for key in keys {
        let (was, now) = (old.get(&key), new.get(&key));
        let entity = was
            .or(now)
            .map_or_else(String::new, |(label, _)| label.clone());
        let was_control = was.map_or(&absent, |(_, control)| *control);
        let now_control = now.map_or(&absent, |(_, control)| *control);
        let fields = [
            ("info", info_field(was), info_field(now)),
            (
                "len",
                was_control.len.map(|n| n.to_string()),
                now_control.len.map(|n| n.to_string()),
            ),
            ("cur", was_control.cur.clone(), now_control.cur.clone()),
            ("min", was_control.min.clone(), now_control.min.clone()),
            ("max", was_control.max.clone(), now_control.max.clone()),
            ("def", was_control.def.clone(), now_control.def.clone()),
            ("res", was_control.res.clone(), now_control.res.clone()),
        ];
        changes.extend(
            fields
                .into_iter()
                .filter(|(_, before, after)| before != after)
                .map(|(field, before, after)| Change {
                    entity: entity.clone(),
                    selector: key.1,
                    field,
                    before,
                    after,
                }),
        );
    }
    changes
}

/// Every control in a snapshot, keyed by entity id and selector, with its
/// entity's label.
fn index(snapshot: &Snapshot) -> BTreeMap<(u8, u8), (String, &ControlReading)> {
    snapshot
        .entities
        .iter()
        .flat_map(|entity| {
            entity
                .controls
                .iter()
                .map(move |control| ((entity.id, control.selector), (label(entity), control)))
        })
        .collect()
}

fn info_field(entry: Option<&(String, &ControlReading)>) -> Option<String> {
    entry.map(|(_, control)| format!("{:#04x}", control.info))
}

fn label(entity: &EntityReading) -> String {
    match &entity.guid {
        Some(guid) => format!("unit {} ({guid})", entity.id),
        None => format!("unit {} ({})", entity.id, entity.kind),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn snapshot(cur: &str, extra: Option<ControlReading>) -> Snapshot {
        let mut controls = vec![ControlReading {
            selector: 2,
            info: 0x03,
            len: Some(1),
            cur: Some(cur.to_owned()),
            ..ControlReading::default()
        }];
        controls.extend(extra);
        Snapshot {
            camera: "MX Brio".to_owned(),
            taken_unix: 0,
            entities: vec![EntityReading {
                id: 9,
                kind: "extension".to_owned(),
                guid: Some("guid".to_owned()),
                controls,
            }],
        }
    }

    #[test]
    fn identical_snapshots_have_no_changes() {
        assert!(diff(&snapshot("00", None), &snapshot("00", None)).is_empty());
    }

    #[test]
    fn a_changed_value_is_reported_once() {
        let changes = diff(&snapshot("00", None), &snapshot("01", None));

        assert_eq!(
            changes,
            [Change {
                entity: "unit 9 (guid)".to_owned(),
                selector: 2,
                field: "cur",
                before: Some("00".to_owned()),
                after: Some("01".to_owned()),
            }]
        );
        assert_eq!(
            changes[0].to_string(),
            "unit 9 (guid) selector 0x02 cur: 00 → 01"
        );
    }

    #[test]
    fn a_control_that_appears_shows_every_field() {
        let extra = ControlReading {
            selector: 5,
            info: 0x01,
            cur: Some("ff".to_owned()),
            ..ControlReading::default()
        };

        let changes = diff(&snapshot("00", None), &snapshot("00", Some(extra)));

        let fields: Vec<_> = changes.iter().map(|c| (c.selector, c.field)).collect();
        assert_eq!(fields, [(5, "info"), (5, "cur")]);
        assert_eq!(changes[0].before, None);
    }

    #[test]
    fn info_bits_are_spelled_out() {
        assert_eq!(describe_info(0x03), "GET|SET");
        assert_eq!(describe_info(0x0d), "GET|disabled|autoupdate");
        assert_eq!(describe_info(0), "");
    }

    #[test]
    fn hex_is_lowercase_pairs() {
        assert_eq!(hex(&[0x0a, 0xff, 0x00]), "0aff00");
    }
}
