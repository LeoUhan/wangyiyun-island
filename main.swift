import SwiftUI
import AppKit

@main
struct LyricsIslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene { Settings { EmptyView() } }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: NSPanel!
    var statusItem: NSStatusItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let view = IslandView()
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 250), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true; panel.level = .statusBar; panel.backgroundColor = .clear
        panel.isMovableByWindowBackground = true; panel.delegate = self
        panel.isOpaque = false; panel.hasShadow = true; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: view.frame(maxHeight: .infinity, alignment: .top))
        if UserDefaults.standard.object(forKey: "islandX") != nil {
            panel.setFrameOrigin(NSPoint(x: UserDefaults.standard.double(forKey: "islandX"),
                                         y: UserDefaults.standard.double(forKey: "islandY")))
        } else if let screen = NSScreen.main {
            panel.setFrameOrigin(NSPoint(x: screen.frame.midX - 270, y: screen.frame.maxY - 278))
        }
        panel.orderFrontRegardless()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        item.button?.title = "♫"
        let menu = NSMenu(); menu.addItem(withTitle: "显示/隐藏歌词", action: #selector(toggle), keyEquivalent: "l").target = self
        menu.addItem(.separator()); menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q").target = self
        item.menu = menu
    }
    func windowDidMove(_ notification: Notification) {
        UserDefaults.standard.set(panel.frame.origin.x, forKey: "islandX")
        UserDefaults.standard.set(panel.frame.origin.y, forKey: "islandY")
    }
    @objc func toggle() { panel.isVisible ? panel.orderOut(nil) : panel.orderFrontRegardless() }
    @objc func quit() { NSApp.terminate(nil) }
}

struct LyricLine: Identifiable { let id = UUID(); let time: Double; let text: String }

enum IslandTheme: Int, CaseIterable, Identifiable {
    case midnight, aurora, ocean, sunset, neon
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .midnight: "夜幕"
        case .aurora: "极光"
        case .ocean: "深海"
        case .sunset: "日落"
        case .neon: "霓虹"
        }
    }
    var colors: [Color] {
        switch self {
        case .midnight: [Color(red: 0.08, green: 0.09, blue: 0.16), Color(red: 0.23, green: 0.24, blue: 0.38), .black]
        case .aurora: [Color(red: 0.08, green: 0.46, blue: 0.37), Color(red: 0.27, green: 0.25, blue: 0.62), Color(red: 0.02, green: 0.09, blue: 0.16)]
        case .ocean: [Color(red: 0.03, green: 0.42, blue: 0.61), Color(red: 0.04, green: 0.19, blue: 0.46), Color(red: 0.01, green: 0.08, blue: 0.17)]
        case .sunset: [Color(red: 0.95, green: 0.31, blue: 0.24), Color(red: 0.55, green: 0.19, blue: 0.48), Color(red: 0.16, green: 0.06, blue: 0.17)]
        case .neon: [Color(red: 0.95, green: 0.13, blue: 0.56), Color(red: 0.20, green: 0.53, blue: 0.89), Color(red: 0.10, green: 0.05, blue: 0.20)]
        }
    }
}

struct IslandBackground: View {
    let theme: IslandTheme
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geometry in
                ZStack {
                    LinearGradient(colors: [theme.colors[2], theme.colors[1].opacity(0.75), theme.colors[2]], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Circle()
                        .fill(theme.colors[0].opacity(0.70))
                        .frame(width: 260, height: 260)
                        .blur(radius: 55)
                        .position(x: geometry.size.width * (0.26 + 0.12 * sin(time * 0.45)), y: geometry.size.height * (0.35 + 0.22 * cos(time * 0.33)))
                    Circle()
                        .fill(theme.colors[1].opacity(0.72))
                        .frame(width: 250, height: 250)
                        .blur(radius: 60)
                        .position(x: geometry.size.width * (0.76 + 0.10 * cos(time * 0.38)), y: geometry.size.height * (0.65 + 0.17 * sin(time * 0.42)))
                    Color.black.opacity(0.26)
                }
                .clipped()
            }
        }
        .allowsHitTesting(false)
    }
}

