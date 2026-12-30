import CoreAudio
import Foundation
import IOKit

/// One microphone, opened straight from Core Audio, which starts it sooner than AVAudioEngine does.
public final class Microphone {
    private let id: AudioDeviceID
    private var proc: AudioDeviceIOProcID?
    public let rate: Double
    public var isBluetooth: Bool { Self.isBluetooth(id) }

    private init?(_ id: AudioDeviceID) {
        let rate = Self.read(id, kAudioDevicePropertyNominalSampleRate, 0.0)
        guard id != 0, rate > 0, Self.hears(id) else { return nil }
        self.id = id; self.rate = rate
    }

    /// The microphones to try, best first. Bluetooth headphones need a second or two to switch their microphone on,
    /// which loses the first words, so the Mac's own microphone goes ahead of them while the lid is open.
    public static func candidates() -> [Microphone] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let chosen = read(system, kAudioHardwarePropertyDefaultInputDevice, AudioDeviceID(0))
        var ids = [chosen]
        if isBluetooth(chosen), !lidClosed,
           let own = devices().first(where: { read($0, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn && hears($0) }) {
            ids.insert(own, at: 0)
        }
        return ids.compactMap(Microphone.init)
    }

    /// Hands out the first channel as it arrives, on Core Audio's own thread, so do little there.
    /// (Given a queue, Core Audio waits for it, and stopping from that same queue would hang.)
    /// Returns false if the microphone will not start.
    public func start(_ onAudio: @escaping ([Float]) -> Void) -> Bool {
        let made = AudioDeviceCreateIOProcIDWithBlock(&proc, id, nil) { _, input, _, _, _ in
            let b = input.pointee.mBuffers   // Core Audio hands out 32-bit float samples
            guard let data = b.mData, b.mNumberChannels > 0 else { return }
            let all = data.assumingMemoryBound(to: Float.self), step = Int(b.mNumberChannels)
            onAudio(stride(from: 0, to: Int(b.mDataByteSize) / 4, by: step).map { all[$0] })
        }
        guard made == noErr, AudioDeviceStart(id, proc) == noErr else { stop(); return false }
        return true
    }

    public func stop() {
        guard let p = proc else { return }
        AudioDeviceStop(id, p); AudioDeviceDestroyIOProcID(id, p)
        proc = nil
    }

    deinit { stop() }

    // MARK: Asking Core Audio

    private static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        .init(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ id: AudioObjectID, _ what: AudioObjectPropertySelector, _ fallback: T) -> T {
        var a = address(what), v = fallback, n = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &n, $0) } == noErr ? v : fallback
    }

    private static func hears(_ id: AudioDeviceID) -> Bool {
        var a = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), n: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &n) == noErr && n > 0
    }

    private static func isBluetooth(_ id: AudioDeviceID) -> Bool {
        [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(read(id, kAudioDevicePropertyTransportType, UInt32(0)))
    }

    private static func devices() -> [AudioDeviceID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = address(kAudioHardwarePropertyDevices), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(n) / MemoryLayout<AudioDeviceID>.size)
        return AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr ? ids : []
    }

    /// The Mac's own microphone hears nothing while the lid is closed.
    private static var lidClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool ?? false
    }
}
