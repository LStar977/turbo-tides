// The Turbo Tides trailer's finishing desk: puts the filmed frames in order, gives every cut a little punch, and
// draws the titles, the start lights, the flashes and the logo in the game's own font and colors.
//   swiftc -O trailer/compose.swift -o trailer/out/compose && trailer/out/compose edit.json [first last] | ffmpeg -f rawvideo -pix_fmt bgra ...
// edit.json comes from trailer/cut.mjs. With "png" as the third argument it writes single frames instead (for checking).
import AppKit
import CoreText
import Foundation
import ImageIO

struct Title: Decodable { var text: String; var at: Double; var len: Double; var y: Double; var size: Double; var color: String; var tilt: Double?; var x: Double?; var plain: Bool? }
struct Cut: Decodable { var at: Double; var punch: Double }
struct Span: Decodable { var at: Double; var len: Double }
struct Lights: Decodable { var at: Double; var beeps: [Double]; var end: Double; var x: Double? }
struct Logo: Decodable { var at: Double; var y: Double; var width: Double }
struct Edit: Decodable { var w: Int; var h: Int; var fps: Double; var font: String; var logo: String; var sign: String; var frames: [String]; var cuts: [Cut]; var flashes: [Cut]; var lines: [Span]; var jolts: [Cut]; var titles: [Title]; var lights: Lights?; var brand: Logo?; var wipes: [Double]; var fadeIn: Double; var fadeOut: Double; var dim: [Span] }

let args = CommandLine.arguments
let edit = try! JSONDecoder().decode(Edit.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let W = CGFloat(edit.w), H = CGFloat(edit.h), seconds = Double(edit.frames.count) / edit.fps
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: edit.font) as CFURL, .process, nil)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])! }
let NAVY = rgb(16, 44, 88), DEEP = rgb(8, 22, 50)
let INKS: [String: (CGColor, CGColor)] = [ // top and bottom of the letters
  "sun": (rgb(255, 232, 110), rgb(255, 176, 24)), "white": (rgb(255, 255, 255), rgb(206, 234, 250)), "teal": (rgb(120, 246, 250), rgb(20, 186, 208)), "coral": (rgb(255, 160, 130), rgb(255, 84, 74)), "pink": (rgb(255, 176, 232), rgb(236, 84, 190)), "violet": (rgb(214, 180, 255), rgb(140, 96, 250)),
]
func picture(_ path: String) -> CGImage? { guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }; return CGImageSourceCreateImageAtIndex(s, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
let logo = picture(edit.logo)!, sign = picture(edit.sign)!
func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, x)) }
func back(_ u: Double, _ over: Double = 1.9) -> Double { let t = clamp(u, 0, 1) - 1; return 1 + (over + 1) * t * t * t + over * t * t } // runs a little past the end, then settles

