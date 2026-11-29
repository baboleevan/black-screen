import Cocoa

// Black Screen.app 아이콘을 그린다. 사용: swift make-icon.swift <출력.iconset 디렉터리>
// build.sh 가 실행하고 iconutil 로 AppIcon.icns 를 만든다.

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let u = s / 1024   // 1024 기준 좌표

    // 배경: macOS 아이콘 그리드(824pt 둥근 사각형), 짙은 회색 그라디언트
    let bg = CGRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let bgPath = CGPath(roundedRect: bg, cornerWidth: 185 * u, cornerHeight: 185 * u, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 24 * u, color: NSColor(white: 0, alpha: 0.35).cgColor)
    ctx.addPath(bgPath); ctx.setFillColor(NSColor(white: 0.2, alpha: 1).cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(bgPath); ctx.clip()
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                       colors: [NSColor(calibratedRed: 0.36, green: 0.38, blue: 0.44, alpha: 1).cgColor,
                                NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.17, alpha: 1).cgColor] as CFArray,
                       locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: bg.maxY), end: CGPoint(x: 0, y: bg.minY), options: [])
    ctx.restoreGState()

    // 모니터 받침대
    ctx.setFillColor(NSColor(white: 0.78, alpha: 1).cgColor)
    ctx.addPath(CGPath(roundedRect: CGRect(x: 462 * u, y: 268 * u, width: 100 * u, height: 110 * u),
                       cornerWidth: 8 * u, cornerHeight: 8 * u, transform: nil)); ctx.fillPath()
    ctx.addPath(CGPath(roundedRect: CGRect(x: 372 * u, y: 238 * u, width: 280 * u, height: 40 * u),
                       cornerWidth: 20 * u, cornerHeight: 20 * u, transform: nil)); ctx.fillPath()

    // 모니터 베젤
    let bezel = CGRect(x: 212 * u, y: 360 * u, width: 600 * u, height: 410 * u)
    ctx.setFillColor(NSColor(white: 0.88, alpha: 1).cgColor)
    ctx.addPath(CGPath(roundedRect: bezel, cornerWidth: 44 * u, cornerHeight: 44 * u, transform: nil)); ctx.fillPath()

    // 검은 화면
    let screen = bezel.insetBy(dx: 26 * u, dy: 26 * u)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: 22 * u, cornerHeight: 22 * u, transform: nil)); ctx.fillPath()

    // 화면 속 초승달: 꺼진 게 아니라 "어둡게 쉬는 중"이라는 표시
    let c = CGPoint(x: screen.midX, y: screen.midY)
    let r = 92 * u
    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setFillColor(NSColor(calibratedRed: 0.55, green: 0.6, blue: 0.75, alpha: 0.55).cgColor)
    ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    ctx.setBlendMode(.clear)
    ctx.fillEllipse(in: CGRect(x: c.x - r + 52 * u, y: c.y - r + 34 * u, width: 2 * r, height: 2 * r))
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset"
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    try render(pt).write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt).png"))
    try render(pt * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt)@2x.png"))
}
