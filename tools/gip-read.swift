// gip-read.swift — Raw GIP probe: configure dongle, send startup packets,
// read from the REAL IN endpoint (0x81), print frames.
// Usage: gip-read [seconds]
import Foundation
import IOKit
import IOUSBHost

@main
struct GIPRead {
    static func prop(_ service: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    static func main() async {
        let seconds = CommandLine.arguments.count > 1 ? (Double(CommandLine.arguments[1]) ?? 15) : 15

        // 1. find the dongle
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iter) == KERN_SUCCESS else {
            print("matching failed"); exit(1)
        }
        var deviceService: io_service_t = 0
        while case let svc = IOIteratorNext(iter), svc != 0 {
            let vid = (prop(svc, "idVendor") as? NSNumber)?.uint16Value ?? 0
            let pid = (prop(svc, "idProduct") as? NSNumber)?.uint16Value ?? 0
            if vid == 0x24c6 && pid == 0x542a { deviceService = svc; break }
            IOObjectRelease(svc)
        }
        IOObjectRelease(iter)
        guard deviceService != 0 else { print("dongle not found"); exit(1) }

        do {
            let device = try IOUSBHostDevice(__ioService: deviceService, options: [], queue: nil, interestHandler: nil)
            defer { device.destroy() }

            // 2. ensure configured
            if device.configurationDescriptor == nil {
                print("device unconfigured -> SET_CONFIGURATION(1)")
                try device.__configure(withValue: 1, matchInterfaces: true)
                try await Task.sleep(nanoseconds: 300_000_000)
            } else {
                print("device already configured")
            }

            // 3. find the vendor interface (class 0xFF)
            var ifaceService: io_service_t = 0
            var childIter: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(deviceService, kIOServicePlane, &childIter) == KERN_SUCCESS else {
                print("child iterator failed"); exit(1)
            }
            while case let ch = IOIteratorNext(childIter), ch != 0 {
                let cls = (prop(ch, "bInterfaceClass") as? NSNumber)?.uint8Value ?? 0
                if cls == 0xFF { ifaceService = ch; break }
                IOObjectRelease(ch)
            }
            IOObjectRelease(childIter)
            guard ifaceService != 0 else { print("no 0xFF interface found"); exit(1) }

            let queue = DispatchQueue(label: "gip-read")
            let iface = try IOUSBHostInterface(__ioService: ifaceService, options: [], queue: queue, interestHandler: nil)
            defer { iface.destroy() }

            let outPipe = try iface.copyPipe(withAddress: 0x02)
            var inPipe = try iface.copyPipe(withAddress: 0x81)
            print("interface opened; pipes: out=0x02 in=0x81")

            // 4. startup sequence (mirrors OJD's observed packets)
            let startup: [[UInt8]] = [
                [0x05, 0x20, 0x33, 0x01, 0x00],                                  // powerOn
                [0x0A, 0x20, 0x33, 0x03, 0x00, 0x01, 0x14],                      // ledOn
                [0x06, 0x20, 0x33, 0x02, 0x01, 0x00],                            // authDone
                [0x09, 0x00, 0x46, 0x09, 0x00, 0x0F, 0x00, 0x00, 0x1D, 0x1D, 0xFF, 0x00, 0x00],  // rumbleBegin
                [0x09, 0x00, 0x47, 0x09, 0x00, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],  // rumbleEnd
            ]
            for packet in startup {
                let buf = try iface.ioData(withCapacity: packet.count)
                packet.withUnsafeBytes { src in
                    guard let base = src.baseAddress else { return }
                    buf.mutableBytes.copyMemory(from: base, byteCount: src.count)
                }
                let (result, count) = try await outPipe.enqueueIORequest(with: buf, completionTimeout: 0)
                print("tx \(packet.map { String(format: "%02x", $0) }.joined(separator: " ")) -> \(result == kIOReturnSuccess ? "ok(\(count))" : "err 0x\(String(result, radix: 16))")")
                try await Task.sleep(nanoseconds: 50_000_000)
            }

            // 5. read loop from the real endpoint
            print("--- reading 0x81 for \(Int(seconds))s (press buttons now) ---")
            let deadline = Date().addingTimeInterval(seconds)
            var frames = 0
            var lastHex = ""
            var consecutiveErrors = 0
            while Date() < deadline {
                do {
                    let buf = try iface.ioData(withCapacity: 64)
                    let (result, count) = try await inPipe.enqueueIORequest(with: buf, completionTimeout: 0)
                    guard result == kIOReturnSuccess else {
                        consecutiveErrors += 1
                        if consecutiveErrors <= 5 {
                            print("read err 0x\(String(result, radix: 16))")
                        }
                        if consecutiveErrors == 3 {
                            print("recreating IN pipe...")
                            inPipe = try iface.copyPipe(withAddress: 0x81)
                        }
                        try await Task.sleep(nanoseconds: 120_000_000)
                        continue
                    }
                    consecutiveErrors = 0
                    guard count > 0 else { continue }
                    let bytes = [UInt8](Data(bytes: buf.bytes, count: min(count, buf.length)))
                    let hex = bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
                    frames += 1
                    if frames <= 40 || hex != lastHex {
                        let t = Date().timeIntervalSince1970
                        print(String(format: "rx[%d] %.3f len=%d %@", frames, t, bytes.count, hex))
                        lastHex = hex
                    }
                    try await Task.sleep(nanoseconds: 2_000_000)
                } catch {
                    consecutiveErrors += 1
                    if consecutiveErrors <= 6 { print("read exception: \(error)") }
                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
            }
            print("--- done: \(frames) frames received ---")
        } catch {
            print("fatal: \(error)")
            exit(1)
        }
    }
}