// ───────────── letters ─────────────
struct Letter { var path: CGPath; var center: CGPoint }
struct Word { var letters: [Letter]; var width: CGFloat; var cap: CGFloat }
var cache: [String: Word] = [:]
func word(_ text: String, _ size: CGFloat) -> Word {
  let key = "\(text)|\(size)"; if let w = cache[key] { return w }
  let font = CTFontCreateWithName("FredokaOne-Regular" as CFString, size, nil), line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .kern: size * 0.015]))
  var letters: [Letter] = [], cap = CTFontGetCapHeight(font); if cap <= 0 { cap = size * 0.7 }
  for run in CTLineGetGlyphRuns(line) as! [CTRun] {
    let n = CTRunGetGlyphCount(run); var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n), adv = [CGSize](repeating: .zero, count: n)
    CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at); CTRunGetAdvances(run, CFRange(), &adv)
    let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
    for k in 0..<n { if let p = CTFontCreatePathForGlyph(f, glyphs[k], nil) { let c = CGPoint(x: at[k].x + adv[k].width / 2, y: cap / 2); var m = CGAffineTransform(translationX: at[k].x - c.x, y: at[k].y - c.y); letters.append(Letter(path: p.copy(using: &m)!, center: c)) } }
  }
  let w = Word(letters: letters, width: CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)), cap: cap); cache[key] = w; return w
}
func draw(_ c: CGContext, _ t: Title, _ now: Double) {
  let s = now - t.at; if s < 0 || s >= t.len { return }
  let size = CGFloat(t.size), w = word(t.text, size), ink = INKS[t.color] ?? INKS["white"]!, out = clamp((t.len - s) / 0.13, 0, 1), rim = size * 0.2
  c.saveGState(); c.translateBy(x: W * CGFloat(t.x ?? 0.5), y: H * CGFloat(1 - t.y)); c.rotate(by: CGFloat(t.tilt ?? 0) * .pi / 180)
  let all = CGFloat((1 + 0.035 * s) * (0.7 + 0.3 * out)); c.scaleBy(x: all, y: all); c.setAlpha(CGFloat(out)); c.beginTransparencyLayer(auxiliaryInfo: nil)
  var shown: [(CGPath, CGFloat)] = []
  for (j, l) in w.letters.enumerated() {
    let u = (s - Double(j) * (t.plain == true ? 0 : 0.02)) / 0.27; if u <= 0 { continue }
    let k = CGFloat(0.25 + 0.75 * back(u)), hop = CGFloat(1 - clamp(u, 0, 1)) * size * -0.5; var m = CGAffineTransform(translationX: l.center.x - w.width / 2, y: l.center.y - w.cap / 2 + hop).rotated(by: CGFloat(1 - clamp(u, 0, 1)) * (j % 2 == 0 ? 0.35 : -0.35)).scaledBy(x: k, y: k)
    if let p = l.path.copy(using: &m) { shown.append((p, k)) }
  }
  c.setLineJoin(.round); c.setLineCap(.round)
  for (pass, color) in [(0, DEEP), (1, NAVY)] { c.saveGState(); if pass == 0 { c.translateBy(x: 0, y: -size * 0.085) }; c.setFillColor(color); c.setStrokeColor(color); c.setLineWidth(rim); for (p, _) in shown { c.addPath(p); c.drawPath(using: .fillStroke) }; c.restoreGState() }
  let g = CGGradient(colorsSpace: space, colors: [ink.0, ink.1] as CFArray, locations: [0.15, 0.95])!
  for (p, _) in shown { c.saveGState(); c.addPath(p); c.clip(); c.drawLinearGradient(g, start: CGPoint(x: 0, y: w.cap / 2), end: CGPoint(x: 0, y: -w.cap / 2), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState() }
  c.endTransparencyLayer(); c.restoreGState()
}

// ───────────── one frame ─────────────
func noise(_ a: Int, _ b: Int) -> Double { var x = UInt64(bitPattern: Int64(a &* 374761393 &+ b &* 668265263)); x = (x ^ (x >> 13)) &* 1274126177; x ^= x >> 16; return Double(x % 100_000) / 100_000 }
let shade: CGGradient = CGGradient(colorsSpace: space, colors: [rgb(4, 10, 30, 0), rgb(4, 10, 30, 0), rgb(4, 10, 30, 0.2)] as CFArray, locations: [0, 0.66, 1])!
let glow: CGGradient = CGGradient(colorsSpace: space, colors: [rgb(8, 26, 70, 0.6), rgb(8, 26, 70, 0.34), rgb(8, 26, 70, 0)] as CFArray, locations: [0, 0.45, 1])!
var lastPath = "", lastImage: CGImage? = nil
func compose(_ c: CGContext, _ i: Int) {
  let t = Double(i) / edit.fps
  if edit.frames[i] != lastPath { lastPath = edit.frames[i]; lastImage = lastPath.isEmpty ? nil : picture(lastPath) }
  c.setFillColor(rgb(10, 24, 56)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
  var zoom = 1.0, dx = 0.0, dy = 0.0
  if let cut = edit.cuts.last(where: { $0.at <= t + 1e-6 }) { zoom += cut.punch * exp(-(t - cut.at) * 11) }
  for j in edit.jolts { let s = t - j.at; if s >= 0 && s < 0.7 { let a = j.punch * exp(-s * 7); dx += a * sin(s * 61); dy += a * sin(s * 79 + 1); zoom += abs(a) * 0.0009 } }
  if let im = lastImage { c.saveGState(); c.interpolationQuality = .high; c.translateBy(x: W / 2 + CGFloat(dx), y: H / 2 + CGFloat(dy)); c.scaleBy(x: CGFloat(zoom), y: CGFloat(zoom)); c.draw(im, in: CGRect(x: -W / 2, y: -H / 2, width: W, height: H)); c.restoreGState() }
  let mid = CGPoint(x: W / 2, y: H / 2), far = hypot(W, H) / 2
  c.drawRadialGradient(shade, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: far, options: [])
  for d in edit.dim where t >= d.at && t < d.at + d.len { c.setFillColor(rgb(4, 12, 40, CGFloat(0.35 * clamp((t - d.at) / 0.3, 0, 1)))); c.fill(CGRect(x: 0, y: 0, width: W, height: H)) }
  for l in edit.lines where t >= l.at && t < l.at + l.len { // speed lines: thin wedges from the edges toward the middle, new ones every other frame
    let seed = Int(t * 15), a = clamp((t - l.at) / 0.08, 0, 1) * clamp((l.at + l.len - t) / 0.12, 0, 1)
    for k in 0..<46 { let u = noise(k, seed), v = noise(k + 99, seed), q = noise(k + 777, seed), ang = u * 2 * .pi, r0 = far * CGFloat(0.62 + 0.3 * v), half = 0.0022 + 0.006 * q, x = CGFloat(cos(ang)), y = CGFloat(sin(ang)); c.setFillColor(rgb(255, 255, 255, CGFloat(0.42 * a * (0.4 + 0.6 * q)))); c.move(to: CGPoint(x: mid.x + x * r0, y: mid.y + y * r0)); for e in [-half, half] { c.addLine(to: CGPoint(x: mid.x + CGFloat(cos(ang + e)) * far * 1.1, y: mid.y + CGFloat(sin(ang + e)) * far * 1.1)) }; c.closePath(); c.fillPath() }
  }
  if let l = edit.lights, t >= l.at, t < l.end { // the start lights come down, light up one by one, and go
    let tall = H * 0.36, wide = tall * CGFloat(sign.width) / CGFloat(sign.height), leave = clamp((t - (l.end - 0.3)) / 0.3, 0, 1), y = H - tall * 1.02 + tall * 1.2 * CGFloat(1 - back((t - l.at) / 0.4, 1.4)) + tall * 1.3 * CGFloat(leave * leave), box = CGRect(x: W * CGFloat(l.x ?? 0.5) - wide / 2, y: y - H * 0.02, width: wide, height: tall); c.draw(sign, in: box)
    let lit = l.beeps.lastIndex(where: { $0 <= t + 1e-6 }) ?? -1
    for (k, v) in [0.229, 0.503, 0.776].enumerated() { let r = wide * 0.245, q = CGPoint(x: box.midX, y: box.maxY - tall * CGFloat(v)); if k != lit { c.setFillColor(rgb(26, 32, 48, 0.78)); c.fillEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)) } else { let hue = [rgb(255, 90, 70, 0.75), rgb(255, 210, 60, 0.75), rgb(90, 255, 120, 0.8)][k], none = [rgb(255, 90, 70, 0), rgb(255, 210, 60, 0), rgb(90, 255, 120, 0)][k], s = t - l.beeps[k], g = CGGradient(colorsSpace: space, colors: [hue, none] as CFArray, locations: [0, 1])!; c.saveGState(); c.setBlendMode(.plusLighter); c.drawRadialGradient(g, startCenter: q, startRadius: 0, endCenter: q, endRadius: r * CGFloat(2.2 + 1.6 * exp(-s * 8)), options: []); c.restoreGState() } }
  }
  if let b = edit.brand, t >= b.at {
    let s = t - b.at, mid = CGPoint(x: W / 2, y: H * CGFloat(1 - b.y)), wide = W * CGFloat(b.width), tall = wide * CGFloat(logo.height) / CGFloat(logo.width), k = CGFloat((1 + 1.4 * exp(-s * 13) * cos(s * 9)) * (1 + 0.012 * min(s, 6)))
    c.saveGState(); c.setAlpha(CGFloat(clamp(s / 0.2, 0, 1))); c.drawRadialGradient(glow, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: wide * 0.72, options: []); c.restoreGState()
    c.saveGState(); c.interpolationQuality = .high; c.setAlpha(CGFloat(clamp(s / 0.05, 0, 1))); c.translateBy(x: mid.x, y: mid.y + CGFloat(5 * sin(s * 1.7) * min(1, s))); c.rotate(by: CGFloat(0.018 * sin(s * 1.2) * min(1, s))); c.scaleBy(x: k, y: k); c.draw(logo, in: CGRect(x: -wide / 2, y: -tall / 2, width: wide, height: tall)); c.restoreGState()
  }
  for title in edit.titles { draw(c, title, t) }
  for w in edit.wipes { // the game's own wave sweeps across, and the next shot is behind it
    let s = t - w; if s < -0.32 || s > 0.32 { continue }
    let u = s < 0 ? -pow(-s / 0.32, 1.7) : pow(s / 0.32, 1.7), wide = W * 1.5, tall = H * 1.9
    c.saveGState(); c.translateBy(x: W / 2 + CGFloat(u) * W * 1.42, y: H / 2); c.rotate(by: -8 * .pi / 180)
    let g = CGGradient(colorsSpace: space, colors: [rgb(24, 120, 214), rgb(31, 200, 214), rgb(24, 120, 214)] as CFArray, locations: [0, 0.5, 1])!, box = CGRect(x: -wide / 2, y: -tall / 2, width: wide, height: tall)
    c.setFillColor(rgb(255, 255, 255)); for side in [-1.0, 1.0] { for k in 0..<13 { let r = H * CGFloat(0.075 + 0.028 * Double(k % 3) + 0.012 * sin(t * 24 + Double(k))), x = CGFloat(side) * wide / 2, y = -tall / 2 + tall * (CGFloat(k) + 0.5) / 13; c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) } }
    c.saveGState(); c.clip(to: box); c.drawLinearGradient(g, start: CGPoint(x: -wide / 2, y: 0), end: CGPoint(x: wide / 2, y: 0), options: []); c.setFillColor(rgb(255, 255, 255, 0.16)); for k in 0..<7 { let y = tall * (CGFloat(k) / 7 - 0.5) + 30 * CGFloat(sin(t * 9 + Double(k) * 2)); c.fill(CGRect(x: -wide * 0.4, y: y, width: wide * CGFloat(0.5 + 0.06 * Double(k % 4)), height: H * 0.018)) }; c.restoreGState(); c.restoreGState()
  }
  for f in edit.flashes { let s = t - f.at; if s >= 0 && s < 0.6 { c.setFillColor(rgb(255, 255, 255, CGFloat(f.punch * exp(-s * 10)))); c.fill(CGRect(x: 0, y: 0, width: W, height: H)) } }
  let dark = max(1 - clamp(t / max(edit.fadeIn, 0.001), 0, 1), 1 - clamp((seconds - 1 / edit.fps - t) / max(edit.fadeOut, 0.001), 0, 1)); if dark > 0 { c.setFillColor(rgb(0, 0, 0, CGFloat(dark))); c.fill(CGRect(x: 0, y: 0, width: W, height: H)) }
}

let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
let c = CGContext(data: nil, width: edit.w, height: edit.h, bitsPerComponent: 8, bytesPerRow: edit.w * 4, space: space, bitmapInfo: info)!
if args.count > 3, args[2] == "png" { // single frames, by time: compose edit.json png out_prefix 1.5 3.0 ...
  for a in args[4...] { let i = Int(clamp(Double(a)! * edit.fps, 0, Double(edit.frames.count - 1))); autoreleasepool { compose(c, i); let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(args[3])\(a).png") as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d) } }
} else {
  let first = args.count > 3 ? Int(args[2])! : 0, last = args.count > 3 ? Int(args[3])! : edit.frames.count - 1, pipe = FileHandle.standardOutput
  for i in first...last { autoreleasepool { compose(c, i); pipe.write(Data(bytesNoCopy: c.data!, count: edit.w * edit.h * 4, deallocator: .none)) } }
}
