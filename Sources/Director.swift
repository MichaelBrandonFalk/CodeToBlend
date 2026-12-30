import SwiftUI
import AVKit

// Use the native AppKit control. SwiftUI.VideoPlayer crashed in _AVKit_SwiftUI on 26.4.
struct MoviePane:NSViewRepresentable {
    let url:URL
    func makeNSView(context:Context)->AVPlayerView{
        let view=AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        return view
    }
    func updateNSView(_ view:AVPlayerView,context:Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != url {
            view.player?.pause()
            view.player=AVPlayer(url:url)
            view.player?.play()
        }
    }
    static func dismantleNSView(_ view:AVPlayerView,coordinator:()) {
        view.player?.pause()
        view.player=nil
    }
}

@MainActor extension Desk {
    var recommendation:Model?{Model.best(memory,free)}
    func chooseModel(_ m:Model){
        model=m
        UserDefaults.standard.set(m.key,forKey:"chosenModel")
    }
    func downloadRecommended(){
        refresh()
        guard let m=recommendation,request==nil else{return}
        if online {modelAction(false,download:m);return}
        guard lmOnline,confirm("Download Qwen2.5 Coder?",m.size+" estimated. LM Studio downloads Q4_K_M weights from Qwen on Hugging Face. You can check progress here.","Download") else{return}
        network="Requesting model…"
        request=Task{
            defer{request=nil}
            do{
                try await lm.fetchStudio(m){label in await MainActor.run{self.network=label}}
                await check()
                if let new=found.first(where:{$0.studio && $0.id.lowercased().contains("qwen")}){chooseModel(new)}
                else if found.isEmpty {network="Download finished. Scan again after LM Studio indexes the model."}
            }catch{network=Task.isCancelled ? "Stopped monitoring. Check Downloads in LM Studio.":error.localizedDescription}
        }
    }
    func createMovie(tool:URL?=nil){
        guard task==nil,request==nil,!scanning else{return}
        if blender.isEmpty {pickBlender();if blender.isEmpty{return}}
        let provider=writer,query=prompt.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !query.isEmpty else{return}
        if let path=tool {
            guard confirm("Make a video with "+provider.rawValue+"?","Sends the prompt and, if needed, generated scene commands and validation errors to "+path.path+". Up to three calls using the CLI’s credentials, settings and billing. Only continue with a trusted tool.","Create") else{return}
        }
        let initial=model
        let needsConnection=tool==nil && !found.contains(initial)
        let host=needsConnection ? localHost:initial.studio
        let startSource=source
        let renderer=URL(fileURLWithPath:blender)
        let originalRequest=scenePrompt(query)
        movieURL=nil;making=true
        request=Task {
            defer{making=false;request=nil}
            var feedback="",previous=""
            do {
                if tool==nil {
                    guard let host else{throw problem("Choose a local model first.")}
                    if needsConnection {try await connectLocal(host)}
                    else {
                        let reachable=host ? (try? await lm.scan(studio:true)) != nil : (try? await local.installed()) != nil
                        if !reachable {try await connectLocal(host)}
                    }
                    try Task.checkCancellation()
                    let options=found.filter{$0.studio==host}
                    guard !options.isEmpty else{throw problem("Connected. Download a text model below to start.")}
                    if !options.contains(model) {model=options[0]}
                    if needsConnection && options.count>1 && UserDefaults.standard.string(forKey:"chosenModel") != model.key {
                        throw problem("Choose a model above, then click Make video.")
                    }
                    chooseModel(model)
                }
                let chosen=model
                let api=chosen.studio ? lm:local
                let template=try readSource(resource("Compose.py"))
                for n in 0...2 {
                    try Task.checkCancellation()
                    network=n==0 ? "Writing the scene with "+(tool==nil ? chosen.id:provider.rawValue)+"…":"Repair \(n) of 2 • "+String(feedback.prefix(125))
                    let instruction=originalRequest+(n==0 ? "":"\nYour last scene failed. Correct this error and return all scene calls again.\n"+feedback+"\nPrevious draft:\n"+String(previous.prefix(4500)))
                    let response:String
                    if let tool {
                        response=try await launchTool(tool,provider.arguments,input:instruction)
                    }else{
                        response=try await api.request("generate",model:chosen,prompt:instruction){_ in}
                    }
                    try Task.checkCancellation()
                    previous=response
                    let script:String
                    do{script=try compose(response,template)}
                    catch{feedback=error.localizedDescription;continue}
                    let id=UUID().uuidString
                    let (proc,folder)=try store.launch(script,id:id,blender:renderer,runner:resource("Runner.py"),base:nil,preview:true,movie:true)
                    task=proc;last=folder
                    network="Testing the scene in Blender…"
                    let deadline=Date().addingTimeInterval(240)
                    let log=folder.appendingPathComponent("Blender.log")
                    while proc.isRunning {
                        if Task.isCancelled || Date()>deadline {proc.terminate();break}
                        do{try await Task.sleep(nanoseconds:400_000_000)}catch{if proc.isRunning{proc.terminate()};break}
                        if let lines=try? String(contentsOf:log,encoding:.utf8),lines.contains("Append frame"){
                            network="Rendering • "+(lines.components(separatedBy:"Append frame").count-1).description+" / 72 frames"
                        }
                    }
                    await Task.detached{proc.waitUntilExit()}.value
                    task=nil
                    let ok=try store.finish(proc,folder,id)
                    try Task.checkCancellation()
                    if Date()>deadline {throw problem("Blender timed out. Try a smaller scene.")}
                    if proc.terminationReason == .uncaughtSignal { throw problem("Blender stopped unexpectedly. See the run log.") }
                    if !ok {
                        let lines=(try? String(contentsOf:log,encoding:.utf8))?.split(separator:"\n") ?? []
                        guard let reason=lines.last(where:{$0.contains("Error:") && !$0.hasPrefix("Error: script failed")}) else{throw problem("Blender stopped. Open the run log for details.")}
                        feedback=String(reason.prefix(280))
                        if feedback.contains("No space left") || feedback.contains("Permission denied") || feedback.contains("Movie was not written"){throw problem(feedback)}
                        continue
                    }
                    let video=folder.appendingPathComponent("Preview.mp4")
                    let asset=AVURLAsset(url:video)
                    let playable=try await asset.load(.isPlayable)
                    let duration=try await asset.load(.duration)
                    guard playable,duration.seconds>0 else{throw problem("Preview unreadable. The editable scene was saved.")}
                    let report=try Review(folder:folder)
                    review=report;inspected=folder
                    if source==startSource && source==original {
                        source=script;original=script;name="Generated animation";selected=nil;base=nil
                    }
                    movieURL=video
                    network=n==0 ? "Ready • 72 frames":"Ready after \(n) automatic repair(s)"
                    tab=7
                    return
                }
                throw problem("Still unable to build after two repairs. "+String(feedback.prefix(220))+" Try fewer details.")
            }catch{network=Task.isCancelled ? "Stopped. Your prompt is still here.":error.localizedDescription}
        }
    }
}

