import BrightnessCore
import CoreAudio

/// The current sound output, from CoreAudio.
public enum SystemAudio {
    private static let displayTransports: Set<UInt32> = [kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI]

    public static func defaultOutput() -> AudioOutput? {
        var device = AudioObjectID(0)
        guard read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, &device),
              device != 0 else { return nil }
        var name: Unmanaged<CFString>?
        var transport: UInt32 = 0
        guard read(device, kAudioObjectPropertyName, &name), let name = name?.takeRetainedValue(),
              read(device, kAudioDevicePropertyTransportType, &transport) else { return nil }
        return AudioOutput(name: name as String, isDisplayAudio: displayTransports.contains(transport))
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutableBytes(of: &value) { buffer in
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!) == noErr
        }
    }
}
