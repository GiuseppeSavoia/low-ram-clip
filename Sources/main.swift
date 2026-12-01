// MiniClip — gestore cronologia appunti minimale (AppKit puro, nessuna dipendenza).
// Testi in memoria (max 50), immagini su disco come PNG: in RAM restano solo i nomi file.

import AppKit
import Carbon.HIToolbox
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

struct TextEntry: Codable { var s: String; var t: Double }
struct ImageEntry: Codable { var file: String; var hash: String; var size: Int; var t: Double }
struct Store: Codable { var texts: [TextEntry] = []; var images: [ImageEntry] = [] }

let maxTexts = 50
let maxTextBytes = 10 * 1024
let maxImages = 20
let maxImageBytes = 200 * 1024 * 1024
let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let fm = FileManager.default
    let baseDir: URL
    let imgDir: URL
    let storeURL: URL
    var store = Store()
    var lastChange = NSPasteboard.general.changeCount
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    var timer: Timer?
    var hotKeyRef: EventHotKeyRef?

    override init() {
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        baseDir = support.appendingPathComponent("MiniClip", isDirectory: true)
        imgDir = baseDir.appendingPathComponent("images", isDirectory: true)
        storeURL = baseDir.appendingPathComponent("history.json")
        super.init()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        try? fm.createDirectory(at: imgDir, withIntermediateDirectories: true)
        load()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "MiniClip")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        let t = Timer(timeInterval: 0.5, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        registerHotKey()
    }

    // MARK: Persistenza

    func load() {
        guard let d = try? Data(contentsOf: storeURL),
              let s = try? JSONDecoder().decode(Store.self, from: d) else { return }
        store = s
        store.images = store.images.filter { fm.fileExists(atPath: imgDir.appendingPathComponent($0.file).path) }
    }

    func save() {
        guard let d = try? JSONEncoder().encode(store) else { return }
        try? d.write(to: storeURL, options: .atomic)
    }

    // MARK: Monitoraggio appunti

    @objc func poll() {
        let pb = NSPasteboard.general
        let c = pb.changeCount
        guard c != lastChange else { return }
        lastChange = c
        autoreleasepool { capture(pb) }
    }

    func capture(_ pb: NSPasteboard) {
        guard let types = pb.types else { return }
        if types.contains(concealedType) || types.contains(transientType) { return }
        if types.contains(.string) {
            if let s = pb.string(forType: .string) { addText(s) }
        } else if types.contains(.png), let d = pb.data(forType: .png) {
            addImage(png: d)
        } else if types.contains(.tiff), let d = pb.data(forType: .tiff), let png = toPNG(d) {
            addImage(png: png)
        }
    }

    func addText(_ s: String) {
        guard s.utf8.count <= maxTextBytes,
              !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if store.texts.first?.s == s { return }
        store.texts.removeAll { $0.s == s }
        store.texts.insert(TextEntry(s: s, t: Date().timeIntervalSince1970), at: 0)
        if store.texts.count > maxTexts { store.texts.removeLast(store.texts.count - maxTexts) }
        save()
    }

    func addImage(png: Data) {
        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        let now = Date().timeIntervalSince1970
        if let i = store.images.firstIndex(where: { $0.hash == hash }) {
            var e = store.images.remove(at: i)
            e.t = now
            store.images.insert(e, at: 0)
            save()
            return
        }
        let name = "\(Int(now * 1000))-\(hash.prefix(12)).png"
        do { try png.write(to: imgDir.appendingPathComponent(name), options: .atomic) } catch { return }
        store.images.insert(ImageEntry(file: name, hash: hash, size: png.count, t: now), at: 0)
        var total = store.images.reduce(0) { $0 + $1.size }
        while store.images.count > 1 && (store.images.count > maxImages || total > maxImageBytes) {
            let old = store.images.removeLast()
            total -= old.size
            try? fm.removeItem(at: imgDir.appendingPathComponent(old.file))
        }
        save()
    }

    func toPNG(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, img, nil)
        return CGImageDestinationFinalize(dst) ? out as Data : nil
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) { rebuild() }

    func rebuild() {
        menu.removeAllItems()
        // Unisce testi e immagini per data (più recenti in alto).
        var rows: [(t: Double, item: NSMenuItem)] = []
        for e in store.texts {
            var title = e.s.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ⏎ ")
            if title.count > 60 { title = String(title.prefix(60)) + "…" }
            let it = NSMenuItem(title: title, action: #selector(pickText(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = e.s
            rows.append((e.t, it))
        }
        let bf = ByteCountFormatter()
        for e in store.images {
            let it = NSMenuItem(title: "Immagine · \(bf.string(fromByteCount: Int64(e.size)))",
                                action: #selector(pickImage(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = e.file
            rows.append((e.t, it))
        }
        rows.sort { $0.t > $1.t }
        if rows.isEmpty {
            let it = NSMenuItem(title: "Cronologia vuota", action: nil, keyEquivalent: "")
            it.isEnabled = false
            menu.addItem(it)
        }
        for (i, r) in rows.enumerated() {
            if i < 9 { r.item.keyEquivalent = "\(i + 1)"; r.item.keyEquivalentModifierMask = [] }
            menu.addItem(r.item)
        }
        menu.addItem(.separator())
        let clear = NSMenuItem(title: "Svuota cronologia", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
        let quit = NSMenuItem(title: "Esci da MiniClip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    // Miniature 32 pt create solo all'apertura, senza decodificare l'immagine intera.
    func menuWillOpen(_ menu: NSMenu) {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(32 * scale),
        ]
        for it in menu.items where it.action == #selector(pickImage(_:)) {
            guard let f = it.representedObject as? String else { continue }
            autoreleasepool {
                let url = imgDir.appendingPathComponent(f) as CFURL
                guard let src = CGImageSourceCreateWithURL(url, [kCGImageSourceShouldCache: false] as CFDictionary),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return }
                let w = CGFloat(cg.width), h = CGFloat(cg.height)
                let k = 32 / max(w, h)
                it.image = NSImage(cgImage: cg, size: NSSize(width: w * k, height: h * k))
            }
        }
    }

    // Rilascia miniature e voci alla chiusura.
    func menuDidClose(_ menu: NSMenu) {
        DispatchQueue.main.async { [weak self] in self?.menu.removeAllItems() }
    }

    @objc func pickText(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? String else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
        lastChange = pb.changeCount
        store.texts.removeAll { $0.s == s }
        store.texts.insert(TextEntry(s: s, t: Date().timeIntervalSince1970), at: 0)
        save()
    }

    @objc func pickImage(_ sender: NSMenuItem) {
        guard let f = sender.representedObject as? String,
              let d = try? Data(contentsOf: imgDir.appendingPathComponent(f)) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(d, forType: .png)
        lastChange = pb.changeCount
        if let i = store.images.firstIndex(where: { $0.file == f }) {
            var e = store.images.remove(at: i)
            e.t = Date().timeIntervalSince1970
            store.images.insert(e, at: 0)
            save()
        }
    }

    @objc func clearHistory() {
        store = Store()
        if let files = try? fm.contentsOfDirectory(at: imgDir, includingPropertiesForKeys: nil) {
            for f in files { try? fm.removeItem(at: f) }
        }
        save()
    }

    // MARK: Scorciatoia globale ⌘⇧V

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ud in
            guard let ud else { return noErr }
            let app = Unmanaged<App>.fromOpaque(ud).takeUnretainedValue()
            DispatchQueue.main.async { app.showMenuAtCursor() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(0x4D434C50), id: 1) // 'MCLP'
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    func showMenuAtCursor() {
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        // Restituisce il focus all'app precedente, così ⌘V incolla lì.
        NSApp.hide(nil)
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
