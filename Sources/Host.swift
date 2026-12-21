import Foundation
import AppKit
import WebKit
import AVKit
import UniformTypeIdentifiers

final class FilmWebView:WKWebView{
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
}
final class FrameService:NSObject,WKURLSchemeHandler{
    let root:URL
    init(_ folder:URL){root=folder}
    func webView(_ webView:WKWebView,start t:WKURLSchemeTask){
        guard let url=t.request.url,url.host=="thumb",url.pathComponents.count==2,
              url.lastPathComponent.range(of:#"^[a-f0-9]{64}(-d)?(-p)?-[0-9]+\.jpg$"#,options:.regularExpression) != nil else{t.didFailWithError(failure("无效画格"));return}
        let p=root.child(url.lastPathComponent)
        guard p.inside(root),let img=try? Data(contentsOf:p) else{t.didFailWithError(failure("画格未找到"));return}
        t.didReceive(URLResponse(url:url,mimeType:"image/jpeg",expectedContentLength:img.count,textEncodingName:nil))
        t.didReceive(img);t.didFinish()
    }
    func webView(_ webView:WKWebView,stop task:WKURLSchemeTask){}
}

final class Viewer:NSObject,NSWindowDelegate{
    var window:NSWindow?
    var player:AVPlayer?
    var boundary:Any?
    var observation:NSKeyValueObservation?
    func stop(){
        observation=nil
        if let tok=boundary{player?.removeTimeObserver(tok)}
        boundary=nil
        player?.pause()
        player=nil
    }
    func windowWillClose(_ notification:Notification){stop()}
    func present(_ file:URL,title:String,photo:Bool=false,start:Double=0,end:Double?=nil,usePixels:Bool=false){
        stop()
        let w=window ?? NSWindow(contentRect:NSRect(x:0,y:0,width:880,height:550),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        if window==nil{w.center()}
        window=w;w.isReleasedWhenClosed=false;w.title=title;w.delegate=self
        w.backgroundColor = .black
        if photo{
            let v=NSImageView()
            v.imageScaling = .scaleProportionallyUpOrDown
            v.image=NSImage(contentsOf:file)
            w.contentView=v
        }else{
            let v=AVPlayerView()
            v.controlsStyle = .floating
            v.showsFullScreenToggleButton=true
            let asset=AVURLAsset(url:file)
            let item:AVPlayerItem
            if let end=end ?? (usePixels ? asset.duration.seconds:nil),end>start{
                // Use a composition so the trim is respected by scrubbing, seeking and replay.
                let c=AVMutableComposition()
                let range=CMTimeRange(start:CMTime(seconds:start,preferredTimescale:6000),end:CMTime(seconds:end,preferredTimescale:6000))
                do{
                    try c.insertTimeRange(range,of:asset,at:.zero)
                    if let t=asset.tracks(withMediaType:.video).first{c.tracks(withMediaType:.video).first?.preferredTransform=usePixels ? .identity:t.preferredTransform}
                    item=AVPlayerItem(asset:c)
                }catch{
                    let alert=NSAlert(error:error);alert.runModal();return
                }
            }else{item=AVPlayerItem(asset:asset)}
            let p=AVPlayer(playerItem:item)
            observation=item.observe(\.status,options:[.new]){i,_ in
                if i.status == .failed{DispatchQueue.main.async{let a=NSAlert(error:i.error ?? failure("无法播放原片"));a.runModal()}}
            }
            player=p;v.player=p;w.contentView=v
            p.play()
        }
        w.makeKeyAndOrderFront(nil)
    }
}

final class Host:NSObject,NSApplicationDelegate,WKScriptMessageHandlerWithReply,WKNavigationDelegate,NSWindowDelegate {
    let lib:Library
    let resources:URL
    var window:NSWindow!
    var web:WKWebView!
    var viewer=Viewer()
    var chosen:URL?
    var running:Work?
    let queue=DispatchQueue(label:"local.film.index",qos:.userInitiated)
    let cameraList:()->[CameraVolume]
    init(_ lib:Library,_ resources:URL,cameras:@escaping ()->[CameraVolume]=CameraVolume.mounted){
        self.lib=lib;self.resources=resources;self.cameraList=cameras
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        mount(show:true)
    }
    func applicationDidBecomeActive(_ notification:Notification){
        if web != nil { notify("foreground",true) }
    }
    func mount(show:Bool){
        if show{menu()}
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.setURLSchemeHandler(FrameService(lib.images),forURLScheme:"frame")
        config.userContentController.addScriptMessageHandler(self,contentWorld:.page,name:"library")
        web=FilmWebView(frame:.zero,configuration:config)
        web.navigationDelegate=self
        web.underPageBackgroundColor=NSColor(calibratedWhite:0.08,alpha:1)
        let visible=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1440,height:900)
        let width=min(1520,visible.width-44),height=min(980,visible.height-68)
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:width,height:height),styleMask:[.titled,.resizable,.miniaturizable,.closable],backing:.buffered,defer:false)
        window.title="我的影像库"
        window.appearance=NSAppearance(named:.darkAqua)
        window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:920,height:610)
        window.contentView=web
        window.delegate=self
        window.center()
        if show{
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(web)
            NSApp.activate(ignoringOtherApps:true)
        }
        let dir=resources.child("Web")
        web.loadFileURL(dir.child("index.html"),allowingReadAccessTo:dir)
        let center=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification,NSWorkspace.didUnmountNotification] {
            center.addObserver(self,selector:#selector(mounted),name:name,object:nil)
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if running != nil {notify("message","任务正在进行，请先停止或等它完成");return .terminateCancel}
        return .terminateNow
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if running != nil{notify("message","任务正在进行，请先停止或等它完成");return false}
        viewer.window?.close();return true
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        let url=action.request.url
        decisionHandler(url?.isFileURL==true && url?.canonical.path==resources.child("Web/index.html").canonical.path ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        window.makeFirstResponder(webView)
    }
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){webView.reload()}
    func menu(){
        let main=NSMenu()
        func group(_ name:String)->NSMenu{
            let item=NSMenuItem();main.addItem(item)
            let menu=NSMenu(title:name);item.submenu=menu;return menu
        }
        let app=group("我的影像库")
        app.addItem(withTitle:"隐藏影像库", action:#selector(NSApp.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出影像库",action:#selector(NSApp.terminate(_:)),keyEquivalent:"q")
        let file=group("文件")
        for (s,act,key) in [("导入素材",#selector(showImport),"i"),("搜索",#selector(find),"f"),("刷新",#selector(refresh),"r")]{
            file.addItem(withTitle:s,action:act,keyEquivalent:key).target=self
        }
        let work=group("影像")
        for (title,code,key) in [("从 iPhone 导入","phone","p"),("查看手机素材数量","count","k"),("从本地目录导入","folder","o"),("全部影像","all","1"),("精选","star","2"),("当前草稿","edit","3"),("成片与版本","history","4"),("交给粗剪","handoff","j"),("预览首个镜头","first","l"),("确认面板操作","submit","\r"),("收起面板","dismiss",".")] {
            let item=work.addItem(withTitle:title,action:#selector(shortcut(_:)),keyEquivalent:key)
            item.target=self;item.representedObject=code
        }
        file.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let edit=group("编辑")
        for (s,a,k) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")]{
            edit.addItem(withTitle:s,action:NSSelectorFromString(a),keyEquivalent:k)
        }
        let wm=group("窗口")
        wm.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        NSApp.windowsMenu=wm;NSApp.mainMenu=main
    }
    @objc func shortcut(_ item:NSMenuItem){
        guard let code=item.representedObject as? String else{return}
        notify("shortcut",code)
    }
    @objc func showImport(){notify("import",true)}
    @objc func find(){notify("find",true)}
    @objc func refresh(){notify("refresh",true)}
    @objc func mounted(_ note:Notification){
        queue.asyncAfter(deadline:.now()+1){[weak self] in
            guard let self,let list=try? jsonObject(self.cameraList()) else{return}
            DispatchQueue.main.async{self.notify("devices",list)}
        }
    }
    func notify(_ name:String,_ value:Any){
        web.callAsyncJavaScript("window.receive?.(name,value)",arguments:["name":name,"value":value],in:nil,in:.page,completionHandler:nil)
    }
    typealias Reply=(Any?,String?)->Void
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage,replyHandler reply:@escaping Reply){
        guard message.frameInfo.isMainFrame,message.frameInfo.request.url?.isFileURL==true,let arg=message.body as? Map,let action=arg["action"] as? String else{reply(nil,"来源无效");return}
        if action=="stop"{running?.cancel();reply(true,nil);return}
        if action=="pickFolder"{
            let panel=NSOpenPanel()
            panel.canChooseDirectories=true; panel.canChooseFiles=false; panel.allowsMultipleSelection=false
            panel.prompt="选择素材目录"
            panel.beginSheetModal(for:window){[weak self] result in
                if result == .OK,let url=panel.url{self?.chosen=url;reply(url.path,nil)}
                else{reply("",nil)}
            }
            return
        }
        if action=="copyHandoff"{
            do{
                let receipt=try lib.receipt(arg["id"] as? String ?? "")
                let paste=NSPasteboard.general
                paste.clearContents()
                reply(paste.setString(receipt.prompt,forType:.string),nil)
            }catch{reply(nil,error.localizedDescription)}
            return
        }
        if action=="settings"{
            if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"){NSWorkspace.shared.open(url)}
            reply(true,nil);return
        }
        if action=="openRoot"{NSWorkspace.shared.open(lib.root);reply(true,nil);return}
        let mutations=["import","photos","count","cameraCount","edit","scan","verify","handoff"]
        let mutating=mutations.contains(action)
        if running != nil{reply(nil,"有任务正在运行");return}
        let work=Work()
        if mutating{running=work}
        work.notify={ [weak self] s,i,n in
            DispatchQueue.main.async{self?.notify("progress",["text":s,"index":i,"total":n] as Map)}
        }
        let selection=chosen
        queue.async{[self] in
            lib.work=work
            do{
                let answer:Any
                if mutating{
                    answer=try lib.locked(snapshot: !["verify","count","cameraCount","handoff"].contains(action)){
                        if let rev=arg["revision"] as? Int,rev != lib.revision,["edit","scan","handoff"].contains(action){throw failure("影像库有新变动，请刷新后重试")}
                        return try operation(action,arg,selected:selection)
                    }
                }else{answer=try operation(action,arg,selected:nil)}
                DispatchQueue.main.async{
                    if mutating {self.running=nil}
                    reply(answer,nil)
                }
            }catch{
                DispatchQueue.main.async{
                    if mutating{self.running=nil}
                    reply(nil,error.localizedDescription)
                }
            }
        }
    }
    func operation(_ action:String,_ arg:Map,selected:URL?)throws->Any{
        let id=arg["id"] as? String ?? ""
        switch action{
        case "load":
            try lib.load()
            var data=try lib.inventory(cameraList())
            let args=CommandLine.arguments
            if let i=args.firstIndex(of:"--phone"),i+2<args.count {
                let scope=Scope(from:args[i+1],until:args[i+2])
                try scope.validate()
                data["phoneDates"]=[scope.from,scope.until]
            }
            return data
        case "detail":
            guard let a=lib.state.items[id] else{throw failure("未找到素材")}
            return try lib.publicAsset(a)
        case "search":return lib.hits(arg)
        case "devices":
            let cameras=cameraList()
            return ["devices":cameras.map{$0.path},"cameras":try jsonObject(cameras),"photos":photoAccess()] as Map
        case "photos","count":
            return try jsonObject(lib.photos(options(arg),onlyCamera:arg["onlyCamera"] as? Bool ?? true,countOnly:action=="count"))
        case "import","cameraCount":
            let scope=try options(arg)
            if action=="cameraCount" && !scope.djiOnly{throw failure("请先选择相机")}
            let dir:URL
            if scope.djiOnly{
                guard let selected=arg["source"] as? String,!selected.isEmpty else{throw failure("请先选择相机存储卷")}
                let camera=try CameraVolume.select(cameraList(),path:selected)
                if arg["automatic"] as? Bool==true {
                    guard camera.recognized,cameraList().count==1,!scope.includeOther else{throw failure("自动导入条件已变化，请手动选择存储卷")}
                }
                return try jsonObject(lib.ingestCamera(camera,scope:scope,countOnly:action=="cameraCount"))
            }else{
                guard let p=selected,p.path==arg["source"] as? String else{throw failure("请先选择目录")}
                dir=p
            }
            return try jsonObject(lib.ingest(dir,scope:scope))
        case "edit":
            let ids=(arg["ids"] as? [String] ?? [id]).uniqued()
            for key in ids{
                try lib.edit(key,status:arg["status"] as? String,pick:arg["pick"] as? Int,notes:arg["notes"] as? String,labels:arg["labels"] as? [String],event:arg["event"] as? String,device:arg["device"] as? String)
            }
            try lib.persist();try lib.archive();return true
        case "scan":try lib.rescan(id,forcePixels:arg["pixels"] as? Bool);return true
        case "verify":return try lib.checkLibrary(hash:arg["hash"] as? Bool ?? false)
        case "handoff":
            let receipt=try lib.createHandoff(mode:arg["mode"] as? String ?? "",ids:arg["ids"] as? [String] ?? [],
                                             hits:arg["hits"] as? [String:Int] ?? [:],version:arg["version"] as? String)
            return ["id":receipt.id,"prompt":receipt.prompt,"count":receipt.matching.count,"skipped":receipt.skipped] as Map
        case "preview","reveal","playExport","showExport":
            let file:URL,title:String,start:Double,end:Double?,still:Bool
            let usePixels=lib.state.items[id]?.usePixels ?? false
            if action=="preview" || action=="reveal"{
                guard let a=lib.state.items[id],a.available else{throw failure("原片离线或变动，请重新连接或导入")}
                file=a.path;title=a.name;still=a.kind=="照片"
                start=arg["start"] as? Double ?? 0;end=arg["end"] as? Double
                guard start>=0,(end ?? a.duration)>start,(end ?? a.duration)<=a.duration+0.002 else{throw failure("片段范围无效")}
            }else{
                guard let v=lib.state.editions.first(where:{$0.version==id}) else{throw failure("找不到该版本")}
                file=URL(fileURLWithPath:v.path).child("成片.mp4");title=v.plan.name
                guard file.inside(lib.root),file.exists else{throw failure("成片不在原位置")}
                still=false;start=0;end=nil
            }
            DispatchQueue.main.async{[self] in
                if action=="reveal" || action=="showExport"{NSWorkspace.shared.activateFileViewerSelecting([file])}
                else{viewer.present(file,title:title,photo:still,start:start,end:end,usePixels:usePixels)}
            }
            return true
        default:throw failure("操作不可用")
        }
    }
}
