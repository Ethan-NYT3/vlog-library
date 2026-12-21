// A small original travel reel generated locally. No photos, network, or external encoder.
import AppKit
import AVFoundation
import CryptoKit

private struct Poster {
    let c: CGContext
    let t: Double     // 0...1, position in this clip

    func color(_ hex: Int, _ alpha: Double = 1) -> CGColor {
        CGColor(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                blue: Double(hex & 255) / 255, alpha: alpha)
    }
    func fade(_ y: Double, _ bottom: Double, _ a: Int, _ b: Int) {
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [color(a), color(b)] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: y), end: CGPoint(x: 0, y: bottom), options: [])
    }
    func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ ink: Int, _ alpha: Double = 1) {
        c.setFillColor(color(ink, alpha))
        c.fill(CGRect(x: x, y: y, width: w, height: h))
    }
    func disc(_ x: Double, _ y: Double, _ r: Double, _ ink: Int, _ alpha: Double = 1) {
        c.setFillColor(color(ink, alpha))
        c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2*r, height: 2*r))
    }
    func shape(_ ink: Int, _ points: [Double], _ alpha: Double = 1) {
        c.beginPath()
        c.move(to: CGPoint(x: points[0], y: points[1]))
        for i in stride(from: 2, to: points.count, by: 2) {
            c.addLine(to: CGPoint(x: points[i], y: points[i + 1]))
        }
        c.closePath()
        c.setFillColor(color(ink, alpha))
        c.fillPath()
    }
    func ripple(_ y: Double, _ ink: Int) {
        for k in 0..<58 {
            let u = Double(k)
            let x = (u*131.0 + t*34).truncatingRemainder(dividingBy: 690) - 45
            let h = y + Double(k*67 % 142) + 3*sin(t*9 + u)
            box(x, h, Double(7 + k*11 % 68), 1.6, ink, 0.3)
        }
    }
    func hills(_ base: Double, _ amp: Double, _ phase: Double, _ ink: Int) {
        var p: [Double] = [0, 360]
        for x in stride(from: 0, through: 640, by: 10) {
            let f = Double(x)/70 + phase
            let v = sin(f) + 0.3*cos(f*2.8) + 0.07*sin(f*12)
            p += [Double(x), base + amp*v]
        }
        shape(ink, p + [640, 360])
    }
    func birds(_ x: Double, _ y: Double, _ ink: Int) {
        for i in 0..<5 {
            let a = x + Double(i)*26 + 59*t, b = y + sin(Double(i)*3.8)*17 - 26*t
            let r = Double(7 + i%3*2), lift = 5*sin(t*14 + Double(i)*2)
            shape(ink, [a-r,b-lift,a-2,b-1,a,b+1,a+3,b-2,a+r,b-lift-1,a,b+5])
        }
    }
    func pine(_ x: Double, _ y: Double, _ r: Double, _ ink: Int) {
        box(x-r*0.025, y-r*0.55, r*0.05, r*0.55, ink)
        for i in 0..<4 {
            let v = Double(i), a = r*(0.11+v*0.04), top = y-r+v*r*0.17
            shape(ink, [x,top,x-a,top+0.39*r,x+a,top+0.39*r])
        }
    }
    func scene(_ index: Int) {
        c.translateBy(x: 0, y: 360)
        c.scaleBy(x: 1, y: -1)
        switch index {
        case 0: // Sunset under sail
            fade(0, 205, 0xc34e58, 0xffbd70)
            disc(395, 132+11*t, 69, 0xffdd88)
            hills(192, 23, 2, 0xc76259)
            hills(203, 20, 0.3, 0x91465a)
            fade(211, 360, 0xf59a65, 0xb94152)
            ripple(213, 0xffeca5)
            for i in 0..<25 {
                let y = Double(i)*5.5, w = Double(12 + i*7 % 50)
                box(393+cos(y+6*t)*22-w/2, 216+y, w, 3, 0xffdf8f, 0.85)
            }
            let x = 176 + 93*t
            shape(0x38283e, [x-63,277,x+45,277,x+30,290,x-44,290])
            box(x, 156, 3, 122, 0x38283e)
            shape(0xffeed0, [x-3,164,x-3,268,x-58,268])
            shape(0xffc383, [x+7,193,x+46,268,x+7,268])
            birds(38, 92, 0x5d3548)
            shape(0x452843, [640,111,590,133,550,191,535,198,500,251,640,263])
        case 1: // Lighthouse
            fade(0, 213, 0x398dc5, 0xcbeaed)
            disc(137, 116, 53, 0xffedb4)
            hills(204, 26, 3, 0x82acba)
            fade(213, 360, 0x32b4bb, 0x0b597c)
            ripple(215, 0xf3f6e6)
            shape(0x124861,[640,156,495,175,360,199,306,230,273,278,382,282,409,308,640,346])
            shape(0x77a968,[640,155,515,153,386,193,293,244,375,221,493,225,640,184])
            shape(0xffefd6,[413,73,450,73,466,193,398,193])
            shape(0xe85838,[409,116,455,116,459,141,406,141])
            box(405, 60, 53, 20, 0x153d4f)
            box(418, 43, 27, 20, 0xffc76f)
            shape(0xc54032, [408,44,431,25,456,44])
            box(426, 160, 12, 33, 0x21495a)
            birds(158,87,0x21495a)
        case 2: // Above a beach
            fade(0, 360, 0x178e94, 0x7eddd0)
            ripple(14,0xffffff)
            for i in 0..<3 {
                let gap = [10.0,23.0,35.0][i], d = 10*sin(6*t)
                var p: [Double] = [0,360]
                for x in stride(from: 0, through: 640, by: 8) {
                    let a = Double(x), v = 263-a*0.34+gap+sin(a/73)*20+d
                    p += [a, v+sin(a/13)*3]
                }
                shape([0x99e8e6,0xfff8e1,0xffd099][i],p+[640,360])
            }
            for (x,y,r) in [(238.0,278.0,52.0),(446,195,48),(543,292,38)] {
                disc(x+10,y+18,r,0x934734,0.32)
                for k in 0..<12 {
                    let a = Double(k)*Double.pi/6, b = a+Double.pi/6
                    shape(k%2==0 ? 0xff5949:0xfff8e4, [x,y,x+r*cos(a),y+r*sin(a),x+r*cos(b),y+r*sin(b)])
                }
                disc(x,y,5,0xffc464)
            }
        case 3: // Cliff railway
            fade(0, 212, 0x7bbdc9, 0xffedb5)
            disc(461,92,52,0xffe69e)
            hills(179,40,1.3,0x519099)
            fade(209,360,0x75cfc4,0x176b83)
            ripple(211,0xc7f1d7)
            for i in 0..<6 {box(Double(i)*123+11,200,21,160,0x324c55)}
            box(0,183,640,24,0x263d4c)
            for i in 0..<4 {
                let x = Double(i)*120 - 168 + 349*t
                box(x,137,116,45,0xd94733)
                box(x,143,116,21,0xffeac9)
                for j in 0..<5 {box(x+7+Double(j)*22,145,14,17,0x224556)}
                box(x,133,116,5,0x283e47)
            }
            shape(0x184b43,[0,166,120,197,257,360,0,360])
            shape(0x459769,[0,151,88,242,166,252,257,360,0,360])
            for k in 0..<11 {pine(Double(k*23)-t*44,250+Double(k*12),Double(145-k*9),0x103b3c)}
        case 4: // Camp at twilight
            fade(0, 287, 0x12234c, 0xb77bab)
            disc(390,70,36,0xffedbe)
            disc(403,58,33,0x3e3968)
            for k in 0..<90 {
                disc(Double(k*183 % 632),Double(k*k*59 % 190),Double(k%4+2)*0.38,0xfff7e5,0.62+0.3*cos(Double(k)+t*8))
            }
            hills(197,36,2.2,0x343f74)
            hills(244,33,3.4,0x212949)
            for k in 0..<18 {pine(Double(k*38),307,Double(70+(k*k*31)%93),0x111f37)}
            box(0,286,640,74,0x101d2e)
            disc(312,284,115,0xffae54,0.07)
            shape(0xffa845,[181,310,257,176,387,175,474,310])
            shape(0xffd573,[181,310,257,176,343,310])
            shape(0x773039,[221,310,259,225,299,310])
            shape(0xd25333,[257,176,353,310,343,310])
            for x in [20.0,608.0] {pine(x,346,293,0x0b1829)}
        case 5: // Mountain lake
            fade(0, 240, 0x247a9b, 0xf1e7c2)
            for (x,y,h) in [(80.0,110.0,170.0),(445,41,232),(257,79,190)] {
                shape(0x395572,[x-h,y+h,x,y,x+h,y+h])
                shape(0x587188,[x-0.15*h,y+h,x,y,x+h,y+h])
                shape(0xfff8e7,[x-h*0.51,y+h*0.51,x,y,x+h*0.46,y+h*0.46,x+28,y+51,x+13,y+70,x-14,y+40,x-45,y+74])
            }
            hills(212,24,2,0x173e50)
            fade(227,360,0x67c3be,0x125d72)
            ripple(228,0xbcefd4)
            let x = 202+120*t
            shape(0xeb6437,[x-74,273,x+65,273,x+35,288,x-43,288])
            box(x-28,267,43,5,0xffb858)
            for k in 0..<5 {pine(Double(30+k*29),340,Double(232-k*31),0x103445)}
        case 6: // Balloon valley
            fade(0,310,0xe58e80,0xffe8ae)
            disc(452,151,86,0xffdd94)
            for i in 0..<4 {hills(202+Double(i)*43,30,Double(i)*2.2,[0xdb7c54,0xb05349,0x86394c,0x5c3142][i])}
            for (x,y,r) in [(420.0,79.0,25.0),(514,133,16),(185,116,73)] {
                let center = y + 10 - t*20
                shape(0xb53732,[x-r*0.82,center+r*0.45,x+r*0.82,center+r*0.45,x,center+r*1.48])
                disc(x,center,r,0xb53732)
                c.setFillColor(color(0xffc162))
                c.fillEllipse(in:CGRect(x:x-r*0.66,y:center-r,width:1.32*r,height:2*r))
                c.setFillColor(color(0xe65938))
                c.fillEllipse(in:CGRect(x:x-r*0.27,y:center-r,width:0.54*r,height:2*r))
                box(x-r*0.16,center+r*1.43,r*0.32,r*0.26,0x533441)
            }
        default: // Waterfall in the forest
            fade(0,265,0xf4d991,0x79bc7c)
            hills(125,54,2,0x3f8b78)
            hills(172,30,1,0x1a635c)
            box(0,161,640,199,0x155750)
            shape(0xa7e5dc,[270,160,402,160,438,308,244,308])
            for k in 0..<8 {
                let x = 270+Double(k*16), offset = 20*cos(t*14+Double(k))
                box(x,162,8,96+offset,0xe5f8df,0.8)
            }
            fade(281,360,0x6bbfaa,0x1d7c72)
            for i in 0..<13 {disc(Double(249+i*15),276,Double(i*13%14)+10,0xb9e8d8)}
            ripple(287,0xffedc4)
            for k in 0..<12 {
                let x = k<6 ? Double(k*37) : Double(449+(k-6)*39)
                pine(x,301,Double(119+k*41%151),k%2==0 ? 0x103e42:0x0b4942)
            }
            shape(0x193e36,[0,304,150,307,338,360,0,360])
        }
    }
}

