import SwiftUI
import AppKit
@main struct Snapshot {
    @MainActor static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let size=NSSize(width:1090,height:740)
        let rect=NSRect(origin:.zero,size:size)
        let scene=DeskView()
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
