import Foundation

typealias RGB = (Double, Double, Double)

private func clock(_ s: Double) -> String { let t = Int(max(0, s)); return "\(t / 60):" + String(format: "%02d", t % 60) }

struct Deck {
    var angle = 0.0      // the record's turn, radians
    var spin = 0.0       // 0 stopped … 1 at speed (it takes a moment to get going, and to stop)
    var arm = 0.0        // 0 parked … 1 on the record
    var lift = 1.0       // 1 raised … 0 down in the groove
}

private func scene(w: Int, h: Int, play: Playback?, at position: Double, deck: Deck, art: Art, live: Bool) -> Canvas {
    var c = Canvas(w, h)
    let rows = h - 5, pw = w, ph = rows * 2
    var px = [RGB](repeating: (16, 14, 14), count: pw * ph)
    func blend(_ x: Int, _ y: Int, _ col: RGB, _ a: Double = 1) {
        guard x >= 0, y >= 0, x < pw, y < ph, a > 0 else { return }
        px[y * pw + x] = a >= 1 ? col : mix3(px[y * pw + x], col, a)
    }
    // the room: a dim wall and the warm edge of a lamp
    for y in 0..<ph { for x in 0..<pw {
        let glow = max(0, 1 - hypot(Double(x) / Double(pw) - 0.15, Double(y) / Double(ph) - 0.1) * 1.4)
        px[y * pw + x] = mix3((18, 16, 18), (54, 40, 30), glow * 0.8)
    }}

    // layout: the sleeve on the left when there's room, the turntable beside it
    let plinthH = Double(ph) - 6, plinthW = min(Double(pw) - 4, plinthH * 1.3)
    let wide = Double(pw) > plinthW + plinthH * 0.75 + 10
    let px0 = wide ? Double(pw) - plinthW - 3 : (Double(pw) - plinthW) / 2, py0 = 3.0

    if wide { // the sleeve, leaning against the wall
        let s = min(plinthH * 0.78, px0 - 8), sx = (px0 - s) / 2, sy = py0 + (plinthH - s) / 2
        for y in Int(sy + 2)..<Int(sy + s + 3) { for x in Int(sx + 3)..<Int(sx + s + 3) { blend(x, y, (6, 4, 4), 0.5) } }
        for y in Int(sy)..<Int(sy + s) { for x in Int(sx)..<Int(sx + s) {
            var col = art.at((Double(x) - sx) / s, (Double(y) - sy) / s)
            blend(x, y, col)
        }}
    }
    // the plinth: walnut with a soft edge
    for y in Int(py0)..<Int(py0 + plinthH) { for x in Int(px0)..<Int(px0 + plinthW) {
        let grain = fbm(Double(x) / 50, Double(y) / 4, 21, octaves: 3)
        var col = mix3((70, 42, 26), (104, 66, 40), grain)
        let edge = min(Double(x) - px0, px0 + plinthW - Double(x), Double(y) - py0, py0 + plinthH - Double(y))
        if edge < 1.5 { col = mix3(col, (140, 100, 70), 0.4) }
        blend(x, y, col)
    }}
    // the platter and record
    let R = plinthH * 0.43, cx = px0 + plinthH * 0.5 + 2, cy = py0 + plinthH / 2
    let labelR = R * 0.34
    for y in Int(cy - R - 2)...Int(cy + R + 2) { for x in Int(cx - R - 2)...Int(cx + R + 2) {
        let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy, d = hypot(dx, dy)
        if d < R + 1.5 && d >= R { blend(x, y, (150, 150, 156)); continue } // the platter's rim
        guard d < R else { continue }
        let theta = atan2(dy, dx)
        if d > labelR { // vinyl: fine grooves, a few gaps between songs, and a still sheen from the lamp
            var v = 15 + 2.2 * sin(d * 1.25) + 1.5 * noise(d * 0.8, 0, 4)
            for gap in [0.82, 0.68, 0.55] where abs(d / R - gap) < 0.008 { v += 10 }
            let sheen = pow(max(0, cos(2 * (theta - 2.4))), 10) * 34 * (d / R)
            v += sheen
            if d > R * 0.97 { v += 6 } // the lip
            blend(x, y, (v, v, v + 3))
        } else { // the label: the cover, turning with the record
            let a = theta - deck.angle
            var col = art.at(0.5 + d / labelR * 0.5 * cos(a), 0.5 + d / labelR * 0.5 * sin(a))
            if d > labelR - 1 { col = mix3(col, (20, 20, 20), 0.4) }
            blend(x, y, col)
        }
    }}
    for y in Int(cy - 2)...Int(cy + 2) { for x in Int(cx - 2)...Int(cx + 2) where hypot(Double(x) + 0.5 - cx, Double(y) + 0.5 - cy) < 1.4 { blend(x, y, (210, 210, 216)) } } // spindle

    // the tonearm: pivot at the top right, needle where the song is
    let pivot = (px0 + plinthW - plinthH * 0.18, py0 + plinthH * 0.2)
    let D = hypot(cx - pivot.0, cy - pivot.1), L = D * 0.92
    let progress = play.map { $0.track.duration > 0 ? min(1, position / $0.track.duration) : 0 } ?? 0
    let groove = R * (0.95 - 0.55 * progress)          // from the outer edge in toward the label
    let rest = D - L * 0.35                             // parked: off the record to the right
    let rr = rest + (groove - rest) * deck.arm
    let cosA = max(-1, min(1, (D * D + L * L - rr * rr) / (2 * D * L)))
    let phi = atan2(cy - pivot.1, cx - pivot.0) - acos(cosA)
    let tip = (pivot.0 + cos(phi) * L, pivot.1 + sin(phi) * L)
    let shadowOff = 2 + deck.lift * 3
    func armLine(_ off: Double, _ col: RGB, _ a: Double) {
        let n = Int(L) + 1
        for i in 0...n {
            let t = Double(i) / Double(n)
            let x = pivot.0 + (tip.0 - pivot.0) * t + off, y = pivot.1 + (tip.1 - pivot.1) * t + off
            blend(Int(x), Int(y), col, a); blend(Int(x + 0.5), Int(y + 0.5), col, a)
        }
    }
    armLine(shadowOff, (8, 6, 6), 0.28)
    armLine(0, (196, 198, 204), 1)
    // the headshell, the counterweight and the pivot base
    for k in -2...2 { blend(Int(tip.0 + cos(phi + .pi / 2) * Double(k) * 0.6), Int(tip.1 + sin(phi + .pi / 2) * Double(k) * 0.6), (40, 40, 44)) }
    let back = (pivot.0 - cos(phi) * 4.5, pivot.1 - sin(phi) * 4.5)
    for y in Int(back.1 - 3)...Int(back.1 + 3) { for x in Int(back.0 - 3)...Int(back.0 + 3) where hypot(Double(x) + 0.5 - back.0, Double(y) + 0.5 - back.1) < 2.4 { blend(x, y, (60, 60, 66)) } }
    for y in Int(pivot.1 - 4)...Int(pivot.1 + 4) { for x in Int(pivot.0 - 4)...Int(pivot.0 + 4) {
        let d = hypot(Double(x) + 0.5 - pivot.0, Double(y) + 0.5 - pivot.1)
        if d < 3.6 { blend(x, y, d < 1.5 ? (220, 220, 226) : (120, 120, 128)) }
    }}
    // the power light, and the speed
    let lightOn = play?.playing == true
    for k in 0..<2 { blend(Int(px0 + 4) + k, Int(py0 + plinthH - 5), lightOn ? (255, 80, 60) : (70, 30, 26)) }

    for y in 0..<rows { for x in 0..<w {
        let top = px[(y * 2) * pw + x], bottom = px[(y * 2 + 1) * pw + x]
        c.sky(x, y, bottom)
        c.put(x, y, "▀", r: top.0, g: top.1, b: top.2, fallback: xterm(top, x, y * 2))
    }}
    c.text(Int(px0) + 7, Int((py0 + plinthH - 6) / 2), "33⅓", 180)

    // ---------------------------------------------------------------- what's playing
    let y0 = rows + 1
    if let p = play {
        let title = p.track.title, who = [p.track.artist, p.track.album].filter { !$0.isEmpty }.joined(separator: " — ")
        c.text(3, y0, String(title.prefix(w - 6)), 230)
        c.text(3, y0 + 1, String(who.prefix(w - 6)), 180)
        let left = clock(position), right = clock(p.track.duration)
        let barW = max(10, w - 10 - left.count - right.count)
        c.text(3, y0 + 3, left, 245)
        let done = Int(Double(barW) * progress)
        for i in 0..<barW { c.put(5 + left.count + i, y0 + 3, i < done ? "━" : i == done ? "●" : "─", i <= done ? 180 : 239) }
        c.text(7 + left.count + barW, y0 + 3, right, 245)
        if !p.playing { c.text(w - 12, y0, "‖ paused", 245) }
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
        func poll() -> Playback? { demo ? demoTrack : NowPlaying.poll() }
        var play = poll()
        if line {
            guard let p = play else { print("♪ nothing playing"); return }
            print("♪ \(p.track.title) — \(p.track.artist)  \(clock(p.position)) / \(clock(p.track.duration))\(p.playing ? "" : "  (paused)")")
            return
        }
        func cover(_ p: Playback?) -> Art {
            guard let p else { return Art.painted(seed: 3) }
            if demo { return Art.painted(seed: 0) }
            var seed = 0
            for b in p.track.key.utf8 { seed = (seed &* 31 &+ Int(b)) & 0xFFFF }
            return Art.fetch(for: p) ?? Art.painted(seed: seed)
        }
        var art = cover(play)
        let env = ProcessInfo.processInfo.environment
        let tty = isatty(STDOUT_FILENO) == 1
        let color = env["NO_COLOR"] == nil && (tty || env["FORCE_COLOR"] != nil)
        if once || !tty || isatty(STDIN_FILENO) != 1 {
            var (w, h) = tty ? terminalSize() : (100, 30)
            if let c = env["COLUMNS"].flatMap(Int.init), let l = env["LINES"].flatMap(Int.init) { (w, h) = (c, l) }
            let on = play != nil
            let deck = Deck(angle: 0.6, spin: on ? 1 : 0, arm: on ? 1 : 0, lift: on && play!.playing ? 0 : 1)
            print(scene(w: w, h: h - 1, play: play, at: play?.position ?? 0, deck: deck, art: art, live: false).render(color: color))
            return
        }

        signal(SIGINT) { _ in quitFlag = 1 }
        signal(SIGTERM) { _ in quitFlag = 1 }
        signal(SIGHUP) { _ in quitFlag = 1 }
        let terminal = Terminal()
        terminal.open()
        defer { terminal.close() }
        let lock = NSLock()
        var fresh: Playback?? = nil, freshArt: Art? = nil
        let poller = Thread { // ask the player once a second, and fetch a cover when the album changes
            var lastKey = play?.track.key
            while quitFlag == 0 {
                for _ in 0..<10 where quitFlag == 0 { usleep(100_000) }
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
            if let a = freshArt { art = a; freshArt = nil }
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
            write(clear + "\u{1b}[H" + scene(w: s.0, h: s.1, play: play, at: pos, deck: deck, art: art, live: true).render(color: color))
            usleep(50_000)
        }
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("vinyl: \(message)\n".utf8))
        exit(1)
    }
}
