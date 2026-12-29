import SwiftUI
import AVKit

enum Writer:String,CaseIterable {
    case local="Local",chat="ChatGPT",claude="Claude",gemini="Gemini"
    var web:String {switch self{case .chat:return "https://chatgpt.com/";case .claude:return "https://claude.ai/new";case .gemini:return "https://gemini.google.com/app";case .local:return "https://ollama.com/"}}
    var tool:String {switch self{case .chat:return "codex";case .claude:return "claude";case .gemini:return "gemini";case .local:return "ollama"}}
    var arguments:[String] {switch self{
    case .chat:return ["exec","--ephemeral","--sandbox","read-only","--skip-git-repo-check","-"]
    case .claude:return ["-p","--tools","","--output-format","text"]
    case .gemini:return ["-p","Return only Python for the request on stdin. Do not call tools.","-o","text"]
    case .local:return []
    }}
}
func executable(_ tool:String)->URL? {
    let home=fm.homeDirectoryForCurrentUser.path
    for dir in ["/opt/homebrew/bin","/usr/local/bin",home+"/.local/bin",home+"/.lmstudio/bin","/Applications/Codex.app/Contents/Resources",home+"/Applications/Codex.app/Contents/Resources","/Applications/Ollama.app/Contents/Resources"] {
        let url=URL(fileURLWithPath:dir).appendingPathComponent(tool)
        if fm.isExecutableFile(atPath:url.path){return url}
    }
    return nil
}
func application(_ name:String)->URL? {
    for base in ["/Applications",fm.homeDirectoryForCurrentUser.path+"/Applications"] {
        let url=URL(fileURLWithPath:base).appendingPathComponent(name+".app")
        if fm.fileExists(atPath:url.path){return url}
    }
    return nil
}
func launchTool(_ path:URL,_ args:[String],input:String="") async throws -> String {
    let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    defer{try? fm.removeItem(at:dir)}
    let src=dir.appendingPathComponent("request"),dst=dir.appendingPathComponent("reply")
    try input.write(to:src,atomically:true,encoding:.utf8)
    try Data().write(to:dst)
    let read=try FileHandle(forReadingFrom:src),write=try FileHandle(forWritingTo:dst)
    defer{try? read.close();try? write.close()}
    let proc=Process()
    proc.executableURL=path;proc.arguments=args;proc.currentDirectoryURL=dir
    var env=ProcessInfo.processInfo.environment
    env["PATH"]="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    proc.environment=env
    proc.standardInput=read;proc.standardOutput=write;proc.standardError=FileHandle.nullDevice
    try proc.run()
    defer{if proc.isRunning {proc.terminate()}}
    let end=Date().addingTimeInterval(300)
    while proc.isRunning {
        if Date()>end {throw problem("Tool timed out. Check its sign-in or try the browser.")}
        try await Task.sleep(nanoseconds:250_000_000)
    }
    guard proc.terminationStatus==0 else{throw problem("Could not run "+path.lastPathComponent+". Check its installation and sign-in in Terminal or use the browser.")}
    return try String(contentsOf:dst,encoding:.utf8)
}

