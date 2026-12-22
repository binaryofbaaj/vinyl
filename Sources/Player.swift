#if canImport(AppKit)
import AppKit
import ImageIO
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Track: Equatable {
    var title: String, artist: String, album: String, duration: Double
    var key: String { "\(artist)\u{1}\(album)" }
}

struct Playback {
    var track: Track, position: Double, playing: Bool, at: Double, app: String
    // where the song is now, counting on from the last time we asked
    func now(_ uptime: Double) -> Double { playing ? min(track.duration, position + (uptime - at)) : position }
}

#if os(macOS)
// Asks Spotify or Apple Music (only if one is running) what's playing. macOS asks once for permission.
enum NowPlaying {
    private static let apps = [("com.spotify.client", "Spotify", 1000.0), ("com.apple.Music", "Music", 1.0)]

    static func poll() -> Playback? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var paused: Playback?
        for (bundle, name, durationScale) in apps where running.contains(bundle) {
            let script = """
            tell application "\(name)"
                if player state is stopped then return ""
                set t to current track
                return (player state as text) & tab & (name of t) & tab & (artist of t) & tab & (album of t) & tab & ((duration of t) as text) & tab & (player position as text)
            end tell
            """
            guard let out = osascript(script) else { continue }
            let f = out.components(separatedBy: "\t")
            guard f.count == 6 else { continue }
            func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0 }
            let p = Playback(track: Track(title: f[1], artist: f[2], album: f[3], duration: number(f[4]) / durationScale),
                             position: number(f[5]), playing: f[0].hasPrefix("playing"), at: ProcessInfo.processInfo.systemUptime, app: name)
            if p.playing { return p }
            paused = paused ?? p
        }
        return paused
    }

    static func osascript(_ script: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
        return text.isEmpty ? nil : text
    }
}
#else
// Asks Windows what's playing (see WindowsMedia.swift).
enum NowPlaying {
    static func poll() -> Playback? {
        guard let n = WindowsMedia.now() else { return nil }
        let app = n.app.localizedCaseInsensitiveContains("spotify") ? "Spotify" : "Windows"
        return Playback(track: Track(title: n.title, artist: n.artist, album: n.album, duration: n.duration),
                        position: n.position, playing: n.playing, at: n.at, app: app)
    }
}
#endif

// ---------------------------------------------------------------- album art

// A small square image, as rows of RGB.
struct Art {
    let size: Int
    var px: [(Double, Double, Double)]
    func at(_ u: Double, _ v: Double) -> (Double, Double, Double) { // u, v in 0…1, blended between pixels
        let fx = max(0, min(Double(size - 1), u * Double(size) - 0.5)), fy = max(0, min(Double(size - 1), v * Double(size) - 0.5))
        let x0 = Int(fx), y0 = Int(fy), x1 = min(size - 1, x0 + 1), y1 = min(size - 1, y0 + 1)
        let tx = fx - Double(x0), ty = fy - Double(y0)
        let a = px[y0 * size + x0], b = px[y0 * size + x1], c = px[y1 * size + x0], d = px[y1 * size + x1]
        func lerp(_ p: Double, _ q: Double, _ r: Double, _ s: Double) -> Double { (p * (1 - tx) + q * tx) * (1 - ty) + (r * (1 - tx) + s * tx) * ty }
        return (lerp(a.0, b.0, c.0, d.0), lerp(a.1, b.1, c.1, d.1), lerp(a.2, b.2, c.2, d.2))
    }

    #if canImport(ImageIO)
    static func decode(_ data: Data, size: Int = 320) -> Art? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(data: &bytes, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: size, height: size))
        var px: [(Double, Double, Double)] = []
        px.reserveCapacity(size * size)
        for i in 0..<(size * size) { px.append((Double(bytes[i * 4]), Double(bytes[i * 4 + 1]), Double(bytes[i * 4 + 2]))) }
        return Art(size: size, px: px)
    }
    #else
    static func decode(_ data: Data, size: Int = 320) -> Art? {
        guard let picture = WindowsMedia.pixels(data) else { return nil }
        let n = picture.size, rgb = picture.rgb
        var px: [(Double, Double, Double)] = []
        px.reserveCapacity(n * n)
        for i in 0..<(n * n) { px.append((Double(rgb[i * 3]), Double(rgb[i * 3 + 1]), Double(rgb[i * 3 + 2]))) }
        return Art(size: n, px: px)
    }
    #endif

    private static var cache: URL { Console.cacheDirectory("vinyl") }

    // The cover of what's playing: from Music, straight out of the library; from Spotify, its cover image link.
    static func fetch(for p: Playback) -> Art? {
        var name = 5381
        for b in p.track.key.utf8 { name = (name &* 33 &+ Int(b)) & 0xFFFFFFF }
        let file = cache.appendingPathComponent("\(name).img")
        if let data = try? Data(contentsOf: file), let art = decode(data) { return art }
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        #if !os(macOS)
        // Windows hands over the cover itself, for any app.
        return WindowsMedia.saveThumbnail(to: file, size: 320) ? (try? Data(contentsOf: file)).flatMap { decode($0) } : nil
        #else
        if p.app == "Music" {
            let script = """
            tell application "Music"
                if (count of artworks of current track) is 0 then return ""
                set d to raw data of artwork 1 of current track
            end tell
            set f to open for access (POSIX file "\(file.path)") with write permission
            set eof f to 0
            write d to f
            close access f
            return "ok"
            """
            if NowPlaying.osascript(script) == "ok", let data = try? Data(contentsOf: file) { return decode(data) }
            return nil
        }
        guard let link = NowPlaying.osascript("tell application \"Spotify\" to return artwork url of current track"),
              let url = URL(string: link), url.scheme == "https" else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("vinyl", forHTTPHeaderField: "User-Agent")
        var result: Data?
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            if (resp as? HTTPURLResponse)?.statusCode == 200 { result = data }
            done.signal()
        }.resume()
        _ = done.wait(timeout: .now() + 12)
        guard let data = result, let art = decode(data) else { return nil }
        try? data.write(to: file)
        return art
        #endif
    }

    // A cover for the demo, and for songs that have none: a sun setting over layered hills.
    static func painted(seed: Int) -> Art {
        let size = 240
        var px: [(Double, Double, Double)] = []
        let hue = Double(seed % 5)
        let skyTop: (Double, Double, Double) = [(244, 170, 120), (120, 150, 210), (230, 140, 160), (150, 200, 180), (240, 200, 120)][Int(hue)]
        for y in 0..<size { for x in 0..<size {
            let u = Double(x) / Double(size), v = Double(y) / Double(size)
            var c = mix3(skyTop, (250, 230, 200), v * 1.2)
            if hypot(u - 0.62, v - 0.42) < 0.16 { c = (250, 244, 228) }
            for (k, base) in [(0.55, 0.0), (0.66, 1.0), (0.78, 2.0)] {
                let ridge = k + 0.06 * sin(u * 9 + base * 2 + Double(seed)) + 0.03 * sin(u * 23 + base)
                if v > ridge { c = mix3((60, 50, 80), (30, 30, 46), base / 2) }
            }
            px.append(c)
        }}
        return Art(size: size, px: px)
    }
}
