import Cocoa
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let body = NSBezierPath(roundedRect: NSRect(x: s*0.06, y: s*0.06, width: s*0.88, height: s*0.88), xRadius: s*0.2, yRadius: s*0.2)
    NSGradient(colors: [NSColor(white: 0.40, alpha: 1), NSColor(white: 0.24, alpha: 1)])!.draw(in: body, angle: -90)
    // LCD
    let lcd = NSBezierPath(roundedRect: NSRect(x: s*0.2, y: s*0.42, width: s*0.6, height: s*0.36), xRadius: s*0.03, yRadius: s*0.03)
    NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.08, alpha: 1).setFill(); lcd.fill()
    let amber = NSColor(calibratedRed: 0.95, green: 0.64, blue: 0.23, alpha: 1)
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: s*0.24, weight: .heavy), .foregroundColor: amber]
    let t = NSAttributedString(string: "FM·1", attributes: attrs)
    let sz = t.size(); t.draw(at: NSPoint(x: (s - sz.width)/2, y: s*0.6 - sz.height/2))
    // keys
    for i in 0..<7 {
        let w = s*0.6/7
        let k = NSBezierPath(roundedRect: NSRect(x: s*0.2 + CGFloat(i)*w + s*0.004, y: s*0.14, width: w - s*0.008, height: s*0.22), xRadius: s*0.012, yRadius: s*0.012)
        NSColor(calibratedRed: 0.42, green: 0.33, blue: 0.34, alpha: 1).setFill(); k.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
let dir = CommandLine.arguments[1]
for (n, px) in [("16",16),("16@2x",32),("32",32),("32@2x",64),("128",128),("128@2x",256),("256",256),("256@2x",512),("512",512),("512@2x",1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(dir)/icon_\(n.replacingOccurrences(of: "@2x", with: "")).png".replacingOccurrences(of: "icon_\(n.replacingOccurrences(of: "@2x", with: ""))", with: n.contains("@2x") ? "icon_\(n.replacingOccurrences(of: "@2x", with: ""))x\(n.replacingOccurrences(of: "@2x", with: ""))@2x" : "icon_\(n)x\(n)")))
}
