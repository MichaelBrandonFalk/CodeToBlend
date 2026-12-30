import SwiftUI
import AppKit
import AVKit
@main struct Snapshot {
    @MainActor static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let size=NSSize(width:1090,height:740)
        let rect=NSRect(origin:.zero,size:size)
        let desk=Desk()
        let args=CommandLine.arguments
        desk.lmPort=1234;desk.ollamaPort=11434
        desk.writer = .local
        if ProcessInfo.processInfo.environment["CTB_CODEX_CHECK"]=="1" {
            var done=false
            Task { @MainActor in
                let state=await checkProvider(.chat,tools("codex"))
                guard case let .ready(path)=state else{print("Codex unavailable");exit(1)}
                print("Codex ready",path.path)
                desk.writer = .chat
                done=true
            }
            while !done {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
        }
        if args.count==2 && args[1]=="7" {
            desk.prompt=ProcessInfo.processInfo.environment["CTB_QUERY"] ?? "A red and white lighthouse with a glowing yellow lantern above a blue island. Slowly orbit the camera."
            if ProcessInfo.processInfo.environment["CTB_TEST_LOCAL"]=="1" {
                let end=Date().addingTimeInterval(950)
                let port=ProcessInfo.processInfo.environment["CTB_TEST_PORT"].flatMap(Int.init)
                desk.lmPort=port ?? 1234;desk.ollamaPort=port ?? 11434
                var ready=false
                Task { @MainActor in
                    await desk.check()
                    ready=true
                }
                while !ready && Date()<end {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
                if ProcessInfo.processInfo.environment["CTB_COLD"]=="1" {
                    precondition(desk.canStartWithFiles && desk.found.isEmpty,desk.network)
                    print("Starting from installed files")
                }else{
                    guard let model=desk.found.first(where:{$0.id==(port==nil ? "google/gemma-4-e4b":"test/writer") && $0.studio}) else{fatalError(desk.network)}
                    desk.model=model
                }
                desk.tab=7
                desk.createMovie()
                while (desk.request != nil || desk.task != nil) && Date()<end {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
                guard let clip=desk.movieURL else{print(desk.network,desk.error);exit(1)}
                print("Rendered "+clip.path)
                precondition(desk.movieURL != nil)
                desk.tab=7
            }
        }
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
        if args.count>3 {
            let file=URL(fileURLWithPath:args[2]).appendingPathComponent("Scene.blend")
            desk.blender=args[3]
            let original=try fingerprint(file)
            var linked=desk.assets[0]
            linked.sha=original
            linked.replacement=file
            let roundtrip=try JSONDecoder().decode(Bookmark.self,from:JSONEncoder().encode(linked))
            precondition(roundtrip.sha==original && roundtrip.blend==file)
            linked.sha="invalid"
            desk.append(linked,to:nil,offset:0)
            precondition(desk.error.contains("Source changed"))
            desk.error=""
            desk.append(roundtrip,to:nil,offset:0,pack:true)
            precondition(desk.source.contains("pack_all"))
            desk.plans=[]
            desk.addShot(file,[1,6])
            desk.plans[0].title="01   •   Fox greeting"
            desk.plans[0].hourly=12
            desk.plans[0].approved=true
            desk.addShot(file,[7,12])
            desk.plans[1].title="02   •   Turn to camera"
            desk.plans[1].hourly=12
            desk.plans[1].approved=true
            let ids=desk.plans.map{$0.id}
            for sample in [true,false] {
                desk.startShots(ids,sample:sample)
                let end=Date().addingTimeInterval(120)
                while desk.task != nil && Date()<end {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
                precondition(desk.error.isEmpty,desk.error)
                precondition(desk.plans.allSatisfy{$0.stats?.count == (sample ? 3:6)})
            }
            let plans=try JSONDecoder().decode([Plan].self,from:Data(contentsOf:planURL))
            precondition(plans.count==2 && plans[1].status=="Rendered")
            print("Planner PASS")
        }
        if args.count>1 {desk.tab=Int(args[1]) ?? 0}
        if let path=ProcessInfo.processInfo.environment["CTB_PLAY"]{desk.movieURL=URL(fileURLWithPath:path)}
        let scene=DeskView(model:desk)
        let view=NSHostingView(rootView:scene)
        let window=NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView=view
        view.frame=rect
        window.displayIfNeeded()
        RunLoop.current.run(until:Date(timeIntervalSinceNow:1.5))
        if desk.movieURL != nil {
            func findPlayer(_ v:NSView)->AVPlayerView?{
                if let layer=v as? AVPlayerView{return layer}
                for child in v.subviews{if let player=findPlayer(child){return player}}
                return nil
            }
            guard let player=findPlayer(view)?.player,let item=player.currentItem else{fatalError("Missing player")}
            let output=AVPlayerItemVideoOutput(pixelBufferAttributes:nil)
            item.add(output)
            player.seek(to:.zero)
            player.play()
            let timeout=Date().addingTimeInterval(8)
            var decoded=false
            while Date()<timeout && !decoded {
                RunLoop.current.run(until:Date().addingTimeInterval(0.05))
                let t=player.currentTime()
                if t.seconds>0.15,let pixel=output.copyPixelBuffer(forItemTime:t,itemTimeForDisplay:nil){
                    print("Playback PASS",t.seconds,CVPixelBufferGetWidth(pixel),CVPixelBufferGetHeight(pixel))
                    decoded=true
                }
            }
            if !decoded {print("No playback progress");exit(1)}
        }
        view.layoutSubtreeIfNeeded()
        let image=view.bitmapImageRepForCachingDisplay(in:rect)!
        view.cacheDisplay(in:rect,to:image)
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/window.png"))
    }
}
