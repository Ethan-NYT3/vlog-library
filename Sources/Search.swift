import Foundation

func matches(_ pattern:String,_ text:String)->[[String]]{
    guard let re=try? NSRegularExpression(pattern:pattern,options:.caseInsensitive) else{return []}
    let s=text as NSString
    return re.matches(in:text,range:NSRange(location:0,length:s.length)).map{m in
        (0..<m.numberOfRanges).map{m.range(at:$0).location==NSNotFound ? "":s.substring(with:m.range(at:$0))}
    }
}
struct Hit:Codable {
    let id:String
    let shot:Int
    let weight:Int
}
struct Query {
    var text:String
    var from="", until="", event="", status="", device="", kind=""
    var cameraFilters=[String]()
    var period="", aspect="", usage="", year="", month="", part=""
    var allowed=Set<String>(), excluded=Set<String>()
    var literal="",raw="", rest="", style=""
    var rejected=false, impossible=false
    var requireAll=false
    var night=false
    var dateLabel:String{
        [from,until,year,month.isEmpty ? "":month+"月",part].filter{!$0.isEmpty}.joined(separator:" ")
    }
    var summary:[String]{
        var parts=[dateLabel,usage,device.isEmpty ? cameraFilters.joined(separator:" / "):device,status,kind,aspect,style]
        if !allowed.isEmpty{parts.append(allowed.sorted().joined(separator:requireAll ? " + ":" / "))}
        if !excluded.isEmpty{parts.append("排除 "+excluded.sorted().joined(separator:" / "))}
        if !literal.isEmpty{parts.append(literal)}
        return parts.filter{!$0.isEmpty}
    }
    init(_ input:String="",now:Date=Date()){
        text=input
        let q=input.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        raw=q
        let cal=clockCalendar
        let today=cal.startOfDay(for:now)
        let yyyy=cal.component(.year,from:now)
        func shift(_ d:Int)->String { stamp(cal.date(byAdding:.day,value:d,to:today)!,"yyyy-MM-dd") }
        func any(_ list:[String])->Bool{list.contains{q.contains($0)}}
        if q.contains("前年"){year=String(yyyy-2)}
        else if q.contains("去年"){year=String(yyyy-1)}
        else if q.contains("今年"){year=String(yyyy)}
        else if let m=matches(#"(?<!\d)(20\d{2})(?:年|(?=\D|$))"#,q).first {year=m[1]}
        if any(["今天","昨日","昨天","前天"]){
            from=shift(q.contains("今天") ? 0:(q.contains("前天") ? -2:-1));until=from
        }else if any(["上周末","上个周末","上星期","上周","这周","本周","这个周末","这周末"]){
            let monday = -((cal.component(.weekday,from:today)+5)%7) - (any(["上周","上个周末","上星期"]) ? 7:0)
            from=shift(monday + (q.contains("周末") ? 5:0));until=shift(monday+6)
        }else if any(["上个月","上月","本月","这个月"]){
            let m=cal.date(byAdding:.month,value:any(["上个月","上月"]) ? -1:0,to:today)!
            month=stamp(m,"MM");year=stamp(m,"yyyy")
        }else if let m=matches(#"(?:近|最近|过去)\s*(\d{1,4})\s*天"#,q).first{
            from=shift(1-max(1,Int(m[1]) ?? 1));until=shift(0)
        }else if any(["国庆","十一假期","十一旅行","十一黄金周"]) || q=="十一" {
            if year.isEmpty{year=String(yyyy)}
            from=year+"-10-01";until=year+"-10-07"
        }
        let dates=matches(#"(?:(20\d{2})[年./-])?(\d{1,2})[月./-](\d{1,2})[日号]?"#,q)
        if let d=dates.first{
            let y=Int(year) ?? yyyy
            func day(_ a:[String])->String{String(format:"%04d-%02d-%02d",Int(a[1]) ?? y,Int(a[2]) ?? 0,Int(a[3]) ?? 0)}
            from=day(d);until=day(dates.last!)
            if dates.count==1,let last=matches(#"(?:到|至|~|—|-)\s*(\d{1,2})[日号]"#,q).last{until=String(from.prefix(8))+String(format:"%02d",Int(last[1]) ?? 0)}
            if from>until{impossible=true}
            year="";month=""
        }else if let m=matches(#"(\d{1,2})月"#,q).first{
            month=String(format:"%02d",Int(m[1]) ?? 0)
        }
        if any(["早上","清晨","上午","凌晨"]){part="上午"}
        if any(["中午","正午"]){part="中午"}
        if any(["下午"]){part="下午"}
        if any(["晚上","夜间"]){part="晚上"}
        if any(["未使用","未用","没用","没剪过","没用过","没入选","没被用","没有用"]){usage="未使用"}
        else if any(["用过","用到过","已使用","已用"]){usage="已使用"}
        if q.contains("精选"){status="精选"}
        if q.contains("备选"){status="备选"}
        if q.contains("拒选"){status="拒选";rejected=true}
        if q.contains("待选"){status="待选"}
        let phone=any(["iphone","苹果手机","手机拍","手机的","手机视频"]) || q=="手机"
        let fileName=Camera.isDJIName(q) || q.hasPrefix("img_")
        if !fileName {
            cameraFilters=Camera.patterns.compactMap{ Camera.has($0.1,q) ? $0.0 : nil }
            if cameraFilters.isEmpty && Camera.has(Camera.brandPattern,q){cameraFilters.append(Camera.generic)}
            if phone{cameraFilters.append("iPhone")}
            for brand in ["GoPro","Insta360"] where q.contains(brand.lowercased()){cameraFilters.append(brand)}
        }
        if q.contains("竖屏") || q.contains("竖版"){aspect="竖屏"}
        if q.contains("横屏") || q.contains("横版"){aspect="横屏"}
        if any(["视频","录像"]) && !q.contains("照片"){kind="视频"}
        if any(["照片","相片"]) && !q.contains("视频"){kind="照片"}
        let scenic=["日落","日出","海边","山景","湖泊","河流","瀑布","草地","树林","雪景","沙漠","蓝天","花朵","云层","夜景","天空","水面","岩石"]
        if any(["风景","风光","自然景色","大自然","空镜"]){style="风光"}
        if any(["转场","过渡镜头"]){style="转场"}
        if any(["同时","并且","而且","都有","+","且有"]){requireAll=true}
        var query=q
        if !cameraFilters.isEmpty {
            for pattern in Camera.patterns.map({$0.1}) + [Camera.brandPattern,"iphone|苹果手机|手机|gopro|insta360"] {
                query=query.replacingOccurrences(of:pattern,with:" ",options:[.regularExpression,.caseInsensitive])
            }
        }
        if part=="晚上"{query=query.replacingOccurrences(of:"晚上",with:"")}
        // Longest phrases have priority. Negation applies only to immediately following concepts.
        var words=[String:Set<String>]()
        for (tag,_,more) in groups+[("日出","","朝阳") as (String,String,String)]{
            for key in [tag]+more.split(separator:" ").map(String.init){words[key,default:[]].insert(tag)}
        }
        for w in words.keys.sorted(by:{$0.count>$1.count}) where query.contains(w) {
            var values=words[w]!
            if w=="日出" || w=="朝霞"{values=["日出"]}
            if w=="落日"{values=["日落"]}
            if ["不要","排除","不含","没有","避开","去掉","不要有","无"].contains(where:{query.contains($0+w)}){excluded.formUnion(values)}
            else{allowed.formUnion(values)}
            query=query.replacingOccurrences(of:w,with:" ")
        }
        if allowed.isEmpty && style=="风光"{allowed.formUnion(scenic)}
        if allowed.isEmpty && style=="转场"{allowed.formUnion(["道路","海边","天空","车窗","云层","运动镜头","隧道"])}
        if any(["不要人","无人","没人","没有人","排除人","空镜"]){excluded.insert("人物")}
        if any(["有人物","有人的"]){allowed.insert("人物")}
        var remainder=query
        for m in dates {remainder=remainder.replacingOccurrences(of:m[0],with:" ")}
        remainder=remainder.replacingOccurrences(of:#"20\d\d年?|\d+月|\d+[日号]|\d+天|\d+秒"#,with:" ",options:.regularExpression)
        for noise in ["上个周末","这个周末","这周末","上周末","昨天","昨日","夜间","刚刚","星期","帮我","请帮忙","找一下","找出","找找","搜一下","搜索","查找","给我","生成","来个","做一个","剪一个","剪一条","剪成","全部","所有","那些","好看的","拍过","拍摄","拍的","拍了","镜头","画面","素材","片段","原片","视频","照片","相片","录像","精选","高分","精华","最好的","备选","拒选","待选","手机","大疆","iphone","nano","dji拍","未使用","未用","没用上","没用","没剪过","没用过","没入选","用过","已使用","已用","去年","今年","前年","上午","下午","中午","正午","晚上","清晨","早上","昨天","今天","前天","上周末","上个周末","上周","这周","本周","上个月","上月","本月","这个月","最近","过去","竖屏","横屏","竖版","横版","十一旅行","十一假期","国庆","年度回忆","年度","回忆","混剪","旅行","合集","vlog","风景","风光","空镜","转场","时候","适合","用于","不要","排除","没有","全部","有关","相关","的","中","里","到","和","或","找","看","请","下","把","给","了","啊","吧","我","与","有","做","拍","个","从","日","至"]{
            remainder=remainder.replacingOccurrences(of:noise,with:" ")
        }
        rest=remainder.trimmingCharacters(in:.punctuationCharacters.union(.whitespacesAndNewlines))
        if fileName {
            year="";month="";from="";until="";literal=q;rest=q
        } else if allowed.isEmpty && excluded.isEmpty && style.isEmpty {
            if !rest.isEmpty && !["十一","期间","出游","假期","星期","这个周末","上个周末","周末","好","来","昨天","近日","年度回顾","这次","一段","过","的时候"].contains(rest){literal=rest}
            if (dateLabel+status+usage+kind+aspect+device+rest).isEmpty && cameraFilters.isEmpty && !q.isEmpty && !any(["全部","所有","年度","合集","回忆","vlog","混剪"]){literal=q}
        }
    }
    func result(_ a:Asset)->Hit?{
        if impossible{return nil}
        if !event.isEmpty && a.event != event{return nil}
        if !from.isEmpty && a.day<from || !until.isEmpty && a.day>until{return nil}
        if !year.isEmpty && !a.date.hasPrefix(year){return nil}
        if !month.isEmpty && String(a.date.dropFirst(5).prefix(2)) != month{return nil}
        if !device.isEmpty {
            if !Camera.matches(device,a.device){return nil}
        }else if !cameraFilters.isEmpty && !cameraFilters.contains(where:{Camera.matches($0,a.device)}) {return nil}
        if !kind.isEmpty && a.kind != kind || !status.isEmpty && status != a.status{return nil}
        if !usage.isEmpty && (usage=="未使用") != a.used.isEmpty{return nil}
        if !aspect.isEmpty && (aspect=="竖屏") != (a.height>a.width){return nil}
        if !part.isEmpty{
            let h=Int(a.date.dropFirst(11).prefix(2)) ?? 0
            if (part=="上午" && h>=12) || (part=="中午" && !(11...13).contains(h)) || (part=="下午" && !(12...18).contains(h)) || (part=="晚上" && (6...17).contains(h)){return nil}
        }
        let local=[a.notes,a.labels.joined(separator:" "),a.event,a.name,a.device,a.id,a.date].joined(separator:" ").lowercased()
        let direct=(!raw.isEmpty && local.contains(raw))
        let manual=(!rest.isEmpty && local.contains(rest))
        var best:Hit?
        for (i,s) in a.shots.enumerated(){
            let labels=Set(s.tags+a.labels)
            if !excluded.isDisjoint(with:labels){continue}
            if !literal.isEmpty && !direct && !manual && !s.terms.contains(literal) && !s.tags.contains(literal){continue}
            let hit=allowed.intersection(labels)
            if !allowed.isEmpty && !direct && ((requireAll && hit.count<allowed.count) || hit.isEmpty){continue}
            var weight=i==a.pick ? 3:0
            var relevance=0
            if !hit.isEmpty {
                let scene=Set(["海边","山景","湖泊","河流","雪景","瀑布","草地","树林","沙漠","云层","蓝天","天空","水面","日落","日出"])
                let tags=Set(s.tags)
                let position=s.tags.firstIndex(where:{hit.contains($0)}) ?? 0
                relevance=max(0,20-3*position)
                if !scene.isDisjoint(with:hit) {
                    if tags.contains("车内"){relevance-=48}
                    if !tags.isDisjoint(with:["餐厅","室内","餐桌"]){relevance-=34}
                    if tags.contains("车窗"){relevance-=12}
                    if hit.contains("海边") && tags.isDisjoint(with:["水面","游泳","船只"]) && tags.contains("道路"){relevance-=17}
                    if hit.contains("海边") && !tags.isDisjoint(with:["水面","岩石"]) {relevance+=7}
                    if hit.contains("山景") && tags.contains("道路"){relevance+=7}
                }
                if !hit.isDisjoint(with:a.labels){relevance+=25}
                if excluded.contains("人物") && tags.contains("车内"){relevance-=10}
                if s.motion=="快速运动" && !hit.contains("快速运动"){relevance-=12}
            }
            if direct || manual{weight+=25}
            if !hit.isEmpty {weight+=relevance+min(2,hit.count)*6}
            if allowed.isEmpty && literal.isEmpty && i==a.pick{weight+=200}
            if best==nil || best!.weight<weight{best=Hit(id:a.id,shot:i,weight:weight)}
        }
        return best
    }
}
extension Library {
    func search(_ query:Query)->[Hit]{
        state.items.values.compactMap{query.result($0)}.sorted{a,b in
            if a.weight != b.weight{return a.weight>b.weight}
            return (state.items[a.id]!.date,a.id) > (state.items[b.id]!.date,b.id)
        }
    }
}
