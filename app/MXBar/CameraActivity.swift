import CoreMediaIO
import Foundation

/// Whether a camera is streaming to any process, from CoreMediaIO.
///
/// `AVCaptureDevice.isInUseByAnotherApplication` stays false while FaceTime
/// streams from the MX Brio (macOS 26), so MXBar asks CoreMediaIO instead.
/// Its answer counts this process too: ask while the preview is stopped.
/// It can also have no answer, which is not the same as "nobody".
enum CameraActivity {
    /// The property `CameraLive` listens to.
    nonisolated static var runningSomewhereAddress: CMIOObjectPropertyAddress {
        globalAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
    }

    /// Whether another process is streaming from the camera, asked once,
    /// while this process isn't. A camera CoreMediaIO doesn't list yet, or
    /// whose state it won't give, is `unknown`: see `CameraUse.settled`.
    nonisolated static func use(uniqueID: String) -> CameraUse {
        guard let device = deviceID(forUID: uniqueID), let running = runningSomewhere(device) else {
            return .unknown
        }
        return running ? .inUse : .free
    }

    /// For following a camera already found: one that can't be read counts
    /// as not streaming.
    nonisolated static func isRunningSomewhere(_ device: CMIOObjectID) -> Bool {
        runningSomewhere(device) == true
    }

    /// `nil` when CoreMediaIO wouldn't say.
    private nonisolated static func runningSomewhere(_ device: CMIOObjectID) -> Bool? {
        var running: UInt32 = 0
        guard read(device, kCMIODevicePropertyDeviceIsRunningSomewhere, into: &running) else { return nil }
        return running != 0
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
