import Foundation
import CoreGraphics
import ImageIO

extension Library {
    func validate(_ plan:Plan,export:Bool=false)throws{
        guard !plan.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              !plan.style.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{throw failure("请提供片名和创作风格")}
        guard ["横屏","竖屏","方形"].contains(plan.aspect),plan.cuts.count<=180 else{throw failure("请使用横屏、竖屏或方形，最多 180 个镜头")}
        if export && plan.cuts.isEmpty{throw failure("请先加入镜头")}
        for c in plan.cuts{
            guard let a=state.items[c.id], a.status != "拒选", c.start.isFinite, c.end.isFinite,
                  c.start>=0,c.start+0.05<=c.end,c.end<=a.duration+0.002 else {throw failure("存在已拒选、缺失或时间区间无效的镜头，请核对剪辑方案")}
            guard a.shots.indices.contains(c.shot),!c.reason.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {throw failure("缺少有效的采样点或镜头说明")}
            if export && !a.available{throw failure("\(a.name) 已离线或修改。请连接磁盘或重新导入。")}
        }
    }
    func storePlan(_ plan:Plan,review:Review)throws{
        try validate(plan,export:true)
        let checked=try review.validated(for:plan,root:root)
        state.draftReview=checked
        state.draftCustom=nil
        state.draft=plan
        try persist()
        try archive()
    }
    func render(_ plan:Plan,script:URL,music:URL?=nil,review:Review,keepDraft:Bool=false,
                movie:URL?=nil,notes:String="",limit:Double?=nil)throws->Edition{
        try validate(plan,export:true)
        var checked=try review.validated(for:plan,root:root)
        if let audio=music?.canonical {
            let song=Soundtrack(file:audio.path,sha256:try fingerprint(audio,work:work))
            if let expected=checked.soundtrack, song != expected{throw failure("配乐路径或指纹已变化，请核对音源")}
            checked.soundtrack=song
        }else if checked.soundtrack != nil{
            throw failure("上版带有配乐，请交给粗剪确认沿用、换曲或只保留原声")
        }
        guard let python=["/opt/homebrew/bin/python3","/usr/local/bin/python3","/opt/local/bin/python3","/usr/bin/python3"].first(where:files.isExecutableFile(atPath:)),script.exists else{throw failure("缺少本地导出组件，请重新构建应用")}
        let uuid=UUID().uuidString
        let version=stamp(Date(),"yyyyMMdd-HHmmss")+"-"+String(uuid.prefix(5))
        let sourceIDs=plan.cuts.map{$0.id}.uniqued()
        let eventDirs=Set(sourceIDs.compactMap{state.items[$0]}.map{eventFolder($0)})
        let parent=eventDirs.count==1 ? eventDirs.first!:root.child("跨事件作品")
        let out=parent.child("05 成片").child(safeName(plan.name)).child(version)
        let drafts=parent.child("04 剪辑工程").child(safeName(plan.name))
        let temp=staging.child("render-"+uuid)
        guard out.inside(root),drafts.inside(root),temp.inside(root) else{throw failure("导出目录不在影像库内")}
        try folder(temp)
        defer{if temp.exists{try? files.removeItem(at:temp)}}
        let estimate:Int64
        if let input=movie {
            guard input.pathExtension.lowercased()=="mp4",music==nil else{throw failure("定制归档只接收已完成的 MP4，不重复混音")}
            estimate=try FileStat(input).bytes+512_000_000
        }else{
            estimate=Int64(plan.cuts.reduce(0.0){$0+$1.end-$1.start}*9_000_000)+512_000_000
        }
        let free=(try files.attributesOfFileSystem(forPath:temp.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        if free<estimate{throw failure("可用空间不足，导出需要保留约 \(estimate/1_000_000) MB")}
        var proxies=[String:URL]()
        defer{for p in proxies.values where p.exists {try? files.removeItem(at:p)}}
        for (i,id) in sourceIDs.enumerated(){
            let a=state.items[id]!
            work.notify("校验原片 \(i+1)/\(sourceIDs.count) · \(a.name)",i,sourceIDs.count)
            guard try fingerprint(a.path,work:work)==id else{throw failure("原片指纹已变 · \(a.name)")}
            if movie==nil && a.kind=="照片"{
                guard let src=CGImageSourceCreateWithURL(a.path as CFURL,nil),let pic=CGImageSourceCreateThumbnailAtIndex(src,0,[
                    kCGImageSourceThumbnailMaxPixelSize:3840,kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true
                ] as CFDictionary) else{throw failure("照片无法读取 · \(a.name)")}
                let p=staging.child(uuid+"-"+id+".jpg")
                try saveJPG(pic,to:p);proxies[id]=p
            }
        }
        let rows:[Map]=plan.cuts.map{c in
            let a=state.items[c.id]!
            var m:Map=["id":a.id,"file":a.file,"name":a.name,"kind":a.kind,"date":a.date,"device":a.device,
                "usePixels":a.usePixels ?? false,"duration":a.duration,"start":c.start,"end":c.end,"reason":c.reason]
            if let p=proxies[c.id]{m["proxy"]=p.path}
            return m
        }
        var job:Map=["plan":try jsonObject(plan),"rows":rows,"music":checked.soundtrack?.file ?? ""]
        if let input=movie {
            let copy=temp.child("成片.mp4")
            let sha=try fingerprint(input,copyTo:copy,work:work)
            guard !sourceIDs.contains(sha),try fingerprint(copy,work:work)==sha else{throw failure("定制成片与原片相同或归档副本校验失败")}
            job["sha256"]=sha
            job["notes"]=String(notes.prefix(4000))
        }
        try JSONSerialization.data(withJSONObject:job).write(to:temp.child("job.json"))
        let proc=Process()
        proc.executableURL=URL(fileURLWithPath:python)
        proc.arguments=["-I","-B",script.path]
        proc.currentDirectoryURL=temp
        proc.standardInput=FileHandle.nullDevice
        let errorPipe=Pipe()
        proc.standardError=errorPipe
        try proc.run()
        var last="",cancelled=false
        while proc.isRunning{
            Thread.sleep(forTimeInterval:0.2)
            if !cancelled,(try? work.check())==nil {
                cancelled=true
                try? Data().write(to:temp.child("stop"))
                work.notify("将于当前镜头结束后停止",0,1)
            }
            if !cancelled,let bytes=try? Data(contentsOf:temp.child("status.json")),
               let msg=try? JSONSerialization.jsonObject(with:bytes) as? [Any],msg.count==3,let s=msg[0] as? String,
               s != last,let n=msg[1] as? Int,let max=msg[2] as? Int{
                last=s;work.notify(s,n,max)
            }
        }
        proc.waitUntilExit()
        try work.check()
        guard proc.terminationStatus==0 else{
            let err=String(data:errorPipe.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? ""
            throw failure("导出失败 · "+String(err.suffix(850)))
        }
        let report=try JSONSerialization.jsonObject(with:Data(contentsOf:temp.child("校验.json"))) as? Map
        guard let length=report?["length"] as? Double,report?["decoded"] as? Bool==true,
              temp.child("成片.mp4").exists else{throw failure("未通过视频完整性检查")}
        if let max=limit,length>max {throw failure("成片实际时长超过要求，未登记新版本")}
        var custom:Delivery?
        if movie != nil {
            let actual=try read(Delivery.self,temp.child("校验.json"))
            guard actual.sha256 == job["sha256"] as? String,actual.resolution.count==2 else{throw failure("定制成片校验不一致")}
            custom=actual
        }
        for id in sourceIDs where state.items[id]?.available != true{throw failure("导出时原片发生变化")}
        if let audio=checked.soundtrack,try fingerprint(URL(fileURLWithPath:audio.file),work:work) != audio.sha256{
            throw failure("导出时配乐发生变化，未登记新版本")
        }
        let edition=Edition(version:version,path:out.path,date:stamp(),length:length,plan:plan,review:checked,custom:custom)
        if checked.hasChoices {
            var record=checked
            record.version=version
            try save(record,to:temp.child("粗剪取舍.json"))
        }
        try save(edition,to:temp.child("剪辑工程.json"))
        try folder(out.deletingLastPathComponent())
        try folder(drafts)
        try files.moveItem(at:temp,to:out)
        for id in sourceIDs{state.items[id]?.used.append(version)}
        state.editions.insert(edition,at:0)
        if !keepDraft {state.draft=plan; state.draftReview=checked; state.draftCustom=custom}
        try persist()
        try save(edition,to:drafts.child(version+".json"))
        try archive()
        return edition
    }
}
