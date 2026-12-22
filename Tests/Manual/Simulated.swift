// Compile in place of Strip.swift to exercise the menu without USB hardware.
import Foundation

final class Strip {
  let writer = DispatchQueue(label: "TestOutput")
  let device: Int? = 1
  var seq: UInt8 = 0
  var count = 92
  let inches = 27
  var isOff = false
  var needsWake = true
  var power: Strip { self }
  var unresponsive = false
  var reachable = true
  func connect() {}
  func blank() {
    isOff = false
    needsWake = false
  }
  func off() {
    isOff = reachable
    unresponsive = !reachable
    needsWake = true
  }
  func drain() { writer.sync {} }
}
func screenPacket(_ data: [UInt8], sequence: UInt8) -> [UInt8] { data }
func transmit(_ device: Int, _ bytes: [UInt8]) -> Bool {
  precondition(bytes.first == 1 && bytes.last == 92 && bytes.count % 5 == 0)
  Thread.sleep(forTimeInterval: 0.015)
  return true
}
