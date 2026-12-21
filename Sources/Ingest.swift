import Foundation

struct Intake: Codable {
    var added=0, skipped=0, linked=0, filtered=0
    var failed=[String]()
    var matching=[String]()
    var bytes:Int64=0
    var countOnly=false
    var videos=0, photos=0
    var library:String?
    var summary:String {
        "新增 \(added) · 已有 \(skipped) · 更新位置 \(linked) · 范围外 \(filtered) · 失败 \(failed.count)"
    }
}
struct Scope {
    var event=""
    var from=""
    var until=""
    var pictures=true
    var device=""
    var managed=true
    var djiOnly=false
    var includeOther=false
    var cameraHint:String?
    func includes(_ d:Date)->Bool{
        let day=stamp(d,"yyyy-MM-dd")
        return (from.isEmpty || day>=from) && (until.isEmpty || day<=until)
    }
    func validate()throws{
        for s in [from,until] where !s.isEmpty {
            guard let d=formatter("yyyy-MM-dd").date(from:s), stamp(d,"yyyy-MM-dd")==s else{throw failure("日期格式需为 年-月-日")}
        }
        if !from.isEmpty && !until.isEmpty && from>until {throw failure("截止日期早于开始日期")}
    }
}
extension Library {
    func sources(_ dir:URL,scope:Scope) throws->[URL]{
        let dir=dir.canonical
        guard dir != root,!dir.inside(root),!dir.pathComponents.contains(where:{$0.lowercased().hasSuffix(".photoslibrary")}) else{
            throw failure("请选择素材来源目录。照片图库请通过 iPhone 入口访问。")
        }
        var issues=[String]()
        guard let it=files.enumerator(at:dir,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey],options:[.skipsHiddenFiles,.skipsPackageDescendants],errorHandler:{u,e in issues.append(u.lastPathComponent+" · "+e.localizedDescription);return true}) else{throw failure("目录不可读")}
        var result=[URL]()
        for case let p as URL in it {
            try work.check()
            let flags=try p.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey])
            if flags.isSymbolicLink == true || p.standardizedFileURL.path==root.path || p.pathExtension.lowercased()=="photoslibrary" {
                it.skipDescendants(); continue
            }
            let ext=p.pathExtension.lowercased()
            guard flags.isRegularFile==true, videoExt.contains(ext) || (scope.pictures && imageExt.contains(ext)) else{continue}
            if scope.djiOnly && !scope.includeOther && !Camera.isDJIName(p.lastPathComponent){continue}
            if p.inside(dir) {result.append(p)}
        }
        if !issues.isEmpty {throw failure("部分目录无法读取 · "+issues.prefix(3).joined(separator:" / "))}
        return result.sorted{($0.lastPathComponent,$0.path)<($1.lastPathComponent,$1.path)}
    }
    func ingest(_ dir:URL,scope input:Scope)throws->Intake{
        var scope=input
        if scope.cameraHint==nil && !scope.djiOnly {
            scope.cameraHint=Camera.family(dir.lastPathComponent)
        }
        try scope.validate()
        work.notify("正在查找原片",0,1)
        try beginImport()
        let list=try sources(dir,scope:scope)
        guard !list.isEmpty else{
            throw failure(scope.djiOnly && !scope.includeOther ? "没有识别到 DJI 原片。若已自定义文件名，请确认来源后勾选「包含其他文件名」。":"此目录没有符合条件的原片，请检查所选目录和文件类型")
        }
        var report=Intake(library:root.path)
        for (n,p) in list.enumerated(){
            do{
                try work.check()
                try autoreleasepool { try add(p,name:p.lastPathComponent,scope:scope,number:n,total:list.count,report:&report) }
            }catch{
                do{try work.check()}catch{try persist();try archive();throw error}
                report.failed.append(p.lastPathComponent+" · "+error.localizedDescription)
            }
        }
        try persist();try archive()
        try rememberImport(report)
        return report
    }
    func add(_ file:URL,name:String,scope:Scope,number:Int,total:Int,report:inout Intake,photoID:String?=nil,photoDate:Date?=nil) throws {
        let stat=try FileStat(file)
        func message(_ text:String){work.notify("\(number+1)/\(total)  \(text) · \(name)",number,total)}
        if let knownDate=photoDate ?? cameraDate(name),!scope.includes(knownDate){report.filtered+=1;return}
        if let prev=state.items.values.first(where:{$0.file==file.path && $0.available}),scope.includes(formatter("yyyy-MM-dd HH:mm:ss").date(from:prev.date) ?? stat.modified) {
            report.skipped+=1;report.matching.append(prev.id);return
        }
        let media=try Media(path:file,name:name,photoDate:photoDate,defaultDate:stat.modified)
        guard scope.includes(media.date) else{report.filtered+=1;return}
        let identified=Camera.classify(name:name,scope:scope,embedded:media.camera,photoLibrary:photoID != nil)
        let device=identified.label
        let day=stamp(media.date,"yyyy-MM-dd")
        let event=scope.event.isEmpty ? day:safeName(scope.event)
        let tmp=staging.child(UUID().uuidString+"."+file.pathExtension)
        defer{if tmp.exists{try? files.removeItem(at:tmp)}}
        // For equal-size candidates, hash before copying to avoid unnecessary transfers.
        let maybeKnown=state.items.values.contains{$0.bytes==stat.bytes}
        let copyFirst=scope.managed && !maybeKnown
        message(copyFirst ? "复制并校验":"计算指纹")
        let sha=try fingerprint(file,copyTo:copyFirst ? tmp:nil,work:work)
        var prior=state.items[sha]
        if var old=prior, old.available {
            var changed=false
            if let pid=photoID,!old.photoIDs.contains(pid){old.photoIDs.append(pid);changed=true}
            if photoID==nil,!old.sources.contains(file.path){old.sources.append(file.path);changed=true}
            if changed{state.items[sha]=old;try persist()}
            report.skipped+=1;report.matching.append(sha);return
        }
        if scope.managed {
            if !copyFirst {
                message("复制原片")
                guard try fingerprint(file,copyTo:tmp,work:work)==sha else{throw failure("原片在传输期间变化")}
            }
            message("复核副本")
            guard try fingerprint(tmp,work:work)==sha else{throw failure("副本校验失败，未入库")}
        }
        try work.check()
        if prior==nil{
            message("本地识别")
            let (shots,summary)=try analyse(media,id:sha){i,t in
                if i%3==0{message("分析 \(i)/\(t)")}
            }
            var a=Asset(id:sha,file:file.path,name:name,bytes:stat.bytes,modified:stat.modified.timeIntervalSince1970,
                managed:scope.managed,device:device,date:stamp(media.date),dateSource:media.source,event:event,
                kind:media.isPhoto ? "照片":"视频",duration:media.duration,width:media.width,height:media.height,shots:shots)
            a.deviceSource=identified.source
            a.pick=shots.count/2
            a.analysis=summary
            a.history=["\(stamp()) · 已建索引"]
            prior=a
        }
        guard var item=prior,try FileStat(file)==stat else{throw failure("原片已发生变化")}
        let isNew=state.items[sha]==nil
        if scope.managed {
            let dest=eventFolder(item).child("01 原片").child(safeName(item.device))
            guard dest.inside(root) else{throw failure("归档路径无效")}
            try folder(dest)
            let base=safeName((name as NSString).deletingPathExtension)
            let ext=file.pathExtension.lowercased()
            guard supported.contains(ext) else{throw failure("不支持的素材类型")}
            var path=dest.child("\(base)_\(sha.prefix(12)).\(ext)")
            if path.exists,try fingerprint(path,work:work) != sha {
                path=dest.child("\(base)_\(UUID().uuidString).\(ext)")
            }
            if !path.exists {try files.moveItem(at:tmp,to:path)}
            item.file=path.path
            item.modified=try FileStat(path).modified.timeIntervalSince1970
            report.bytes+=stat.bytes
        }else{
            item.file=file.path
            item.modified=stat.modified.timeIntervalSince1970
        }
        item.managed=scope.managed
        if let id=photoID {item.photoIDs=(item.photoIDs+[id]).uniqued()}
        else{item.sources=(item.sources+[file.path]).uniqued()}
        if !isNew {item.history.append("\(stamp()) · 已校验并更新原片位置")}
        state.items[sha]=item
        try persist()
        if isNew{report.added+=1}else{report.linked+=1}
        report.matching.append(sha)
    }
    func rescan(_ id:String,forcePixels:Bool?=nil)throws{
        guard var a=state.items[id],a.available,try fingerprint(a.path,work:work)==id else{throw failure("原片不在原位置或指纹已变化")}
        let usePixels=forcePixels ?? a.usePixels ?? false
        let media=try Media(path:a.path,name:a.name,usePixels:usePixels)
        let (shots,note)=try analyse(media,id:id,dense:true){i,t in self.work.notify("精扫 · \(i)/\(t)",i,t)}
        let t=a.selected.time
        a.shots=shots
        if let flag=forcePixels{
            a.usePixels=flag
            a.width=media.width;a.height=media.height
            a.history.append(stamp()+(flag ? " · 忽略方向标记，使用原始像素方向":" · 使用设备方向标记"))
        }
        a.pick=shots.indices.min{abs(shots[$0].time-t)<abs(shots[$1].time-t)} ?? 0
        for i in state.draft.cuts.indices where state.draft.cuts[i].id==id{
            let c=state.draft.cuts[i],center=(c.start+c.end)/2
            let n=shots.indices.min{abs(shots[$0].time-center)<abs(shots[$1].time-center)} ?? 0
            state.draft.cuts[i].shot=n
            state.draft.cuts[i].thumb=shots[n].thumb
        }
        a.analysis=note
        a.history.append("\(stamp()) · 精扫 · 选片状态保留")
        state.items[id]=a
        try persist();try archive()
    }
}
