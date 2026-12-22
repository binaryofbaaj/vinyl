import Foundation

typealias RGB = (Double, Double, Double)

private func clock(_ s: Double) -> String { let t = Int(max(0, s)); return "\(t / 60):" + String(format: "%02d", t % 60) }

struct Deck {
    var angle = 0.0      // the record's turn, radians
    var spin = 0.0       // 0 stopped … 1 at speed (it takes a moment to get going, and to stop)
    var arm = 0.0        // 0 parked … 1 on the record
    var lift = 1.0       // 1 raised … 0 down in the groove
}

// ---------------------------------------------------------------- drawing in fine pixels
// The picture is drawn on a grid of square pixels, two across and four down per character cell,
// then each cell becomes one of the sixteen quarter-block glyphs (▘▝▖▗▚▞▌▐▀▄▙▛▜▟█) in the two
// colours that fit its four quarters best. That's twice the detail across of half-blocks.

private struct Layout {
    let w: Int, h: Int, rows: Int, pw: Int, ph: Int
    let k: Double                       // fine pixels per "unit", so sizes scale with the grid
    let px0: Double, py0: Double, plinthW: Double, plinthH: Double
    let wide: Bool, sx: Double, sy: Double, sleeve: Double
    let cx: Double, cy: Double, R: Double, labelR: Double
    let pivot: (Double, Double)

    init(w: Int, h: Int) {
        self.w = w; self.h = h
        rows = max(6, h - 4)
        pw = w * 2; ph = rows * 4; k = 2
        plinthH = Double(ph) - 4 * k
        plinthW = min(Double(pw) - 4 * k, plinthH * 1.32)
        wide = Double(pw) > plinthW + plinthH * 0.7 + 8 * k
        px0 = wide ? Double(pw) - plinthW - 2 * k : (Double(pw) - plinthW) / 2
        py0 = 2 * k
        sleeve = wide ? min(plinthH * 0.92, px0 - 6 * k) : 0
        sx = (px0 - sleeve) / 2; sy = py0 + (plinthH - sleeve) / 2
        R = plinthH * 0.46
        cx = px0 + plinthH * 0.5 + k; cy = py0 + plinthH / 2
        labelR = R * 0.4
        pivot = (px0 + plinthW - plinthH * 0.16, py0 + plinthH * 0.17)
    }
}

private struct Backdrop { let w: Int, h: Int, art: Int; var px: [RGB] }
nonisolated(unsafe) private var backdrop: Backdrop?

