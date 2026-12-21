//! The MX Brio over USB: find it, open it, and read or write any of its UVC
//! controls by entity and selector.

use std::collections::BTreeSet;
use std::time::{SystemTime, UNIX_EPOCH};

use super::descriptor::{self, Entity, EntityKind, VideoControl};
use super::iokit::{self, IoObject, OpenDevice, TransferError, UsbInterface};
use super::snapshot::{ControlReading, EntityReading, Snapshot, hex};

const LOGITECH_VID: u16 = 0x046d;
/// `bmRequestType` for a class request to an interface: device-to-host, then
/// host-to-device.
const REQUEST_GET: u8 = 0xA1;
const REQUEST_SET: u8 = 0x21;
/// Largest control value a snapshot reads. Reading the MX Brio's 512-byte
/// control (unit 6, selector 8) makes the camera reset and drop off USB, so
/// longer controls are listed by length only.
const MAX_SNAPSHOT_READ: usize = 64;
/// Read size for a standard control, which may not answer GET_LEN. The camera
/// returns a short packet with the real length.
const STANDARD_READ: usize = 64;
/// Controls a request to which has hung the MX Brio's firmware (unit,
/// selector). `brio-xu` adds any new ones to its own skip list.
const KNOWN_HANGS: [(u8, u8); 4] = [(6, 8), (8, 8), (10, 22), (10, 23)];
/// Controls holding the camera's serial number (unit, selector): unit 8 is
/// Logitech's device-information unit, and selector 7 reads back as the
/// serial in ASCII. Never saved in a snapshot.
const SERIAL_NUMBER: [(u8, u8); 1] = [(8, 7)];

/// UVC class-specific request codes (UVC 1.5 table A-8).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Request {
    SetCur = 0x01,
    GetCur = 0x81,
    GetMin = 0x82,
    GetMax = 0x83,
    GetRes = 0x84,
    GetLen = 0x85,
    GetInfo = 0x86,
    GetDef = 0x87,
}

/// Why the Brio couldn't be opened.
#[derive(Debug, thiserror::Error)]
pub enum OpenError {
    #[error("no MX Brio is connected over USB")]
    NotFound,
    #[error("another app is using the MX Brio; quit it and try again")]
    InUse,
    #[error("macOS refused to open the MX Brio")]
    Refused,
    #[error("the MX Brio's descriptor lists no VideoControl interface")]
    NoVideoControl,
    #[error("this camera has no MX Brio field-of-view control")]
    NoFieldOfView,
    #[error("the MX Brio refused the field-of-view value {0}")]
    FieldOfViewRefused(u8),
    #[error("IOKit call {0} failed")]
    Io(&'static str),
    #[error("the MX Brio stopped answering; unplug it and plug it back in, then try again")]
    Lost,
    #[error(
        "the MX Brio stopped answering while reading unit {unit} selector {selector:#04x}; \
         unplug it and plug it back in, then try again (that control will be skipped)"
    )]
    Hung { unit: u8, selector: u8 },
}

/// An open MX Brio with its VideoControl topology resolved. Closes on drop.
pub struct Brio {
    device: OpenDevice,
    name: String,
    topology: VideoControl,
}

impl Brio {
    /// Open the connected MX Brio, unless another app is capturing from it.
    ///
    /// # Errors
    /// See [`OpenError`].
    pub fn open() -> Result<Self, OpenError> {
        if in_use() {
            return Err(OpenError::InUse);
        }
        let (device, name, topology) = connect(UsbInterface::open)?;
        Ok(Self {
            device,
            name,
            topology,
        })
    }

    /// Reset the camera's USB port so it re-enumerates, which recovers it
    /// from a hang without unplugging it. Returns whether the reset was
    /// accepted; the camera comes back as a new device a few seconds later.
    #[must_use]
    pub fn reset(self) -> bool {
        self.device.re_enumerate()
    }

    #[must_use]
    pub fn name(&self) -> &str {
        &self.name
    }

