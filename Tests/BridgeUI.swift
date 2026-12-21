import Foundation
import AppKit
import WebKit

/// Render the actual bundled web assets against a synthetic library. No system UI automation.
@main
struct BridgeUI {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            do { try await test(); exit(0) }
            catch { fputs("UI test: \(error)\n",stderr); exit(1) }
        }
        app.run()
    }
    @MainActor static func test() async throws {
        let args = CommandLine.arguments
        if args.count == 4 && args[1] == "--demo" {
            try await demo(URL(fileURLWithPath:args[2]).canonical, resources: URL(fileURLWithPath:args[3]))
            return
        }
        guard args.count == 4 else { throw failure("Expected temporary library, resources and snapshots directory") }
        let root = URL(fileURLWithPath:args[1]).canonical
        guard root.deletingLastPathComponent().lastPathComponent.hasPrefix("film-bridge-") else {
            throw failure("Use the isolated integration test library")
        }
        let lib = try Library(root:root)
        let out = URL(fileURLWithPath:args[3])
        try folder(out)
        let testDir = root.deletingLastPathComponent()
        let card = testDir.child("OSMO POCKET 3")
        let action = testDir.child("OSMO ACTION 5 PRO")
        try folder(card)
        try folder(action.child("DCIM/100MEDIA"))
        try files.copyItem(at:testDir.child("input/DCIM"),to:card.child("DCIM"))
        let cards = [card,action].compactMap(CameraVolume.scan)
        guard cards.count==2,cards[0].hint=="DJI Pocket",cards[1].hint=="DJI Action" else{throw failure("Simulated cards not found")}
        let host = Host(lib, URL(fileURLWithPath:args[2]),cameras:{cards})
        host.mount(show:false)
        host.window.setContentSize(NSSize(width:1150,height:760))
        var web = host.web!
        func run(_ body:String) async throws {
            _ = try await web.callAsyncJavaScript(body,arguments:[:],in:nil,contentWorld:.page)
        }
        func wait(_ expression:String) async throws {
            for _ in 0..<160 {
                if let result=try? await web.evaluateJavaScript("Boolean(\(expression))"),result as? Bool == true {return}
                try await Task.sleep(nanoseconds:50_000_000)
            }
            let text=try? await web.evaluateJavaScript("document.body.innerText.slice(-350)")
            throw failure("Timeout · \(expression) · \(text ?? "")")
        }
        func capture(_ name:String) async throws {
            try await Task.sleep(nanoseconds:180_000_000)
            let image=try await web.takeSnapshot(configuration:nil)
            guard let tiff=image.tiffRepresentation,let bmp=NSBitmapImageRep(data:tiff),
                  let png=bmp.representation(using:.png,properties:[:]) else{throw failure("Snapshot failed")}
            try png.write(to:out.child(name+".png"))
        }
        let before=try Data(contentsOf:lib.db)
        try await wait("document.querySelectorAll('.card').length===3 && document.querySelector('#make')")
        try await capture("library")
        try await run("document.querySelector('#bring').click()")
        try await wait("document.querySelector('#source')?.options.length===3 && document.querySelector('[data-a=runImport]').disabled")
        try await run("""
            let source=document.getElementById('source')
            source.selectedIndex=2; source.dispatchEvent(new Event('change',{bubbles:true}))
            document.getElementById('inDevice').value='DJI Action'
            document.getElementById('includeOther').checked=true
            source.selectedIndex=1; source.dispatchEvent(new Event('change',{bubbles:true}))
            """)
        try await wait("!document.getElementById('includeOther').checked && !document.getElementById('inDevice').value && !document.querySelector('[data-a=runImport]').disabled")
        try await run("document.getElementById('inDevice').value='DJI Pocket';document.querySelector('[data-a=cameraCount]').click()")
        try await wait("document.querySelector('#modalStatus').textContent.includes('1 条视频、1 张照片')")
        try await run("""
            for (const selector of ['#modalStatus','[data-a=runImport]','[data-a=cameraCount]']) {
              const rect=document.querySelector(selector).getBoundingClientRect()
              if(rect.height<2 || rect.top<0 || rect.bottom>innerHeight) throw Error('Hidden import controls')
            }
            if (document.querySelector('#deviceHint').textContent.includes('/')) {
              if(document.querySelector('#deviceHint').textContent.includes('film-bridge-')) throw Error('Private path in hint')
            }
            """)
        try await capture("camera")
        try await run("document.querySelector('dialog [data-a=dismiss]').click(); document.querySelector('.card').click()")
        try await wait("document.querySelector('#detail [data-a=editDevice]')")
        try await run("document.querySelector('#detail [data-a=editDevice]').click()")
        try await wait("document.querySelector('#correctModel') && document.body.innerText.includes('更正拍摄设备')")
        try await capture("correctDevice")
        try await run("document.querySelector('dialog [data-a=dismiss]').click();hideDetail()")
        try await run("document.getElementById('make').click()")
        try await wait("document.querySelector('dialog[open] [data-a=startSelection]')")
        try await run("document.querySelector('[data-a=startSelection]').click(); document.querySelectorAll('.card')[0].click();document.querySelectorAll('.card')[1].click(); document.querySelector('#bulk [data-a=handoff]').click()")
        try await wait("document.querySelector('dialog[open] [data-a=makeHandoff]') && document.querySelector('dialog .badge').textContent==='2 项'")
        try await run("const old=searchNo; await window.receive('foreground', true); if(old!==searchNo || selected.size!==2 || !document.querySelector('dialog[open]')) throw Error('Interrupted selection')")
        try await capture("handoff")
        try await run("document.querySelector('[data-a=makeHandoff]').click()")
        try await wait("document.querySelector('dialog[open] [data-a=copyHandoff]')")
        let r=try lib.receipt("latest")
        guard r.matching.count==2,r.mode=="selection" else{throw failure("Incorrect multi-selection")}
        try await wait("document.querySelector('.prompt').textContent.includes('\(r.id)')")
        try await capture("ready")
        try await run("document.querySelector('dialog [data-a=dismiss]').click(); document.querySelector('nav [data-v=edit]').click()")
        try await wait("document.querySelectorAll('.cut').length===2 && document.querySelector('.cut .badge')")
        try await capture("draft")
        try await run("document.querySelector('[data-a=handoffDraft]').click();document.querySelector('[data-a=makeHandoff]').click()")
        try await wait("document.querySelector('dialog[open] [data-a=copyHandoff]')")
        let draft=try lib.receipt("latest")
        guard draft.mode=="draft",draft.plan?.cuts.count==2,draft.review?.locks.count==1 else{throw failure("Draft not retained")}
        try await run("document.querySelector('dialog [data-a=dismiss]').click(); document.querySelector('nav [data-v=history]').click()")
        try await wait("document.querySelectorAll('[data-a=handoffVersion]').length===3")
        // Simulate a window still displaying the two previous versions while the catalog has three.
        try await run("db.editions=db.editions.slice(1); await display()")
        try await wait("document.querySelectorAll('[data-a=handoffVersion]').length===2")
        host.applicationDidBecomeActive(Notification(name:NSApplication.didBecomeActiveNotification))
        try await wait("document.querySelectorAll('[data-a=handoffVersion]').length===3 && !document.getElementById('toast').hidden")
        try await capture("history")
        try await run("document.querySelectorAll('[data-a=handoffVersion]')[1].click();document.querySelector('[data-a=makeHandoff]').click()")
        try await wait("document.querySelector('dialog[open] [data-a=copyHandoff]')")
        let history=try lib.receipt("latest")
        guard history.mode=="version",history.version==lib.state.editions[1].version,history.review?.locks.count==1,
              try Data(contentsOf:lib.db)==before else{throw failure("Wrong version or changed catalog")}
        print("PASS · WKWebView, multiple camera volumes, preview, correction controls, selection, draft, foreground refresh, exact older version, no catalog changes")
        // Exercise the write path in a separate library so the history fixture stays immutable.
        let target=try Library(root:testDir.child("UI-import"))
        let importer=Host(target,URL(fileURLWithPath:args[2]),cameras:{cards})
        importer.mount(show:false)
        importer.window.setContentSize(NSSize(width:1040,height:675))
        web=importer.web!
        try await wait("document.querySelector('#bring') && db.cameras?.length===2 && !busy")
        try await run("document.getElementById('bring').click()")
        try await wait("document.querySelector('#source')?.options.length===3")
        try await run("""
            const source=document.getElementById('source')
            source.selectedIndex=1;source.dispatchEvent(new Event('change',{bubbles:true}))
            document.getElementById('inEvent').value='Camera demo'
            document.querySelector('[data-a=runImport]').click()
            """)
        try await wait("document.querySelector('dialog[open]')?.innerText.includes('新增 2 项') && !busy")
        try target.load()
        let saved=target.state.items
        guard saved.count==2,saved.values.allSatisfy({$0.device=="DJI Pocket" && $0.event=="Camera demo" && $0.managed}) else{
            throw failure("The UI did not import the selected camera into its event")
        }
        try await run("document.querySelector('dialog .buttons [data-a=dismiss]').click()")
        try await wait("document.querySelectorAll('.card').length===2 && document.querySelector('[data-a=selection]')")
        try await run("""
            document.querySelector('[data-a=selection]').click()
            document.querySelector('#bulk [data-a=selectAll]').click()
            document.querySelector('#bulk [data-a=editDevice]').click()
            """)
        try await wait("document.getElementById('correctModel')?.value==='DJI Pocket' && deviceTargets.length===2")
        try await run("""
            document.getElementById('correctModel').value='DJI Action'
            document.querySelector('[data-a=applyDevice]').click()
            """)
        try await wait("!busy && db.items.length===2 && db.items.every(a=>a.device==='DJI Action') && !selected.size")
        try target.load()
        guard target.state.items.count==saved.count,target.state.items.values.allSatisfy({
            $0.device=="DJI Action" && $0.deviceSource=="手动更正" && $0.file==saved[$0.id]?.file && $0.status==saved[$0.id]?.status
        }),try Data(contentsOf:lib.db)==before else{throw failure("Incorrect bulk correction or original file moved")}
        for a in target.state.items.values {
            guard try fingerprint(a.path,work:target.work)==a.id else{throw failure("Original bytes changed")}
        }
        print("PASS · actual camera import from an empty UI, selected volume, event, bulk correction, original paths and hashes")
        _=host
        _=importer
    }
}