@MainActor extension Desk {
    var available:[Model] {found.filter{m in !Model.all.contains(m)}+Model.all}
    var local:Ollama {Ollama(endpoint:Ollama.loopback(ollamaPort))}
    var lm:Ollama {Ollama(endpoint:Ollama.loopback(lmPort,path:""))}
    func check() async {
        guard !scanning else{return}
        guard (1...65535).contains(ollamaPort),(1...65535).contains(lmPort) else{network="Use a local port between 1 and 65535.";return}
        UserDefaults.standard.set(ollamaPort,forKey:"ollamaPort")
        UserDefaults.standard.set(lmPort,forKey:"lmPort")
        scanning=true;defer{scanning=false}
        network="Scanning Ollama and LM Studio on this Mac…"
        async let a=try? local.scan(studio:false)
        async let b=try? lm.scan(studio:true)
        let (tags,studio)=await(a,b)
        online=tags != nil;lmOnline=studio != nil
        let list=(tags ?? [])+(studio ?? [])
        found=list
        installed=(tags ?? []).map{$0.id}
        if !list.contains(model){model=list.first ?? Model.all[0]}
        network="Ollama "+(online ? "online":"offline")+"  ·  LM Studio "+(lmOnline ? "online":"offline")+"  ·  \(list.count) text models"
        if list.isEmpty {network += ". Start a local server or open Model setup."}
    }
    func startup(_ studio:Bool) {
        let port=studio ? lmPort:ollamaPort
        guard (1...65535).contains(port) else{error="Check the server port.";return}
        network="Starting local service…"
        request=Task {
            defer{request=nil}
            do {
                if studio,let path=executable("lms") {
                    _=try await launchTool(path,["server","start","--port",String(port),"--bind","127.0.0.1"])
                }else if let app=application(studio ? "LM Studio":"Ollama"){
                    NSWorkspace.shared.open(app)
                    if studio {network="In LM Studio, open Developer and start the server. Then scan again.";return}
                }else if !studio,let path=executable("ollama"){
                    let p=Process()
                    p.executableURL=path;p.arguments=["serve"]
                    var env=ProcessInfo.processInfo.environment
                    env["OLLAMA_HOST"]="127.0.0.1:\(port)"
                    p.environment=env
                    p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
                    try p.run();service=p
                }else{throw problem("Install or open the local service first.")}
                for _ in 0..<8 {
                    try await Task.sleep(nanoseconds:900_000_000)
                    await check()
                    if studio ? lmOnline:online {break}
                }
            }catch{network=error.localizedDescription}
        }
    }
    func accept(_ text:String) throws {
        let code=cleanDraft(text)
        guard code.contains("bpy"),code.utf8.count<2_000_000 else{throw problem("Expected Blender Python. Copy the complete Python code block and try again.")}
        let id=try store.submit(code)
        refresh()
        network="Draft saved to Inbox. Review before running."
        if edit(code,"Animation draft") {
            selected=store.dir("Inbox").appendingPathComponent(id+".py")
            message="Check the code, then choose Make video."
        }
    }
    func codingTool(_ path:URL) {
        let provider=writer,query=brief(prompt)
        guard confirm("Send prompt to "+provider.rawValue+"?", "Uses "+path.path+" with its own sign-in, tool settings and billing. API charges may apply. Only continue if you trust this CLI and prompt.","Send") else{return}
        network="Waiting for "+provider.rawValue+"…"
        request=Task{
            defer{request=nil}
            do{let result=try await launchTool(path,provider.arguments,input:query);try Task.checkCancellation();try accept(result)}
            catch{network=error.localizedDescription}
        }
    }
}
struct LocalControls:View {
    @ObservedObject var d:Desk
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack{
                if !d.found.isEmpty {
                    Picker("Use",selection:$d.model){
                        ForEach(d.available,id:\.self){m in Text(m.label).tag(m)}
                    }.frame(maxWidth:340)
                }
                Button("Scan for local compatible models"){Task{await d.check()}}
                if d.scanning {ProgressView().controlSize(.small)}
            }
            HStack{
                if !d.lmOnline && (executable("lms") != nil || application("LM Studio") != nil){Button("Start LM Studio"){d.startup(true)}}
                if !d.online && (executable("ollama") != nil || application("Ollama") != nil){Button("Start Ollama"){d.startup(false)}}
                if d.tab==7 {Button("Model setup"){d.tab=2}}
            }.controlSize(.small)
        }.disabled(d.request != nil || d.scanning)
    }
}
struct StartView:View {
    @ObservedObject var d:Desk
    @State private var player:AVPlayer?
    var empty:Bool {d.prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    var cloud:some View {
        VStack(alignment:.leading,spacing:9){
            Text("Use your existing account. Paste the copied request in "+d.writer.rawValue+", then copy its Python response and return here.").foregroundStyle(.secondary)
            HStack {
                Button("1   Copy prompt & open "+d.writer.rawValue){
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(brief(d.prompt),forType:.string)
                    NSWorkspace.shared.open(URL(string:d.writer.web)!)
                }.disabled(empty)
                Button("2   Paste script for review"){
                    do{try d.accept(NSPasteboard.general.string(forType:.string) ?? "")}catch{d.error=error.localizedDescription}
                }
                Button("Import .py…"){if let file=choose("Choose the returned script","py"){do{try d.accept(readSource(file))}catch{d.error=error.localizedDescription}}}
            }
            if let tool=executable(d.writer.tool) {
                Button("Try "+d.writer.tool+" CLI"){d.codingTool(tool)}.disabled(empty)
                Text("Uses the CLI’s sign-in and billing. Run "+d.writer.tool+" in Terminal first to sign in.").font(.caption).foregroundStyle(.secondary)
            }
        }.disabled(d.request != nil || d.task != nil)
    }
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                if let movie=d.movieURL {
                    HStack{
                        Text("Your preview").font(.title2.bold())
                        Spacer()
                        Button("Show MP4"){NSWorkspace.shared.activateFileViewerSelecting([movie])}
                        Button("Open scene"){NSWorkspace.shared.open(movie.deletingLastPathComponent().appendingPathComponent("Scene.blend"))}
                    }
                    VideoPlayer(player:player).aspectRatio(16/9,contentMode:.fit).frame(maxHeight:330).id(movie)
                        .onAppear{player=AVPlayer(url:movie);player?.play()}.onDisappear{player?.pause()}
                }
                HStack{
                    Text("What should move?").font(.largeTitle.bold())
                    Spacer()
                    if d.blender.isEmpty {
                        Link("Install Blender",destination:URL(string:"https://www.blender.org/download/")!)
                        Button("Choose Blender…"){d.pickBlender()}
                    }else{Label("Blender found",systemImage:"checkmark.circle").foregroundStyle(sea)}
                }
                VStack(alignment:.leading,spacing:13){
                    TextField("Describe a three-second shot, its motion and lighting…",text:$d.prompt,axis:.vertical).lineLimit(3...6).font(.title3).textFieldStyle(.plain).padding(14).background(Color.black.opacity(0.36),in:RoundedRectangle(cornerRadius:9))
                    HStack{
                        Text("Try").foregroundStyle(.secondary)
                        Button("Spinning cube"){d.prompt="A glossy turquoise cube spins and bobs on a dark blue studio floor."}
                        Button("Solar system"){d.prompt="Three colorful planets orbit a glowing orange sun against a deep navy sky. Keep every planet in frame."}
                        Button("Bouncing ball"){d.prompt="A red rubber ball bounces across a cream studio floor with soft shadows. Track it with the camera."}
                    }.controlSize(.small)
                    Picker("Write with",selection:$d.writer){
                        ForEach(Writer.allCases,id:\.self){w in Text(w.rawValue).tag(w)}
                    }.pickerStyle(.segmented).disabled(d.request != nil)
                    if d.writer == .local {
                        Picker("Mode",selection:$d.guided){
                            Text("Quick video").tag(true)
                            Text("Custom Python").tag(false)
                        }.pickerStyle(.segmented)
                        Text(d.guided ? "Spin, bounce or orbit a cube, ball, ring or planets. Your model picks colors and motion for a tested 3-second scene.":"For any subject. Review the generated Blender code before rendering.").font(.callout).foregroundStyle(.secondary)
                        LocalControls(d:d)
                        HStack{
                            Button{d.modelAction(true)} label:{
                                Label(d.guided ? "Make video":"Draft animation",systemImage:"play.fill").fontWeight(.bold).foregroundStyle(Color.black)
                                    .padding(.horizontal,16).padding(.vertical,10).background(amber,in:RoundedRectangle(cornerRadius:9))
                            }.buttonStyle(.plain).opacity(empty || !d.found.contains(d.model) ? 0.53:1).disabled(empty || !d.found.contains(d.model) || d.request != nil || d.task != nil || d.scanning)
                            Text(d.guided ? "Local  ·  72 frames  ·  MP4":"Review Python → Make video").foregroundStyle(.secondary)
                        }
                    }else{cloud}
                    HStack{
                        if d.request != nil{ProgressView().controlSize(.small);Button("Cancel"){d.request?.cancel()}}
                        if d.writer == .local || d.request != nil || d.network.contains("CLI") || d.network.contains("Terminal"){Text(d.network).font(.callout).foregroundStyle(sea).textSelection(.enabled)}
                    }
                }.padding(17).background(panel,in:RoundedRectangle(cornerRadius:14))
                HStack(spacing:16){
                    if let pic=NSImage(contentsOf:resource("Fox.png")){Image(nsImage:pic).resizable().scaledToFill().frame(width:108,height:96).clipped().cornerRadius(10)}
                    VStack(alignment:.leading,spacing:7){
                        Text("Try a video without AI").font(.headline)
                        Text("Render a built-in animation using Blender. No account required.").foregroundStyle(.secondary)
                        HStack{
                            Button("Waving fox"){d.exampleMovie("Character.py")}
                            Button("Orbit study"){d.exampleMovie("Example.py")}
                        }.disabled(d.task != nil || d.request != nil)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.task{if d.request==nil && d.movieURL==nil && d.writer == .local {await d.check()}}
    }
}
