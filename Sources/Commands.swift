import Foundation
import AppKit

func options(_ arg:Map)throws->Scope{
    let s=Scope(event:arg["event"] as? String ?? "",from:arg["from"] as? String ?? "",until:arg["until"] as? String ?? "",pictures:arg["pictures"] as? Bool ?? true,device:arg["device"] as? String ?? "",managed:arg["managed"] as? Bool ?? true,djiOnly:arg["dji"] as? Bool ?? false,includeOther:arg["includeOther"] as? Bool ?? false)
    try s.validate()
    return s
}
func parseQuery(_ arg:Map)->Query{
    var q=Query(arg["q"] as? String ?? "")
    for (k,kp) in [("event",\Query.event),("from",\Query.from),("until",\Query.until),("device",\Query.device),("kind",\Query.kind),("status",\Query.status),("usage",\Query.usage),("aspect",\Query.aspect)]{
        if let s=arg[k] as? String, !s.isEmpty{q[keyPath:kp]=s}
    }
    return q
}
func output(_ a:Any)throws{
    let data=try JSONSerialization.data(withJSONObject:a,options:[.withoutEscapingSlashes,.prettyPrinted,.sortedKeys,.fragmentsAllowed])
    FileHandle.standardOutput.write(data);print()
}
extension Library{
    func card(_ a:Asset)->Map{
        let s=a.selected
        return ["id":a.id,"name":a.name,"date":a.date,"event":a.event,"duration":a.duration,
                "device":a.device,"kind":a.kind,"status":a.status,"manual":a.manual,"manualPick":a.manualPick,"legacySuggestion":a.legacySuggestion ?? "","width":a.width,"height":a.height,
                "managed":a.managed,"available":a.available,"bytes":a.bytes,"used":a.used.count,
                "thumb":s.thumb,"pick":a.pick,"tags":s.tags,"notes":a.notes,"labels":a.labels,
                "start":s.start,"end":s.end,"reason":s.reason]
    }
    func displayPlan(_ plan:Plan)->Plan{
        var p=planForSkill(plan)
        for i in p.cuts.indices{
            let c=p.cuts[i]
            if let a=state.items[c.id],a.shots.indices.contains(c.shot){p.cuts[i].thumb=a.shots[c.shot].thumb}
        }
        return p
    }
    func displayEdition(_ edition:Edition)->Edition{
        var e=edition;e.plan=displayPlan(e.plan);return e
    }
    func inventory(_ cameras:[CameraVolume])throws->Map{
        let cards=state.items.values.sorted{($0.date,$0.id)>($1.date,$1.id)}.map(card)
        let available=(try? files.attributesOfFileSystem(forPath:root.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        return ["items":cards,"revision":state.revision,"root":root.path,"free":available,
                "editions":try jsonObject(state.editions.map(displayEdition)),"draft":try jsonObject(displayPlan(state.draft)),
                "draftReview":try jsonObject(currentReview()),"recent":recentIDs(),"draftCustom":try jsonObject(state.draftCustom),
                "photos":photoAccess(),"devices":cameras.map{$0.path},"cameras":try jsonObject(cameras),"timeZone":libraryTimeZone.identifier]
    }
    func hits(_ arg:Map)->Map{
        let q=parseQuery(arg)
        return ["summary":q.summary,"results":search(q).compactMap{h->Map? in
            guard let a=state.items[h.id] else{return nil}
            let s=a.shots[h.shot]
            let tags=(s.tags.filter{q.allowed.contains($0)}+s.tags).uniqued()
            return ["id":a.id,"name":a.name,"date":a.date,"shot":h.shot,"thumb":s.thumb,"tags":tags,"start":s.start,"end":s.end,"reason":s.reason,"status":a.status]
        }]
    }
    func checkLibrary(hash:Bool)throws->Map{
        var missing=[String](),broken=[String](),mismatch=[String]()
        let rows=state.items.values.sorted{$0.date<$1.date}
        for (n,a) in rows.enumerated(){
            if !a.available{missing.append(a.name)}
            else if hash{
                work.notify("复查原片 \(n+1)/\(rows.count)",n,rows.count)
                if try fingerprint(a.path,work:work) != a.id{mismatch.append(a.name)}
            }
            for s in a.shots where !images.child(s.thumb).exists {broken.append(s.thumb)}
        }
        return ["count":rows.count,"frames":rows.reduce(0){$0+$1.shots.count},"offline":missing,"changed":mismatch,"missingImages":broken,"fullHash":hash]
    }
}
func commandLine(_ args:[String],root:URL,script:URL)throws{
    let verb=args.first ?? "help"
    func arg(_ key:String)->String? {
        guard let n=args.firstIndex(of:key),n+1<args.count else{return nil}
        return args[n+1]
    }
    if verb=="help"{
        print("""
        我的影像库 · 本地命令行
        status | verify [--hash] | search --query '今年的公路' | inspect --id SHA256
        import --folder PATH [--reference] [--device NAME] [--from YYYY-MM-DD --until YYYY-MM-DD] [--event NAME] [--videos]
        devices [--folder VOLUME_OR_DCIM]
        dji [--source MOUNTED_DCIM | --folder VOLUME_OR_DCIM] [--device pocket|action|nano|DJI] [--include-other] [--count]
            [--from YYYY-MM-DD --until YYYY-MM-DD] [--event NAME] [--videos]
        nano 兼容原入口。多卷请用 dji --source 指定来源。相机导入始终校验复制。
        photos --from ... --until ... [--pictures] [--include-other] [--count]
        scan --id SHA256 [--raw-angle | --camera-angle] | mark --id SHA256 [--device NAME] [--status 精选] [--notes ...] [--labels 标签1,标签2] [--pick 0]
        event --from YYYY-MM-DD --until YYYY-MM-DD --name 事件名
        handoff (--id SHA256 [--id SHA256] | --query 词 | --from 日期 --until 日期 | --event 名称 | --last-import | --draft | --version 版本号)
        receipt (--id FL-编号 | --latest | --last-import)
        draft --plan JSON [--review JSON] [--expected-revision N]
        register --movie 定制成片.mp4 --plan JSON [--review JSON] [--notes 制作说明] [--keep-draft] [--limit 秒]
        export [--plan JSON] [--review JSON] [--music PATH] [--keep-draft] [--expected-revision N] | history
        选镜头、编排与续剪交给 $vlog-roughcut。影像库只按传入的方案保存或导出。
        import 默认校验复制。--reference 只登记现有文件。照片权限首次在 .app 内授权。
        """)
        return
    }
    if ["dji","nano","devices","import","photos"].contains(verb) {
        let common=["--library","--from","--until","--event"]
        let values=Set(common + ["--folder","--device","--source"])
        var allowed=Set(["--library"])
        switch verb {
        case "dji","nano": allowed=values.union(["--videos","--include-other","--count"])
        case "devices": allowed.insert("--folder")
        case "photos": allowed=Set(common+["--pictures","--count","--include-other"])
        default: allowed=Set(common+["--folder","--reference","--device","--videos"])
        }
        var i=1,seen=Set<String>()
        while i<args.count {
            let flag=args[i]
            guard allowed.contains(flag),seen.insert(flag).inserted else{throw failure("未知或重复参数 · "+flag)}
            i+=1
            if values.contains(flag){
                guard i<args.count,!args[i].hasPrefix("--"),!args[i].isEmpty else{throw failure("缺少参数值 · "+flag)}
                i+=1
            }
        }
    }
    func suppliedCamera(_ folder:String)throws->CameraVolume{
        guard let c=CameraVolume.scan(URL(fileURLWithPath:folder)) else{throw failure("请选择相机存储卷或其中的 DCIM 目录")}
        return c
    }
    if verb=="devices" {
        let devices=try arg("--folder").map{[try suppliedCamera($0)]} ?? CameraVolume.mounted()
        try output(try jsonObject(devices))
        return
    }
    let countOnly = ["dji","nano","photos"].contains(verb) && args.contains("--count")
    let lib=try Library(root:root,readOnly:countOnly)
    lib.work.notify={s,_,_ in if !s.contains("分析"){FileHandle.standardError.write(Data((s+"\n").utf8))}}
    var scope=Scope(event:arg("--event") ?? "",from:arg("--from") ?? "",until:arg("--until") ?? "",pictures:!args.contains("--videos"),device:arg("--device") ?? "",managed:!args.contains("--reference"))
    try scope.validate()
    var q=Query(arg("--query") ?? "")
    if !scope.from.isEmpty{q.from=scope.from}
    if !scope.until.isEmpty{q.until=scope.until}
    if !scope.event.isEmpty{q.event=scope.event}
    if !scope.device.isEmpty{q.device=scope.device}
    if !scope.pictures{q.kind="视频"}
    if let s=arg("--status"){q.status=s}
    let id=arg("--id") ?? ""
    func path(_ key:String)throws->URL{
        guard let p=arg(key) else{throw failure("请指定 \(key)")}
        return URL(fileURLWithPath:p).canonical
    }
    switch verb{
    case "status":try output(["root":lib.root.path,"items":lib.state.items.count,"versions":lib.state.editions.count,
                              "draft":try jsonObject(lib.planForSkill(lib.state.draft)),"draftReview":try jsonObject(lib.currentReview()),
                              "draftCustom":try jsonObject(lib.state.draftCustom),"devices":CameraVolume.mounted().map{$0.path},"timeZone":libraryTimeZone.identifier,"photos":photoAccess(),"revision":lib.revision,"bridge":2] as Map)
    case "verify":try output(try lib.checkLibrary(hash:args.contains("--hash")))
    case "history":try output(try jsonObject(lib.state.editions.map(lib.versionForSkill)))
    case "inspect":
        guard let a=lib.state.items[id] else{throw failure("素材不存在")}
        try output(try lib.publicAsset(a))
    case "search":
        let results:[Map]=lib.search(q).compactMap{h in
            guard let a=lib.state.items[h.id] else{return nil}
            let s=a.shots[h.shot]
            return ["id":a.id,"date":a.date,"name":a.name,"device":a.device,"file":a.file,"shot":h.shot,"in":s.start,"out":s.end,"tags":s.tags,"status":a.status,"event":a.event,"thumb":lib.images.child(s.thumb).path]
        }
        try output(["summary":q.summary,"count":results.count,"results":results] as Map)
    case "import","dji","nano","photos":
        func intake() throws -> Intake {
            if verb=="photos"{
                guard ["已允许","部分允许"].contains(photoAccess()) else{throw failure("请先在应用内授权照片访问")}
                scope.pictures=args.contains("--pictures")
                return try lib.photos(scope,onlyCamera:!args.contains("--include-other"),countOnly:args.contains("--count"))
            }
            if verb=="dji" || verb=="nano" {
                guard arg("--source")==nil || arg("--folder")==nil else{throw failure("只选择一个来源")}
                let camera:CameraVolume
                if let dir=arg("--folder"){camera=try suppliedCamera(dir)}
                else{camera=try CameraVolume.select(CameraVolume.mounted(),path:arg("--source"))}
                if verb=="nano" {
                    guard (scope.device.isEmpty || Camera.label(scope.device)=="DJI Nano"),
                          (camera.hint==nil || camera.hint=="DJI Nano") else{throw failure("检测到其他机型，请使用 dji 命令")}
                    scope.device="DJI Nano"
                }
                scope.includeOther=args.contains("--include-other")
                return try lib.ingestCamera(camera,scope:scope,countOnly:args.contains("--count"))
            }
            return try lib.ingest(path("--folder"),scope:scope)
        }
        let report = try countOnly ? intake() : lib.locked { try intake() }
        try output(try jsonObject(report))
        if !report.failed.isEmpty{throw failure(report.summary)}
    case "event":
        guard !scope.from.isEmpty,!scope.until.isEmpty,let name=arg("--name"),!name.isEmpty else{throw failure("请指定起止日期与新事件名")}
        try lib.locked{
            let matches=lib.search(q)
            for h in matches{try lib.edit(h.id,event:name)}
            try lib.persist();try lib.archive()
            try output(["event":name,"count":matches.count] as Map)
        }
    case "scan":try lib.locked{
            let flag:Bool?=args.contains("--raw-angle") ? true:(args.contains("--camera-angle") ? false:nil)
            try lib.rescan(id,forcePixels:flag)
        }
    case "mark":
        try lib.locked{
            try lib.edit(id,status:arg("--status"),pick:arg("--pick").flatMap(Int.init),notes:arg("--notes"),labels:arg("--labels")?.components(separatedBy:","),event:arg("--event"),device:arg("--device"))
            try lib.persist();try lib.archive()
        }
    case "handoff":
        let supplied=args.indices.filter{args[$0]=="--id"}
        guard supplied.allSatisfy({$0+1<args.count}) else{throw failure("需要完整原片指纹")}
        let ids=supplied.map{args[$0+1]}
        let modes=["--draft","--version","--last-import"].filter{args.contains($0)}
        let filtered=["--from","--until","--query","--event","--status","--device"].contains{!(arg($0) ?? "").isEmpty}
        guard modes.count + (ids.isEmpty ? 0:1) + (filtered ? 1:0) == 1,
              (!args.contains("--videos") || filtered) else{throw failure("只指定一个范围，按勾选、筛选、最近导入、草稿或版本交接")}
        let receipt=try lib.locked(snapshot:false){ ()throws->Handoff in
            if args.contains("--draft"){return try lib.createHandoff(mode:"draft")}
            if args.contains("--version"){return try lib.createHandoff(mode:"version",version:arg("--version"))}
            if args.contains("--last-import"){return try lib.createHandoff(mode:"selection",ids:lib.receipt("import").matching)}
            if !ids.isEmpty{return try lib.createHandoff(mode:"selection",ids:ids)}
            let hits=lib.search(q)
            return try lib.createHandoff(mode:"selection",ids:hits.map{$0.id},hits:Dictionary(uniqueKeysWithValues:hits.map{($0.id,$0.shot)}))
        }
        try output(try jsonObject(receipt))
    case "receipt":
        guard ["--id","--latest","--last-import"].filter({args.contains($0)}).count==1 else{throw failure("指定交接单编号、最近交接或最近导入")}
        let token=args.contains("--last-import") ? "import":(args.contains("--latest") ? "latest":id)
        try output(try jsonObject(lib.receipt(token)))
    case "plan","curate":throw failure("自动选片和编排已交给 $vlog-roughcut，请使用 handoff 交接素材")
    case "draft","export","register":
        let result=try lib.locked{ ()throws->Any in
            if args.contains("--expected-revision"), arg("--expected-revision").flatMap(Int.init) != lib.revision{
                throw failure("影像库有新变动，请重新取回素材与草稿")
            }
            if verb=="draft" && (arg("--plan")==nil || args.contains("--music") || args.contains("--keep-draft")){
                throw failure("保存草稿需要明确的 --plan 方案")
            }
            if verb=="register" && (arg("--movie")==nil || arg("--plan")==nil || args.contains("--music")){
                throw failure("请提供成片 --movie、剪辑清单 --plan，定制归档不另加音乐")
            }
            if verb != "register" && args.contains("--movie"){throw failure("请使用 register 原样归档成片")}
            let limit=arg("--limit").flatMap(Double.init)
            if args.contains("--limit") && !(limit.map{$0.isFinite && $0>0} ?? false){throw failure("时长上限无效")}
            let incoming=try arg("--plan")==nil ? lib.state.draft:read(Plan.self,path("--plan"))
            let plan=lib.planForSkill(incoming)
            let review:Review
            if arg("--review") != nil{review=try read(Review.self,path("--review"))}
            else if plan==lib.planForSkill(lib.state.draft){review=try lib.currentReview()}
            else{review=Review()}
            if verb=="export",arg("--plan")==nil,lib.state.draftCustom != nil{throw failure("当前是定制成片，请交给粗剪按原规格续剪")}
            if verb=="draft"{
                try lib.storePlan(plan,review:review)
                return ["draft":try jsonObject(plan),"revision":lib.revision] as Map
            }
            return try jsonObject(lib.render(plan,script:script,music:arg("--music").map{URL(fileURLWithPath:$0)},review:review,keepDraft:args.contains("--keep-draft"),
                                            movie:verb=="register" ? try path("--movie"):nil,notes:arg("--notes") ?? "",limit:limit))
        }
        try output(result)
    default:throw failure("未知命令，使用 help 查看")
    }
}