    #[must_use]
    pub fn entities(&self) -> &[Entity] {
        &self.topology.entities
    }

    /// Send a GET request for `len` bytes. Returns the bytes the camera sent,
    /// or `None` if it refused the request.
    ///
    /// # Errors
    /// [`OpenError::Lost`] when the camera didn't answer at all.
    pub fn get(
        &self,
        entity: u8,
        selector: u8,
        request: Request,
        len: usize,
    ) -> Result<Option<Vec<u8>>, OpenError> {
        let mut buffer = vec![0u8; len];
        let sent = self.device.control_request(
            REQUEST_GET,
            request as u8,
            w_value(selector),
            self.index(entity),
            &mut buffer,
        );
        match sent {
            Ok(done) => {
                buffer.truncate(done);
                Ok(Some(buffer))
            }
            Err(TransferError::Refused) => Ok(None),
            Err(TransferError::Failed) => Err(OpenError::Lost),
        }
    }

    /// SET_CUR `data` on a control.
    ///
    /// # Errors
    /// [`OpenError::InUse`] if another app started capturing meanwhile, or
    /// [`OpenError::Refused`] if the camera rejected the write.
    pub fn set_cur(&self, entity: u8, selector: u8, data: &[u8]) -> Result<(), OpenError> {
        if in_use() {
            return Err(OpenError::InUse);
        }
        let mut payload = data.to_vec();
        let sent = self.device.control_request(
            REQUEST_SET,
            Request::SetCur as u8,
            w_value(selector),
            self.index(entity),
            &mut payload,
        );
        match sent {
            Ok(_) => Ok(()),
            Err(TransferError::Refused) => Err(OpenError::Refused),
            Err(TransferError::Failed) => Err(OpenError::Lost),
        }
    }

    /// The control's payload length: GET_LEN where the camera answers it.
    ///
    /// # Errors
    /// [`OpenError::Lost`] when the camera didn't answer at all.
    pub fn length(&self, entity: u8, selector: u8) -> Result<Option<u16>, OpenError> {
        let bytes = self.get(entity, selector, Request::GetLen, 2)?;
        Ok(bytes.and_then(|b| Some(u16::from_le_bytes(b.get(..2)?.try_into().ok()?))))
    }

    /// Read every control on every entity, never reading a value from a
    /// control in `skip` (entity id, selector).
    ///
    /// Every selector's GET_INFO and GET_LEN are read. Values are read only
    /// where it has proved safe: reading some of the Brio's vendor controls
    /// hangs its firmware until it is power-cycled. So a vendor unit's values
    /// are read only for the selectors it declares, only GET_CUR, and only up
    /// to [`MAX_SNAPSHOT_READ`] bytes.
    ///
    /// # Errors
    /// [`OpenError::Hung`] naming the control being read when the camera
    /// stopped answering, so it can be added to `skip`.
    pub fn snapshot(&self, skip: &BTreeSet<(u8, u8)>) -> Result<Snapshot, OpenError> {
        self.check_responding()?;
        let mut entities = Vec::new();
        for entity in self.entities() {
            let mut controls = Vec::new();
            for selector in entity.probe_selectors() {
                let reading =
                    self.read_control(entity, selector, skip)
                        .map_err(|error| match error {
                            OpenError::Lost => OpenError::Hung {
                                unit: entity.id,
                                selector,
                            },
                            other => other,
                        })?;
                controls.extend(reading);
            }
            entities.push(EntityReading {
                id: entity.id,
                kind: kind_name(&entity.kind).to_owned(),
                guid: match &entity.kind {
                    EntityKind::Extension { guid, .. } => Some(guid.to_string()),
                    _ => None,
                },
                controls,
            });
        }
        Ok(Snapshot {
            camera: self.name.clone(),
            taken_unix: SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map_or(0, |elapsed| elapsed.as_secs()),
            entities,
        })
    }

