import SwiftUI
import AppKit
import CoreImage
import LaserCoreKit

// MARK: - Modelo

struct Item: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    var outcome: Outcome?
    static func == (a: Item, b: Item) -> Bool { a.id == b.id && a.outcome == b.outcome }
    func hash(into h: inout Hasher) { h.combine(id) }
}

@MainActor
final class Model: ObservableObject {
    @Published var items: [Item] = []
    @Published var running = false
    @Published var done = 0
    @Published var scanning = false
    @Published var selection: Item.ID?
    @AppStorage("guardarOriginales") var keepOriginals = true
    private var cancelled = false

    nonisolated static var mapDirs: [URL] {
        var dirs: [URL] = []
        if let r = Bundle.main.resourceURL { dirs.append(r.appendingPathComponent("mapas")) }
        let user = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Laser Cure/mapas")
        dirs.append(user)
        return dirs
    }

    var fixed: Int { items.filter { $0.outcome == .fixed }.count }
    var already: Int { items.filter { $0.outcome == .alreadyFixed }.count }
    var other: Int { items.filter { if case .skipped = $0.outcome { return true }; if case .failed = $0.outcome { return true }; return false }.count }

    func start(_ urls: [URL]) {
        guard !running else { return }
        scanning = true
        Task.detached(priority: .userInitiated) {
            let files = Engine.collect(urls)
            await MainActor.run {
                self.scanning = false
                self.items = files.map { Item(url: $0) }
                self.done = 0
                self.selection = nil
                if !files.isEmpty { self.run() }
            }
        }
    }

    func cancel() { cancelled = true }

    private func run() {
        running = true; cancelled = false
        let urls = items.map(\.url), keep = keepOriginals
        let workers = max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2))
        Task.detached(priority: .userInitiated) {
            await withTaskGroup(of: Void.self) { group in
                for w in 0..<workers {
                    group.addTask {
                        let engine = Engine(mapDirs: Model.mapDirs)
                        var i = w
                        while i < urls.count {
                            if await self.isCancelled() { return }
                            let res = engine.process(urls[i], keepOriginal: keep)
                            let idx = i
                            await MainActor.run { self.items[idx].outcome = res; self.done += 1 }
                            i += workers
                        }
                    }
                }
            }
            await MainActor.run {
                self.running = false
                NSApp.requestUserAttention(.informationalRequest)
            }
        }
    }

    private func isCancelled() -> Bool { cancelled }

    func choose() {
        let p = NSOpenPanel()
        p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = true
        p.message = L("Choose ARW photos or folders (subfolders are included)", "Elegí fotos ARW o carpetas (se revisan también las subcarpetas)")
        p.prompt = L("Remove spots", "Quitar manchas")
        if p.runModal() == .OK { start(p.urls) }
    }
}

// MARK: - Vista previa antes / después

enum Preview {
    static let ctx = CIContext()

    /// Recorta la zona más dañada del sensor, renderizada con el revelado RAW de macOS.
    static func crop(_ url: URL, center: (y: Int, x: Int), sensor: (h: Int, w: Int)) -> NSImage? {
        guard let f = CIRAWFilter(imageURL: url) else { return nil }
        f.orientation = .up
        f.isLensCorrectionEnabled = false
        guard let img = f.outputImage else { return nil }
        let e = img.extent
        let sx = e.width / CGFloat(sensor.w), sy = e.height / CGFloat(sensor.h)
        let cw: CGFloat = 900, ch: CGFloat = 560
        let cx = CGFloat(center.x) * sx, cy = e.height - CGFloat(center.y) * sy
        let rect = CGRect(x: cx - cw / 2, y: cy - ch / 2, width: cw, height: ch).intersection(e)
        guard let cg = ctx.createCGImage(img.cropped(to: rect), from: rect) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: rect.width, height: rect.height))
    }
}

// La zona con la línea de manchas más fuerte de la a6300 (centro aproximado en el sensor).
let damageCenter = (y: 1820, x: 980)
let sensorSize = (h: 4024, w: 6024)

