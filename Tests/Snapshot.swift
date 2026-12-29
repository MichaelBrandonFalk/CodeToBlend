import SwiftUI
import AppKit
@main struct Snapshot {
    @MainActor static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let size=NSSize(width:1090,height:740)
        let rect=NSRect(origin:.zero,size:size)
        let desk=Desk()
        let args=CommandLine.arguments
        if args.count>2 {
            let folder=URL(fileURLWithPath:args[2])
            desk.inspect(folder)
            guard let group=desk.review?.collections.first else {fatalError("Missing test collection")}
            let entry=Bookmark(label:group,folder:folder,collection:group)
            desk.assets=[entry]
            let catalog=Catalog(url:URL(fileURLWithPath:".build/Demo/test.json"))
            try catalog.write([entry])
            let read=try catalog.read()
            precondition(read==[entry])
            let script=try appendCode(readSource(resource("Append.py")),entry,2)
            precondition(script.contains("OFFSET = 2.0") && !script.contains("SOURCE = None"))
            var p=Puppet()
            p.reset(1)
            p.animated=false
            let code=p.generate(try readSource(resource("Character.py")))
            precondition(code.contains("PRESET = 'Rabbit'") && code.contains("ANIMATE = False"))
        }
        if args.count>1 {desk.tab=Int(args[1]) ?? 0}
        let scene=DeskView(model:desk)
        let view=NSHostingView(rootView:scene)
        let window=NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView=view
        view.frame=rect
        window.displayIfNeeded()
        RunLoop.current.run(until:Date(timeIntervalSinceNow:0.45))
        view.layoutSubtreeIfNeeded()
        let image=view.bitmapImageRepForCachingDisplay(in:rect)!
        view.cacheDisplay(in:rect,to:image)
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/window.png"))
    }
}