private enum SampleError: Error {
    case invalidTarget, drawing, encoding, importFailed, unexpectedCatalog
}

private func render(_ index: Int, at t: Double, into context: CGContext) {
    context.saveGState()
    Poster(c: context, t: t).scene(index)
    context.restoreGState()
}

private func still(_ index: Int, to file: URL) throws {
    guard let bitmap = CGContext(data: nil, width: 640, height: 360, bitsPerComponent: 8,
                                 bytesPerRow: 2560, space: CGColorSpaceCreateDeviceRGB(),
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {throw SampleError.drawing}
    render(index, at: 0.5, into: bitmap)
    guard let image = bitmap.makeImage(),
          let jpg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.95])
    else {throw SampleError.drawing}
    try jpg.write(to: file, options: .withoutOverwriting)
}

private func movie(_ index: Int, to file: URL, captured: Date) throws {
    let writer = try AVAssetWriter(outputURL: file, fileType: .mov)
    let date = AVMutableMetadataItem()
    date.identifier = .quickTimeMetadataCreationDate
    date.value = ISO8601DateFormatter().string(from: captured) as NSString
    writer.metadata = [date]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360
    ])
    guard writer.canAdd(input) else {throw SampleError.encoding}
    writer.add(input)
    guard writer.startWriting() else {throw writer.error ?? SampleError.encoding}
    writer.startSession(atSourceTime: .zero)
    let count = (4 + index % 4)*24
    for n in 0..<count {
        let deadline = Date().addingTimeInterval(15)
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing && Date() < deadline else {throw writer.error ?? SampleError.encoding}
            Thread.sleep(forTimeInterval: 0.005)
        }
        try autoreleasepool {
            var sample: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool,
                  CVPixelBufferPoolCreatePixelBuffer(nil, pool, &sample) == kCVReturnSuccess,
                  let frame = sample else {throw SampleError.encoding}
            guard CVPixelBufferLockBaseAddress(frame, []) == kCVReturnSuccess else {throw SampleError.drawing}
            do {
                defer {CVPixelBufferUnlockBaseAddress(frame, [])}
                let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
                guard let c = CGContext(data: CVPixelBufferGetBaseAddress(frame), width: 640, height: 360,
                                        bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(frame),
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else {throw SampleError.drawing}
                render(index, at: Double(n)/Double(count - 1), into: c)
            }
            guard adaptor.append(frame, withPresentationTime: CMTime(value: Int64(n), timescale: 24)) else {
                throw writer.error ?? SampleError.encoding
            }
        }
    }
    input.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting {done.signal()}
    guard done.wait(timeout: .now()+30) == .success, writer.status == .completed else {
        throw writer.error ?? SampleError.encoding
    }
}