struct PreviewPane: View {
    let item: Item
    @State private var before: NSImage?
    @State private var after: NSImage?
    @State private var loading = true

    var original: URL {
        let dir = item.url.deletingLastPathComponent()
        let candidates = Engine.originalsFolderNames.map {
            dir.appendingPathComponent($0).appendingPathComponent(item.url.lastPathComponent)
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) } ?? candidates[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.url.lastPathComponent).font(.headline)
            if loading {
                ProgressView(L("Developing…", "Revelando…")).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if before != nil {
                    VStack(spacing: 10) {
                        pane(L("Before", "Antes"), before)
                        pane(L("After", "Después"), after)
                    }
                    Text(L("Laser-damaged area of the sensor, at 100%.", "Zona del sensor con el daño de láser, al 100%.")).font(.caption).foregroundStyle(.secondary)
                } else {
                    pane(L("Fixed", "Corregida"), after)
                    Text(L("Turn on “Keep originals” to compare with the before.", "Para comparar con el antes, activá «Guardar originales».")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .task(id: item.id) {
            loading = true
            let orig = original, cur = item.url
            let (b, a) = await Task.detached {
                (FileManager.default.fileExists(atPath: orig.path) ? Preview.crop(orig, center: damageCenter, sensor: sensorSize) : nil,
                 Preview.crop(cur, center: damageCenter, sensor: sensorSize))
            }.value
            before = b; after = a; loading = false
        }
    }

    func pane(_ title: String, _ img: NSImage?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.85))
                if let img {
                    Image(nsImage: img).resizable().interpolation(.high).scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text(L("Couldn't develop the photo", "No se pudo revelar la foto")).foregroundStyle(.secondary)
                }
            }
            .aspectRatio(900.0 / 560.0, contentMode: .fit)
        }
    }
}

// MARK: - Ventana principal

struct DropZone: View {
    @ObservedObject var model: Model
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wand.and.sparkles").font(.system(size: 46, weight: .light))
                .foregroundStyle(LinearGradient(colors: [.pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(L("Drop your ARW photos or folders here", "Arrastrá tus fotos ARW o carpetas acá")).font(.title2.weight(.semibold))
            Text(L("They’re fixed inside the same RAW file. Capture One and Lightroom open them as before.", "Se corrigen dentro del mismo archivo RAW. Capture One y Lightroom los siguen viendo igual."))
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(L("Choose photos or folder…", "Elegir fotos o carpeta…")) { model.choose() }.controlSize(.large).buttonStyle(.borderedProminent)
        }
        .padding(30)
        .frame(maxWidth: .infinity, minHeight: 230)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .foregroundStyle(hovering ? Color.pink : Color.secondary.opacity(0.5))
                .background(RoundedRectangle(cornerRadius: 18).fill(hovering ? Color.pink.opacity(0.07) : Color.clear))
        )
        .dropDestination(for: URL.self) { urls, _ in model.start(urls); return true } isTargeted: { hovering = $0 }
    }
}

struct StatusIcon: View {
    let outcome: Outcome?
    var body: some View {
        switch outcome {
        case .none: Image(systemName: "circle.dotted").foregroundStyle(.secondary)
        case .fixed?: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .alreadyFixed?: Image(systemName: "checkmark.circle").foregroundStyle(.secondary)
        case .skipped?: Image(systemName: "minus.circle").foregroundStyle(.orange)
        case .failed?: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        }
    }
}

struct ContentView: View {
    @StateObject var model = Model()

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.items.isEmpty && !model.scanning {
                DropZone(model: model).padding(24)
                Spacer()
            } else {
                HSplitView {
                    list.frame(minWidth: 300)
                    detail.frame(minWidth: 380)
                }
                Divider()
                footer
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .dropDestination(for: URL.self) { urls, _ in model.start(urls); return true }
        .onReceive(NotificationCenter.default.publisher(for: .init("LaserCureStart"))) { n in
            if let urls = n.object as? [URL] { model.start(urls) }
        }
    }

