import SwiftUI
import CoreLocation
import AVFoundation
import UIKit

// Type what you want; particles form a card; send it as a Zalo photo or video.

// MARK: - Content

struct Place: Equatable {
    let name: String, country: String
    let lat: Double, lon: Double
    let zone: String?
}

enum SmartContent: Equatable {
    case orb
    case distance(Place, Place)
    case place(Place)                    // destination typed, origin not yet
    case clock(Place?)
    case bill(total: Double, people: Int, tip: Double, unit: String)
    case plot(String)
    case emoji(String)
    case color(UInt32)
    case command(symbol: String, title: String)

    /// Square-card background.
    var background: Color {
        switch self {
        case .orb: return Color(hex: 0xF4F4EF)
        case .distance, .place: return Color(hex: 0xE7F0FD)
        case .clock(let p): return Card.isNight(p) ? Color(hex: 0x070B1E) : Color(hex: 0xFCE3CF)
        case .bill: return Color(hex: 0xD9F3E3)
        case .plot: return Color(hex: 0x0C0C0E)
        case .emoji: return .white
        case .color(let c): return Color(hex: c)
        case .command: return Color(hex: 0xF4F4EF)
        }
    }

    var ink: Color {
        switch self {
        case .plot: return .white
        case .clock(let p): return Card.isNight(p) ? .white : .black
        case .color(let c): return Card.luminance(c) < 0.45 ? .white : .black
        default: return .black
        }
    }

    var headline: (big: String, small: String) {
        switch self {
        case .orb, .plot, .emoji: return ("", "")
        case .command(_, let title): return (title, "Press send")
        case .place(let p): return (p.name, p.country)
        case .distance(let a, let b):
            let km = CLLocation(latitude: a.lat, longitude: a.lon).distance(from: CLLocation(latitude: b.lat, longitude: b.lon)) / 1000
            return ("\(Card.whole(km)) km", "\(Card.whole(km * 0.621371)) miles")
        case .clock(let p):
            let zone = Card.zone(p)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mm a"; f.timeZone = zone
            guard let p else { return (f.string(from: Date()), "where you are") }
            var there = Calendar(identifier: .gregorian); there.timeZone = zone
            var here = Calendar(identifier: .gregorian); here.timeZone = .current
            let a = there.component(.day, from: Date()), b = here.component(.day, from: Date())
            let ahead = zone.secondsFromGMT() > TimeZone.current.secondsFromGMT()
            let day = a == b ? "today" : (ahead ? "tomorrow" : "yesterday")
            return (f.string(from: Date()), "\(day), in \(p.name)")
        case .bill(let total, let people, let tip, let unit):
            let each = total * (1 + tip / 100) / Double(max(people, 1))
            if people <= 1 && tip == 0 { return (Card.money(total, unit), "") }
            return (Card.money(each, unit), tip > 0 ? "each, with the tip" : "each")
        case .color(let c): return (String(format: "#%06X", c), "")
        }
    }
}

// MARK: - Particles

struct Dot {
    var x: Double, y: Double      // 0...1 in the card
    var r: Double                 // radius, fraction of the card
    var color: UInt32
    var alpha: Double = 1
}

enum Card {
    static let count = 2600

