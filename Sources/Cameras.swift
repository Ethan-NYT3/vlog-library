import Foundation

/// Families are stable library labels. A DJI filename does not encode a particular camera.
enum Camera {
    static let generic = "DJI"
    static let families = ["DJI Nano", "DJI Pocket", "DJI Action"]
    static let patterns: [(String, String)] = [
        ("DJI Pocket", #"(?<![a-z])(?:(?:dji|osmo)[\s_.-]*){0,2}pocket(?:[\s_.-]*\d+(?:p|[\s_.-]*pro)?)?(?![a-z])|口袋相机|灵眸"#),
        ("DJI Action", #"(?<![a-z])(?:(?:dji|osmo)[\s_.-]*){0,2}action(?:[\s_.-]*\d+(?:[\s_.-]*pro)?)?(?![a-z])|运动相机"#),
        ("DJI Nano", #"(?<![a-z])(?:(?:dji|osmo)[\s_.-]*){0,2}nano(?:[\s_.-]*\d+)?(?![a-z])"#)
    ]
    static let brandPattern = #"(?<![a-z])(?:dji|osmo)(?![a-z])|大疆"#
    static func has(_ pattern:String, _ text:String) -> Bool {
        text.range(of:pattern, options:[.regularExpression,.caseInsensitive]) != nil
    }
    static func family(_ text:String) -> String? {
        let hits = patterns.filter { has($0.1,text) }
        return hits.count == 1 ? hits[0].0 : nil
    }
    static func isDJIName(_ name:String) -> Bool {
        has(#"^(?:DJI|OSMO)(?:[_-]|\d)"#,name)
    }
    static func isDJIFolder(_ name:String) -> Bool {
        has(#"^(?:\d{3})?(?:DJI|OSMO)(?:[_ -]|\d|$)"#,name)
    }
    static func label(_ text:String) -> String {
        let s=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if s.isEmpty || s.lowercased()=="auto" || s=="自动识别" {return ""}
        if let f=family(s) {return f}
        if ["dji","osmo","大疆"].contains(s.lowercased()) {return generic}
        if ["iphone","苹果手机"].contains(s.lowercased()) {return "iPhone"}
        return safeName(s,fallback:"其他")
    }
    static func matches(_ filter:String, _ actual:String) -> Bool {
        let expected=label(filter)
        if expected==generic {
            return has(brandPattern, actual) || family(actual) != nil
        }
        return expected.caseInsensitiveCompare(label(actual)) == .orderedSame
    }
    // Only known, non-identifying names are persisted. Never retain arbitrary EXIF tags or serials.
    static func metadata(make:String?, model:String?) -> String? {
        let maker=make ?? "", name=model ?? ""
        let joined=maker+" "+name
        if has(brandPattern,joined) || has(#"^(?:pocket|action|nano)(?:[ _-]?\d|$)"#,name) {
            return family(joined) ?? generic
        }
        if name.lowercased().hasPrefix("iphone") {return "iPhone"}
        if maker.lowercased().contains("gopro") || name.lowercased().hasPrefix("gopro") {return "GoPro"}
        if maker.lowercased().contains("insta360") {return "Insta360"}
        return nil
    }
    // Some MOV writers expose mdta to AVFoundation only as numeric iTunes keys.
    // Ask ffprobe for these specific fields, never infer a model from free-form titles.
    static func probeModel(_ url:URL) -> String? {
        let env=ProcessInfo.processInfo.environment
        let dirs=env["VLOG_LIBRARY_FFMPEG_DIR"].map{[$0]} ??
            ["/opt/homebrew/bin","/usr/local/bin","/opt/local/bin"]+(env["PATH"] ?? "").components(separatedBy:":")
        guard let binary=dirs.filter({$0.hasPrefix("/")}).map({URL(fileURLWithPath:$0).child("ffprobe")})
            .first(where:{files.isExecutableFile(atPath:$0.path)}) else{return nil}
        let process=Process(),pipe=Pipe()
        process.executableURL=binary
        process.arguments=["-v","error","-protocol_whitelist","file","-f","mov","-show_entries",
            "format_tags=make,model,com.apple.quicktime.make,com.apple.quicktime.model","-of","json",url.path]
        process.standardInput=FileHandle.nullDevice
        process.standardError=FileHandle.nullDevice
        process.standardOutput=pipe
        let completed=DispatchSemaphore(value:0)
        process.terminationHandler={ _ in completed.signal() }
        do{try process.run()}catch{return nil}
        guard completed.wait(timeout:.now()+8) == .success else{
            if process.isRunning{process.terminate()}
            return nil
        }
        guard process.terminationStatus==0,let data=try? pipe.fileHandleForReading.read(upToCount:65536),
              let info=try? JSONSerialization.jsonObject(with:data) as? Map,let format=info["format"] as? Map,
              let tags=format["tags"] as? [String:String] else{return nil}
        return metadata(make:tags["com.apple.quicktime.make"] ?? tags["make"],
                        model:tags["com.apple.quicktime.model"] ?? tags["model"])
    }
    static func classify(name:String, scope:Scope, embedded:String?, photoLibrary:Bool) -> (label:String, source:String) {
        let manual=label(scope.device)
        if !manual.isEmpty {return (manual,"手动指定")}
        if let model=embedded, model != generic {return (model,"相机元数据")}
        let brand=embedded==generic || isDJIName(name) || scope.djiOnly
        if brand, let f=family((name as NSString).deletingPathExtension) {
            return (f,"文件名标识")
        }
        if let f=scope.cameraHint, brand || scope.includeOther {
            return (f,"存储卷或来源目录")
        }
        if brand {return (generic,embedded==generic ? "相机元数据":"DJI 来源，型号待确认")}
        if name.uppercased().hasPrefix("IMG_") {return ("iPhone","文件名推测")}
        return photoLibrary ? ("系统照片","系统照片"):("其他","未识别")
    }
}

/// A mounted volume can be a generic card. Detect it without opening any video or photo.
struct CameraVolume: Codable {
    let path:String
    let name:String
    let hint:String?
    let recognized:Bool
    var directory:URL { URL(fileURLWithPath:path,isDirectory:true) }

    static func scan(_ input:URL) -> CameraVolume? {
        guard isFolder(input) else{return nil}
        let root=input.canonical
        let isDCIM=root.lastPathComponent.uppercased()=="DCIM"
        let volume=isDCIM ? root.deletingLastPathComponent():root
        let dcim:URL
        if isDCIM {dcim=root}
        else if let found=children(volume).first(where:{$0.lastPathComponent.uppercased()=="DCIM"}) {dcim=found}
        else{return nil}
        guard dcim.inside(volume),isFolder(dcim),!dcim.pathComponents.contains(where:{$0.lowercased().hasSuffix(".photoslibrary")}) else{return nil}
        let label=volume.lastPathComponent
        let entries=children(dcim)
        let subdirs=entries.filter(isFolder)
        let known=Set(subdirs.compactMap{Camera.family($0.lastPathComponent)} + [Camera.family(label)].compactMap{$0})
        let hint=known.count==1 ? known.first : nil
        func brandedFile(_ file:URL) -> Bool {
            Camera.isDJIName(file.lastPathComponent) && supported.contains(file.pathExtension.lowercased())
        }
        let recognized=Camera.has(Camera.brandPattern,label) || hint != nil ||
            subdirs.contains{Camera.isDJIFolder($0.lastPathComponent)} ||
            entries.contains(where:brandedFile) ||
            subdirs.prefix(64).contains {children($0).contains(where:brandedFile)}
        return CameraVolume(path:dcim.path,name:label,hint:hint,recognized:recognized)
    }
    private static func isFolder(_ url:URL) -> Bool {
        let flags=try? url.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        return flags?.isDirectory==true && flags?.isSymbolicLink==false
    }
    private static func children(_ url:URL) -> [URL] {
        (try? files.contentsOfDirectory(at:url,includingPropertiesForKeys:[.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles])) ?? []
    }
    static func mounted() -> [CameraVolume] {
        var roots=files.mountedVolumeURLs(includingResourceValuesForKeys:[.volumeIsLocalKey],options:[.skipHiddenVolumes]) ?? []
        roots += children(URL(fileURLWithPath:"/Volumes")).filter(isFolder)
        return roots.filter {url in
            url.path.hasPrefix("/Volumes/") && url.canonical.path.hasPrefix("/Volumes/") &&
                (try? url.resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal) != false
        }.map{$0.canonical}.uniqued().compactMap(scan).sorted{$0.path<$1.path}
    }
    static func select(_ cameras:[CameraVolume], path:String?) throws -> CameraVolume {
        if let path=path,!path.isEmpty {
            guard let chosen=cameras.first(where:{$0.path==path}) else{throw failure("相机或存储卡已断开，请重新选择来源")}
            return chosen
        }
        guard cameras.count==1,let only=cameras.first else{throw failure(cameras.isEmpty ? "未检测到相机或存储卡，请检查文件传输模式或选择本地目录":"检测到多个来源，请明确选择一个存储卷")}
        return only
    }
}

extension Library {
    func ingestCamera(_ camera:CameraVolume, scope requested:Scope,countOnly:Bool=false) throws -> Intake {
        var scope=requested
        guard let current=CameraVolume.scan(camera.directory),current.path==camera.path else{throw failure("存储设备已断开或更改，请重新检测")}
        scope.djiOnly=true
        scope.managed=true
        scope.cameraHint=current.hint
        if !countOnly {return try ingest(current.directory,scope:scope)}
        try scope.validate()
        let scan=try sources(current.directory,scope:scope)
        var tally=Intake(countOnly:true,library:root.path)
        for (n,url) in scan.enumerated() {
            try work.check()
            work.notify("检查相机文件 \(n+1)/\(scan.count)",n,scan.count)
            do {
                try autoreleasepool {
                    let stat=try FileStat(url)
                    if !scope.from.isEmpty || !scope.until.isEmpty {
                        let name=url.lastPathComponent
                        let date=try cameraDate(name) ?? Media(path:url,name:name,defaultDate:stat.modified).date
                        if !scope.includes(date){tally.filtered+=1;return}
                    }
                    if videoExt.contains(url.pathExtension.lowercased()){tally.videos+=1}else{tally.photos+=1}
                    tally.bytes+=stat.bytes
                }
            }catch{tally.failed.append(url.lastPathComponent+" · "+error.localizedDescription)}
        }
        return tally
    }
}
