import AppKit

let n = 1024
let rep = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB,
  bitmapFormat: .alphaNonpremultiplied, bytesPerRow: 4 * n, bitsPerPixel: 32)!
func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Double {
  let a = abs(x) - w + r
  let b = abs(y) - h + r
  return hypot(max(0, a), max(0, b)) + min(max(a, b), 0) - r
}
for j in 0..<n {
  for i in 0..<n {
    let x = Double(i) - 511.5
    let y = Double(j) - 511.5
    let p = rep.bitmapData! + 4 * (j * n + i)
    let d = box(x, y, 412, 412, 190)
    let rim = abs(box(x, y + 38, 282, 193, 62))
    let stand = box(x, y - 246, 110, 21, 21)
    let a = atan2(y + 38, x)
    let hue = 0.76 + 0.33 * cos(a + 0.65) + 0.07 * sin(2 * a)
    let color = NSColor(calibratedHue: hue - floor(hue), saturation: 0.95, brightness: 1, alpha: 1)
      .usingColorSpace(.sRGB)!
    let shine = exp(-pow((d + 4) / 3, 2)) * (0.18 - y / 2600)
    let light = exp(-pow(rim / 96, 2)) * 0.54 + exp(-rim / 98) * 0.28
    let core = max(min(1, max(0, 24 - rim)), min(1, max(0, 1 - stand)))
    for (k, c) in [color.redComponent, color.greenComponent, color.blueComponent].enumerated() {
      let bg =
        [0.045, 0.051, 0.112][k] + 0.04 - y / 7200 + shine + c * light
        * min(1, hypot(x, y + 38) / 130)
      let fg = stand < 1 ? [0.84, 0.88, 1][k] : 0.42 + 0.65 * c + 0.15 * exp(-rim / 12)
      p[k] = UInt8(clamping: Int(255 * (bg * (1 - core) + fg * core)))
    }
    p[3] = UInt8(255 * min(1, max(0, 0.5 - d)))
  }
}
try rep.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: "Assets/EdgeGlow.png"))