    static func whole(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "en_US"))) }

    static func money(_ v: Double, _ unit: String) -> String {
        if unit == "₫" { return whole(v) + "₫" }
        let digits = v == v.rounded() && v >= 100 ? 0 : 2
        return unit + v.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
    }

    static func zone(_ p: Place?) -> TimeZone { p?.zone.flatMap(TimeZone.init(identifier:)) ?? .current }

    static func isNight(_ p: Place?) -> Bool {
        guard p != nil else { return false }
        var c = Calendar(identifier: .gregorian); c.timeZone = zone(p)
        let h = c.component(.hour, from: Date())
        return h < 6 || h >= 18
    }

    static func rgb(_ c: UInt32) -> (Double, Double, Double) {
        (Double((c >> 16) & 255) / 255, Double((c >> 8) & 255) / 255, Double(c & 255) / 255)
    }
    static func luminance(_ c: UInt32) -> Double { let (r, g, b) = rgb(c); return 0.299 * r + 0.587 * g + 0.114 * b }

    static func noise(_ i: Int, _ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - floor(v) }

    /// Maps local coordinates (-1...1) into the upper part of the card, above the headline.
    static func at(_ x: Double, _ y: Double, r: Double = 0.0036, _ color: UInt32, _ alpha: Double = 1) -> Dot {
        Dot(x: 0.5 + x * 0.31, y: 0.39 + y * 0.31, r: r, color: color, alpha: alpha)
    }

    static func dots(_ content: SmartContent, t: Double) -> [Dot] {
        switch content {
        case .orb: return orb(t)
        case .place(let p): return globe(from: nil, to: p, t: t)
        case .distance(let a, let b): return globe(from: a, to: b, t: t)
        case .clock(let p): return clock(p)
        case .bill(_, let people, let tip, _): return bill(people: people, tip: tip)
        case .plot(let f): return plot(f, t: t)
        case .emoji(let e): return emoji(e)
        case .color(let c): return sunset(c, t: t)
        case .command(let symbol, _): return glyph(symbol)
        }
    }

    /// A slowly rolling, lumpy sphere: the idle state.
    static func orb(_ t: Double) -> [Dot] {
        (0..<count).map { i in
            let y = 1 - 2 * (Double(i) + 0.5) / Double(count)
            let ring = (1 - y * y).squareRoot()
            let a = Double(i) * 2.399963 + t * 0.5
            var x = cos(a) * ring, z = sin(a) * ring
            let wobble = 0.62 + 0.07 * sin(x * 4 + t * 1.7) + 0.07 * sin(y * 5 - t * 1.3) + 0.05 * sin(z * 4 + t)
            x *= wobble; z *= wobble
            return at(x, y * wobble, r: 0.0022, 0x222222, 0.25 + 0.75 * (z + 0.7) / 1.4)
        }
    }

    private static let land: [UInt8] = Array(Data(base64Encoded: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAOA/gP8DAAAAAAAAAAAAAAAAAAAAAAD8/////wcAAAAEAAAHAAAAAAAAAAAApP/5//8fAPADAAAA4AMAAAAAAAAA4ADMh////wAABgAACABwAAAAAAAAAADw0T8A/v8PAAAAABwA/n8AOAAAAAAA+JHvD8D/fwAAAAAwIPz//wMDABDAAwD5w/4P/P8HAAAcAIP//////z8A/v//////////////A+Bv2QAAAAAAgMD//////////////x8ALAAEAAAAAAAA+f///////////////////////////wfw/////xE88AEAAP7+////////////gP////8HeAAcAADw5////////////ADgAf//f4AvAAAAAH78////////H8QAACyA//8/+AcAAIBB4/////////8ADwAAAPD//5//AQAAPBz/////////A3AAAAAA/v///T8AAGDz//////////8DAwAAAMD/////AwAA+P//////////PwAAAAAA+P///2MAAAD+//////////8CAAAAAAD///8/DAAA4P//////////LwAAAAAA8P///wcAAAD+/+nz/////38CAAAAAAD///8HAAAA/tgPPP//////MQAAAAAA8P//PwAAAOBH/v/n/////wcBAAAAAAD///8BAAAAPgD7f/7///8xEAAAAAAA4P//DwAAAMB5Iv/v////f8YBAAAAAAD+//8AAAAA+AcA//////8jDwAAAAAAgP//AwAAAOD/Afj/////fxgAAAAAAADw/z8AAAAA/n////////8HAAAAAAAAAP4HAwAAAPD////7////fwAAAAAAAACgHyAAAACA//9/f/////8DAAAAAAAAAPQBAAAAAPz///9v////fwAAAAAAAAAAHjAAAADA/////g////8EAAAAAAAAAOBjCAAAAP7//9//4D//AgAAAAAAAAAAPAMOAADA/////Qf84RcAAAAAAAAAAAA/AAAAAPz//78/gAf+QAAAAAAAAAAAAA8AAADg////+wA4gB8EAAAAAAAAAADAAAAAAP7///8BgAP4wQAAAAAAAAAAAAgPAADA////7wAwgAwYAAAAAAAAAAAA/w8AAPj///8HAAcIgAEAAAAAAAAAAID/AQAA////fwBAAAEQAAAAAAAAAAAA+P8AAODj//8DAAA0GAAAAAAAAAAAAID/HwAAAPj/HwAAwMMBAAAAAAAAAAAA/P8BAACA//8AAAA4XwAAAAAAAAAAAMD/fwAAAPz/BwAAAOMFAQAAAAAAAAAA/P8/AACA/z8AAABgbvABAAAAAAAAAOD//w8AAPD/AwAAAAQAfAIAAAAAAAAA/P//AQAA/z8AAACAA4APAAAAAAAAAMD//x8AAPD/AwAAAAAQsAEAAAAAAAAA+P//AAAA/j8AAAAAAAAAAAAAAAAAAAD//wcAAPD/QwAAAACAIwAAAAAAAAAA8P9/AAAA/z8GAAAAAD8GAAAAAAAAAAD+/wcAAPj/cwAAAAD4fwAAAAAAAAAAgP8/AAAA/w8HAAAAgP8PAAAAAAAAAAD4/wMAAOD/MAAAAAD//wEBAAAAAAAAgP8fAAAA/g8DAAAA+P8/AAAAAAAAAAD4PwAAAOB/EAAAAID//wMAAAAAAAAAwP8DAAAA/gcAAAAA+P9/AAAAAAAAAAD8HwAAAMA/AAAAAID//wcAAAAAAAAAwP8BAAAA+AEAAAAA8P9/AAAAAAAAAAD8DwAAAIAPAAAAAAAP/gMAAAAAAAAAwH8AAAAAAAAAAAAAEIA/AAAAAAAAAAD+AwAAAAAAAAAAAAAA8AEgAAAAAAAA4A8AAAAAAAAAAAAAAAAAAAYAAAAAAAB+AAAAAAAAAAAAAAAAgAAwAAAAAAAA4AMAAAAAAAAAAAAAAAAIgAEAAAAAAAAeAAAAAAAAAAAAAAAAAAAMAAAAAAAA8AEAAAAAAAAAAAAAAAAAAAAAAAAAAAAfAAAAAAAAAAAAAAAAAAAAAAAAAAAA8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAOAAAAAAAAAAAAAAAAAAAAAAAAAAAAwAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAMAAAAAAAB8APD///8HAAAAAAAAAAA0AAAAAADA/f/h/////w8AAAAAAAAA4AcAAED6////z///////fwAAAAAAPAb+AADA//////////////8HAAD4/////wMAAP7/////////////HwCA+/////8DAID///////////////8AAPL/////BwAO////////////////HwAA+v/////3ePj//////////////38AAOD/////////////////////////PwAAfAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==") ?? Data())

    static func isLand(lat: Double, lon: Double) -> Bool {
        let x = min(179, max(0, Int((lon + 180) / 2))), y = min(89, max(0, Int((90 - lat) / 2)))
        let i = y * 180 + x
        return i / 8 < land.count && land[i / 8] & (1 << (i % 8)) != 0
    }

    private static let sphere: [(lat: Double, lon: Double)] = (0..<9000).compactMap { i in
        let y = 1 - 2 * (Double(i) + 0.5) / 9000
        let lat = asin(y) * 180 / .pi
        let lon = (Double(i) * 137.50776).truncatingRemainder(dividingBy: 360) - 180
        return isLand(lat: lat, lon: lon) ? (lat, lon) : nil
    }

    private static func vector(_ lat: Double, _ lon: Double) -> SIMD3<Double> {
        let a = lat * .pi / 180, o = lon * .pi / 180
        return SIMD3(cos(a) * sin(o), sin(a), cos(a) * cos(o))
    }

    static func globe(from: Place?, to: Place, t: Double) -> [Dot] {
        let end = vector(to.lat, to.lon)
        let start = from.map { vector($0.lat, $0.lon) }
        var mid = end + (start ?? end)
        mid = (mid * mid).sum() < 0.01 ? end : mid / (mid * mid).sum().squareRoot()
        let yaw = atan2(mid.x, mid.z) + sin(t * 0.4) * 0.08
        let pitch = asin(max(-1, min(1, mid.y))) * 0.7
        func project(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let x = v.x * cos(yaw) - v.z * sin(yaw), z = v.x * sin(yaw) + v.z * cos(yaw)
            return SIMD3(x, v.y * cos(pitch) - z * sin(pitch), v.y * sin(pitch) + z * cos(pitch))
        }
        var out = sphere.compactMap { p -> Dot? in
            let v = project(vector(p.lat, p.lon))
            return v.z > 0 ? at(v.x, -v.y, r: 0.0042, 0x2456E6, 0.45 + 0.55 * v.z) : nil
        }
        func marker(_ v: SIMD3<Double>) {
            let p = project(v)
            guard p.z > 0 else { return }
            out.append(at(p.x, -p.y, r: 0.012, 0xF2492C))
            for k in 0..<40 { let a = Double(k) / 40 * 2 * .pi; out.append(at(p.x + cos(a) * 0.07, -p.y + sin(a) * 0.07, 0xF2492C)) }
        }
        marker(end)
        if let start {
            marker(start)
            for k in 0...220 {
                let f = Double(k) / 220
                var v = start * (1 - f) + end * f
                let n = (v * v).sum().squareRoot()
                guard n > 0.001 else { continue }
                v = v / n * (1 + 0.16 * sin(f * .pi))
                let p = project(v)
                if p.z > 0 { out.append(at(p.x, -p.y, r: 0.0045, 0xF2492C)) }
            }
        }
        return out
    }

    static func clock(_ p: Place?) -> [Dot] {
        let night = isNight(p)
        let ink: UInt32 = night ? 0xFFFFFF : 0x111111
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone(p)
        let now = cal.dateComponents([.hour, .minute, .second, .nanosecond], from: Date())
        let s = Double(now.second ?? 0) + Double(now.nanosecond ?? 0) / 1e9
        let m = Double(now.minute ?? 0) + s / 60
        let h = Double((now.hour ?? 0) % 12) + m / 60
        var out: [Dot] = []
        func line(_ turn: Double, _ from: Double, _ to: Double, _ n: Int, _ r: Double, _ c: UInt32) {
            let a = turn * 2 * .pi
            for i in 0..<n {
                let d = from + (to - from) * Double(i) / Double(n - 1)
                out.append(at(sin(a) * d, -cos(a) * d, r: r, c))
            }
        }
        for i in 0..<420 { let a = Double(i) / 420 * 2 * .pi; out.append(at(cos(a), sin(a), r: 0.0022, ink, 0.6)) }
        for i in 0..<12 { line(Double(i) / 12, 0.78, 0.9, 10, 0.0045, ink) }
        line(h / 12, -0.05, 0.5, 70, 0.0085, ink)
        line(m / 60, -0.05, 0.76, 100, 0.0062, ink)
        line(s / 60, -0.16, 0.84, 110, 0.0028, 0xF2492C)
        if night { for i in 0..<160 { out.append(Dot(x: noise(i, 1), y: noise(i, 2), r: 0.0017, color: 0xFFFFFF, alpha: 0.2 + 0.5 * noise(i, 3))) } }
        return out
    }

    /// One disc for the bill; one per person once it is split, with an orange rim for the tip.
    static func bill(people: Int, tip: Double) -> [Dot] {
        let n = min(max(people, 1), 12)
        let cols = n == 1 ? 1 : (n <= 4 ? 2 : (n <= 9 ? 3 : 4))
        let rows = (n + cols - 1) / cols
        let cell = 2.0 / Double(max(cols, rows))
        let radius = cell * 0.43
        let per = count / n
        var out: [Dot] = []
        for k in 0..<n {
            let cx = (Double(k % cols) + 0.5 - Double(cols) / 2) * cell
            let cy = (Double(k / cols) + 0.5 - Double(rows) / 2) * cell
            for i in 0..<per {
                let d = (Double(i) / Double(per)).squareRoot() * radius, a = Double(i) * 2.399963
                let rim = tip > 0 && d > radius * 0.88
                out.append(at(cx + cos(a) * d, cy + sin(a) * d, r: 0.0033, rim ? 0xF2642C : 0x11805A))
            }
        }
        return out
    }

    static func plot(_ f: String, t: Double) -> [Dot] {
        guard let e = Expression(f) else { return orb(t) }
        let n = 51, span = Double.pi * 2
        var values: [Double] = []
        for row in 0..<n { for col in 0..<n {
            let v = e.value(x: (Double(col) / Double(n - 1) - 0.5) * 2 * span, y: (Double(row) / Double(n - 1) - 0.5) * 2 * span)
            values.append(v.isFinite ? v : 0)
        } }
        let peak = max(values.map { abs($0) }.max() ?? 1, 0.0001)
        let turn = 0.55 + sin(t * 0.5) * 0.25
        let ramp: [UInt32] = [0x1E4BFF, 0x14A6D9, 0x39D98A, 0xE8D33A, 0xFF8A1E, 0xFF4B1E]
        var out: [Dot] = []
        for row in 0..<n { for col in 0..<n {
            let x = Double(col) / Double(n - 1) * 2 - 1, z = Double(row) / Double(n - 1) * 2 - 1
            let v = values[row * n + col] / peak
            let rx = x * cos(turn) - z * sin(turn), rz = x * sin(turn) + z * cos(turn)
            let shade = ramp[min(5, max(0, Int((v + 1) / 2 * 6)))]
            out.append(at(rx * 0.85, rz * 0.45 - v * 0.34 + 0.1, r: 0.0033 + 0.0012 * rz, shade))
        } }
        return out
    }

    private static var emojiCache: [String: [Dot]] = [:]

    /// The emoji's own pixels, one dot each.
    static func emoji(_ e: String) -> [Dot] {
        sampled(e) { (e as NSString).draw(at: CGPoint(x: 3, y: 1), withAttributes: [.font: UIFont.systemFont(ofSize: 54)]) }
    }

    /// An SF Symbol in dots, for commands.
    static func glyph(_ name: String) -> [Dot] {
        sampled("symbol:" + name) {
            let config = UIImage.SymbolConfiguration(pointSize: 44, weight: .medium)
            guard let image = UIImage(systemName: name, withConfiguration: config)?.withTintColor(.black) else { return }
            let k = min(1, 56 / max(image.size.width, image.size.height))
            let w = image.size.width * k, h = image.size.height * k
            image.draw(in: CGRect(x: (64 - w) / 2, y: (64 - h) / 2, width: w, height: h))
        }
    }

    private static func sampled(_ key: String, _ draw: () -> Void) -> [Dot] {
        if let d = emojiCache[key] { return d }
        let side = 64
        var px = [UInt8](repeating: 0, count: side * side * 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(side)); ctx.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(ctx)
            draw()
            UIGraphicsPopContext()
        }
        var out: [Dot] = []
        for y in 0..<side { for x in 0..<side {
            let i = (y * side + x) * 4, a = Double(px[i + 3]) / 255
            guard a > 0.4 else { continue }
            func c(_ k: Int) -> UInt32 { UInt32(min(255, Double(px[i + k]) / a)) }
            out.append(at(Double(x) / Double(side) * 2.2 - 1.1, Double(y) / Double(side) * 2.2 - 1.0, r: 0.0062, c(0) << 16 | c(1) << 8 | c(2)))
        } }
        emojiCache[key] = out
        return out
    }

    /// A half sun and its reflection on water.
    static func sunset(_ c: UInt32, t: Double) -> [Dot] {
        let light: UInt32 = luminance(c) > 0.75 ? 0x555555 : 0xFFE3C4
        var out: [Dot] = []
        for i in 0..<1500 {
            let d = (Double(i) / 1500).squareRoot() * 0.62, a = Double(i) * 2.399963
            let y = sin(a) * d
            if y < 0 { out.append(at(cos(a) * d, y + 0.1, light, 0.95 - 0.5 * (1 + y / 0.62))) }
        }
        for row in 0..<11 {
            let y = 0.2 + Double(row) * 0.07, half = 0.66 - Double(row) * 0.012
            for i in 0..<80 {
                let x = (Double(i) / 79 * 2 - 1) * half
                if sin(x * 23 + Double(row) * 2.1 + t * 2) > 0.1 { out.append(at(x, y, light, 0.8 - Double(row) * 0.055)) }
            }
        }
        return out
    }
}

