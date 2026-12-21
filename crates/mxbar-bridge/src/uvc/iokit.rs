//! IOKit USB plumbing for reading and writing the Brio's UVC controls.
//!
//! Adapted from OpenLogi's `openlogi-camera/src/uvc_macos/iokit.rs`
//! (MIT/Apache-2.0, <https://github.com/AprilNEA/OpenLogi>), which keeps it
//! private. MXBar doesn't modify upstream crates, so the bridge carries this
//! copy. Changes from upstream: the BOS read is gone, the device can be opened
//! shared before falling back to a seize, transfers carry a timeout, and the
//! product name is read from the registry.
//!
//! Every handle IOKit hands out is `+1` and is released exactly once by the
//! wrapper that holds it, and every `unsafe` block of the bridge's UVC code
//! lives in this file.

#![expect(
    unsafe_code,
    reason = "IOKit USB plug-in (IOUSBDeviceInterface187) FFI for UVC control transfers"
)]

use std::ffi::c_void;
use std::num::NonZeroU32;
use std::ptr;
use std::ptr::NonNull;

use objc2_core_foundation::{CFDictionary, CFRetained, CFString, CFUUID};
use objc2_io_kit::{
    IOCFPlugInInterface, IOCreatePlugInInterfaceForService, IODestroyPlugInInterface,
    IOIteratorNext, IOObjectRelease, IORegistryEntryCreateCFProperty, IOServiceGetMatchingServices,
    IOServiceMatching, IOUSBConfigurationDescriptor, IOUSBConfigurationDescriptorPtr,
    IOUSBDevRequestTO, IOUSBDeviceInterface187, io_iterator_t, io_object_t, kIOMainPortDefault,
    kIOUSBPipeStalled,
};

/// `kIOReturnSuccess`.
const SUCCESS: i32 = 0;

/// How long the camera gets to answer one control request, in milliseconds.
const TRANSFER_TIMEOUT_MS: u32 = 500;

/// A reference to an IOKit object this process owns, released on drop.
pub(super) struct IoObject(NonZeroU32);

impl IoObject {
    fn adopt(raw: io_object_t) -> Option<Self> {
        NonZeroU32::new(raw).map(Self)
    }

    fn raw(&self) -> io_object_t {
        self.0.get()
    }

    /// A string property of this registry entry, such as `"USB Product Name"`.
    pub(super) fn string_property(&self, key: &str) -> Option<String> {
        let key = CFString::from_str(key);
        // SAFETY: `self` holds a live reference for the whole call and `key` is
        // a live CFString. The `+1` value it creates is adopted by `CFRetained`.
        let value = unsafe { IORegistryEntryCreateCFProperty(self.raw(), Some(&key), None, 0) }?;
        Some(value.downcast::<CFString>().ok()?.to_string())
    }
}

impl Drop for IoObject {
    fn drop(&mut self) {
        let _ = IOObjectRelease(self.0.get());
    }
}

/// The services an IOKit iterator yields; the iterator is released on drop.
pub(super) struct IoServices(Option<IoObject>);

impl Iterator for IoServices {
    type Item = IoObject;

    fn next(&mut self) -> Option<IoObject> {
        IoObject::adopt(IOIteratorNext(self.0.as_ref()?.raw()))
    }
}

/// Every `IOUSBDevice` currently attached.
///
/// # Errors
/// The name of the IOKit call that failed.
pub(super) fn usb_devices() -> Result<IoServices, &'static str> {
    // SAFETY: a NUL-terminated literal names the class, and the `+1` dictionary
    // the call creates is adopted by `CFRetained`.
    let matching =
        unsafe { IOServiceMatching(c"IOUSBDevice".as_ptr()) }.ok_or("IOServiceMatching")?;
    // The lookup consumes one reference to the dictionary, which this binding
    // spells by taking it by value.
    let matching = CFRetained::<CFDictionary>::from(&*matching);
    let mut iterator: io_iterator_t = 0;
    // SAFETY: `kIOMainPortDefault` is IOKit's own static, and `iterator` is a
    // live local the call fills in on success.
    let rc = unsafe {
        IOServiceGetMatchingServices(kIOMainPortDefault, Some(matching), &raw mut iterator)
    };
    if rc != SUCCESS {
        return Err("IOServiceGetMatchingServices");
    }
    Ok(IoServices(IoObject::adopt(iterator)))
}

