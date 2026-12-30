import SwiftUI
import AVKit

enum Writer:String,CaseIterable {
    case local="Local",chat="ChatGPT",claude="Claude",gemini="Gemini"
    var tool:String {switch self{case .chat:return "codex";case .claude:return "claude";case .gemini:return "gemini";case .local:return "ollama"}}
    var arguments:[String] {switch self{
    case .chat:return ["exec","--ephemeral","--sandbox","read-only","--skip-git-repo-check","-"]
    case .claude:return ["-p","--tools","","--output-format","text"]
    case .gemini:return ["-p","Return only Python for the request on stdin. Do not call tools.","-o","text"]
    case .local:return []
    }}
}
func toolCandidates(_ tool:String,home:String,roots:[String],apps:[String],preferred:String?)->[URL] {
    var dirs=[String]()
    for app in apps {
        let resources=app+"/Contents/Resources"
        if tool=="codex" {dirs += [resources+"/codex-cli/CodexCLI.app/Contents/MacOS",resources+"/codex-cli/bin"]}
        if tool=="lms" {dirs.append(resources+"/app/.webpack")}
        dirs.append(resources)
    }
    dirs += roots + ["/.local/bin","/.npm-global/bin","/.volta/bin","/.asdf/shims","/.lmstudio/bin","/bin"].map{home+$0}
    let nvm=home+"/.nvm/versions/node"
    let versions=(try? fm.contentsOfDirectory(atPath:nvm)) ?? []
    for version in versions.sorted(by:{$0.localizedStandardCompare($1) == .orderedDescending}) where version.hasPrefix("v") {
        dirs.append(nvm+"/"+version+"/bin")
    }
    var paths=preferred.map{[$0]} ?? []
    paths+=dirs.map{$0+"/"+tool}
    var seen=Set<String>()
    return paths.compactMap {path in
        let url=URL(fileURLWithPath:path)
        guard fm.isExecutableFile(atPath:path),!url.hasDirectoryPath,seen.insert(url.resolvingSymlinksInPath().path).inserted else{return nil}
        return url
    }
}
func tools(_ tool:String)->[URL] {
    let names=["codex":["ChatGPT","Codex"],"lms":["LM Studio"],"ollama":["Ollama"]][tool] ?? []
    let apps=names.compactMap{application($0)?.path}
    return toolCandidates(tool,home:fm.homeDirectoryForCurrentUser.path,roots:["/opt/homebrew/bin","/usr/local/bin"],apps:apps,preferred:UserDefaults.standard.string(forKey:"cli."+tool))
}
func executable(_ tool:String)->URL? {tools(tool).first}