// MARK: - Card face

/// Draws one frame. `progress` morphs from `from` to the content's dots. Used on screen and for export.
struct CardFace: View {
    let content: SmartContent
    let from: [Dot]
    let progress: Double
    let t: Double

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            content.background
            Canvas { ctx, size in
                let dots = CardFace.frame(content, from: from, progress: progress, t: t)
                for d in dots {
                    let r = d.r * size.width
                    let rect = CGRect(x: d.x * size.width - r, y: d.y * size.height - r, width: r * 2, height: r * 2)
                    let (red, green, blue) = Card.rgb(d.color)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.sRGB, red: red, green: green, blue: blue, opacity: d.alpha))
                }
            }
            GeometryReader { geo in
                let h = content.headline, s = geo.size.width / 360
                VStack(alignment: .leading, spacing: 2 * s) {
                    Spacer()
                    Text(h.big).font(.system(size: 40 * s, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(h.small).font(.system(size: 14 * s)).opacity(0.6)
                }
                .foregroundStyle(content.ink)
                .padding(20 * s)
                .opacity(min(1, progress * 1.6))
            }
        }
    }

    nonisolated static func frame(_ content: SmartContent, from: [Dot], progress: Double, t: Double) -> [Dot] {
        let to = Card.dots(content, t: t)
        guard progress < 1, !from.isEmpty, !to.isEmpty else { return to }
        let n = max(to.count, from.count)
        return (0..<n).map { i in
            let a = from[i * from.count / n], b = to[i * to.count / n]
            // Each particle leaves a little later than the last and swirls on the way.
            var p = min(1, max(0, progress * 1.4 - Card.noise(i, 4) * 0.4))
            p = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
            let swirl = sin(p * .pi) * 0.14
            let (ar, ag, ab) = Card.rgb(a.color), (br, bg, bb) = Card.rgb(b.color)
            let c = UInt32((ar + (br - ar) * p) * 255) << 16 | UInt32((ag + (bg - ag) * p) * 255) << 8 | UInt32((ab + (bb - ab) * p) * 255)
            return Dot(x: a.x + (b.x - a.x) * p + (Card.noise(i, 5) - 0.5) * swirl,
                       y: a.y + (b.y - a.y) * p + (Card.noise(i, 6) - 0.5) * swirl,
                       r: a.r + (b.r - a.r) * p, color: c, alpha: a.alpha + (b.alpha - a.alpha) * p)
        }
    }
}