    /// Fail with [`OpenError::Lost`] if the camera is already not answering,
    /// so a hang left by an earlier run isn't blamed on the first control.
    /// Asks a standard entity for its first control's GET_INFO, which a
    /// working camera always answers, stall or not.
    fn check_responding(&self) -> Result<(), OpenError> {
        let standard = self
            .entities()
            .iter()
            .find(|entity| !matches!(entity.kind, EntityKind::Extension { .. }))
            .ok_or(OpenError::NoVideoControl)?;
        let selector = *standard.probe_selectors().start();
        self.get(standard.id, selector, Request::GetInfo, 1)
            .map(|_| ())
    }

    /// One control's reading, or `None` if the selector doesn't exist (the
    /// camera refuses GET_INFO for it).
    fn read_control(
        &self,
        entity: &Entity,
        selector: u8,
        skip: &BTreeSet<(u8, u8)>,
    ) -> Result<Option<ControlReading>, OpenError> {
        let id = entity.id;
        if skip.contains(&(id, selector)) || KNOWN_HANGS.contains(&(id, selector)) {
            // Not even GET_INFO: some of these hang the camera on any request.
            return Ok(Some(ControlReading {
                selector,
                skipped: Some("hangs the camera".to_owned()),
                ..ControlReading::default()
            }));
        }
        let Some(info) = self
            .get(id, selector, Request::GetInfo, 1)?
            .and_then(|bytes| bytes.first().copied())
        else {
            return Ok(None);
        };
        let len = self.length(id, selector)?;
        let size = len.map_or(STANDARD_READ, usize::from);
        let mut reading = ControlReading {
            selector,
            info,
            len,
            ..ControlReading::default()
        };
        reading.skipped = if SERIAL_NUMBER.contains(&(id, selector)) {
            Some("serial number".to_owned())
        } else if !entity.declares(selector) {
            Some("not declared".to_owned())
        } else if size > MAX_SNAPSHOT_READ {
            Some(format!("{size} bytes"))
        } else {
            None
        };
        if reading.skipped.is_some() {
            return Ok(Some(reading));
        }
        let read = |request| -> Result<Option<String>, OpenError> {
            Ok(self.get(id, selector, request, size)?.map(|b| hex(&b)))
        };
        reading.cur = read(Request::GetCur)?;
        if !matches!(entity.kind, EntityKind::Extension { .. }) {
            reading.min = read(Request::GetMin)?;
            reading.max = read(Request::GetMax)?;
            reading.def = read(Request::GetDef)?;
            reading.res = read(Request::GetRes)?;
        }
        Ok(Some(reading))
    }

    fn index(&self, entity: u8) -> u16 {
        w_index(entity, self.topology.interface)
    }
}

/// `wValue` for a request to control `selector`: the selector in the high byte.
fn w_value(selector: u8) -> u16 {
    u16::from(selector) << 8
}

/// `wIndex` for a request to `entity`: entity id high, interface low.
fn w_index(entity: u8, interface: u8) -> u16 {
    (u16::from(entity) << 8) | u16::from(interface)
}

/// The MX Brio's field-of-view setting, found in Phase 2a: one byte on
/// extension unit 10, selector 5 (`docs/brio-xu.md`).
const FOV_UNIT: u8 = 10;
const FOV_UNIT_GUID: &str = "49e40215-f434-47fe-b158-0e885023e51b";
const FOV_SELECTOR: u8 = 5;

/// The one vendor control MXBar writes in normal use: the field of view.
///
/// Opened shared, never seized, so it works while another app is capturing
/// from the camera and doesn't interrupt that stream. It reaches no other
/// control, so none of the controls that hang the firmware can be touched
/// through it.
pub struct FieldOfView {
    device: OpenDevice,
    index: u16,
}