// The parts that never move: the room, the sleeve, the plinth and the grooves.
private func still(_ L: Layout, art: Art, artID: Int) -> [RGB] {
    if let b = backdrop, b.w == L.w, b.h == L.h, b.art == artID { return b.px }
    let pw = L.pw, ph = L.ph, k = L.k
    var px = [RGB](repeating: (16, 14, 14), count: pw * ph)
    for y in 0..<ph { for x in 0..<pw {
        let glow = max(0, 1 - hypot(Double(x) / Double(pw) - 0.15, Double(y) / Double(ph) - 0.1) * 1.4)
        px[y * pw + x] = mix3((18, 16, 18), (54, 40, 30), glow * 0.8)
    }}
    func blend(_ x: Int, _ y: Int, _ col: RGB, _ a: Double = 1) {
        guard x >= 0, y >= 0, x < pw, y < ph, a > 0 else { return }
        px[y * pw + x] = a >= 1 ? col : mix3(px[y * pw + x], col, a)
    }
    if L.wide { // the sleeve, with a soft shadow
        let s = L.sleeve, sx = L.sx, sy = L.sy
        for y in Int(sy)..<Int(sy + s + 3 * k) { for x in Int(sx)..<Int(sx + s + 3 * k) {
            let dx = max(0, Double(x) - (sx + s)), dy = max(0, Double(y) - (sy + s))
            if dx > 0 || dy > 0 { blend(x, y, (6, 4, 4), 0.45 * max(0, 1 - hypot(dx, dy) / (3 * k))) }
        }}
        for y in Int(sy)..<Int(sy + s) { for x in Int(sx)..<Int(sx + s) {
            blend(x, y, art.at((Double(x) + 0.5 - sx) / s, (Double(y) + 0.5 - sy) / s))
        }}
    }
    // the plinth: walnut, with a lit edge
    for y in Int(L.py0)..<Int(L.py0 + L.plinthH) { for x in Int(L.px0)..<Int(L.px0 + L.plinthW) {
        let grain = fbm(Double(x) / (50 * k), Double(y) / (4 * k), 21, octaves: 3)
        var col = mix3((70, 42, 26), (104, 66, 40), grain)
        let edge = min(Double(x) - L.px0, L.px0 + L.plinthW - Double(x), Double(y) - L.py0, L.py0 + L.plinthH - Double(y))
        if edge < 1.5 * k { col = mix3(col, (140, 100, 70), 0.4) }
        blend(x, y, col)
    }}
    // the platter's shadow, its rim, and the vinyl with its grooves and the lamp's still sheen
    let R = L.R
    for y in Int(L.cy - R - 4 * k)...Int(L.cy + R + 4 * k) { for x in Int(L.cx - R - 4 * k)...Int(L.cx + R + 4 * k) {
        let dx = Double(x) + 0.5 - L.cx, dy = Double(y) + 0.5 - L.cy, d = hypot(dx, dy)
        let sd = hypot(dx - 1.5 * k, dy - 2 * k)
        if d >= R + 1.5 * k && sd < R + 1.5 * k { blend(x, y, (24, 14, 8), 0.5); continue }
        if d >= R + 1.5 * k { continue }
        if d >= R { blend(x, y, mix3((120, 120, 126), (190, 190, 196), max(0, -dy / R)), min(1, R + 1.5 * k - d)); continue }
        guard d > L.labelR - 1 else { continue }
        let theta = atan2(dy, dx)
        var v = 15 + 2.4 * sin(d / k * 1.25) + 1.6 * noise(d / k * 0.8, 0, 4)
        for gap in [0.84, 0.72, 0.6] where abs(d / R - gap) < 0.006 { v += 10 } // the quiet between songs
        v += pow(max(0, cos(2 * (theta - 2.4))), 10) * 36 * (d / R)
        if d > R * 0.975 { v += 6 }
        blend(x, y, (v, v, v + 3), min(1, R - d + 0.5))
    }}
    backdrop = Backdrop(w: L.w, h: L.h, art: artID, px: px)
    return px
}

// Four colours → the quarter-block glyph and its two colours.
private let quarters: [Unicode.Scalar] = [" ", "▘", "▝", "▀", "▖", "▌", "▞", "▛", "▗", "▚", "▐", "▜", "▄", "▙", "▟", "█"]
private func cell(_ q: [RGB]) -> (Unicode.Scalar, RGB, RGB) {
    var best = (Double.infinity, 0, (0.0, 0.0, 0.0), (0.0, 0.0, 0.0))
    for m in 0..<8 { // each split into two groups, once
        var a = (0.0, 0.0, 0.0), b = (0.0, 0.0, 0.0), na = 0.0, nb = 0.0
        for i in 0..<4 {
            if m & (1 << i) != 0 { a.0 += q[i].0; a.1 += q[i].1; a.2 += q[i].2; na += 1 } else { b.0 += q[i].0; b.1 += q[i].1; b.2 += q[i].2; nb += 1 }
        }
        if na > 0 { a = (a.0 / na, a.1 / na, a.2 / na) }
        if nb > 0 { b = (b.0 / nb, b.1 / nb, b.2 / nb) }
        var err = 0.0
        for i in 0..<4 {
            let c = m & (1 << i) != 0 ? a : b
            err += (q[i].0 - c.0) * (q[i].0 - c.0) + (q[i].1 - c.1) * (q[i].1 - c.1) + (q[i].2 - c.2) * (q[i].2 - c.2)
        }
        if err < best.0 { best = (err, m, a, b) }
        if err < 1 { break }
    }
    return best.1 == 0 ? (" ", best.3, best.3) : (quarters[best.1], best.2, best.3)
}