// MARK: - Understanding what was typed

/// x and y with + - * / ^, brackets and the usual functions.
struct Expression {
    private let s: [Character]

    init?(_ text: String) {
        s = Array(text.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "pi", with: "π"))
        var i = 0
        guard !s.isEmpty, sum(&i, 1, 1) != nil, i == s.count else { return nil }
    }

    func value(x: Double, y: Double) -> Double { var i = 0; return sum(&i, x, y) ?? 0 }

    private func sum(_ i: inout Int, _ x: Double, _ y: Double) -> Double? {
        guard var v = product(&i, x, y) else { return nil }
        while i < s.count, s[i] == "+" || s[i] == "-" {
            let plus = s[i] == "+"; i += 1
            guard let r = product(&i, x, y) else { return nil }
            v += plus ? r : -r
        }
        return v
    }

    private func product(_ i: inout Int, _ x: Double, _ y: Double) -> Double? {
        guard var v = power(&i, x, y) else { return nil }
        while i < s.count, s[i] != "+", s[i] != "-", s[i] != ")" {
            var divide = false
            if s[i] == "*" { i += 1 } else if s[i] == "/" { divide = true; i += 1 }
            guard let r = power(&i, x, y) else { return nil }
            v = divide ? v / r : v * r
        }
        return v
    }

    private func power(_ i: inout Int, _ x: Double, _ y: Double) -> Double? {
        if i < s.count, s[i] == "-" { i += 1; return power(&i, x, y).map { -$0 } }
        guard let v = atom(&i, x, y) else { return nil }
        if i < s.count, s[i] == "^" { i += 1; return power(&i, x, y).map { pow(v, $0) } }
        return v
    }

    private func atom(_ i: inout Int, _ x: Double, _ y: Double) -> Double? {
        guard i < s.count else { return nil }
        if s[i] == "(" {
            i += 1
            guard let v = sum(&i, x, y), i < s.count, s[i] == ")" else { return nil }
            i += 1; return v
        }
        if s[i] == "x" { i += 1; return x }
        if s[i] == "y" { i += 1; return y }
        if s[i] == "π" { i += 1; return .pi }
        if s[i].isNumber || s[i] == "." {
            var n = ""
            while i < s.count, s[i].isNumber || s[i] == "." { n.append(s[i]); i += 1 }
            return Double(n)
        }
        let functions: [(String, (Double) -> Double)] = [("sin", sin), ("cos", cos), ("tan", tan), ("sqrt", { sqrt(abs($0)) }),
                                                          ("abs", { abs($0) }), ("exp", exp), ("log", { log(abs($0)) })]
        for (name, f) in functions where i + name.count <= s.count && String(s[i..<i + name.count]) == name {
            i += name.count
            return atom(&i, x, y).map(f)
        }
        return nil
    }
}