impl FieldOfView {
    /// Open the connected MX Brio's field-of-view control.
    ///
    /// # Errors
    /// [`OpenError::NoFieldOfView`] when unit 10 isn't the expected vendor
    /// unit, otherwise as [`Brio::open`] minus [`OpenError::InUse`].
    pub fn open() -> Result<Self, OpenError> {
        let (device, _, topology) = connect(UsbInterface::open_shared)?;
        let unit = topology
            .entities
            .iter()
            .find(|entity| entity.id == FOV_UNIT)
            .ok_or(OpenError::NoFieldOfView)?;
        match &unit.kind {
            EntityKind::Extension { guid, .. } if guid.to_string() == FOV_UNIT_GUID => {}
            _ => return Err(OpenError::NoFieldOfView),
        }
        Ok(Self {
            device,
            index: w_index(FOV_UNIT, topology.interface),
        })
    }

    /// The current setting: `0`, `1` or `2` for 90°, 78° or 65°.
    ///
    /// # Errors
    /// [`OpenError::NoFieldOfView`] if the camera refuses the read,
    /// [`OpenError::Lost`] if it doesn't answer.
    pub fn get(&self) -> Result<u8, OpenError> {
        let mut value = [0u8; 1];
        match self.device.control_request(
            REQUEST_GET,
            Request::GetCur as u8,
            w_value(FOV_SELECTOR),
            self.index,
            &mut value,
        ) {
            Ok(1) => Ok(value[0]),
            Ok(_) | Err(TransferError::Refused) => Err(OpenError::NoFieldOfView),
            Err(TransferError::Failed) => Err(OpenError::Lost),
        }
    }

    /// Write `value` (`0`, `1` or `2`) and read it back.
    ///
    /// # Errors
    /// [`OpenError::FieldOfViewRefused`] if the camera rejects or doesn't
    /// keep the value, [`OpenError::Lost`] if it doesn't answer.
    pub fn set(&self, value: u8) -> Result<(), OpenError> {
        let mut data = [value];
        match self.device.control_request(
            REQUEST_SET,
            Request::SetCur as u8,
            w_value(FOV_SELECTOR),
            self.index,
            &mut data,
        ) {
            Ok(_) => {}
            Err(TransferError::Refused) => return Err(OpenError::FieldOfViewRefused(value)),
            Err(TransferError::Failed) => return Err(OpenError::Lost),
        }
        if self.get()? == value {
            Ok(())
        } else {
            Err(OpenError::FieldOfViewRefused(value))
        }
    }
}

/// Find the Brio, open it with `open`, and resolve its VideoControl topology.
fn connect(
    open: fn(UsbInterface) -> Option<OpenDevice>,
) -> Result<(OpenDevice, String, VideoControl), OpenError> {
    let (service, name) = find()?;
    let device =
        open(UsbInterface::new(&service).ok_or(OpenError::Refused)?).ok_or(OpenError::Refused)?;
    let topology = (0..device.configuration_count().unwrap_or(1))
        .filter_map(|index| device.configuration_descriptor(index))
        .find_map(descriptor::parse)
        .ok_or(OpenError::NoVideoControl)?;
    Ok((device, name, topology))
}

/// The name used in snapshots for an entity kind.
#[must_use]
pub fn kind_name(kind: &EntityKind) -> &'static str {
    match kind {
        EntityKind::CameraTerminal => "camera_terminal",
        EntityKind::ProcessingUnit => "processing_unit",
        EntityKind::Extension { .. } => "extension",
    }
}

/// The Brio's USB service and product name. Matched by Logitech vendor id
/// and "Brio" in the name, like the app's camera list.
fn find() -> Result<(IoObject, String), OpenError> {
    iokit::usb_devices()
        .map_err(OpenError::Io)?
        .find_map(|service| {
            let name = service.string_property("USB Product Name")?;
            if !name.to_ascii_lowercase().contains("brio") {
                return None;
            }
            let interface = UsbInterface::new(&service)?;
            (interface.vendor_id()? == LOGITECH_VID && interface.product_id().is_some())
                .then_some((service, name))
        })
        .ok_or(OpenError::NotFound)
}

/// Whether another app is capturing from the Brio right now.
fn in_use() -> bool {
    let busy = openlogi_camera::cameras_in_use();
    crate::devices::brio_camera(&openlogi_camera::enumerate_cameras())
        .is_some_and(|brio| busy.contains(&brio.unique_id))
}