@MainActor final class LyricsModel: ObservableObject {
    @Published var title = "粘贴歌词开始使用"
    @Published var artist = "网易云音乐 · 灵动歌词"
    @Published var lines: [LyricLine] = []
    @Published var translations: [LyricLine] = []
    @Published var elapsed: Double = 0
    @Published var duration: Double = 0
    @Published var artworkURL: URL?
    @Published var isPlaying = false
    @Published var editing = false
    private var timer: Timer?
    private var pollTimer: Timer?
    private var lastKey = ""
    private var playing = false
    private var lastSample = Date()
    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.poll() } }
        poll()
    }
    var currentIndex: Int { lines.lastIndex(where: { $0.time <= elapsed }) ?? 0 }
    var current: String { lines.indices.contains(currentIndex) ? lines[currentIndex].text : "等待歌词…" }
    var previous: String { currentIndex > 0 && lines.indices.contains(currentIndex - 1) ? lines[currentIndex - 1].text : "" }
    var next: String { lines.indices.contains(currentIndex + 1) ? lines[currentIndex + 1].text : "" }
    var currentTranslation: String {
        guard lines.indices.contains(currentIndex), !translations.isEmpty else { return "" }
        let time = lines[currentIndex].time
        guard let match = translations.min(by: { abs($0.time - time) < abs($1.time - time) }),
              abs(match.time - time) < 1.5 else { return "" }
        return match.text
    }
    func tick() { if playing && !lines.isEmpty { elapsed += 0.25 } }
    func poll() {
        let script = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("nowplaying.jxa")
        let task = Process(); task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-l", "JavaScript", script.path]
        let pipe = Pipe(); task.standardOutput = pipe; task.standardError = FileHandle.nullDevice
        DispatchQueue.global(qos: .utility).async {
            do {
                try task.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile(); task.waitUntilExit()
                guard let info = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      info["Bundle"] as? String == "com.netease.163music",
                      let name = info["Title"] as? String, let singer = info["Artist"] as? String else { return }
                let sampledPosition = info["ElapsedTime"] as? Double ?? 0
                let duration = info["Duration"] as? Double ?? 0
                let active = info["isPlaying"] as? Bool ?? false
                let rate = info["PlaybackRate"] as? Double ?? (active ? 1 : 0)
                let timestamp = info["Timestamp"] as? Double ?? Date().timeIntervalSince1970
                let delta = active ? max(0, Date().timeIntervalSince1970 - timestamp) * max(0, rate) : 0
                let position = duration > 0 ? min(duration, sampledPosition + delta) : sampledPosition + delta
                Task { @MainActor in
                    let key = singer + "|" + name
                    self.title = name; self.artist = singer
                    self.elapsed = position; self.duration = duration; self.isPlaying = active
                    self.playing = active; self.lastSample = Date()
                    if key != self.lastKey { self.lastKey = key; self.lines = []; self.translations = []; self.artworkURL = nil; self.fetchNetease(name: name, artist: singer); self.fetchLyrics(name: name, artist: singer, duration: duration) }
                }
            } catch { }
        }
    }
    func fetchLyrics(name: String, artist: String, duration: Double) {
        var parts = URLComponents(string: "https://lrclib.net/api/get")!
        parts.queryItems = [URLQueryItem(name: "track_name", value: name), URLQueryItem(name: "artist_name", value: artist), URLQueryItem(name: "duration", value: String(Int(duration.rounded())))]
        guard let url = parts.url else { return }
        var request = URLRequest(url: url); request.setValue("LyricsIsland/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let lrc = object["syncedLyrics"] as? String, !lrc.isEmpty else {
                return
            }
            Task { @MainActor in if self.lastKey == artist + "|" + name && self.translations.isEmpty { self.load(lrc); self.title = name; self.artist = artist } }
        }.resume()
    }
    func fetchNetease(name: String, artist: String) {
        let path = NSHomeDirectory() + "/Library/Containers/com.netease.163music/Data/Documents/storage/file_storage/webdata/file/playingList"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let archive = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let objects = archive["$objects"] as? [Any], objects.count > 1,
              let json = objects[1] as? String,
              let listData = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: listData) as? [String: Any],
              let list = root["list"] as? [[String: Any]],
              let match = list.first(where: { ($0["track"] as? [String: Any])?["name"] as? String == name }),
              let id = match["id"] as? String,
              let url = URL(string: "https://music.163.com/api/song/lyric?id=\(id)&lv=1&tv=1") else { return }
        if let track = match["track"] as? [String: Any], let album = track["album"] as? [String: Any],
           let artwork = album["picUrl"] as? String { artworkURL = URL(string: artwork.replacingOccurrences(of: "http://", with: "https://")) }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let original = (root["lrc"] as? [String: Any])?["lyric"] as? String
            let translated = (root["tlyric"] as? [String: Any])?["lyric"] as? String
            Task { @MainActor in
                guard self.lastKey == artist + "|" + name else { return }
                if let original, !original.isEmpty { self.load(original) }
                if let translated { self.translations = self.parseLines(translated) }
                self.title = name; self.artist = artist
            }
        }.resume()
    }
    func parseLines(_ raw: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]([^\r\n]*)"#)
        let ns = raw as NSString
        let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        return matches.compactMap { m in
            guard m.numberOfRanges >= 5 else { return nil }
            let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let sec = Double(ns.substring(with: m.range(at: 2))) ?? 0
            let fraction = m.range(at: 3).location == NSNotFound ? 0 : (Double("0." + ns.substring(with: m.range(at: 3))) ?? 0)
            let text = ns.substring(with: m.range(at: 4)).trimmingCharacters(in: .whitespaces)
            return LyricLine(time: min * 60 + sec + fraction, text: text)
        }.sorted { $0.time < $1.time }
    }
    func load(_ raw: String) {
        lines = parseLines(raw)
        if !lines.isEmpty { elapsed = 0; title = "已载入 \(lines.count) 行歌词"; editing = false }
    }
    func command(_ number: Int) {
        guard [2, 4, 5].contains(number) else { return }
        let source = "ObjC.import('Foundation'); const b=$.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/'); b.load; const c=$.NSClassFromString('MRNowPlayingController').localRouteController; c.sendCommandOptionsCompletion(\(number), $.NSDictionary.alloc.init, null);"
        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process(); task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            task.arguments = ["-l", "JavaScript", "-e", source]
            task.standardOutput = FileHandle.nullDevice; task.standardError = FileHandle.nullDevice
            try? task.run(); task.waitUntilExit()
        }
    }
}