/// `kIOUSBDeviceUserClientTypeID`.
const USB_DEVICE_USER_CLIENT_TYPE_ID: [u8; 16] = [
    0x9d, 0xc7, 0xb7, 0x80, 0x9e, 0xc0, 0x11, 0xd4, 0xa5, 0x4f, 0x00, 0x0a, 0x27, 0x05, 0x28, 0x61,
];
/// `kIOCFPlugInInterfaceID`.
const CF_PLUGIN_INTERFACE_ID: [u8; 16] = [
    0xc2, 0x44, 0xe8, 0x58, 0x10, 0x9c, 0x11, 0xd4, 0x91, 0xd4, 0x00, 0x50, 0xe4, 0xc6, 0x42, 0x6f,
];
/// `kIOUSBDeviceInterfaceID187`: 182 plus `USBDeviceReEnumerate`, which the
/// hang recovery needs. (Upstream uses 182.)
const USB_DEVICE_INTERFACE_ID_187: [u8; 16] = [
    0x3c, 0x9e, 0xe1, 0xeb, 0x24, 0x02, 0x11, 0xb2, 0x8e, 0x7e, 0x00, 0x0a, 0x27, 0x80, 0x1e, 0x86,
];

fn uuid(b: [u8; 16]) -> Option<CFRetained<CFUUID>> {
    CFUUID::constant_uuid_with_bytes(
        None, b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12],
        b[13], b[14], b[15],
    )
}

/// A retained `IOUSBDeviceInterface187`, released on drop. Not open yet.
pub(super) struct UsbInterface(NonNull<*mut IOUSBDeviceInterface187>);

impl UsbInterface {
    /// Ask IOKit's USB plug-in for `service`'s device interface.
    pub(super) fn new(service: &IoObject) -> Option<Self> {
        let user_client = uuid(USB_DEVICE_USER_CLIENT_TYPE_ID)?;
        let plugin_type = uuid(CF_PLUGIN_INTERFACE_ID)?;
        let device_type = uuid(USB_DEVICE_INTERFACE_ID_187)?;
        let mut plugin: *mut *mut IOCFPlugInInterface = ptr::null_mut();
        let mut score = 0i32;

        // SAFETY: `service` is live for the whole call, the UUIDs are only
        // borrowed, and `plugin`/`score` are live locals it writes.
        let rc = unsafe {
            IOCreatePlugInInterfaceForService(
                service.raw(),
                Some(&user_client),
                Some(&plugin_type),
                &raw mut plugin,
                &raw mut score,
            )
        };
        if rc != SUCCESS {
            return None;
        }
        let plugin = NonNull::new(plugin)?;

        // SAFETY: the plug-in is live until `IODestroyPlugInInterface`, which
        // runs on every path below. Per the IOKit plug-in ABI the interface
        // pointer is the `this` argument, and `device` is a live local. The
        // interface returned carries its own reference, so it outlives the
        // plug-in.
        let device = unsafe {
            let mut device: *mut c_void = ptr::null_mut();
            let queried = (**plugin.as_ptr()).QueryInterface.is_some_and(|query| {
                query(
                    plugin.as_ptr().cast(),
                    device_type.uuid_bytes(),
                    &raw mut device,
                ) == SUCCESS
            });
            let _ = IODestroyPlugInInterface(plugin.as_ptr());
            if !queried {
                return None;
            }
            device
        };
        NonNull::new(device.cast::<*mut IOUSBDeviceInterface187>()).map(Self)
    }

    fn vtable(&self) -> &IOUSBDeviceInterface187 {
        // SAFETY: `self.0` is the interface pointer IOKit returned, valid until
        // `Release` (only `Drop` calls it), and it points at its own vtable.
        unsafe { &**self.0.as_ptr() }
    }

    fn this(&self) -> *mut c_void {
        self.0.as_ptr().cast()
    }

    /// The device's USB vendor id, without opening it.
    pub(super) fn vendor_id(&self) -> Option<u16> {
        let get = self.vtable().GetDeviceVendor?;
        let mut vendor = 0u16;
        // SAFETY: this interface's own vtable entry with the interface as
        // `this`; it writes only the local.
        (unsafe { get(self.this(), &raw mut vendor) } == SUCCESS).then_some(vendor)
    }

    /// The device's USB product id, without opening it.
    pub(super) fn product_id(&self) -> Option<u16> {
        let get = self.vtable().GetDeviceProduct?;
        let mut product = 0u16;
        // SAFETY: as `vendor_id`.
        (unsafe { get(self.this(), &raw mut product) } == SUCCESS).then_some(product)
    }

    /// Open the device for control transfers without ever seizing it, so a
    /// video stream another app is running carries on. `None` if macOS
    /// refuses the shared open.
    pub(super) fn open_shared(self) -> Option<OpenDevice> {
        let open = self.vtable().USBDeviceOpen?;
        // SAFETY: as `vendor_id`; takes no out-parameter.
        (unsafe { open(self.this()) } == SUCCESS).then(|| OpenDevice(self))
    }

    /// Open the device for control transfers: shared first, which leaves the
    /// video driver alone, then seized if the shared open is refused.
    pub(super) fn open(self) -> Option<OpenDevice> {
        let vtable = self.vtable();
        for open in [vtable.USBDeviceOpen, vtable.USBDeviceOpenSeize]
            .into_iter()
            .flatten()
        {
            // SAFETY: as `vendor_id`; takes no out-parameter.
            if unsafe { open(self.this()) } == SUCCESS {
                return Some(OpenDevice(self));
            }
        }
        None
    }
}