private func scene(w: Int, h: Int, play: Playback?, at position: Double, deck: Deck, art: Art, artID: Int, live: Bool) -> Canvas {
    var c = Canvas(w, h)
    let L = Layout(w: w, h: h), pw = L.pw, ph = L.ph, k = L.k
    var px = still(L, art: art, artID: artID)
    func blend(_ x: Int, _ y: Int, _ col: RGB, _ a: Double = 1) {
        guard x >= 0, y >= 0, x < pw, y < ph, a > 0 else { return }
        px[y * pw + x] = a >= 1 ? col : mix3(px[y * pw + x], col, a)
    }
    func disc(_ cx: Double, _ cy: Double, _ r: Double, _ col: RGB, _ a: Double = 1) {
        for y in Int(cy - r - 1)...Int(cy + r + 1) { for x in Int(cx - r - 1)...Int(cx + r + 1) {
            let d = hypot(Double(x) + 0.5 - cx, Double(y) + 0.5 - cy)
            if d < r + 0.5 { blend(x, y, col, a * min(1, r + 0.5 - d)) }
        }}
    }
    // the label: the cover, turning with the record, sampled four times a pixel so it stays crisp as it turns
    let lr = L.labelR, ca = cos(-deck.angle), sa = sin(-deck.angle)
    for y in Int(L.cy - lr - 1)...Int(L.cy + lr + 1) { for x in Int(L.cx - lr - 1)...Int(L.cx + lr + 1) {
        let d = hypot(Double(x) + 0.5 - L.cx, Double(y) + 0.5 - L.cy)
        guard d < lr + 0.5 else { continue }
        var sum = (0.0, 0.0, 0.0)
        for (ox, oy) in [(0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75)] {
            let dx = Double(x) + ox - L.cx, dy = Double(y) + oy - L.cy
            let rx = dx * ca - dy * sa, ry = dx * sa + dy * ca
            let col = art.at(0.5 + rx / (2 * lr), 0.5 + ry / (2 * lr))
            sum = (sum.0 + col.0, sum.1 + col.1, sum.2 + col.2)
        }
        var col = (sum.0 / 4, sum.1 / 4, sum.2 / 4)
        if d > lr - k { col = mix3(col, (20, 20, 20), 0.35) }
        blend(x, y, col, min(1, lr + 0.5 - d))
    }}
    disc(L.cx, L.cy, 1.6 * k, (90, 90, 96)); disc(L.cx, L.cy, 1.0 * k, (220, 220, 228)) // the spindle

    // the tonearm: pivot at the top right, needle where the song is
    let pivot = L.pivot
    let D = hypot(L.cx - pivot.0, L.cy - pivot.1), armL = D * 0.92
    let progress = play.map { $0.track.duration > 0 ? min(1, position / $0.track.duration) : 0 } ?? 0
    let groove = L.R * (0.95 - 0.5 * progress)
    let rest = D - armL * 0.35
    let rr = rest + (groove - rest) * deck.arm
    let cosA = max(-1, min(1, (D * D + armL * armL - rr * rr) / (2 * D * armL)))
    let phi = atan2(L.cy - pivot.1, L.cx - pivot.0) - acos(cosA)
    let tip = (pivot.0 + cos(phi) * armL, pivot.1 + sin(phi) * armL)
    func arm(_ off: Double, _ col: RGB, _ a: Double, _ r: Double) {
        let n = Int(armL * 2)
        for i in 0...n {
            let t = Double(i) / Double(n)
            disc(pivot.0 + (tip.0 - pivot.0) * t + off, pivot.1 + (tip.1 - pivot.1) * t + off, r, col, a)
        }
    }
    arm(2 * k + deck.lift * 3 * k, (8, 6, 6), 0.12, 0.8 * k)            // its shadow on the plinth
    arm(0, (150, 152, 160), 1, 0.85 * k)                                   // the tube
    arm(-0.3 * k, (226, 228, 234), 0.8, 0.3 * k)                           // and the light along its top
    // the headshell, the counterweight and the pivot
    let across = (cos(phi + .pi / 2), sin(phi + .pi / 2))
    for t in stride(from: -2.2, through: 2.2, by: 0.5) {
        for s in stride(from: 0.0, through: 3.5, by: 0.5) {
            blend(Int(tip.0 + across.0 * t * k + cos(phi) * s * k), Int(tip.1 + across.1 * t * k + sin(phi) * s * k), (44, 44, 48))
        }
    }
    let back = (pivot.0 - cos(phi) * 5 * k, pivot.1 - sin(phi) * 5 * k)
    disc(back.0, back.1, 2.6 * k, (70, 70, 76)); disc(back.0 - 0.6 * k, back.1 - 0.6 * k, 1.2 * k, (110, 110, 118))
    disc(pivot.0, pivot.1, 3.6 * k, (110, 110, 118)); disc(pivot.0, pivot.1, 1.6 * k, (220, 220, 228))
    // the power light
    disc(L.px0 + 5 * k, L.py0 + L.plinthH - 5 * k, 1.1 * k, play?.playing == true ? (255, 80, 60) : (70, 30, 26))

    // into the terminal: each cell's four quarters, each the average of two fine pixels stacked
    for y in 0..<L.rows { for x in 0..<w {
        var q: [RGB] = []
        for (qx, qy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
            let a = px[(y * 4 + qy * 2) * pw + x * 2 + qx], b = px[(y * 4 + qy * 2 + 1) * pw + x * 2 + qx]
            q.append(((a.0 + b.0) / 2, (a.1 + b.1) / 2, (a.2 + b.2) / 2))
        }
        let (g, fg, bg) = cell(q)
        c.sky(x, y, bg)
        c.put(x, y, g, r: fg.0, g: fg.1, b: fg.2, fallback: xterm(fg, x, y))
    }}
    c.text(Int((L.px0 + 8 * k) / 2), Int((L.py0 + L.plinthH - 5 * k) / 4), "33⅓", 180)

    // ---------------------------------------------------------------- what's playing
    let y0 = L.rows
    if let p = play {
        let title = p.track.title, who = [p.track.artist, p.track.album].filter { !$0.isEmpty }.joined(separator: " — ")
        c.text(3, y0, String(title.prefix(w - 16)), 230)
        if !p.playing { c.text(w - 11, y0, "‖ paused", 245) }
        c.text(3, y0 + 1, String(who.prefix(w - 6)), 180)
        let left = clock(position), right = clock(p.track.duration)
        let barW = max(10, w - 10 - left.count - right.count)
        c.text(3, y0 + 2, left, 245)
        let done = Int(Double(barW) * progress)
        for i in 0..<barW { c.put(5 + left.count + i, y0 + 2, i < done ? "━" : i == done ? "●" : "─", i <= done ? 180 : 239) }
        c.text(7 + left.count + barW, y0 + 2, right, 245)
    } else {
        c.text(3, y0, "nothing playing", 187)
        c.text(3, y0 + 1, "play something in Music or Spotify and the needle will drop", 242)
    }
    if live { c.text(w - 9, h - 1, "q quit", 239) }
    return c
}

