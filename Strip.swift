import Foundation
import IOKit.hid

final class Strip {
  let writer = DispatchQueue(label: "EdgeGlow.USB", qos: .userInteractive)
  private var querying = false
  let manager = IOHIDManagerCreate(nil, 0)
  var device: IOHIDDevice?
  var seq: UInt8 = 0
  var count = 0
  var inches = 0
  let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
  init() {
    IOHIDManagerSetDeviceMatching(
      manager,
      ["VendorID": 0x1a86, "ProductID": 0xfe07, "PrimaryUsagePage": 65280, "PrimaryUsage": 1]
        as CFDictionary)
    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    IOHIDManagerOpen(manager, 0)
  }
  func connect() {
    guard let d = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
      device = nil
      count = 0
      return
    }
    if device == d && count > 0 { return }
    guard !querying else { return }
    querying = true
    count = 0
    device = d
    IOHIDDeviceRegisterInputReportCallback(
      d, buffer, 64,
      { ctx, _, _, _, _, p, n in
        guard n >= 12, p[0] == 82, p[1] == 66, p[4] == 130 else { return }
        let s = Unmanaged<Strip>.fromOpaque(ctx!).takeUnretainedValue()
        s.count = Int(p[11])
        s.inches = Int(p[8])
      }, Unmanaged.passUnretained(self).toOpaque())
    command(130, []) { self.querying = false }
  }
  func command(_ action: UInt8, _ data: [UInt8], done: @escaping () -> Void = {}) {
    guard let d = device else {
      done()
      return
    }
    seq = seq % 254 + 1
    var bytes: [UInt8] = [82, 66, UInt8(data.count + 6), seq, action] + data
    bytes.append(bytes.reduce(0, &+))
    bytes += Array(repeating: 0, count: 64 - bytes.count)
    let packet = bytes
    writer.async {
      if !transmit(d, packet) { NSLog("EdgeGlow command failed: %d", action) }
      DispatchQueue.main.async { done() }
    }
  }

  func off() { command(134, [1, 0, 0, 0, 254]) }

  func drain() {
    let finished = DispatchSemaphore(value: 0)
    writer.async { finished.signal() }
    if finished.wait(timeout: .now() + 0.5) == .timedOut {
      NSLog("EdgeGlow USB shutdown timed out")
    }
  }
}

// A single screen-sync command can span several 64-byte HID reports.
func screenPacket(_ data: [UInt8], sequence: UInt8) -> [UInt8] {
  let length = data.count + 7
  var bytes: [UInt8] = [
    0x53, 0x43, UInt8(length >> 8), UInt8(truncatingIfNeeded: length), sequence, 0x80,
  ]
  bytes += data
  bytes.append(bytes.reduce(0, &+))
  bytes += repeatElement(0, count: (64 - length % 64) % 64)
  return bytes
}

func transmit(_ device: IOHIDDevice, _ bytes: [UInt8]) -> Bool {
  retryFrame {
    bytes.withUnsafeBufferPointer { buf in
      for offset in stride(from: 0, to: buf.count, by: 64) {
        if offset > 0 { usleep(1000) }
        let result = IOHIDDeviceSetReport(
          device, kIOHIDReportTypeOutput, 0, buf.baseAddress! + offset, 64)
        if result != 0 {
          NSLog("EdgeGlow USB report %d failed: 0x%08x", offset / 64, result)
          return false
        }
      }
      return true
    }
  }
}

func retryFrame(_ attempt: () -> Bool) -> Bool {
  if attempt() { return true }
  usleep(20000)
  return attempt()
}
