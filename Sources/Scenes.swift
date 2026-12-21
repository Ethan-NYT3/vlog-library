import Foundation
import AVFoundation
import Vision
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

// Chinese search vocabulary for Vision labels. Keep the original labels too.
let groups:[(String,String,String)] = [
("日落","sunset_sunrise","黄昏 夕阳 傍晚 晚霞 日出 朝霞 落日 暮色 日落日出"),
("蓝天","blue_sky","晴空 蓝天白云 晴天"),("云层","cloudy storm haze","白云 云朵 阴天 云海 多云"),("天空","sky","天际"),
("夜景","night_sky moon nightclub","夜晚 夜空 夜色 月亮 晚上 黑夜"),("阳光","sun","太阳 日光"),
("雪景","snow snowman glacier iceberg blizzard","雪山 下雪 冬天 冰川"),("山景","mountain hill cliff canyon","山脉 山丘 群山 山峦 高山 大山 山峰 山间 峡谷"),
("树林","tree forest evergreen maple_tree jungle","树木 森林 林间 山林 树林 树叶 林荫"),
("草地","grass farm rice_field agriculture","草原 田园 田野 草坪 稻田"),("绿植","vegetation plant foliage garden","植物 绿色 绿树"),
("花朵","flower blossom rose lily sunflower tulip bouquet","鲜花 花海 花园 赏花"),("海边","beach shore ocean island sand","海洋 海滩 沙滩 海浪 大海 海面 海景 海岛 看海"),
("湖泊","lake","湖边 湖面 湖水"),("河流","river creek waterways","溪流 河边 江边 江水 小溪 江河"),
("水面","water_body water","水景 水边 水波"),("瀑布","waterfall",""),("沙漠","desert sand_dune","戈壁"),("岩石","rocks cave","石头"),
("道路","road road_other dirt_road driveway road_safety_equipment","公路 高速公路 马路 山路 高速 路面 道路 自驾 在路上 行车"),
("车内","dashboard car_seat tachometer","车里 主驾 副驾 驾驶舱 挡风玻璃 自驾 开车 行车"),
("汽车","automobile car suv jeep vehicle convertible truck tire","车辆 轿车 自驾 开车 车流 驾车 汽车"),
("车窗","window","窗户 窗外 车窗外"),("街道","street alley crosswalk sidewalk","街头 街景 小巷 城市街道 街上"),
("路牌","street_sign sign traffic_light billboards","标识 标牌 红绿灯 指示牌 交通灯 广告牌"),
("隧道","tunnel","山洞"),("大桥","bridge","桥梁 过桥"),("停车场","parking_lot garage","停车"),
("骑行","cycling bicycle","自行车 单车 骑车"),("摩托车","motorcycle scooter","摩托"),
("火车","train train_real train_station railroad track_rail tramway","高铁 铁路 地铁 车站"),("飞机","aircraft airplane airport","机场 飞行"),
("船只","boat sailboat watercraft cruise_ship yacht harbour pier","轮船 港口 码头 游船 帆船"),
("城市","cityscape skyscraper tower","都市 天际线 高楼 城景 城市风光"),("建筑","building house_single apartment monument castle arch","房子 楼房 房屋 建筑物"),
("餐厅","restaurant dining_room","饭店 餐馆 聚餐"),("美食","food dish meat rice fruit vegetable dessert pasta pizza steak soup bread cake sushi noodle ramen seafood","食物 吃饭 晚餐 午饭 早餐 小吃 火锅 菜品 美味 吃的"),
("餐桌","plate tableware chopsticks bowl fork table","碗筷 盘子"),("咖啡","coffee mug coffee_bean","咖啡店"),
("饮品","drink beer wine bubble_tea cocktail juice tea_drink","饮料 奶茶 喝酒 啤酒 茶水"),("厨房","kitchen kitchen_room grill pot_cooking","做饭 烹饪"),
("人物","people adult teen crowd","人像 人物出镜 朋友 家人 人群 路人 合照 合影 自拍 人物镜头 有人"),
("小孩","child baby","儿童 孩子 宝宝"),("宠物","cat dog kitten canine feline puppy","小动物 萌宠"),("猫咪","cat feline kitten adult_cat","小猫 猫"),("狗狗","dog canine puppy","小狗 狗"),
("动物","animal mammal fish bird horse cow sheep deer","野生动物"),("飞鸟","bird gull eagle","海鸥 鸟类 鸟"),
("徒步","hiking trail path","步行 散步 登山 爬山 山径 小路 走路"),("露营","camping tent","帐篷 野营"),
("游泳","swimming pool underwater","泳池 水下 潜水"),("运动","sport skiing snowboard football basketball workout","滑雪 健身 球赛"),
("演出","concert performance singer guitar music dancing","音乐会 演唱会 舞台 表演 音乐"),
("节日","celebration fireworks carnival christmas_tree","烟花 庆祝 过年"),("灯光","light lamp lantern lamppost","路灯 灯笼"),
("公园","park playground","游乐园"),("室内","interior_room living_room bedroom","屋内 房间"),
("户外","outdoor","室外 外景"),("雨天","umbrella storm","下雨 雨伞"),("行李","suitcase luggage backpack","背包 行李箱"),
("电脑","computer laptop computer_monitor","屏幕 工作"),("手机","phone","电话"),("相机","camera","摄影"),
("商店","storefront interior_shop","商场 购物"),("书本","book bookshelf library","读书 书店"),
("远景","land","大地"),("游乐场","amusement_park ferris_wheel","摩天轮"),("地标","statue monument museum","雕像 博物馆"),
("固定镜头","","稳定 静止 静景 固定机位"),("运动镜头","","移动 运镜 动态 跟拍"),("快速运动","","晃动 抖动"),("弱光","","昏暗 太暗")
]
let dictionary:[String:[String]] = {
    var d=[String:[String]]()
    for (title,ids,_) in groups{for id in ids.split(separator:" "){d[String(id),default:[]].append(title)}}
    return d
}()
let imageExt:Set<String>=["jpg","jpeg","heic","heif","png","tif","tiff"]
let videoExt:Set<String>=["mp4","mov","m4v"]
let supported=imageExt.union(videoExt)
func cameraDate(_ name:String) -> Date? {
    let s=name.uppercased()
    guard let value=matches(#"^(?:DJI|OSMO)[_-](20\d{12})(?:\D|$)"#,s).first?[1],
          let d=formatter("yyyyMMddHHmmss").date(from:value),
          stamp(d,"yyyyMMddHHmmss")==value else{return nil}
    return d
}
struct Media {
    let path:URL
    let isPhoto:Bool
    let duration:Double
    let date:Date
    let source:String
    let camera:String?
    let usePixels:Bool
    let generator:AVAssetImageGenerator?
    let still:CGImage?
    let width:Int
    let height:Int
    init(path p:URL,name:String,photoDate:Date?=nil,defaultDate:Date?=nil,usePixels:Bool=false) throws {
        self.usePixels=usePixels
        path=p
        let byName=cameraDate(name)
        var embedded:Date?
        isPhoto=imageExt.contains(p.pathExtension.lowercased())
        if isPhoto {
            guard let src=CGImageSourceCreateWithURL(p as CFURL,nil),
                  let raw=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                  let pic=CGImageSourceCreateThumbnailAtIndex(src,0,[
                    kCGImageSourceThumbnailMaxPixelSize:900,kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true
                  ] as CFDictionary) else{throw failure("照片无法解码")}
            let tiff=raw[kCGImagePropertyTIFFDictionary] as? [CFString:Any]
            camera=Camera.metadata(make:tiff?[kCGImagePropertyTIFFMake] as? String,model:tiff?[kCGImagePropertyTIFFModel] as? String)
            let exif=raw[kCGImagePropertyExifDictionary] as? [CFString:Any]
            embedded=(exif?[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap{formatter("yyyy:MM:dd HH:mm:ss").date(from:$0)}
            let w=raw[kCGImagePropertyPixelWidth] as? Int ?? pic.width
            let h=raw[kCGImagePropertyPixelHeight] as? Int ?? pic.height
            let swap=(raw[kCGImagePropertyOrientation] as? Int ?? 1)>=5
            width=swap ? h:w; height=swap ? w:h
            generator=nil; still=pic; duration=3
        }else{
            let asset=AVURLAsset(url:p,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
            let len=asset.duration.seconds
            guard len.isFinite,len>0.05,let track=asset.tracks(withMediaType:.video).first else{throw failure("视频无有效画面或时长")}
            duration=len
            let size=usePixels ? track.naturalSize : track.naturalSize.applying(track.preferredTransform)
            width=Int(abs(size.width));height=Int(abs(size.height))
            embedded=asset.creationDate?.dateValue
            let tags=asset.commonMetadata + asset.metadata
            func value(_ identifier:AVMetadataIdentifier,_ key:AVMetadataKey)->String? {
                tags.first(where:{$0.identifier==identifier || $0.commonKey==key})?.stringValue
            }
            let native=Camera.metadata(make:value(.quickTimeMetadataMake,.commonKeyMake),
                                   model:value(.quickTimeMetadataModel,.commonKeyModel))
            if (native==nil || native==Camera.generic) && tags.contains(where:{$0.key is NSNumber}) {
                camera=Camera.probeModel(p) ?? native
            } else {camera=native}
            let g=AVAssetImageGenerator(asset:asset)
            g.appliesPreferredTrackTransform = !usePixels
            g.maximumSize=CGSize(width:720,height:720)
            g.requestedTimeToleranceBefore=CMTime(seconds:0.045,preferredTimescale:600)
            g.requestedTimeToleranceAfter=g.requestedTimeToleranceBefore
            generator=g;still=nil
        }
        if let d=photoDate{date=d;source="照片图库"}
        else if let d=byName{date=d;source="DJI 文件名"}
        else if let d=embedded{date=d;source="拍摄元数据"}
        else{date=try defaultDate ?? FileStat(p).modified;source="修改时间（待核）"}
    }
    func frame(_ t:Double)throws->CGImage{
        if let pic=still{return pic}
        guard let g=generator else{throw failure("没有可用的视频轨")}
        return try g.copyCGImage(at:CMTime(seconds:max(0,min(duration-0.04,t)),preferredTimescale:600),actualTime:nil)
    }
}
func saveJPG(_ image:CGImage,to file:URL)throws{
    guard let target=CGImageDestinationCreateWithURL(file as CFURL,UTType.jpeg.identifier as CFString,1,nil) else{throw failure("不能写入缩略图")}
    CGImageDestinationAddImage(target,image,[kCGImageDestinationLossyCompressionQuality:0.78] as CFDictionary)
    guard CGImageDestinationFinalize(target) else{throw failure("缩略图保存失败")}
}
// A tiny luma grid is enough to estimate exposure, detail and short-term motion.
struct Grid {
    var pixels=[UInt8](repeating:0,count:64*36)
    var light=0.0, detail=0.0
    init(_ img:CGImage) {
        pixels.withUnsafeMutableBytes{buf in
            let c=CGContext(data:buf.baseAddress,width:64,height:36,bitsPerComponent:8,bytesPerRow:64,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)
            c?.interpolationQuality = .medium
            c?.draw(img,in:CGRect(x:0,y:0,width:64,height:36))
        }
        var edge=0, total=0
        for i in pixels.indices{
            total+=Int(pixels[i])
            if i%64 != 0{edge+=abs(Int(pixels[i])-Int(pixels[i-1]))}
        }
        light=Double(total)/Double(pixels.count)
        detail=Double(edge)/Double(pixels.count)
    }
    func delta(_ other:Grid)->Double{
        var result=0
        for i in pixels.indices {result+=abs(Int(pixels[i])-Int(other.pixels[i]))}
        return Double(result)/Double(pixels.count)
    }
}
func classify(_ img:CGImage) throws -> ([String],[String]){
    let req=VNClassifyImageRequest()
    let handler=VNImageRequestHandler(cgImage:img)
    try handler.perform([req])
    let recognized=(req.results ?? []).prefix(24).filter{$0.confidence>=0.14}.map{$0.identifier}
    let tags=recognized.flatMap{dictionary[$0] ?? []}.uniqued()
    return (tags,recognized)
}
extension Library {
    func analyse(_ media:Media,id:String,dense:Bool=false, progress:(Int,Int)->Void)throws->([Shot],String){
        let d=media.duration
        let count=media.isPhoto ? 1 : (dense ? min(600,max(1,Int(ceil(d/3)))) : min(36,max(1,Int(ceil(d/10)))))
        var shots=[Shot](), warnings=0, failed=0
        let suffix=(dense ? "-d":"")+(media.usePixels ? "-p":"")
        for i in 0..<count{
            try work.check()
            let t=d*(Double(i)+0.5)/Double(count)
            try autoreleasepool{
                guard let img=try? media.frame(t) else{failed+=1;return}
                let grid=Grid(img)
                let next=media.isPhoto ? nil:try? media.frame(t+min(0.25,d*0.25))
                let delta=next.map{grid.delta(Grid($0))} ?? 0
                let motion=media.isPhoto ? "照片":(delta<6 ? "固定镜头":(delta<36 ? "运动镜头":"快速运动"))
                var tags=[String](),terms=[String]()
                do{(tags,terms)=try classify(img)}catch{warnings+=1}
                let badLight=grid.light<28 || grid.light>230
                if grid.light<50{tags.append("弱光")}
                if grid.light<66 && (tags.contains("灯光") || (tags.contains("户外") && [0,1,2,3,4,5,19,20,21,22,23].contains(clockCalendar.component(.hour,from:media.date)))) {tags.append("夜景")}
                if tags.contains("日落"),let h=Int(stamp(media.date,"HH")),h<=10{
                    tags=tags.map{$0=="日落" ? "日出":$0}
                }
                let length=min(d,media.isPhoto ? 3:6)
                let start=max(0,min(t-length/2,d-length))
                let filename="\(id)\(suffix)-\(i).jpg"
                try saveJPG(img,to:images.child(filename))
                let why=[tags.prefix(2).joined(separator:" · "),motion,badLight ? "曝光需检查":(grid.detail<2 ? "细节较少":"")].filter{!$0.isEmpty}.joined(separator:" · ")
                shots.append(Shot(time:t,start:start,end:start+length,tags:(tags+[motion]).uniqued(),terms:terms,thumb:filename,motion:motion,reason:why))
            }
            progress(i+1,count)
        }
        guard !shots.isEmpty else{throw failure("无法解码任何采样画格")}
        let mode=dense ? "精扫":"快扫"
        return (shots,"\(mode) \(shots.count) 帧" + (warnings>0 ? " · \(warnings) 帧识别不可用":"") + (failed>0 ? " · \(failed) 帧未解码":""))
    }
}
