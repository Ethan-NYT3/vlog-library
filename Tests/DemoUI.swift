import AppKit
import WebKit

extension BridgeUI {
    // Exercise the optional demo on a fresh synthetic library. Never snapshot a user's catalog.
    @MainActor static func demo(_ root: URL, resources: URL) async throws {
        let parent = root.deletingLastPathComponent()
        guard root.lastPathComponent == "Library", parent.lastPathComponent.hasPrefix("demo."),
              parent.deletingLastPathComponent().lastPathComponent == ".build" else {
            throw failure("Use the directory created by demo.sh --prepare-only")
        }
        let library = try Library(root: root, readOnly: true)
        let items = library.state.items.values
        let picks = Set(items.filter { $0.status == "精选" }.map(\.id))
        guard items.count == 8, picks.count == 3,
              Set(items.map(\.event)) == ["演示 · 沿海列车","演示 · 山间露营"],
              items.allSatisfy({$0.managed && $0.path.inside(root) && $0.available}),
              items.filter({$0.kind == "视频"}).count == 5,
              Set(items.map(\.device)) == ["DJI Nano","DJI Pocket","DJI Action","iPhone"] else {
            throw failure("Unexpected demo data")
        }
        let host = Host(library, resources, cameras: { [] })
        host.mount(show: false)
        host.window.setContentSize(NSSize(width: 1280, height: 745))
        let web = host.web!
        func wait(_ expression: String) async throws {
            for _ in 0..<250 {
                if let ok = try? await web.evaluateJavaScript("Boolean(\(expression))"), ok as? Bool == true {return}
                try await Task.sleep(nanoseconds: 40_000_000)
            }
            throw failure("Demo UI timeout · \(expression)")
        }
        func snapshot(_ name: String) async throws {
            try await wait("Array.from(document.images).every(img => img.complete && img.naturalWidth>0)")
            // Omit local disk capacity from shareable previews.
            _ = try await web.evaluateJavaScript("document.querySelector('#foot small').hidden=true")
            try await Task.sleep(nanoseconds: 350_000_000)
            let text = try await web.evaluateJavaScript("document.body.innerText") as? String ?? ""
            guard text.contains("交给粗剪"), !text.contains("本机可用"), !text.contains("/"),
                  !text.contains("FL-"), !text.contains("@") else {throw failure("Unexpected data in preview")}
            let config = WKSnapshotConfiguration()
            config.snapshotWidth = NSNumber(value: 1280 / host.window.backingScaleFactor)
            let image = try await web.takeSnapshot(configuration: config)
            guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else {throw failure("Snapshot failed")}
            // Only write image and color chunks. AppKit may attach EXIF to its default encoding.
            var bytes = Data(png.prefix(8))
            var offset = 8
            while offset + 12 <= png.count {
                let size = png[offset..<offset+4].reduce(0) { ($0 << 8) | Int($1) }
                let end = offset + size + 12
                guard end <= png.count else {throw failure("Invalid PNG size")}
                let tag = String(decoding: png[offset+4..<offset+8], as: UTF8.self)
                if ["IHDR", "sRGB", "IDAT", "IEND"].contains(tag) {
                    bytes.append(png[offset..<end])
                }
                offset = end
            }
            try bytes.write(to: parent.child(name + ".png"), options: .atomic)
        }
        try await wait("document.querySelectorAll('.card').length===8 && !busy")
        try await snapshot("library")
        _ = try await web.evaluateJavaScript("document.querySelector('nav [data-v=star]').click()")
        try await wait("document.querySelectorAll('.card').length===3 && !busy")
        _ = try await web.evaluateJavaScript("document.getElementById('make').click()")
        try await wait("document.querySelector('dialog[open] [data-a=makeHandoff]') && handoffArgs.ids.length===3")
        try await snapshot("handoff")
        _ = try await web.evaluateJavaScript("document.querySelector('[data-a=makeHandoff]').click()")
        try await wait("document.querySelector('dialog[open] [data-a=copyHandoff]') && !busy")
        let delivered = try library.receipt("latest")
        guard Set(delivered.matching) == picks else {throw failure("Demo selection changed during handoff")}
        print("PASS · generated demo, 4 device labels, 8 items, 3 exact handoff IDs, local previews")
    }
}