    var header: some View {
        HStack(spacing: 12) {
            if let icon = NSApp.applicationIconImage { Image(nsImage: icon).resizable().frame(width: 40, height: 40) }
            VStack(alignment: .leading, spacing: 2) {
                Text("Laser Cure").font(.title2.bold())
                Text(L("Removes laser sensor damage from Sony ARW photos", "Quita las manchas de láser del sensor en fotos Sony ARW")).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(L("Keep originals", "Guardar originales"), isOn: $model.keepOriginals)
                .toggleStyle(.switch).disabled(model.running)
                .help(L("Copies each original photo to the “\(Engine.originalsFolder)” folder before fixing it", "Copia cada foto original a la carpeta «\(Engine.originalsFolder)» antes de corregirla"))
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    var list: some View {
        List(selection: $model.selection) {
            ForEach(model.items) { it in
                HStack {
                    StatusIcon(outcome: it.outcome)
                    Text(it.url.lastPathComponent).font(.body.monospacedDigit())
                    Spacer()
                    if let o = it.outcome, o != .fixed {
                        Text(o.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .tag(it.id)
            }
        }
    }

    @ViewBuilder var detail: some View {
        if let id = model.selection, let it = model.items.first(where: { $0.id == id }), it.outcome != nil {
            PreviewPane(item: it)
        } else if model.scanning {
            ProgressView(L("Looking for photos…", "Buscando fotos…")).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 38)).foregroundStyle(.secondary)
                Text(model.running ? L("Fixing… pick a finished photo to see the before and after", "Corrigiendo… elegí una foto lista para ver el antes y después")
                                   : L("Pick a photo from the list to see the before and after", "Elegí una foto de la lista para ver el antes y después"))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var footer: some View {
        HStack(spacing: 14) {
            if model.running {
                ProgressView(value: Double(model.done), total: Double(max(model.items.count, 1)))
                    .frame(maxWidth: 260)
                Text(L("Photo \(model.done) of \(model.items.count)", "Foto \(model.done) de \(model.items.count)")).monospacedDigit()
                Spacer()
                Button(L("Cancel", "Cancelar"), role: .cancel) { model.cancel() }
            } else {
                Label(L("\(model.fixed) fixed", "\(model.fixed) corregidas"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                if model.already > 0 { Text(L("\(model.already) already fixed", "\(model.already) ya estaban")).foregroundStyle(.secondary) }
                if model.other > 0 { Text(L("\(model.other) skipped", "\(model.other) salteadas")).foregroundStyle(.orange) }
                Spacer()
                Button(L("Fix more…", "Corregir más…")) { model.choose() }
                Button(L("Done", "Listo")) { model.items = [] }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

extension Notification.Name { static let openFiles = Notification.Name("LaserCureOpenFiles") }

/// Recibe fotos/carpetas arrastradas al ícono del Dock o abiertas con "Abrir con".
final class AppDelegate: NSObject, NSApplicationDelegate {
    var pending: [URL] = []
    func application(_ application: NSApplication, open urls: [URL]) {
        pending += urls
        NotificationCenter.default.post(name: .openFiles, object: nil)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct LaserCureApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("Laser Cure", id: "main") {
            ContentView()
                .tint(Color.laserRed)
                .onReceive(NotificationCenter.default.publisher(for: .openFiles)) { _ in openPending() }
                .onAppear { openPending() }
        }
            .windowResizability(.contentMinSize)
            .commands { CommandGroup(replacing: .newItem) {} }
    }
    func openPending() {
        guard !delegate.pending.isEmpty else { return }
        let urls = delegate.pending; delegate.pending = []
        NotificationCenter.default.post(name: .init("LaserCureStart"), object: urls)
    }
}

extension Color {
    /// Rojo de la marca (mismo sistema que noamdan.com, con rojo en lugar de cobalto).
    static let laserRed = Color(red: 0.91, green: 0.137, blue: 0.10)
}