enum SmartParser {
    private static func match(_ pattern: String, _ text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    private static var places: [String: Place] = [:]

    /// Apple's geocoder: any city, with its time zone.
    private static func place(_ name: String) async -> Place? {
        let key = name.lowercased().trimmingCharacters(in: .whitespaces)
        guard key.count > 2 else { return nil }
        if let p = places[key] { return p }
        guard let m = try? await CLGeocoder().geocodeAddressString(key).first, let l = m.location else { return nil }
        let p = Place(name: m.locality ?? m.name ?? name.capitalized, country: m.country ?? "",
                      lat: l.coordinate.latitude, lon: l.coordinate.longitude, zone: m.timeZone?.identifier)
        places[key] = p
        return p
    }

    private static let colors: [(String, UInt32)] = [
        ("sunset orange", 0xFF6430), ("sky blue", 0x5AB9FF), ("navy", 0x14245C), ("red", 0xE5372B), ("orange", 0xFF8A1E),
        ("yellow", 0xFFD23A), ("mint", 0x9EE6C4), ("teal", 0x14A098), ("green", 0x2FA84F), ("blue", 0x2563EB),
        ("purple", 0x7C4DDB), ("lavender", 0xB9A7F0), ("pink", 0xFF6FA5), ("coral", 0xFF7466), ("gold", 0xD9A520),
        ("brown", 0x8A5A3B), ("gray", 0x8A8A8E), ("grey", 0x8A8A8E), ("black", 0x111111), ("white", 0xF7F7F7)]

    /// Moves HSL lightness, keeping the hue.
    private static func shade(_ c: UInt32, _ delta: Double) -> UInt32 {
        let (r, g, b) = Card.rgb(c)
        let hi = max(r, g, b), lo = min(r, g, b), l = (hi + lo) / 2
        let sat = hi == lo ? 0 : (hi - lo) / (1 - abs(2 * l - 1))
        let nl = min(0.95, max(0.08, l + delta))
        let chroma = (1 - abs(2 * nl - 1)) * sat
        func ch(_ v: Double) -> UInt32 {
            let unit = hi == lo ? 0.5 : (v - lo) / (hi - lo)
            return UInt32(max(0, min(1, nl + chroma * (unit - 0.5))) * 255 + 0.5)
        }
        return ch(r) << 16 | ch(g) << 8 | ch(b)
    }

    private static func emoji(named words: String) -> String? {
        let want = words.uppercased().split(separator: " ").map(String.init)
        guard !want.isEmpty, words.count > 2 else { return nil }
        var best: (String, Int)?
        for v in 0x1F300...0x1FAFF {
            guard let u = Unicode.Scalar(v), u.properties.isEmojiPresentation, let name = u.properties.name else { continue }
            let parts = name.split(separator: " ").map(String.init)
            guard want.allSatisfy(parts.contains) else { continue }
            // Prefer "FOX FACE" for "fox" over longer names that merely mention it.
            let score = parts.count - (parts.last == "FACE" ? 1 : 0)
            if best == nil || score < best!.1 { best = (String(u), score) }
        }
        return best?.0
    }

    static func parse(_ raw: String) async -> SmartContent {
        let q = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return .orb }

        if let m = match(#"^(?:plot|graph)\s+(.+)$"#, q) { return Expression(m[1]) == nil ? .orb : .plot(m[1]) }
        if let m = match(#"^(?:draw|vẽ)\s+(?:an?\s+|con\s+)?(.+)$"#, q) { return emoji(named: m[1]).map(SmartContent.emoji) ?? .orb }

        if let m = match(#"^#?([0-9a-f]{6})$"#, q), q.hasPrefix("#"), let v = UInt32(m[1], radix: 16) { return .color(v) }
        for (name, value) in colors where q == name || q.hasPrefix(name + ",") || q.hasPrefix(name + " but") {
            if q.contains("darker") { return .color(shade(value, -0.21)) }
            if q.contains("lighter") { return .color(shade(value, 0.15)) }
            return .color(value)
        }

        if let m = match(#"(?:time.*\bin|mấy giờ ở)\s+(.+?)\??$"#, q) {
            if let p = await place(m[1]) { return .clock(p) }
            return .clock(nil)
        }
        if q.hasPrefix("what time") || q.hasPrefix("mấy giờ") { return .clock(nil) }

        // Money: needs a currency mark, a split or a tip, so plain numbers stay idle.
        if let m = match(#"^([$€£¥])?\s*([0-9][0-9.,]*)\s*(k|tr|₫|đ|vnd)?(?![a-z0-9])"#, q),
           !m[1].isEmpty || !m[3].isEmpty || q.contains("tip") || q.contains("people") || q.contains("người") || q.contains("split") {
            let dong = ["k", "tr", "₫", "đ", "vnd"].contains(m[3])
            var digits = m[2].replacingOccurrences(of: ",", with: dong && m[3] != "tr" ? "" : (dong ? "." : ""))
            if dong && m[3] != "tr" && m[3] != "k" { digits = digits.replacingOccurrences(of: ".", with: "") }
            guard var total = Double(digits) else { return .orb }
            if m[3] == "k" { total *= 1_000 }
            if m[3] == "tr" { total *= 1_000_000 }
            let people = (match(#"(\d+)\s*(?:people|ppl|persons?|người)"#, q) ?? match(#"split\s+(\d+)"#, q)).flatMap { Int($0[1]) } ?? 1
            let tip = match(#"(\d+(?:\.\d+)?)\s*%"#, q).flatMap { Double($0[1]) } ?? 0
            return .bill(total: total, people: max(people, 1), tip: tip, unit: dong ? "₫" : (m[1].isEmpty ? "$" : m[1]))
        }

        var to: String?, from: String?
        if let m = match(#"^(?:how far is|distance to)\s+(.+?)(?:\s+from(?:\s+(.*?))?)?\??$"#, q) { to = m[1]; from = m[2] }
        else if let m = match(#"^(?:distance from|from|khoảng cách(?: từ)?)\s+(.+?)\s+(?:to|đến)\s+(.+)$"#, q) { from = m[1]; to = m[2] }
        if let to, let b = await place(to) {
            if let from, let a = await place(from) { return .distance(a, b) }
            return .place(b)
        }
        return .orb
    }
}

// MARK: - Video export

enum CardVideo {
    /// 2.6 s square video: the particles assemble, then the card stays alive.
    @MainActor static func make(_ content: SmartContent) async -> URL? {
        guard let movie = MovieWriter(width: 1080, height: 1080) else { return nil }
        let start = Card.orb(0)
        for i in 0..<78 {
            let t = Double(i) / 30
            let renderer = ImageRenderer(content: CardFace(content: content, from: start, progress: min(1, t / 1.1), t: t)
                .frame(width: 360, height: 360))
            renderer.scale = 3
            renderer.isOpaque = true
            guard let image = renderer.cgImage, await movie.add(image, at: t) else { return nil }
            await Task.yield()   // keep the spinner turning
        }
        return await movie.finish(at: 2.6)
    }
}

// MARK: - Sheet

private extension View {
    @ViewBuilder func cardGlass<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) { glassEffect(.regular.interactive(), in: shape) }
        else { background(.ultraThinMaterial, in: shape).overlay(shape.stroke(Theme.Palette.hairline, lineWidth: Theme.Rim.width)) }
    }
}

struct SmartCardPage: View {
    let commands: [AttachItem]
    let sendPhoto: (Data) -> Void
    let sendVideo: (URL) -> Void
    @Environment(\.dismiss) var dismiss
    @Environment(\.themeTint) var tint
    @Environment(\.accessibilityReduceMotion) var still
    @State private var text = ""
    @State private var content = SmartContent.orb
    @State private var from: [Dot] = []
    @State private var changed = Date.distantPast
    @State private var video = false
    @State private var working = false
    @State private var failed = false
    @FocusState private var focused: Bool

    private let suggestions = ["how far is tokyo from paris", "what time is it in tokyo", "$184 dinner, 4 people, 20% tip",
                               "plot sin(x) * cos(y)", "draw a fox", "sunset orange, but darker"]

    /// Command messages first, then card examples.
    private var offered: [String] {
        // The most used commands, then the card examples, then everything else.
        let messages = commands.map { AskCommand.message($0.title) }
        let all = Array(messages.prefix(6)) + suggestions + messages.dropFirst(6)
        let typed = text.lowercased()
        let hits = all.filter { $0.lowercased().hasPrefix(typed) }
        return typed.isEmpty || hits.isEmpty ? all : hits
    }

    private var isCard: Bool {
        if case .command = content { return false }
        return content != .orb
    }

    private var completion: String {
        let typed = text.lowercased()
        guard !typed.isEmpty, let s = offered.first(where: { $0.lowercased().hasPrefix(typed) }) else { return "" }
        return String(s.dropFirst(typed.count))
    }

    private var ready: Bool { content != .orb && !working }

    var body: some View {
        VStack(spacing: Theme.Space.panelGap) {
            TimelineView(.animation(paused: working)) { time in
                CardFace(content: content, from: from,
                         progress: still ? 1 : min(1, max(0, time.date.timeIntervalSince(changed) / 0.8)),
                         t: still ? 0 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000))
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
            .frame(maxHeight: .infinity)
            .accessibilityElement()
            .accessibilityLabel(content.headline.big + " " + content.headline.small)

            if failed { Text("Couldn't make the video. Send it as a photo instead.").font(.footnote).foregroundStyle(Theme.Palette.ink2) }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(offered, id: \.self) { s in
                        Button {
                            // A command opens at once; a card example is typed in.
                            if let c = commands.first(where: { AskCommand.message($0.title) == s }) { c.action() } else { text = s }
                        } label: {
                            Text(s).font(.footnote).foregroundStyle(Theme.Palette.ink)
                                .padding(.horizontal, 12).frame(height: 34).cardGlass(Capsule())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }

            Picker("Send as", selection: $video) { Text("Photo").tag(false); Text("Video").tag(true) }
                .pickerStyle(.segmented)
                .opacity(isCard ? 1 : 0)
                .disabled(!isCard)

            HStack(spacing: 8) {
                ZStack(alignment: .leading) {
                    (Text(text).foregroundColor(.clear) + Text(completion).foregroundColor(Theme.Palette.ink3)).lineLimit(1)
                        .accessibilityHidden(true)
                    TextField("Send a photo, a sticker, a card…", text: $text)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.send)
                        .onSubmit(send)
                }
                Button(action: send) {
                    Group {
                        if working { ProgressView().tint(Theme.Palette.canvas) }
                        else { Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.Palette.canvas) }
                    }
                    .frame(width: 32, height: 32).background(ready || working ? tint : Theme.Palette.ink3, in: Circle())
                }
                .disabled(!ready)
                .accessibilityLabel(isCard ? "Send card" : "Run command")
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 44)
            .cardGlass(Capsule())
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, 8)
        .onAppear { focused = true }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return }
            let next: SmartContent
            if let c = AskCommand.match(text, in: commands) { next = .command(symbol: c.symbol, title: c.title) }
            else { next = await SmartParser.parse(text) }
            if !Task.isCancelled, next != content { show(next) }
        }
    }

    private func show(_ next: SmartContent) {
        let now = Date()
        let t = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
        // Start the morph from wherever the particles are right now.
        from = CardFace.frame(content, from: from, progress: min(1, now.timeIntervalSince(changed) / 0.8), t: t)
        changed = now
        failed = false
        withAnimation(.snappy) { content = next }
    }

    private func send() {
        // Read the text itself, so Return works before the preview has caught up.
        if let c = AskCommand.match(text, in: commands) { c.action(); return }
        guard ready, isCard else { return }
        let card = content
        if video {
            working = true
            Task {
                if let url = await CardVideo.make(card) { sendVideo(url); dismiss() }
                else { failed = true }
                working = false
            }
        } else {
            let renderer = ImageRenderer(content: CardFace(content: card, from: [], progress: 1, t: 1.2).frame(width: 360, height: 360))
            renderer.scale = 3
            renderer.isOpaque = true
            guard let data = renderer.uiImage?.pngData() else { return }
            sendPhoto(data)
            dismiss()
        }
    }
}
