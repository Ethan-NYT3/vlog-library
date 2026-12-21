import Foundation
import CryptoKit
import Darwin

typealias Map = [String: Any]
let files = FileManager.default
let libraryTimeZone = TimeZone.current
var clockCalendar: Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = libraryTimeZone
    return cal
}
func formatter(_ fmt: String) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier:"en_US_POSIX")
    f.timeZone = libraryTimeZone
    f.dateFormat = fmt
    f.isLenient = false
    return f
}
func stamp(_ date: Date = Date(),_ format: String = "yyyy-MM-dd HH:mm:ss") -> String {
    formatter(format).string(from: date)
}
func failure(_ text: String) -> NSError {
    NSError(domain:"LocalFilmLibrary", code:1, userInfo:[NSLocalizedDescriptionKey:text])
}
func safeName(_ input: String, fallback: String = "未命名") -> String {
    let cleaned = input.components(separatedBy:CharacterSet(charactersIn:"/\\:\n\r\t").union(.controlCharacters)).joined(separator:" ")
        .trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:".")))
    return cleaned.isEmpty ? fallback : String(cleaned.prefix(52))
}
func folder(_ url: URL) throws {
    try files.createDirectory(at:url, withIntermediateDirectories:true, attributes:[.posixPermissions:0o700])
}
extension URL {
    var exists: Bool { files.fileExists(atPath:path) }
    func child(_ s:String) -> URL { appendingPathComponent(s) }
    var canonical: URL { standardizedFileURL.resolvingSymlinksInPath() }
    func inside(_ base:URL) -> Bool { canonical.path.hasPrefix(base.canonical.path + "/") }
}
func encode<T:Encodable>(_ item:T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys,.withoutEscapingSlashes]
    return try encoder.encode(item)
}
func jsonObject<T:Encodable>(_ item:T) throws -> Any { try JSONSerialization.jsonObject(with:encode(item),options:.fragmentsAllowed) }
func save<T:Encodable>(_ v:T, to p:URL) throws { try encode(v).write(to:p,options:.atomic) }
func read<T:Decodable>(_ type:T.Type,_ path:URL) throws -> T {
    try JSONDecoder().decode(type,from:Data(contentsOf:path))
}
func csv(_ rows:[[String]],_ path:URL) throws {
    let data = rows.map{ row in row.map{ s in
        let safe = "=+-@\t\r".contains(s.first ?? " ") ? "'" + s : s
        return "\"" + safe.replacingOccurrences(of:"\"",with:"\"\"") + "\""
    }.joined(separator:",") }.joined(separator:"\r\n")
    try ("\u{FEFF}" + data + "\r\n").write(to:path,atomically:true,encoding:.utf8)
}
func digest(_ s:String) -> String { hex(SHA256.hash(data:Data(s.utf8))) }
func hex(_ h:SHA256.Digest) -> String { h.map{String(format:"%02x",$0)}.joined() }
struct FileStat:Equatable {
    let bytes:Int64
    let modified:Date
    init(_ p:URL) throws {
        let a = try files.attributesOfItem(atPath:p.path)
        guard a[.type] as? FileAttributeType == .typeRegular, let b = a[.size] as? NSNumber, b.int64Value>0, let d = a[.modificationDate] as? Date else {
            throw failure("文件为空或不是普通文件 · \(p.lastPathComponent)")
        }
        bytes=b.int64Value; modified=d
    }
}
final class Work {
    private let lock = NSLock()
    private var stop = false
    var notify: (String,Int,Int) -> Void = { _,_,_ in }
    func cancel(){ lock.lock(); stop=true; lock.unlock() }
    func check() throws {
        lock.lock(); let c=stop; lock.unlock()
        if c {throw failure("操作已停止，已完成的素材仍在库中")}
    }
}
/// Stream to a private staging file and hash the bytes. Never open the source for writing.
func fingerprint(_ file:URL, copyTo:URL?=nil, work:Work) throws -> String {
    let before=try FileStat(file)
    let src=try FileHandle(forReadingFrom:file)
    defer{try? src.close()}
    var dst:FileHandle?
    if let to=copyTo {
        let free=(try files.attributesOfFileSystem(forPath:to.deletingLastPathComponent().path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        guard free > before.bytes+512_000_000 else{throw failure("归档磁盘可用空间不足")}
        try Data().write(to:to,options:.withoutOverwriting)
        dst=try FileHandle(forWritingTo:to)
    }
    defer{try? dst?.close()}
    var sha=SHA256(), total:Int64=0
    while true {
        let more=try autoreleasepool { () throws -> Bool in
        guard let data=try src.read(upToCount:4*1024*1024), !data.isEmpty else{return false}
        try work.check()
        sha.update(data:data); total += Int64(data.count)
        try dst?.write(contentsOf:data)
        return true
        }
        if !more{break}
    }
    try dst?.synchronize()
    guard total == before.bytes, try FileStat(file) == before else{throw failure("传输期间原片发生变化，请重试")}
    return hex(sha.finalize())
}

struct Shot: Codable {
    var time:Double
    var start:Double
    var end:Double
    var score:Int? // v1.0 data, never used to choose shots.
    var tags:[String]
    var terms:[String]
    var thumb:String
    var motion:String
    var mark:String?
    var reason:String
}
struct Asset:Codable {
    var id:String
    var file:String
    var name:String
    var bytes:Int64
    var modified:Double
    var managed:Bool
    var device:String
    var date:String
    var dateSource:String
    var event:String
    var kind:String
    var duration:Double
    var width:Int
    var height:Int
    var shots:[Shot]
    var pick:Int = 0
    var status:String = "待选"
    var notes:String = ""
    var labels:[String] = []
    var history:[String] = []
    var photoIDs:[String] = []
    var sources:[String] = []
    var used:[String] = []
    var analysis:String = ""
    var usePixels:Bool?
    // Old recommendations remain available in the original history and on disk.
    var manual:Bool { history.contains { $0.contains(" · 人工选片 · ") } }
    var manualPick:Bool { history.contains { $0.contains(" · 人工指定片段") } }
    var legacySuggestion:String?
    var deviceSource:String?
    var selected:Shot{shots[pick]}
    var path:URL{URL(fileURLWithPath:file)}
    var day:String{String(date.prefix(10))}
    var tags:[String]{(labels + shots.flatMap{$0.tags}).uniqued()}
    var available:Bool { guard let s=try? FileStat(path) else{return false}; return s.bytes==bytes && abs(s.modified.timeIntervalSince1970-modified)<0.001 }
}
extension Array where Element:Hashable {
    func uniqued()->[Element]{var seen=Set<Element>();return filter{seen.insert($0).inserted}}
}
struct Cut:Codable,Equatable {
    var id:String
    var start:Double
    var end:Double
    var shot:Int
    var reason:String
    var thumb:String? = nil
}
struct Plan:Codable,Equatable {
    var name:String
    var aspect:String
    var style:String
    var cuts:[Cut]
}
// Factual metadata of a finished file supplied by the skill. No re-encoding.
struct Delivery:Codable {
    let resolution:[Int]
    let fps:String
    let videoCodec:String
    let audioCodec:String?
    let length:Double
    let sha256:String
    let notes:String
}
struct Edition:Codable {
    var version:String
    var path:String
    var date:String
    var length:Double
    var plan:Plan
    var review:Review?
    var custom:Delivery?
}
struct State:Codable {
    var schema=1
    var items:[String:Asset]=[:]
    var editions:[Edition]=[]
    var draft=Plan(name:"我的 Vlog",aspect:"横屏",style:"",cuts:[])
    var draftReview:Review?
    var draftCustom:Delivery?
    var revision=0
}

final class Library {
    static var home: URL {
        if let path=ProcessInfo.processInfo.environment["VLOG_LIBRARY_HOME"],path.hasPrefix("/") {
            return URL(fileURLWithPath:path,isDirectory:true)
        }
        return files.homeDirectoryForCurrentUser.child("Movies/我的影像库")
    }
    let root:URL
    var index:URL{root.child("全局索引")}
    var db:URL{index.child("影像库.json")}
    var images:URL{index.child("画格")}
    var staging:URL{index.child("临时传输")}
    var state=State()
    private var priorDirectories=Set<URL>()
    var revision=0
    var work=Work()
    init(root:URL=Library.home, readOnly:Bool=false) throws {
        self.root=root.canonical
        if !readOnly {
            for dir in [self.root,index,images,staging] { try folder(dir) }
        }
        try load()
    }
    func load()throws{
        if db.exists{
            do{state=try read(State.self,db)}catch{throw failure("索引无法读取。为保护选片记录已停止写入，请检查全局索引。\(error.localizedDescription)")}
            guard state.schema==1, state.items.allSatisfy({$0.key==$0.value.id && $0.value.shots.indices.contains($0.value.pick)}) else {throw failure("索引版本不兼容或内容不完整")}
            // Upgrade in memory only. The next real catalog edit persists both fields together.
            let legacy=state.items.values.filter { item in
                item.legacySuggestion == nil && !item.manual && ["精选","备选"].contains(item.status) &&
                    item.history.contains{$0.contains(" · 自动建议 ")}
            }
            for item in legacy {
                state.items[item.id]?.legacySuggestion=item.status
                state.items[item.id]?.status="待选"
            }
        }
        revision=state.revision
    }
    func locked<T>(snapshot:Bool=true,_ f:()throws->T)throws->T{
        let fd=open(index.child(".lock").path,O_CREAT|O_RDWR,0o600)
        guard fd>=0 else{throw failure("无法锁定影像库")}
        defer{close(fd)}
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else{throw failure("另一个窗口正在处理影像库，稍后刷新再试")}
        defer{flock(fd,LOCK_UN)}
        try load()
        let saved=state
        priorDirectories=Set(state.items.values.map(eventFolder))
        if snapshot && db.exists {
            let previous=index.child("上次索引.json")
            try Data(contentsOf:db).write(to:previous,options:.atomic)
        }
        do{return try f()}catch{
            state=saved
            try? load()
            throw error
        }
    }
    func persist()throws{
        state.revision+=1
        try save(state,to:db)
        revision=state.revision
    }
    func eventFolder(_ a:Asset)->URL {
        root.child(String(a.date.prefix(4))).child(safeName(a.event,fallback:a.day))
    }
    func archive()throws {
        let all=state.items.values.sorted{$0.date<$1.date}
        let header=["拍摄时间","事件","设备","原文件名","原片位置","保存方式","SHA-256","时长秒","标签","选片","入点秒","出点秒","画格信息","备注","已用版本","时间依据","选片来源","旧版建议","设备依据"]
        func row(_ a:Asset)->[String] {
            let s=a.selected
            return [a.date,a.event,a.device,a.name,a.file,a.managed ? "归档副本":"原位引用",a.id,String(a.duration),a.tags.joined(separator:" "),a.status,String(s.start),String(s.end),s.reason,a.notes,a.used.joined(separator:" / "),a.dateSource,a.manual ? "手动":"未标记",a.legacySuggestion ?? "",a.deviceSource ?? "历史记录"]
        }
        try csv([header]+all.map(row),index.child("全部素材.csv"))
        let grouped=Dictionary(grouping:all,by:eventFolder)
        for dir in priorDirectories.union(grouped.keys) {
            let items=grouped[dir] ?? []
            guard dir.inside(root) else{throw failure("归档目录越界")}
            for d in ["01 原片","02 素材索引","03 选片","04 剪辑工程","05 成片"]{try folder(dir.child(d))}
            try csv([["原片名","保存方式","实际路径","SHA-256"]]+items.map{[$0.name,$0.managed ? "已复制":"原位引用",$0.file,$0.id]},dir.child("01 原片/原片位置.csv"))
            try csv([header]+items.map(row),dir.child("02 素材索引/素材清单.csv"))
            for status in ["精选","备选","待选","拒选"] {
                try csv([header]+items.filter{$0.status==status}.map(row),dir.child("03 选片/\(status).csv"))
            }
        }
        priorDirectories=Set(grouped.keys)
        try save(state.draft,to:index.child("当前剪辑.json"))
    }
    func edit(_ id:String, status:String?=nil, pick:Int?=nil, notes:String?=nil, labels:[String]?=nil, event:String?=nil, device:String?=nil) throws{
        guard var a=state.items[id] else{throw failure("找不到素材")}
        let old=a
        if let s=status{
            guard ["待选","拒选","精选","备选"].contains(s) else{throw failure("选片状态无效")}
            a.status=s
            if s=="拒选",state.draft.cuts.contains(where:{$0.id==id}){
                var review=try currentReview()
                state.draft.cuts.removeAll{$0.id==id}
                review.locks.removeAll{$0.id==id}
                state.draftReview=state.draft.cuts.isEmpty ? Review():review
                if state.draft.cuts.isEmpty{state.draftCustom=nil}
            }
        }
        if let n=pick{
            guard a.shots.indices.contains(n) else{throw failure("片段不存在")}
            a.pick=n
        }
        if let n=notes {a.notes=String(n.prefix(2000))}
        if let list=labels{a.labels=Array(list.filter{!$0.isEmpty}.uniqued().prefix(30))}
        if let e=event,!e.isEmpty{a.event=safeName(e)}
        if let raw=device {
            let changed=Camera.label(raw)
            guard !changed.isEmpty else{throw failure("请选择明确的设备名称")}
            a.device=changed
            a.deviceSource="手动更正"
            a.history.append("\(stamp()) · 更正设备 · \(old.device) → \(changed)")
        }
        if pick != nil { a.history.append(stamp()+" · 人工指定片段") }
        a.history.append("\(stamp()) · \(status == nil ? "编辑" : "人工选片") · \(old.status) → \(a.status) · 片段 \(old.pick+1) → \(a.pick+1) · \(old.event) · \(old.labels.joined(separator:" ")) \(old.notes)")
        state.items[id]=a
    }
}