struct IslandView: View {
    @StateObject private var model = LyricsModel()
    @AppStorage("islandTheme") private var themeIndex = 0
    @AppStorage("islandLayout") private var layoutIndex = 0
    @State private var expanded = false
    @State private var lyricText = ""
    private var theme: IslandTheme { IslandTheme(rawValue: themeIndex) ?? .midnight }
    private func clock(_ value: Double) -> String {
        let seconds = max(0, Int(value))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
    private var deluxe: some View {
        HStack(alignment: .top, spacing: 14) {
            AsyncImage(url: model.artworkURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ZStack { theme.colors[1]; Image(systemName: "music.note").font(.system(size: 36)) }
            }
            .frame(width: 110, height: 110).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 7) {
                Text(model.title).font(.system(size: 15, weight: .bold)).lineLimit(2)
                Text(model.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                Spacer(minLength: 2)
                GeometryReader { geometry in
                    Capsule().fill(.white.opacity(0.20)).overlay(alignment: .leading) {
                        Capsule().fill(.white).frame(width: geometry.size.width * min(1, model.elapsed / max(1, model.duration)))
                    }
                }.frame(height: 3)
                HStack { Text(clock(model.elapsed)); Spacer(); Text(clock(model.duration)) }
                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
                HStack(spacing: 18) {
                    Button { model.command(5) } label: { Image(systemName: "backward.fill") }
                    Button { model.command(2) } label: { Image(systemName: model.isPlaying ? "pause.fill" : "play.fill") }
                    Button { model.command(4) } label: { Image(systemName: "forward.fill") }
                }.buttonStyle(.plain).font(.system(size: 15))
            }.frame(width: 175, height: 110)
            VStack(alignment: .leading, spacing: 10) {
                Text(model.previous).foregroundStyle(.white.opacity(0.42))
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.current).fontWeight(.bold)
                    if !model.currentTranslation.isEmpty {
                        Text(model.currentTranslation).font(.system(size: 10)).foregroundStyle(.white.opacity(0.75))
                    }
                }
                Text(model.next).foregroundStyle(.white.opacity(0.55))
            }.font(.system(size: 12)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 15).padding(.bottom, 17)
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "music.note").foregroundStyle(theme.colors[0])
                VStack(alignment: .leading, spacing: 3) {
                    Text(expanded ? model.title : model.current).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    if !expanded && !model.currentTranslation.isEmpty {
                        Text(model.currentTranslation).font(.system(size: 10)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                    } else if expanded {
                        Text(model.artist).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Menu {
                    Button("简洁版", systemImage: layoutIndex == 0 ? "checkmark" : "rectangle") { layoutIndex = 0 }
                    Button("豪华版", systemImage: layoutIndex == 1 ? "checkmark" : "rectangle.split.2x1") { layoutIndex = 1; model.editing = false }
                } label: { Image(systemName: "square.on.square") }
                .menuStyle(.borderlessButton).frame(width: 24).help("显示模式")
                Menu {
                    ForEach(IslandTheme.allCases) { option in
                        Button(option.name, systemImage: option == theme ? "checkmark" : "circle.fill") { themeIndex = option.rawValue }
                    }
                } label: { Image(systemName: "paintpalette") }
                .menuStyle(.borderlessButton)
                .frame(width: 24)
                .help("背景效果")
                if layoutIndex == 0 { Button { expanded.toggle() } label: { Image(systemName: expanded ? "chevron.up" : "chevron.down") }.buttonStyle(.plain) }
                Button { model.editing.toggle(); expanded = true } label: { Image(systemName: "text.badge.plus") }.buttonStyle(.plain).help("粘贴 LRC 歌词")
                Button { NSApp.terminate(nil) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .help("退出歌词岛")
            }.padding(.horizontal, 18).frame(height: 58)
            if layoutIndex == 1 && !model.editing { deluxe }
            if layoutIndex == 0 && expanded && !model.editing {
                VStack(spacing: 8) {
                    if !model.previous.isEmpty { Text(model.previous).foregroundStyle(.white.opacity(0.38)) }
                    VStack(spacing: 3) {
                        Text(model.current).fontWeight(.bold).foregroundStyle(.white)
                        if !model.currentTranslation.isEmpty {
                            Text(model.currentTranslation).font(.system(size: 10)).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    if !model.next.isEmpty { Text(model.next).foregroundStyle(.white.opacity(0.55)) }
                }.font(.system(size: 13)).lineLimit(1).padding(.horizontal, 18).padding(.bottom, 14)
            }
            if expanded && model.editing {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("歌曲名 / 歌手（可选）", text: $model.title).textFieldStyle(.plain).padding(8).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    TextEditor(text: $lyricText).font(.system(size: 12, design: .monospaced)).scrollContentBackground(.hidden).frame(height: 110).padding(5).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8)).overlay(alignment: .topLeading) { if lyricText.isEmpty { Text("粘贴网易云复制的 LRC 歌词，例如 [00:12.30]歌词…").font(.system(size: 11)).foregroundStyle(.white.opacity(0.35)).padding(10).allowsHitTesting(false) } }
                    HStack { Text("每行需带 [分:秒] 时间标签").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)); Spacer(); Button("载入歌词") { model.load(lyricText) }.buttonStyle(.borderedProminent).tint(.pink) }
                }.padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .foregroundStyle(.white)
        .frame(width: 540)
        .background { IslandBackground(theme: theme) }
        .clipShape(RoundedRectangle(cornerRadius: expanded ? 20 : 32))
        .overlay(RoundedRectangle(cornerRadius: expanded ? 20 : 32).stroke(.white.opacity(0.12), lineWidth: 1))
        .animation(.spring(response: 0.35), value: expanded)
    }
}
