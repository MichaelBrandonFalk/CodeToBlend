import AppKit
let canvas=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1024,pixelsHigh:1024,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:canvas)
let rect=NSBezierPath(roundedRect:NSRect(x:66,y:66,width:892,height:892),xRadius:210,yRadius:210)
func rgb(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat)->NSColor {NSColor(srgbRed:r,green:g,blue:b,alpha:1)}
NSGradient(starting:rgb(0.14,0.2,0.27),ending:rgb(0.035,0.05,0.09))!.draw(in:rect,angle:-85)
func path(_ points:[(Int,Int)],_ color:NSColor,_ stroke:CGFloat=0){
    let p=NSBezierPath()
    for (i,xy) in points.enumerated(){let pt=NSPoint(x:xy.0,y:xy.1);if i==0{p.move(to:pt)}else{p.line(to:pt)}}
    color.set()
    if stroke>0{p.lineWidth=stroke;p.lineJoinStyle = .round;p.lineCapStyle = .round;p.stroke()}else{p.close();p.fill()}
}
path([(512,756),(695,650),(512,545),(329,650)],rgb(1,0.84,0.53))
path([(312,617),(493,512),(493,301),(312,405)],rgb(1,0.57,0.23))
path([(531,512),(712,617),(712,405),(531,301)],rgb(0.9,0.32,0.14))
for i in [1,-1]{path([(512+i*250,715),(512+i*350,645),(512+i*350,378),(512+i*250,309)],rgb(0.35,0.86,0.8),43)}
try canvas.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
