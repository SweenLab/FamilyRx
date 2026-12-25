// Generates the native icon adaptation of the owner-approved FamilyRx capsule.
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(red:r/255,green:g/255,blue:b/255,alpha:1) }
func draw(size: Int, mac: Bool, name: String) {
    let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
    let bg = color(16,20,24)
    ctx.setFillColor(bg)
    if mac { ctx.addPath(CGPath(roundedRect:CGRect(x:74,y:74,width:876,height:876),cornerWidth:192,cornerHeight:192,transform:nil));ctx.fillPath() }
    else { ctx.fill(CGRect(x:0,y:0,width:1024,height:1024)) }
    ctx.translateBy(x:512,y:512)
    ctx.rotate(by:-39 * .pi / 180)
    let rect = CGRect(x:-163,y:-310,width:326,height:620)
    let capsule = CGPath(roundedRect:rect,cornerWidth:163,cornerHeight:163,transform:nil)
    ctx.saveGState()
    ctx.addPath(capsule);ctx.clip()
    ctx.setFillColor(color(249,115,22));ctx.fill(CGRect(x:-200,y:-340,width:400,height:340))
    ctx.restoreGState()
    ctx.setStrokeColor(color(34,197,94));ctx.setLineWidth(27);ctx.addPath(capsule);ctx.strokePath()
    ctx.setLineWidth(25);ctx.move(to:CGPoint(x:-163,y:0));ctx.addLine(to:CGPoint(x:163,y:0));ctx.strokePath()
    let dest = CGImageDestinationCreateWithURL(output.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,ctx.makeImage()!,nil);CGImageDestinationFinalize(dest)
}
draw(size:1024,mac:false,name:"ios-1024.png")
for size in [16,32,64,128,256,512,1024] { draw(size:size,mac:true,name:"mac-\(size).png") }
