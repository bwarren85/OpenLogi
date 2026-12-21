import CoreMediaIO
import Foundation

/// Whether a camera is streaming to any process, from CoreMediaIO.
///
/// `AVCaptureDevice.isInUseByAnotherApplication` stays false while FaceTime
/// streams from the MX Brio (macOS 26), so MXBar asks CoreMediaIO instead.
/// Its answer counts this process too: ask while the preview is stopped.
enum CameraActivity {
    /// The property `CameraLive` listens to.
    nonisolated static var runningSomewhereAddress: CMIOObjectPropertyAddress {
        globalAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
    }

    /// Whether another process is streaming from the camera, asked while this
    /// process isn't. A "yes" is checked again shortly after, in case it was
    /// this process's own session still winding down.
    nonisolated static func isInUseElsewhere(uniqueID: String) -> Bool {
        guard isRunningSomewhere(uniqueID: uniqueID) else { return false }
        Thread.sleep(forTimeInterval: 0.3)
        return isRunningSomewhere(uniqueID: uniqueID)
    }

    private nonisolated static func isRunningSomewhere(uniqueID: String) -> Bool {
        guard let device = deviceID(forUID: uniqueID) else { return false }
        return isRunningSomewhere(device)
    }

    nonisolated static func isRunningSomewhere(_ device: CMIOObjectID) -> Bool {
        var running: UInt32 = 0
        return read(device, kCMIODevicePropertyDeviceIsRunningSomewhere, into: &running) && running != 0
    }

    nonisolated static func deviceID(forUID uniqueID: String) -> CMIOObjectID? {
        var address = globalAddress(kCMIOHardwarePropertyDevices)
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == kCMIOHardwareNoError else {
            return nil
        }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == kCMIOHardwareNoError
        else { return nil }
        return devices.first { device in
            var uid: Unmanaged<CFString>?
            guard read(device, kCMIODevicePropertyDeviceUID, into: &uid), let uid else { return false }
            return uid.takeRetainedValue() as String == uniqueID
        }
    }

    private nonisolated static func read<T: BitwiseCopyable>(_ object: CMIOObjectID, _ selector: Int, into value: inout T) -> Bool {
        var address = globalAddress(selector)
        var used: UInt32 = 0
        return CMIOObjectGetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &used, &value)
            == kCMIOHardwareNoError
    }

    private nonisolated static func globalAddress(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }
}
