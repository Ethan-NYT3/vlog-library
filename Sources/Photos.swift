import Foundation
import Photos

func photoAccess()->String{
    switch PHPhotoLibrary.authorizationStatus(for:.readWrite) {
    case .authorized:return "已允许"
    case .limited:return "部分允许"
    case .notDetermined:return "尚未授权"
    default:return "未允许"
    }
}
private func requireAccess() throws {
    if PHPhotoLibrary.authorizationStatus(for:.readWrite) == .notDetermined {
        let wait=DispatchSemaphore(value:0)
        DispatchQueue.main.async{
            PHPhotoLibrary.requestAuthorization(for:.readWrite){_ in wait.signal()}
        }
        guard wait.wait(timeout:.now()+180) == .success else{throw failure("等待照片授权超时，请授权后重试")}
    }
    guard [.authorized,.limited].contains(PHPhotoLibrary.authorizationStatus(for:.readWrite)) else{
        throw failure("请在 系统设置 › 隐私与安全性 › 照片 中允许「我的影像库」访问，或把导出的原片放到文件夹导入。")
    }
}
private final class Sink {
    let ready=DispatchSemaphore(value:0)
    let lock=NSLock()
    var handle:FileHandle?
    var issue:Error?
    var last=Date()
    init(_ url:URL)throws{
        try Data().write(to:url,options:.withoutOverwriting)
        handle=try FileHandle(forWritingTo:url)
    }
    func write(_ data:Data){
        lock.lock(); defer{lock.unlock()}
        guard issue==nil else{return}
        do{try handle?.write(contentsOf:data);last=Date()}catch{issue=error}
    }
    func finish(_ error:Error?){
        lock.lock()
        issue=issue ?? error
        lock.unlock()
        ready.signal()
    }
    func check()throws{
        lock.lock(); defer{lock.unlock()}
        if let e=issue{throw e}
        if Date().timeIntervalSince(last)>300{throw failure("iCloud 传输长时间无数据，请检查网络后重试")}
    }
    func close()throws{
        lock.lock();defer{lock.unlock()}
        try handle?.synchronize()
        try handle?.close()
        handle=nil
    }
}
extension Library {
    private func fetchOriginal(_ resource:PHAssetResource,to target:URL,index:Int,total:Int)throws{
        let options=PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed=true
        let work=self.work
        options.progressHandler={f in work.notify("iCloud 原片 \(index+1)/\(total) · \(Int(f*100))%",index,total)}
        let sink=try Sink(target)
        let manager=PHAssetResourceManager.default()
        let request=manager.requestData(for:resource,options:options,dataReceivedHandler:sink.write,completionHandler:sink.finish)
        do {
            while sink.ready.wait(timeout:.now()+0.35) == .timedOut{
                try work.check();try sink.check()
            }
            try sink.check();try sink.close()
        } catch {
            manager.cancelDataRequest(request)
            try? sink.close()
            throw error
        }
    }
    /// Public PhotoKit APIs only. There is no change transaction against the Photos library.
    func photos(_ scope:Scope,onlyCamera:Bool=true,countOnly:Bool=false)throws->Intake{
        try scope.validate()
        guard let start=formatter("yyyy-MM-dd").date(from:scope.from),
              let last=formatter("yyyy-MM-dd").date(from:scope.until),
              let end=clockCalendar.date(byAdding:.day,value:1,to:last) else{throw failure("请先指定手机素材的起止日期")}
        if !countOnly {try beginImport()}
        try requireAccess()
        let options=PHFetchOptions()
        options.predicate=NSPredicate(format:"creationDate >= %@ AND creationDate < %@",start as NSDate,end as NSDate)
        options.sortDescriptors=[NSSortDescriptor(key:"creationDate",ascending:true)]
        options.includeHiddenAssets=false
        options.includeAssetSourceTypes=[.typeUserLibrary]
        let results=PHAsset.fetchAssets(with:options)
        var report=Intake(countOnly:countOnly,library:root.path)
        var indexed=[String:String]()
        for item in state.items.values where !item.photoIDs.isEmpty && item.available{
            for id in item.photoIDs{indexed[id]=item.id}
        }
        var local=scope
        local.managed=true
        var done=false
        defer{ if !done && !countOnly {try? persist();try? archive()} }
        for n in 0..<results.count{
            try work.check()
            let a=results.object(at:n)
            let pid=digest("PhotoKit "+a.localIdentifier)
            if a.isHidden || a.mediaSubtypes.contains(.videoScreenRecording) ||
                a.mediaSubtypes.contains(.photoScreenshot) ||
                (a.mediaType != .video && !(a.mediaType == .image && scope.pictures)){
                report.filtered+=1;continue
            }
            let res=PHAssetResource.assetResources(for:a)
            let type:PHAssetResourceType = a.mediaType == .video ? .video:.photo
            guard let r=res.first(where:{$0.type==type}) else{report.failed.append("第 \(n+1) 项缺少原始资源");continue}
            let name=r.originalFilename
            if onlyCamera && !name.uppercased().hasPrefix("IMG_"){report.filtered+=1;continue}
            if let ref=indexed[pid]{report.skipped+=1;report.matching.append(ref);continue}
            let ext=(name as NSString).pathExtension.lowercased()
            guard supported.contains(ext) else{report.failed.append(name+" · 暂不支持此格式");continue}
            if countOnly {report.added+=1;continue}
            let tmp=staging.child(UUID().uuidString+"."+ext)
            defer{if tmp.exists{try? files.removeItem(at:tmp)}}
            do{
                work.notify("读取原片 · \(name)",n,results.count)
                try fetchOriginal(r,to:tmp,index:n,total:results.count)
                local.device=""
                try autoreleasepool { try add(tmp,name:name,scope:local,number:n,total:results.count,report:&report,photoID:pid,photoDate:a.creationDate) }
            }catch{
                try work.check()
                report.failed.append(name+" · "+error.localizedDescription)
            }
        }
        if !countOnly{try persist();try archive();try rememberImport(report)}
        done=true;return report
    }
}
