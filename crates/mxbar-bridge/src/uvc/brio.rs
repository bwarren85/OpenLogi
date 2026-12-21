//! The MX Brio over USB: find it, open it, and read or write any of its UVC
//! controls by entity and selector.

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
    #[error("IOKit call {0} failed")]
    Io(&'static str),
    #[error("the MX Brio stopped answering; unplug it and plug it back in, then try again")]
    Lost,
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
        let (service, name) = find()?;
        let device = UsbInterface::new(&service)
            .ok_or(OpenError::Refused)?
            .open()
            .ok_or(OpenError::Refused)?;
        let topology = (0..device.configuration_count().unwrap_or(1))
            .filter_map(|index| device.configuration_descriptor(index))
            .find_map(descriptor::parse)
            .ok_or(OpenError::NoVideoControl)?;
        Ok(Self {
            device,
            name,
            topology,
        })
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
            u16::from(selector) << 8,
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
            u16::from(selector) << 8,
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

    /// Read every control on every entity.
    ///
    /// # Errors
    /// [`OpenError::Lost`] when the camera stops answering partway.
    pub fn snapshot(&self) -> Result<Snapshot, OpenError> {
        let mut entities = Vec::new();
        for entity in self.entities() {
            let mut controls = Vec::new();
            for selector in entity.probe_selectors() {
                controls.extend(self.read_control(entity.id, selector)?);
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

    /// One control's reading, or `None` if the selector doesn't exist (the
    /// camera refuses GET_INFO for it). Values longer than
    /// [`MAX_SNAPSHOT_READ`] are left unread.
    fn read_control(&self, entity: u8, selector: u8) -> Result<Option<ControlReading>, OpenError> {
        let Some(info) = self
            .get(entity, selector, Request::GetInfo, 1)?
            .and_then(|bytes| bytes.first().copied())
        else {
            return Ok(None);
        };
        let len = self.length(entity, selector)?;
        let size = len.map_or(STANDARD_READ, usize::from);
        let mut reading = ControlReading {
            selector,
            info,
            len,
            ..ControlReading::default()
        };
        if size > MAX_SNAPSHOT_READ {
            return Ok(Some(reading));
        }
        let read = |request| -> Result<Option<String>, OpenError> {
            Ok(self.get(entity, selector, request, size)?.map(|b| hex(&b)))
        };
        reading.cur = read(Request::GetCur)?;
        reading.min = read(Request::GetMin)?;
        reading.max = read(Request::GetMax)?;
        reading.def = read(Request::GetDef)?;
        reading.res = read(Request::GetRes)?;
        Ok(Some(reading))
    }

    /// `wIndex` for a request to `entity`: entity id high, interface low.
    fn index(&self, entity: u8) -> u16 {
        (u16::from(entity) << 8) | u16::from(self.topology.interface)
    }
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
    crate::devices::brio(&openlogi_camera::enumerate_cameras())
        .is_some_and(|brio| busy.contains(&brio.unique_id))
}
