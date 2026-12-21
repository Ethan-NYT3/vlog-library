import Foundation

// Only the skill creates a cut list. This file stores stable references to it.
struct LockedRange: Codable, Hashable {
    let id:String
    let start:Double
    let end:Double
    init(_ c:Cut) { id=c.id; start=c.start; end=c.end }
    init(from decoder:Decoder)throws {
        var row=try decoder.unkeyedContainer()
        id=try row.decode(String.self)
        start=try row.decode(Double.self)
        end=try row.decode(Double.self)
        guard row.isAtEnd else{throw failure("锁定区间字段过多")}
    }
    func encode(to encoder:Encoder)throws {
        var row=encoder.unkeyedContainer()
        try row.encode(id); try row.encode(start); try row.encode(end)
    }
}
// Keep a verifiable reference to the skill's chosen audio. Reading a plan never opens this path.
struct Soundtrack: Codable, Equatable {
    let file:String
    let sha256:String
}
struct Review: Codable {
    var version:String?
    var library:String?
    var locks:[LockedRange]=[]
    var exclude:[String]=[]
    var soundtrack:Soundtrack?
    var hasChoices:Bool{ !locks.isEmpty || !exclude.isEmpty || soundtrack != nil }
    func validated(for plan:Plan,root:URL)throws -> Review{
        if let original=library, original != root.path{throw failure("取舍记录来自另一座影像库")}
        guard exclude.allSatisfy({$0.range(of:#"^[a-f0-9]{64}$"#,options:.regularExpression) != nil}),
              Set(exclude).isDisjoint(with:plan.cuts.map{$0.id}) else{throw failure("本片排除项无效或重新出现在方案中")}
        guard Set(locks).isSubset(of:Set(plan.cuts.map(LockedRange.init))) else{throw failure("锁定段缺失或入出点被改动")}
        if let s=soundtrack {
            guard s.file.hasPrefix("/"),s.sha256.range(of:#"^[a-f0-9]{64}$"#,options:.regularExpression) != nil
            else{throw failure("原配乐的路径或指纹无效")}
        }
        return Review(locks:locks.uniqued(),exclude:exclude.uniqued(),soundtrack:soundtrack)
    }
}

struct Handoff:Codable {
    var schema:String="film-library/1"
    var id:String="FL-"+String(UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(16))
    var created:String=stamp()
    let library:String
    let revision:Int
    let mode:String
    let matching:[String]
    var failed:[String]=[]
    var skipped:Int=0
    var hits:[String:Int]=[:]
    var version:String?
    var plan:Plan?
    var review:Review?
    var custom:Delivery?
    var prompt:String {
        let scope:String
        if let p=plan { scope="接着这份 \(p.cuts.count) 段的\(version == nil ? "草稿":"历史版本")继续剪，沿用本片锁定和排除。" }
        else { scope="只用交接单里的 \(matching.count) 项素材剪一版。" }
        return "用 $vlog-roughcut 读取「我的影像库」交接单 \(id)，"+scope
    }
}
extension Library {
    var handoffs:URL {index.child("粗剪交接")}
    var lastBatch:URL {index.child("最近导入.json")}

    // An interrupted or empty import must never fall back to an earlier batch.
    func beginImport()throws {
        try save(Handoff(library:root.path,revision:revision,mode:"import",matching:[],failed:["本次导入未完成"]),to:lastBatch)
    }
    func rememberImport(_ report:Intake)throws {
        guard !report.countOnly else{return}
        let errors=report.failed.isEmpty ? []:["导入失败 \(report.failed.count) 项，请先确认可用范围"]
        try save(Handoff(library:root.path,revision:revision,mode:"import",matching:report.matching.uniqued(),failed:errors),to:lastBatch)
    }
    func recentIDs()->[String] {
        guard let b=try? read(Handoff.self,lastBatch), b.library==root.path, b.failed.isEmpty else{return []}
        return b.matching.filter{state.items[$0] != nil}
    }
    func publicAsset(_ a:Asset)throws->Map{
        var row=try jsonObject(a) as! Map
        row["manual"]=a.manual
        row["manualPick"]=a.manualPick
        return row
    }
    // Preview filenames are presentation data. They must not enter the editing schema.
    func planForSkill(_ plan:Plan)->Plan{
        var p=plan
        for i in p.cuts.indices {
            var c=p.cuts[i]
            if let a=state.items[c.id], !a.shots.indices.contains(c.shot) || (c.thumb != nil && c.thumb != a.shots[c.shot].thumb){
                let center=(c.start+c.end)/2
                c.shot=a.shots.indices.min{abs(a.shots[$0].time-center)<abs(a.shots[$1].time-center)} ?? 0
            }
            c.thumb=nil
            p.cuts[i]=c
        }
        return p
    }
    func versionForSkill(_ e:Edition)->Edition{
        var copy=e;copy.plan=planForSkill(e.plan);return copy
    }
    func editionReview(_ e:Edition)throws->Review{
        let path=URL(fileURLWithPath:e.path).child("粗剪取舍.json")
        guard path.inside(root) else{throw failure("版本位置不在当前库内")}
        if let known=e.review{return known}
        if !path.exists{return Review()}
        let value=try read(Review.self,path)
        guard value.version==e.version else{throw failure("版本与本片取舍不符")}
        return try value.validated(for:e.plan,root:root)
    }
    func currentReview()throws->Review{
        if let saved=state.draftReview{return saved}
        // v1.0 stored review metadata beside an edition only.
        if !state.draft.cuts.isEmpty,let match=state.editions.first(where:{$0.plan==state.draft}){
            return try editionReview(match)
        }
        return Review()
    }
    func createHandoff(mode:String,ids:[String]=[],hits:[String:Int]=[:],version:String?=nil)throws->Handoff{
        var source:Plan?
        var choices:Review?
        var custom:Delivery?
        switch mode {
        case "draft":source=state.draft;choices=try currentReview();custom=state.draftCustom
        case "version":
            guard let ed=state.editions.first(where:{$0.version==version}) else{throw failure("找不到指定版本")}
            source=ed.plan;choices=try editionReview(ed);custom=ed.custom
        case "selection":break
        default:throw failure("请选择当前素材、草稿或历史版本")
        }
        let keys=(source?.cuts.map{$0.id} ?? ids).uniqued()
        guard !keys.isEmpty else{throw failure("当前没有可交接的素材")}
        var selected=[String](),points=[String:Int]()
        for key in keys {
            guard let item=state.items[key] else{throw failure("清单中的原片不存在，请刷新")}
            if !item.available || item.status=="拒选"{continue}
            selected.append(key)
            if let hit=hits[key] {
                guard item.shots.indices.contains(hit) else{throw failure("采样画格已更新，请刷新")}
                points[key]=hit
            }
        }
        guard !selected.isEmpty else{throw failure("没有可用素材，所选项目均为拒选、离线或已变化")}
        if let p=source,let review=choices{
            // Preserve the original cut order, including multiple ranges from one file.
            guard selected.count==keys.count else{throw failure("工程里有拒选或离线原片，请先核对该版本，不能自动替换镜头")}
            choices=try review.validated(for:p,root:root)
        }
        let receipt=Handoff(library:root.path,revision:revision,mode:mode,matching:selected,
                            skipped:keys.count-selected.count,hits:points,version:mode=="version" ? version:nil,
                            plan:source.map(planForSkill),review:choices,custom:custom)
        guard handoffs.inside(index) else{throw failure("交接目录位置无效")}
        try folder(handoffs)
        let destination=handoffs.child(receipt.id+".json")
        guard !destination.exists else{throw failure("交接编号冲突，请重试")}
        try save(receipt,to:destination)
        try save(receipt.id,to:handoffs.child("最近交接.json"))
        return receipt
    }
    func receipt(_ token:String)throws->Handoff{
        let value:Handoff
        if token=="import" {
            guard lastBatch.exists,lastBatch.inside(index) else{throw failure("尚无导入记录，可按日期或事件查找")}
            value=try read(Handoff.self,lastBatch)
            guard value.mode=="import" else{throw failure("导入回执损坏")}
        }else{
            guard handoffs.inside(index) else{throw failure("交接目录位置无效")}
            let current=handoffs.child("最近交接.json")
            var code=token.uppercased()
            if token=="latest" {
                guard current.exists,current.inside(handoffs) else{throw failure("还没有交接单")}
                code=try read(String.self,current)
            }
            guard code.range(of:#"^FL-[0-9A-F]{16}$"#,options:.regularExpression) != nil else{throw failure("交接单编号无效")}
            let path=handoffs.child(code+".json")
            guard path.exists,path.inside(handoffs) else{throw failure("找不到指定交接单")}
            value=try read(Handoff.self,path)
            guard value.id==code else{throw failure("交接单编号与内容不一致")}
        }
        guard value.library==root.path,value.schema=="film-library/1" else{throw failure("交接单来自其他影像库或版本不支持")}
        guard value.failed.isEmpty else{throw failure(value.failed.joined(separator:" "))}
        guard !value.matching.isEmpty else{throw failure("本批没有符合条件的素材")}
        if let plan=value.plan {
            guard plan.cuts.map({$0.id}).uniqued()==value.matching else{throw failure("交接单与原工程不一致")}
            _=try value.review?.validated(for:plan,root:root)
        }
        return value
    }
}
