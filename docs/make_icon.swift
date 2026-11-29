// xrlens 图标：深海军蓝圆角底 + 一颗青色的光拖着细尾巴飞过（「萤火」），和 xrkit / xrhea 同一套配色。
//   swift docs/make_icon.swift            → docs/xrlens-icon.png（1024）和 Prefs/Resources/icon*.png（29 / 58 / 87）
// 只生成最终图标
import AppKit

let args = CommandLine.arguments
let side = 1024
let space = CGColorSpaceCreateDeviceRGB()
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
let stroke = rgb(0xD5D9DE)
let lineW: CGFloat = 26

func canvas(_ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(side)); ctx.scaleBy(x: 1, y: -1)
    ctx.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
    // 圆角底 + 左上亮、右下暗的渐变
    let bg = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: 230, cornerHeight: 230, transform: nil)
    ctx.addPath(bg); ctx.clip()
    let g = CGGradient(colorsSpace: space, colors: [rgb(0x1B2631), rgb(0x0A1016)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1024, y: 1024), options: [])
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    draw(ctx)
    return ctx.makeImage()!
}

func strokePath(_ ctx: CGContext, _ p: CGPath, width: CGFloat = lineW) {
    ctx.saveGState()
    ctx.addPath(p); ctx.setStrokeColor(stroke); ctx.setLineWidth(width); ctx.strokePath()
    ctx.restoreGState()
}

// 青绿渐变灯点 + 外发光
func lamp(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat) {
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: r * 1.3, color: rgb(0x2EE6C8, 0.85))
    ctx.setFillColor(rgb(0x2EE6C8)); ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); ctx.clip()
    let g = CGGradient(colorsSpace: space, colors: [rgb(0x3CEFC2), rgb(0x12C6F6)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: c.x - r, y: c.y - r), end: CGPoint(x: c.x + r, y: c.y + r), options: [])
    ctx.restoreGState()
}

func capsule(_ r: CGRect) -> CGPath {
    let k = min(r.width, r.height) / 2; return CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil)
}

// 柔光：径向渐变，中心 color(alpha) → 透明
func bloom(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: [rgb(hex, alpha), rgb(hex, alpha * 0.35), rgb(hex, 0)] as CFArray, locations: [0, 0.4, 1])!
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
}

let jColors: [UInt32] = [0xFF375F, 0xBF5AF2, 0x5E5CE6, 0x0A84FF, 0x2EE6C8, 0xFF9F0A]
func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UInt32 {
    func ch(_ v: UInt32, _ s: UInt32) -> CGFloat { CGFloat((v >> s) & 0xFF) }
    var out: UInt32 = 0
    for s in [16, 8, 0] as [UInt32] { out |= UInt32(ch(a, s) + (ch(b, s) - ch(a, s)) * t) << s }
    return out
}
func colorAt(_ t: CGFloat) -> UInt32 {   // t 0…1 沿色环
    let n = CGFloat(jColors.count), x = (t - floor(t)) * n
    let i = Int(x) % jColors.count
    return mix(jColors[i], jColors[(i + 1) % jColors.count], x - floor(x))
}
func colorDot(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ hex: UInt32, _ alpha: CGFloat = 1) {
    ctx.saveGState(); ctx.setShadow(offset: .zero, blur: r * 1.4, color: rgb(hex, 0.9 * alpha))
    ctx.setFillColor(rgb(hex, alpha)); ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); ctx.restoreGState()
}
func neutralBG(_ ctx: CGContext, _ a: UInt32, _ b: UInt32) {
    let g = CGGradient(colorsSpace: space, colors: [rgb(a), rgb(b)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 1024, y: 1024), options: [])
}

func fireflyAt(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, widthMul: CGFloat, headR: CGFloat) -> CGImage {
    return canvas { ctx in
        neutralBG(ctx, 0x18222C, 0x070B10)
        let n = 160
        var pts: [CGPoint] = []
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n), u = 1 - t
            let b0: CGFloat = u * u * u, b1: CGFloat = 3 * u * u * t, b2: CGFloat = 3 * u * t * t, b3: CGFloat = t * t * t
            let x: CGFloat = b0 * p0.x + b1 * p1.x + b2 * p2.x + b3 * p3.x
            let y: CGFloat = b0 * p0.y + b1 * p1.y + b2 * p2.y + b3 * p3.y
            pts.append(CGPoint(x: x, y: y))
        }
        for i in 1..<pts.count {
            let t = CGFloat(i) / CGFloat(n)
            let seg = CGMutablePath(); seg.move(to: pts[i - 1]); seg.addLine(to: pts[i])
            let alpha: CGFloat = 0.22 + 0.58 * pow(t, 1.3)
            let col = rgb(colorAt(0.55 + t * 0.3), alpha)
            let width: CGFloat = widthMul * (4 + 10 * t)
            ctx.saveGState(); ctx.setShadow(offset: .zero, blur: 18 * widthMul, color: col)
            ctx.addPath(seg); ctx.setStrokeColor(col); ctx.setLineWidth(width); ctx.setLineCap(.round); ctx.strokePath()
            ctx.restoreGState()
        }
        for (t, r) in [(0.35, 7.0), (0.6, 9.0), (0.8, 11.0)] as [(CGFloat, CGFloat)] {
            colorDot(ctx, pts[Int(t * CGFloat(n))], r * widthMul, colorAt(0.55 + t * 0.3), 0.7 + 0.3 * t)
        }
        bloom(ctx, p3, 300 * headR / 40, 0x2EE6C8, 0.30)
        bloom(ctx, p3, 120 * headR / 40, 0xBFFFF0, 0.5)
        lamp(ctx, p3, headR)
    }
}

// 构图：光点偏右上、尾巴从左下飞进来（不居中）。小图和大图一样细（加粗会显笨重）
let shift = CGPoint(x: 45, y: -40)
func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x + shift.x, y: y + shift.y) }
let p = (at(250, 720), at(330, 470), at(560, 620), at(680, 380))

func save(_ img: CGImage, _ path: String) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
    print("写好 \(path)")
}
let big = fireflyAt(p.0, p.1, p.2, p.3, widthMul: 1.0, headR: 40)
save(big, "docs/xrlens-icon.png")
// 设置页小图：从大图缩小（直接按小尺寸画的话，阴影模糊半径不跟着缩，光晕会糊成一片）
for (name, px) in [("icon", 29), ("icon@2x", 58), ("icon@3x", 87)] {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(big, in: CGRect(x: 0, y: 0, width: px, height: px))
    save(ctx.makeImage()!, "Prefs/Resources/\(name).png")
}