private func populate(_ app: URL, in session: URL) throws {
    let fm = FileManager.default
    let source = session.appendingPathComponent("Sample clips")
    let library = session.appendingPathComponent("Library")
    guard session.lastPathComponent.hasPrefix("demo."), !fm.fileExists(atPath: library.path) else {
        throw SampleError.invalidTarget
    }
    try fm.createDirectory(at: source, withIntermediateDirectories: false)
    let data = [
        ("Pocket", "20250817183700", "落日,白帆,海风"),
        ("iPhone", "20250817161000", "灯塔,远眺,海岸"),
        ("Action", "20250817132600", "沙滩,俯拍,浪花"),
        ("Nano",   "20250817090700", "列车,跨海大桥,出发"),
        ("iPhone", "20250816211000", "星空,帐篷,营地"),
        ("Pocket", "20250816155200", "雪山,湖泊,独木舟"),
        ("Action", "20250816093900", "热气球,山谷,晨光"),
        ("iPhone", "20250816074800", "森林,瀑布,徒步")
    ]
    let date = DateFormatter()
    date.locale = Locale(identifier: "en_US_POSIX")
    date.dateFormat = "yyyyMMddHHmmss"
    var marks = [[String]]()
    for (i, row) in data.enumerated() {
        let (device, when, labels) = row
        let dir = source.appendingPathComponent(device)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let photo = [1, 6, 7].contains(i)
        let name = device == "iPhone" ? "IMG_000\(i)" : "DJI_\(when)_000\(i)_D"
        let file = dir.appendingPathComponent(name + (photo ? ".JPG" : ".MOV"))
        guard let captured = date.date(from: when) else {throw SampleError.invalidTarget}
        if photo {try still(i, to: file)} else {try movie(i, to: file, captured: captured)}
        try fm.setAttributes([.modificationDate: captured], ofItemAtPath: file.path)
        let key = SHA256.hash(data: try Data(contentsOf: file)).map {String(format: "%02x", $0)}.joined()
        let event = i < 4 ? "演示 · 沿海列车" : "演示 · 山间露营"
        var args = ["mark", "--id", key, "--event", event, "--labels", labels]
        if [0, 3, 5].contains(i) {args += ["--status", "精选"]}
        marks.append(args)
        if i == 0 {try fm.copyItem(at: file, to: dir.appendingPathComponent("DJI_copy.MOV"))}
    }
    func cli(_ args: [String]) throws -> [String: Any] {
        let p = Process(), out = Pipe()
        p.executableURL = app
        p.arguments = args + ["--library", library.path]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = out
        try p.run()
        let result = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {throw SampleError.importFailed}
        return result.isEmpty ? [:] : try JSONSerialization.jsonObject(with: result) as? [String: Any] ?? [:]
    }
    var added = 0, skipped = 0
    for device in ["Action","Pocket","Nano","iPhone"] {
        let report = try cli(["import", "--folder", source.appendingPathComponent(device).path, "--device", device])
        added += report["added"] as? Int ?? 0
        skipped += report["skipped"] as? Int ?? 0
    }
    guard added == 8 && skipped == 1 else {throw SampleError.unexpectedCatalog}
    for args in marks {_ = try cli(args)}
    let verified = try cli(["verify","--hash"])
    guard verified["count"] as? Int == 8,
          ["offline","changed","missingImages"].allSatisfy({(verified[$0] as? [String])?.isEmpty == true})
    else {throw SampleError.unexpectedCatalog}
    print("8 项影像 · 2 个事件 · 3 项精选 · 已跳过 1 个副本")
}

umask(0o077)
guard CommandLine.arguments.count == 3 else {exit(2)}
do {
    try populate(URL(fileURLWithPath: CommandLine.arguments[1]), in: URL(fileURLWithPath: CommandLine.arguments[2]))
} catch {
    fputs("Could not build the demo · \(error)\n", stderr)
    exit(1)
}