@main struct Vinyl {
    static let usage = """
    vinyl: what's playing, as a record turning on a turntable.

      vinyl            Watch it play (q quit). Follows Spotify or Apple Music.
      vinyl --line     One line: ♪ title — artist  1:23 / 3:45
      vinyl --demo     A made-up record, for trying it out
      vinyl --once     Print once and exit
    """

    static func main() {
        Console.setup()
        var args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") || args.contains("-h") { print(usage); return }
        let demo = args.contains("--demo"), once = args.contains("--once"), line = args.contains("--line")
        var at: Double?
        if let i = args.firstIndex(of: "--at"), i + 1 < args.count { at = Double(args[i + 1]); args.removeSubrange(i...i + 1) }
        args.removeAll { $0 == "--demo" || $0 == "--once" || $0 == "--line" }
        guard args.isEmpty else { fail(usage) }

        let uptime0 = ProcessInfo.processInfo.systemUptime
        let demoTrack = Playback(track: Track(title: "Paper Lanterns", artist: "Yuzu Fields", album: "Night Market", duration: 214),
                                 position: at ?? 61, playing: true, at: uptime0, app: "demo")
        // Closures, not local functions, so the polling thread may call them.
        let poll: @Sendable () -> Playback? = { demo ? demoTrack : NowPlaying.poll() }
        var play = poll()
        if line {
            guard let p = play else { print("♪ nothing playing"); return }
            print("♪ \(p.track.title) — \(p.track.artist)  \(clock(p.position)) / \(clock(p.track.duration))\(p.playing ? "" : "  (paused)")")
            return
        }
        let cover: @Sendable (Playback?) -> Art = { p in
            guard let p else { return Art.painted(seed: 3) }
            if demo { return Art.painted(seed: 0) }
            var seed = 0
            for b in p.track.key.utf8 { seed = (seed &* 31 &+ Int(b)) & 0xFFFF }
            return Art.fetch(for: p) ?? Art.painted(seed: seed)
        }
        var art = cover(play), artID = 1
        let env = ProcessInfo.processInfo.environment
        let tty = Console.stdoutIsTTY
        let color = env["NO_COLOR"] == nil && (tty || env["FORCE_COLOR"] != nil)
        if once || !tty || !Console.stdinIsTTY {
            var (w, h) = tty ? terminalSize() : (100, 30)
            if let c = env["COLUMNS"].flatMap(Int.init), let l = env["LINES"].flatMap(Int.init) { (w, h) = (c, l) }
            let on = play != nil
            let deck = Deck(angle: 0.6, spin: on ? 1 : 0, arm: on ? 1 : 0, lift: on && play!.playing ? 0 : 1)
            print(scene(w: w, h: h - 1, play: play, at: play?.position ?? 0, deck: deck, art: art, artID: artID, live: false).render(color: color))
            return
        }

        Console.onQuit { _ in quitFlag = 1 }
        let terminal = Terminal()
        terminal.open()
        defer { terminal.close() }
        let lock = NSLock()
        var fresh: Playback?? = nil, freshArt: Art? = nil
        let poller = Thread { // ask the player once a second, and fetch a cover when the album changes
            var lastKey = play?.track.key
            while quitFlag == 0 {
                for _ in 0..<10 where quitFlag == 0 { Console.sleep(100_000) }
                let p = poll()
                var a: Art? = nil
                if p?.track.key != lastKey { a = cover(p); lastKey = p?.track.key }
                lock.lock(); fresh = .some(p); if let a { freshArt = a }; lock.unlock()
            }
        }
        poller.start()
        var deck = Deck(), size = (0, 0), last = ProcessInfo.processInfo.systemUptime
        while quitFlag == 0 {
            let now = ProcessInfo.processInfo.systemUptime, dt = min(0.2, now - last)
            last = now
            for key in terminal.keys() where key == 113 || key == 81 || key == 3 { quitFlag = 1 }
            lock.lock()
            if let f = fresh { play = f; fresh = nil }
            if let a = freshArt { art = a; artID += 1; freshArt = nil }
            lock.unlock()
            let playing = play?.playing == true
            // the platter spins up and runs down; the arm swings over, then lowers into the groove
            deck.spin += ((playing ? 1 : 0) - deck.spin) * min(1, dt * (playing ? 1.6 : 0.9))
            deck.angle += dt * deck.spin * 2 * .pi * (100.0 / 3 / 60) // 33⅓ turns a minute
            let armTarget = play != nil ? 1.0 : 0.0
            if deck.lift > 0.95 || armTarget == 1 { deck.arm += (armTarget - deck.arm) * min(1, dt * 1.5) }
            let liftTarget = playing && abs(deck.arm - 1) < 0.02 ? 0.0 : 1.0
            deck.lift += (liftTarget - deck.lift) * min(1, dt * 2.5)
            let s = terminalSize()
            let clear = s != size ? "\u{1b}[2J" : ""
            size = s
            let pos = play?.now(now) ?? 0
            write(clear + "\u{1b}[H" + scene(w: s.0, h: s.1, play: play, at: pos, deck: deck, art: art, artID: artID, live: true).render(color: color))
            Console.sleep(50_000)
        }
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("vinyl: \(message)\n".utf8))
        exit(1)
    }
}