enum ToolIssue:LocalizedError {
    case login,broken,limit,connection,unknown
    var errorDescription:String? {
        switch self {
        case .login:return "Sign in to your coding tool, then try again."
        case .broken:return "This coding tool is incomplete or outdated. Update it, then check again."
        case .limit:return "Your provider reported a usage limit. Try again later or switch to Local."
        case .connection:return "Can't reach the provider. Check your connection or switch to Local."
        case .unknown:return "The coding tool stopped before returning a scene. Check its access and settings or switch to Local."
        }
    }
    static func parse(_ text:String)->ToolIssue {
        let s=text.lowercased()
        if ["enoent","command not found","bad cpu type","unexpected argument","no such file or directory"].contains(where:s.contains){return .broken}
        if ["rate limit","quota","usage limit","429 too many"].contains(where:s.contains){return .limit}
        if ["not logged","unauthorized","please log in","401 unauthorized","authentication failed","token expired","sign in required"].contains(where:s.contains){return .login}
        if ["timed out","connection refused","failed to connect","error sending request","network error"].contains(where:s.contains){return .connection}
        return .unknown
    }
}
enum ProviderState:Equatable {
    case checking,missing,broken,signIn(URL),ready(URL)
}
func checkProvider(_ writer:Writer,_ paths:[URL]) async ->ProviderState {
    var login:URL?
    for path in paths {
        if Task.isCancelled {return .checking}
        do {
            let version=try await launchTool(path,["--version"],timeout:6)
            guard !version.isEmpty else{continue}
            if writer == .chat {
                guard version.lowercased().contains("codex") else{continue}
                let help=try await launchTool(path,["exec","--help"],timeout:6)
                guard help.contains("--ephemeral") && help.contains("--skip-git-repo-check") else{continue}
                _=try await launchTool(path,["login","status"],timeout:8)
            }else if writer == .claude {
                let text=try await launchTool(path,["auth","status"],timeout:8)
                if let info=try? JSONSerialization.jsonObject(with:Data(text.utf8)) as? [String:Any],info["loggedIn"] as? Bool == false {throw ToolIssue.login}
            }
            return .ready(path)
        }catch ToolIssue.login{if login==nil{login=path}}
        catch{continue}
    }
    if let login{return .signIn(login)}
    return paths.isEmpty ? .missing:.broken
}
func application(_ name:String)->URL? {
    for base in ["/Applications",fm.homeDirectoryForCurrentUser.path+"/Applications"] {
        let url=URL(fileURLWithPath:base).appendingPathComponent(name+".app")
        if fm.fileExists(atPath:url.path){return url}
    }
    let ids=["ChatGPT":"com.openai.codex","LM Studio":"ai.elementlabs.lmstudio","Ollama":"com.electron.ollama","Blender":"org.blenderfoundation.blender"]
    if let id=ids[name],let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id),
       !app.path.hasPrefix("/Volumes/"),!app.path.contains("/AppTranslocation/"){return app}
    return nil
}
func launchTool(_ path:URL,_ args:[String],input:String="",timeout:TimeInterval=300) async throws -> String {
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
    env["PATH"]=path.deletingLastPathComponent().path+":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    proc.environment=env
    let log=dir.appendingPathComponent("diagnostic")
    try Data().write(to:log)
    let diagnostic=try FileHandle(forWritingTo:log)
    defer{try? diagnostic.close()}
    proc.standardInput=read;proc.standardOutput=write;proc.standardError=diagnostic
    try proc.run()
    defer{if proc.isRunning {proc.terminate()}}
    let end=Date().addingTimeInterval(timeout)
    while proc.isRunning {
        if Date()>end {throw problem("The tool timed out. Try again or choose another model.")}
        try await Task.sleep(nanoseconds:250_000_000)
    }
    guard proc.terminationStatus==0 else{
        let message=(try? String(contentsOf:log,encoding:.utf8)) ?? ""
        let output=(try? String(contentsOf:dst,encoding:.utf8)) ?? ""
        let issue=ToolIssue.parse(String(message.suffix(4096))+String(output.suffix(512)))
        if args==["auth","status"],issue == .unknown,output.contains("loggedIn"),output.contains("false") {throw ToolIssue.login}
        throw issue
    }
    return try String(contentsOf:dst,encoding:.utf8)
}