struct ModelPanel:View {
    @ObservedObject var d:Desk
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack {
                if d.scanning {ProgressView().controlSize(.small);Text("Looking for local models…")}
                else if d.found.isEmpty && !d.offlineModels.isEmpty {
                    Label("Installed models",systemImage:"internaldrive").foregroundStyle(amber).bold()
                }
                else if d.found.isEmpty {
                    Label("No active text model found",systemImage:"magnifyingglass").foregroundStyle(amber)
                }else{
                    Label("\(d.found.count) found  ·  Ready to use",systemImage:"checkmark.circle.fill").foregroundStyle(sea).bold()
                }
                Spacer()
                Button("Scan again"){Task{await d.check()}}
            }
            if !d.found.isEmpty {
                ForEach(d.found,id:\.key){m in
                    Button{d.chooseModel(m)} label:{
                        HStack {
                            Image(systemName:m==d.model ? "checkmark.circle.fill":"circle")
                            VStack(alignment:.leading,spacing:3){
                                Text(m.id).font(.headline)
                                Text((m.studio ? "LM Studio":"Ollama")+"   ·   "+m.size).font(.caption)
                            }
                            Spacer()
                            Text(m==d.model ? "Selected":"Use model").bold()
                        }.padding(12).background((m==d.model ? sea:Color.secondary).opacity(0.12),in:RoundedRectangle(cornerRadius:9))
                            .overlay(RoundedRectangle(cornerRadius:9).stroke(m==d.model ? sea:Color.clear))
                    }.buttonStyle(.plain).foregroundStyle(m==d.model ? sea:Color.primary)
                }
                if d.model.ram>d.memory{Text("This model may exceed available memory. Try a smaller model.").foregroundStyle(amber)}
            }
            if !d.scanning {
                if d.found.isEmpty && !d.offlineModels.isEmpty {
                    ForEach(d.offlineModels.prefix(5),id:\.self){title in
                        Text(title).font(.headline).textSelection(.enabled)
                    }
                    Text("Connect to see available models.").foregroundStyle(.secondary)
                }
                HStack {
                    if !d.lmOnline && application("LM Studio") != nil{Button("Connect LM Studio"){d.startup(true)}}
                    if !d.online && (executable("ollama") != nil || application("Ollama") != nil){Button("Start Ollama & scan"){d.startup(false)}}
                    if d.tab==7{Button("Model settings"){d.tab=2}.buttonStyle(.link)}
                }
                if d.found.isEmpty && (d.offlineModels.isEmpty || d.online || d.lmOnline) {
                    if let pick=d.recommendation {
                        Text("Recommended for \(d.memory) GB RAM  ·  \(pick.id)").font(.headline)
                        Text("About \(pick.size) to download  ·  \(pick.disk) GB disk budget  ·  \(d.free) GB free").foregroundStyle(.secondary)
                        if d.online || d.lmOnline {
                            Button("Download & select via "+(d.online ? "Ollama":"LM Studio")){d.downloadRecommended()}.controlSize(.large)
                        }else{
                            Text("Start a model service to check your library before downloading.").font(.callout)
                            HStack{
                                Link("Get Ollama",destination:URL(string:"https://ollama.com/download/mac")!)
                                Link("Get LM Studio",destination:URL(string:"https://lmstudio.ai/download")!)
                            }
                        }
                    }else{Text("No suggested model fits the detected memory and free space. Use a connected coding CLI or free up disk space.")}
                }
            }
        }.disabled(d.request != nil || d.scanning)
    }
}
