import AppKit
let dir=URL(fileURLWithPath:CommandLine.arguments[1])
for side in [16,32,128,256,512]{
 for scale in [1,2]{
    let n=side*scale
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    let c=NSGraphicsContext.current!.cgContext
    c.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    func color(_ hex:Int)->NSColor {NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)%256)/255,blue:CGFloat(hex%256)/255,alpha:1)}
    let p=NSBezierPath(roundedRect:NSRect(x:76,y:76,width:872,height:872),xRadius:198,yRadius:198)
    NSGradient(starting:color(0x394948),ending:color(0x142625))!.draw(in:p,angle:-80)
    color(0xffc77d).setFill()
    NSBezierPath(ovalIn:NSRect(x:522,y:501,width:201,height:201)).fill()
    let frame=NSBezierPath(roundedRect:NSRect(x:210,y:258,width:604,height:508),xRadius:75,yRadius:75)
    frame.lineWidth=36;color(0xffedd3).setStroke();frame.stroke()
    func ridge(_ coords:[(Int,Int)],_ shade:Int){
        let path=NSBezierPath();for(i,t) in coords.enumerated(){let point=NSPoint(x:t.0,y:t.1);if i==0{path.move(to:point)}else{path.line(to:point)}}
        path.close();color(shade).setFill();path.fill()
    }
    ridge([(234,338),(410,571),(620,290),(260,290)],0x81b59c)
    ridge([(250,288),(575,479),(770,363),(780,304),(756,281),(262,281)],0xffedd3)
    frame.stroke()
    try bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("icon_\(side)x\(side)"+(scale==2 ? "@2x":"")+".png"))
    NSGraphicsContext.current=nil
 }
}
func block(_ type:String,_ data:Data)->Data{
    var payload=Data(type.utf8)
    var length=UInt32(data.count+8).bigEndian
    withUnsafeBytes(of:&length){payload.append(contentsOf:$0)}
    payload.append(data);return payload
}
var body=Data()
for (px,k1,k2) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")]{
    for (k,end) in [(k1,""),(k2,"@2x")] {
        let data=try Data(contentsOf:dir.appendingPathComponent("icon_\(px)x\(px)\(end).png"))
        body.append(block(k,data))
    }
}
try block("icns",body).write(to:dir.deletingLastPathComponent().appendingPathComponent("FilmLibrary.icns"))