impl Drop for UsbInterface {
    fn drop(&mut self) {
        let Some(release) = self.vtable().Release else {
            return;
        };
        // SAFETY: balances the one reference `QueryInterface` handed over in
        // `new`, and `Drop` runs exactly once.
        unsafe { release(self.this()) };
    }
}

/// Why a control request got no answer.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum TransferError {
    /// The camera stalled it: the control or request doesn't exist.
    Refused,
    /// No answer at all, such as a timeout. On the MX Brio this has meant the
    /// camera reset itself and dropped off USB.
    Failed,
}

/// An open [`UsbInterface`]. Closes on drop, before the interface releases.
pub(super) struct OpenDevice(UsbInterface);

impl OpenDevice {
    /// Send a request on the default control pipe. Returns the bytes
    /// transferred.
    ///
    /// # Errors
    /// [`TransferError::Refused`] when the camera stalls the request (it does
    /// for controls it doesn't implement), [`TransferError::Failed`] for
    /// anything else, such as a timeout.
    pub(super) fn control_request(
        &self,
        request_type: u8,
        request: u8,
        value: u16,
        index: u16,
        data: &mut [u8],
    ) -> Result<usize, TransferError> {
        let send = self
            .0
            .vtable()
            .DeviceRequestTO
            .ok_or(TransferError::Failed)?;
        let length = u16::try_from(data.len()).map_err(|_| TransferError::Failed)?;
        let mut transfer = IOUSBDevRequestTO {
            bmRequestType: request_type,
            bRequest: request,
            wValue: value,
            wIndex: index,
            wLength: length,
            pData: data.as_mut_ptr().cast(),
            wLenDone: 0,
            noDataTimeout: TRANSFER_TIMEOUT_MS,
            completionTimeout: TRANSFER_TIMEOUT_MS,
        };
        // SAFETY: the device is open for the whole call, `send` is its own
        // vtable entry called with the interface as `this`, and it reads
        // `transfer` and moves at most `wLength` bytes through `pData`, which
        // is `data`'s whole length.
        let rc = unsafe { send(self.0.this(), &raw mut transfer) };
        match rc {
            SUCCESS => Ok(usize::try_from(transfer.wLenDone).unwrap_or(0)),
            stalled if stalled == kIOUSBPipeStalled.cast_signed() => Err(TransferError::Refused),
            _ => Err(TransferError::Failed),
        }
    }

    /// Reset the device's USB port and enumerate it again, as if it had been
    /// unplugged and plugged back in. The device closes and disappears; open
    /// it afresh once it has come back.
    pub(super) fn re_enumerate(self) -> bool {
        let Some(re_enumerate) = self.0.vtable().USBDeviceReEnumerate else {
            return false;
        };
        // SAFETY: an open device's vtable entry with the interface as `this`;
        // option bits 0 ask for a plain reset and re-enumeration.
        unsafe { re_enumerate(self.0.this(), 0) == SUCCESS }
    }

    /// How many configurations the device advertises.
    pub(super) fn configuration_count(&self) -> Option<u8> {
        let get = self.0.vtable().GetNumberOfConfigurations?;
        let mut count = 0u8;
        // SAFETY: an open device's vtable entry, writing only the local.
        (unsafe { get(self.0.this(), &raw mut count) } == SUCCESS).then_some(count)
    }

    /// Configuration descriptor `index` as IOKit cached it, bounded by its own
    /// `wTotalLength`. Borrowed from the open device.
    pub(super) fn configuration_descriptor(&self, index: u8) -> Option<&[u8]> {
        let get = self.0.vtable().GetConfigurationDescriptorPtr?;
        let mut header: IOUSBConfigurationDescriptorPtr = ptr::null_mut();
        // SAFETY: an open device's vtable entry, writing only `header`. On
        // success it points at IOUSBLib's cached copy, which lives as long as
        // the device is open (hence the borrow of `self`) and is exactly
        // `wTotalLength` bytes. The nine-byte header is checked before the
        // slice is built, and `wTotalLength` is read by value because the
        // descriptor is `#[repr(packed)]`.
        unsafe {
            if get(self.0.this(), index, &raw mut header) != SUCCESS {
                return None;
            }
            let header = NonNull::new(header)?;
            let total = usize::from((*header.as_ptr()).wTotalLength);
            (total >= size_of::<IOUSBConfigurationDescriptor>())
                .then(|| std::slice::from_raw_parts(header.as_ptr().cast::<u8>(), total))
        }
    }
}

impl Drop for OpenDevice {
    fn drop(&mut self) {
        let Some(close) = self.0.vtable().USBDeviceClose else {
            return;
        };
        // SAFETY: balances the open that built `self`, and `Drop` runs exactly
        // once, before the inner interface releases.
        unsafe { close(self.0.this()) };
    }
}