@MainActor extension Desk {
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
        offlineModels=diskModels(home:fm.homeDirectoryForCurrentUser,lmOffline:!lmOnline,ollamaOffline:!online)
        found=list
        installed=(tags ?? []).map{$0.id}
        let preferred=UserDefaults.standard.string(forKey:"chosenModel")
        if let picked=list.first(where:{$0.key==preferred}) ?? list.first(where:{$0.ram<=memory}) ?? list.first {model=picked}
        else{model=recommendation ?? Model.all[0]}
        if tab==7 {network="";return}
        network="Ollama "+(online ? "online":"offline")+"  ·  LM Studio "+(lmOnline ? "online":"offline")+"  ·  \(list.count) text models"
        if list.isEmpty && offlineModels.isEmpty {network += online || lmOnline ? ". Download a model to begin.":". Open a local service to see installed models."}
    }
    var localHost:Bool? {
        let hasLM=application("LM Studio") != nil || executable("lms") != nil
        let hasOllama=application("Ollama") != nil || executable("ollama") != nil
        let lmFiles=offlineModels.contains{$0.hasPrefix("LM Studio · ")}
        let ollamaFiles=offlineModels.contains{$0.hasPrefix("Ollama · ")}
        if lmFiles && hasLM && ollamaFiles && hasOllama {
            return UserDefaults.standard.string(forKey:"chosenModel")?.hasPrefix("ollama:") != true
        }
        if lmFiles && hasLM {return true}
        if ollamaFiles && hasOllama {return false}
        if online || lmOnline {return lmOnline && !online}
        if hasOllama {return false}
        return hasLM ? true:nil
    }
    var canStartWithFiles:Bool {
        guard let studio=localHost else{return false}
        return offlineModels.contains{$0.hasPrefix(studio ? "LM Studio · ":"Ollama · ")}
    }
    func connectLocal(_ studio:Bool) async throws {
        let port=studio ? lmPort:ollamaPort
        guard (1...65535).contains(port) else{throw problem("Check the port in Local model.")}
        let name=studio ? "LM Studio":"Ollama"
        network="Connecting to "+name+"…"
        if let app=application(name) {
            let config=NSWorkspace.OpenConfiguration()
            config.activates=false
            if !NSWorkspace.shared.runningApplications.contains(where:{$0.bundleURL==app}) {
                _=try await NSWorkspace.shared.openApplication(at:app,configuration:config)
                try await Task.sleep(nanoseconds:1_500_000_000)
            }
        }
        try Task.checkCancellation()
        if studio {
            if (try? await lm.scan(studio:true)) == nil,let path=executable("lms") {
                try Task.checkCancellation()
                _=try? await launchTool(path,["server","start","--bind","127.0.0.1","--port",String(port)],timeout:25)
            }
        }else if application(name)==nil,let path=executable("ollama"),service?.isRunning != true {
            let p=Process()
            p.executableURL=path;p.arguments=["serve"]
            var env=ProcessInfo.processInfo.environment
            env["OLLAMA_HOST"]="127.0.0.1:\(port)"
            p.environment=env
            p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
            try p.run();service=p
        }
        for _ in 0..<18 {
            try Task.checkCancellation()
            let reachable=studio ? (try? await lm.scan(studio:true)) != nil : (try? await local.installed()) != nil
            if reachable {
                await check()
                if studio ? lmOnline:online {return}
            }
            try await Task.sleep(nanoseconds:500_000_000)
        }
        throw problem(studio ? "Couldn't connect automatically. In LM Studio choose Developer → Start Server, then retry. Check port \(port) in Local model.":"Open Ollama and retry. Check port \(port) in Local model.")
    }
    func startup(_ studio:Bool,download:Bool=false) {
        guard request==nil,!scanning else{return}
        request=Task {
            do {
                try await connectLocal(studio)
                try Task.checkCancellation()
                request=nil
                if download && found.isEmpty {downloadRecommended()}
                else if download {network="Existing models found. Choose a model to make your video."}
            }catch{
                network=Task.isCancelled ? "Connection stopped.":error.localizedDescription
                request=nil
            }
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
}
struct StartView:View {
    @ObservedObject var d:Desk
    @State private var provider=ProviderState.checking
    @State private var recheck=0
    var empty:Bool {d.prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    var busy:Bool {d.request != nil || d.task != nil}
    func make(_ tool:URL?=nil)->some View {
        Button{d.createMovie(tool:tool)} label:{
            Label("Make video",systemImage:"play.fill").fontWeight(.bold).foregroundStyle(Color.black)
                .padding(.horizontal,18).padding(.vertical,11).background(amber,in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).keyboardShortcut(.return,modifiers:.command)
            .opacity(empty || busy ? 0.55:1).disabled(empty || busy || d.scanning)
    }
    @ViewBuilder var localPicker:some View {
        if d.scanning && !busy {ProgressView("Checking this Mac…").controlSize(.small)}
        else if !d.found.isEmpty || d.canStartWithFiles {
            HStack {
                VStack(alignment:.leading,spacing:5){
                    if d.found.count>1 {
                        Picker("Model",selection:Binding(get:{d.model.key},set:{key in
                            if let m=d.found.first(where:{$0.key==key}){d.chooseModel(m)}
                        })){ForEach(d.found,id:\.key){m in Text(m.id+" · "+(m.studio ? "LM Studio":"Ollama")).tag(m.key)}}
                            .labelsHidden().frame(maxWidth:340).disabled(busy)
                    }else if !d.found.isEmpty {
                        Label(d.model.id,systemImage:"checkmark.circle.fill").foregroundStyle(sea).bold()
                    }else{
                        let host=d.localHost==true ? "LM Studio":"Ollama"
                        let names=d.offlineModels.filter{$0.hasPrefix(host+" · ")}
                        Label(names.count==1 ? String(names[0].dropFirst(host.count+3)):"\(names.count) installed models",systemImage:"internaldrive.fill").bold()
                    }
                    if d.found.isEmpty {
                        Text("Make video connects to "+(d.localHost==true ? "LM Studio":"Ollama")+" automatically.").foregroundStyle(.secondary)
                    }else{
                        Text((d.model.studio ? "LM Studio":"Ollama")+" · Ready on this Mac").foregroundStyle(.secondary)
                    }
                    if !d.found.isEmpty && d.model.ram>d.memory {Text("This model may exceed available memory.").foregroundStyle(amber)}
                }
                Spacer()
                Button("Change"){d.tab=2}.buttonStyle(.link).disabled(busy)
                make()
            }
        }else{
            if let pick=d.recommendation {
                Text("Recommended for your Mac · "+pick.id+" · "+pick.size).bold()
                if let host=d.localHost {
                    Button("Find or download model with "+(host ? "LM Studio":"Ollama")){
                        if d.online || d.lmOnline {d.downloadRecommended()}
                        else {d.startup(host,download:true)}
                    }.controlSize(.large).disabled(busy)
                }else{
                    Text("Install a local app, then return to download the model.").foregroundStyle(.secondary)
                    HStack{
                        Link("Get Ollama for Mac",destination:URL(string:"https://ollama.com/download/mac")!)
                        Link("Get LM Studio",destination:URL(string:"https://lmstudio.ai/download")!)
                    }
                }
            }else{Text("No recommended model fits. Free up disk space or choose a cloud provider.")}
            HStack{Button("Check again"){Task{await d.check()}};Button("Model settings"){d.tab=2}.buttonStyle(.link)}.disabled(busy)
        }
    }
    var guide:URL {
        URL(string:d.writer == .chat ? "https://developers.openai.com/codex/cli/":d.writer == .claude ? "https://code.claude.com/docs/en/setup":"https://geminicli.com/docs/get-started/authentication/")!
    }
    func ready(_ tool:URL)->some View {
        HStack {
            VStack(alignment:.leading,spacing:4) {
                Label(d.writer == .chat ? "Codex signed in":d.writer == .claude ? "Claude signed in":"Gemini CLI installed",systemImage:"checkmark.circle.fill").foregroundStyle(sea).bold()
                Text("Uses your provider’s plan. Up to three requests.").foregroundStyle(.secondary)
            }
            Spacer()
            Menu("Connection"){
                Button("Check again"){d.network="";recheck+=1}
                Button("Choose executable…"){chooseCLI()}
                Button("Use automatic detection"){UserDefaults.standard.removeObject(forKey:"cli."+d.writer.tool);recheck+=1}
                Link("Sign-in help",destination:guide)
            }.fixedSize()
            make(tool)
        }
    }
    func chooseCLI(){
        let picker=NSOpenPanel()
        picker.message="Choose a trusted "+d.writer.tool+" executable. It will be run to check this connection."
        picker.showsHiddenFiles=true
        guard picker.runModal() == .OK,let file=picker.url else{return}
        guard file.lastPathComponent==d.writer.tool,fm.isExecutableFile(atPath:file.path),!file.hasDirectoryPath else{
            d.network="Choose the executable named "+d.writer.tool+"."
            return
        }
        UserDefaults.standard.set(file.path,forKey:"cli."+d.writer.tool)
        recheck+=1
    }
    @ViewBuilder var cloud:some View {
        switch provider {
        case .checking: ProgressView("Checking "+d.writer.rawValue+"…").controlSize(.small)
        case .ready(let tool):ready(tool)
        case .signIn(let path):
            HStack {
                if d.writer != .gemini {
                    Button("Sign in with "+d.writer.rawValue){
                        let args=d.writer == .chat ? ["login"]:["auth","login"]
                        d.network="Finish signing in in your browser. Your prompt will stay here."
                        d.request=Task {
                            defer{d.request=nil;recheck+=1}
                            do{_=try await launchTool(path,args);d.network=""}
                            catch{d.network=Task.isCancelled ? "Sign-in cancelled.":"Sign-in didn't finish. Try sign-in help or use Local."}
                        }
                    }
                }
                Link("Sign-in help",destination:guide)
                Button("Check again"){d.network="";recheck+=1}
            }
        case .missing,.broken:
            Text(provider == .missing ? "Install "+d.writer.tool+" to connect "+d.writer.rawValue+".":"No working "+d.writer.tool+" installation found.").bold()
            HStack{Link("Set up "+d.writer.rawValue,destination:guide);Button("Choose executable…"){chooseCLI()};Button("Check again"){d.network="";recheck+=1}}
        }
    }
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                if let movie=d.movieURL {
                    HStack{
                        Text("Your preview").font(.title2.bold())
                        Spacer()
                        Button("Code"){if let code=try? readSource(movie.deletingLastPathComponent().appendingPathComponent("script.py")){_=d.edit(code,"Animation")}}
                        Button("Open video"){NSWorkspace.shared.open(movie)}
                        Button("Show MP4"){NSWorkspace.shared.activateFileViewerSelecting([movie])}
                        Button("Open scene"){NSWorkspace.shared.open(movie.deletingLastPathComponent().appendingPathComponent("Scene.blend"))}
                    }
                    MoviePane(url:movie).aspectRatio(16/9,contentMode:.fit).frame(maxHeight:330).id(movie)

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
                        Button("Windmill"){d.prompt="A windmill with four red blades turning together above a cream tower on a grassy hill."}
                        Button("Solar system"){d.prompt="Three colorful planets orbit a glowing orange sun against a deep navy sky. Keep every planet in frame."}
                        Button("Robot"){d.prompt="A cute mint robot waves its orange arm. Give it two bright yellow eyes and a shiny antenna."}
                    }.controlSize(.small)
                    Picker("Write with",selection:$d.writer){
                        ForEach(Writer.allCases,id:\.self){w in Text(w.rawValue).tag(w)}
                    }.pickerStyle(.segmented).disabled(d.request != nil)
                    if d.writer == .local {localPicker}
                    else {cloud.disabled(busy).id(recheck)}
                    if d.request != nil || !d.network.isEmpty {
                        HStack{
                            if d.request != nil{ProgressView().controlSize(.small);Button("Cancel"){d.request?.cancel()}}
                            Text(d.network).font(.callout).foregroundStyle(sea).textSelection(.enabled)
                        }
                    }
                }.padding(17).background(panel,in:RoundedRectangle(cornerRadius:14))
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.task(id:d.writer.rawValue+String(recheck)){
            if d.writer != .local {
                provider = .checking
                let state=await checkProvider(d.writer,tools(d.writer.tool))
                if !Task.isCancelled {provider=state}
            }else if d.writer == .local && !busy {await d.check()}
        }.onChange(of:d.making){_,working in
            if !working && d.writer != .local && d.network==ToolIssue.login.localizedDescription {recheck+=1}
        }.onChange(of:d.writer){_,_ in provider = .checking;d.network=""}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            if d.blender.isEmpty {d.detectBlender()}
            if !busy && (d.writer != .local || d.found.isEmpty) {recheck+=1}
        }
    }
}
