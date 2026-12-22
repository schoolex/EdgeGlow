import Foundation

let strip = Strip()
strip.connect()
RunLoop.main.run(until: Date().addingTimeInterval(0.4))
precondition(strip.count == 92)
let start = ProcessInfo.processInfo.systemUptime
var durations = [Double]()
for frame in 0..<120 {
  let t = ProcessInfo.processInfo.systemUptime
  var data = [UInt8]()
  for i in 1...92 {
    let x = UInt8((i + frame) % 92)
    data += [UInt8(i), x / 3, 8, (92 - x) / 3, UInt8(i)]
  }
  precondition(transmit(strip.device!, screenPacket(data, sequence: UInt8(frame + 2))))
  durations.append(ProcessInfo.processInfo.systemUptime - t)
  let delay = start + Double(frame + 1) / 60 - ProcessInfo.processInfo.systemUptime
  if delay > 0 { Thread.sleep(forTimeInterval: delay) }
}
print(
  "FPS", 120 / (ProcessInfo.processInfo.systemUptime - start), "median ms",
  durations.sorted()[60] * 1000, "p95", durations.sorted()[114] * 1000)
strip.off()
strip.drain()
strip.count = 0
strip.connect()
RunLoop.main.run(until: Date().addingTimeInterval(0.5))
precondition(strip.count == 92)
print("Device responded after test")
