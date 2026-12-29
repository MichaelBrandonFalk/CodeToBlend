import SwiftUI
import AppKit
import UniformTypeIdentifiers

let store=Store()
func resource(_ name:String)->URL { Bundle.main.resourceURL!.appendingPathComponent(name) }
let amber=Color(red:1,green:0.65,blue:0.28)
let sea=Color(red:0.35,green:0.85,blue:0.79)
let panel=Color(red:0.105,green:0.125,blue:0.16)
func choose(_ title:String,_ ext:String)->URL? {
    let dialog=NSOpenPanel()
    dialog.title=title
    dialog.allowedContentTypes=[UTType(filenameExtension:ext) ?? .data]
    dialog.allowsMultipleSelection=false
    return dialog.runModal() == .OK ? dialog.url : nil
}
func confirm(_ title:String,_ details:String,_ action:String)->Bool {
    let alert=NSAlert()
    alert.messageText=title
    alert.informativeText=details
    alert.addButton(withTitle:action)
    alert.addButton(withTitle:"Cancel")
    return alert.runModal() == .alertFirstButtonReturn
}
@MainActor final class Desk:ObservableObject {
    @Published var plans:[Plan]=[] {
        didSet {
            do {try JSONEncoder().encode(plans).write(to:planURL,options:.atomic)}
            catch {self.error=error.localizedDescription}
        }
    }
    @Published var review:Review?
    @Published var inspected:URL?
    @Published var assets:[Bookmark]=[]
    let catalog=Catalog(url:store.root.appendingPathComponent("Library.json"))
    @Published var files:[URL]=[]
    @Published var source=(try? readSource(resource("Example.py"))) ?? ""
    @Published var original=""
    @Published var name="Orbit study"
    @Published var selected:URL?
    @Published var blender=findBlender()
    @Published var base:URL?
    @Published var preview=true
    @Published var message="Review the example, then run it in Blender."
    @Published var task:Process?
    @Published var last:URL?
    @Published var error=""
    @Published var tab=0
    @Published var model=Model.all[0]
    @Published var prompt=""
    @Published var installed:[String]=[]
    @Published var network="Check the local Ollama service to begin."
    @Published var request:Task<Void,Never>?
    @Published var free = -1
    @Published var online=false
    let memory=Int(ProcessInfo.processInfo.physicalMemory/1073741824)
    let local=Ollama()
    init() {
        original=source
        do { try store.setup(); assets=try catalog.read()
            if fm.fileExists(atPath:planURL.path) {
                plans=try JSONDecoder().decode([Plan].self,from:Data(contentsOf:planURL))
                for i in plans.indices where plans[i].status.hasSuffix("…"){plans[i].status="Check output"}
            } } catch { self.error=error.localizedDescription }
        refresh()
    }
    func refresh(){
        let now=store.scripts()
        if files != now {files=now}
        let bytes=(try? store.root.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity)
        free=bytes.map{$0/1_000_000_000} ?? -1
    }
    func load(_ file:URL,inbox:Bool=false) {
        guard source==original || confirm("Replace your edits?","Save a copy first to keep these changes.","Replace") else{return}
        do {
            source=try readSource(file)
            original=source
            name=file.lastPathComponent
            selected=inbox ? file:nil
            message="Loaded a snapshot. Review every line before running."
            tab=0
        } catch {self.error=error.localizedDescription}
    }
    func audioExample(){
        let open=NSOpenPanel()
        open.title="Choose 1–12 aligned WAV tracks • 16-bit PCM • first minute"
        open.allowedContentTypes=[.wav]
        open.allowsMultipleSelection=true
        guard open.runModal() == .OK else{return}
        guard open.urls.count<=12 else {error="Choose up to twelve WAV files.";return}
        do {
            let files=open.urls.map{$0.path}
            let paths=String(decoding:try JSONEncoder().encode(files),as:UTF8.self)
                .replacingOccurrences(of:"\\/",with:"/")
            let template=try readSource(resource("Levels.py"))
            let source=template.replacingOccurrences(of:"TRACKS = []",with:"TRACKS = "+paths)
            let id=try store.submit(source)
            let file=store.dir("Inbox").appendingPathComponent(id+".py")
            load(file,inbox:true)
            if selected==file {
                base=nil
                message="Audio example • 16-bit PCM WAV • up to 60 seconds. Keep source files in place."
            }
            refresh()
        } catch {self.error=error.localizedDescription}
    }
    func save(){
        let dialog=NSSavePanel()
        dialog.nameFieldStringValue="Scene.py"
        guard dialog.runModal() == .OK,let path=dialog.url else{return}
        do {try source.write(to:path,atomically:true,encoding:.utf8); original=source}
        catch {self.error=error.localizedDescription}
    }
    func pickBlender(){
        if let app=choose("Choose Blender.app","app") {
            let path=app.appendingPathComponent("Contents/MacOS/Blender").path
            guard fm.isExecutableFile(atPath:path) else {error="No Blender executable found in that app.";return}
            blender=path;UserDefaults.standard.set(path,forKey:"blender")
        }
    }
    func run(live:Bool) {
        guard task==nil,!source.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        if !live && blender.isEmpty {pickBlender();if blender.isEmpty{return}}
        let id=selected?.deletingPathExtension().lastPathComponent ?? UUID().uuidString
        let body=source
        let target=live ? "The connector will ask for review in Blender." : "Target: "+(base?.lastPathComponent ?? "Empty scene")
        guard confirm(live ? "Queue this script for Blender?" : "Run this Python script?",target+"\n\nPython has your account’s file and network access. Run only trusted code, including drafts from AI. This is not a sandbox.",live ? "Queue":"Run") else{return}
        do {
            if live {
                let dest=store.dir("Live").appendingPathComponent(id+".py")
                guard !fm.fileExists(atPath:dest.path) else {throw problem("This request is already queued.")}
                try store.update(id,"live-pending","Review in Blender’s Text Editor sidebar.")
                try body.write(to:dest,atomically:true,encoding:.utf8)
                message="Queued. In Blender use Text Editor → Sidebar → Code To Blend."
                tab=1
                return
            }
            let (proc,folder)=try store.launch(body,id:id,blender:URL(fileURLWithPath:blender),runner:resource("Runner.py"),base:base,preview:preview)
            task=proc;last=folder;message="Running Blender locally…"
            DispatchQueue.global(qos:.userInitiated).async {
                proc.waitUntilExit()
                let success=try? store.finish(proc,folder,id)
                DispatchQueue.main.async {
                    self.task=nil
                    if success == true {self.inspect(folder)}
                    self.message=success==true ? "Scene saved. Open the run for the report and log." : "Run stopped or failed. Open the log for details."
                }
            }
        } catch {self.error=error.localizedDescription}
    }
    func check() async {
        do {installed=try await local.installed();online=true;network="Connected to local Ollama."}
        catch {online=false;installed=[];network="Start Ollama on this Mac, then check again."}
    }
    func modelAction(_ generate:Bool) {
        let chosen=model
        refresh()
        if !generate {
            guard free>=chosen.disk, memory>=chosen.ram else{return}
            guard confirm("Download "+chosen.id+"?",chosen.size+" of model weights to Ollama. "+chosen.advice(memory,free)+"\nApache 2.0 • Downloaded separately from the Ollama registry.","Download") else{return}
        }
        let query=prompt
        network=generate ? "Drafting Python locally…":"Contacting Ollama…"
        request=Task {
            defer {request=nil}
            do {
                let text=try await local.request(generate ? "generate":"pull",model:chosen,prompt:query){ progress in
                    await MainActor.run{ self.network=progress }
                }
                if generate {
                    guard !text.isEmpty else {throw problem("No script received.")}
                    let id=try store.submit(text)
                    refresh()
                    network="Draft saved to Inbox. Review before running."
                    self.load(store.dir("Inbox").appendingPathComponent(id+".py"),inbox:true)
                } else {await check()}
            } catch {network=Task.isCancelled ? "Request stopped. Check Ollama for download state." : error.localizedDescription}
        }
    }
}

struct DeskView:View {
    @StateObject var d:Desk
    init(){_d=StateObject(wrappedValue:Desk())}
    init(model:Desk){_d=StateObject(wrappedValue:model)}
    let timer=Timer.publish(every:3,on:.main,in:.common).autoconnect()
    var sidebar:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Image(systemName:"cube.transparent").font(.system(size:26)).foregroundStyle(amber)
                VStack(alignment:.leading){Text("Code To Blend").font(.headline);Text("v"+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.2.0")+"  /  MAC").font(.caption2).foregroundStyle(.secondary)}
            }.padding(.bottom,12)
            ForEach([0,3,6,4,5,1,2],id:\.self){i in
                Button {d.tab=i} label:{
                    Label(["Script studio","Connections","Local model","Inspector","Asset library","Characters","Shot planner"][i],systemImage:["chevron.left.forwardslash.chevron.right","cable.connector","cpu","viewfinder","square.stack.3d.up","person.crop.square","film.stack"][i])
                        .frame(maxWidth:.infinity,alignment:.leading).padding(10)
                        .background(d.tab==i ? sea.opacity(0.14):Color.clear,in:RoundedRectangle(cornerRadius:8))
                        .foregroundStyle(d.tab==i ? sea:Color.white)
                }.buttonStyle(.plain)
            }
            Divider()
            HStack {Text("INBOX  ·  "+String(d.files.count)).font(.caption.bold()).foregroundStyle(.secondary);Spacer()
                Button {NSWorkspace.shared.open(store.dir("Inbox"))} label:{Image(systemName:"folder")}.help("Show inbox in Finder")
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12){
                    ForEach(d.files,id:\.self){ file in
                        Button {d.load(file,inbox:true)} label:{
                            Label(file.lastPathComponent,systemImage:"doc.text").lineLimit(1).truncationMode(.middle).frame(maxWidth:.infinity,alignment:.leading)
                        }.buttonStyle(.plain).foregroundStyle(file==d.selected ? sea:Color.white.opacity(0.85))
                    }
                    if d.files.isEmpty {Text("Drop .py files into the Inbox folder or submit from another tool.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                }
            }
            Divider()
            Button("Open run history"){NSWorkspace.shared.open(store.dir("Runs"))}
            Button(d.blender.isEmpty ? "Choose Blender…" : "Change Blender…"){d.pickBlender()}.help(d.blender)
        }.padding(18).frame(width:218).background(panel)
    }
    var editor:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                Text(d.name).font(.title2.bold()).lineLimit(1).truncationMode(.middle)
                Spacer()
                Menu("Examples"){
                    Button("Orbit study"){d.load(resource("Example.py"))}
                    Button("Audio levels from WAV…"){d.audioExample()}
                }.fixedSize()
                Button("Import…"){if let f=choose("Open a Python script","py"){d.load(f)}}.keyboardShortcut("o")
                Button("Save as…"){d.save()}.keyboardShortcut("s")
            }
            HStack{
                Button("Base file…"){if let f=choose("Open an existing Blender scene","blend"){d.base=f}}
                Text(d.base?.lastPathComponent ?? "Empty scene").foregroundStyle(.secondary).lineLimit(1)
                if d.base != nil {Button("Clear"){d.base=nil}}
                Spacer()
                Toggle("Render previews",isOn:$d.preview)
            }
            TextEditor(text:$d.source).font(.system(size:13,design:.monospaced))
                .scrollContentBackground(.hidden).padding(12)
                .background(Color.black.opacity(0.38),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(Color.white.opacity(0.1)))
                .onAppear{ DispatchQueue.main.async {
                    for win in NSApp.windows {
                        func plain(_ v:NSView) {
                            if let t=v as? NSTextView {t.isAutomaticQuoteSubstitutionEnabled=false;t.isAutomaticDashSubstitutionEnabled=false;t.isAutomaticSpellingCorrectionEnabled=false}
                            v.subviews.forEach(plain)
                        }
                        if let v=win.contentView {plain(v)}
                    }
                }}
            if d.task==nil,let last=d.last,let image=NSImage(contentsOf:last.appendingPathComponent("Preview.png")){
                Button{NSWorkspace.shared.open(last.appendingPathComponent("Preview.png"))} label:{
                    Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:148)
                }.buttonStyle(.plain)
            }
            HStack {
                if d.task != nil {ProgressView().controlSize(.small)}
                Text(d.message).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                if let f=d.last {
                    Button("Log"){NSWorkspace.shared.open(f.appendingPathComponent("Blender.log"))}
                    Button("Show run"){NSWorkspace.shared.open(f)}
                }
            }
            HStack {
                if let task=d.task {Button("Stop"){if task.isRunning{task.terminate()}}}
                else {
                    Button {d.run(live:false)} label:{Label("Run in background",systemImage:"play.fill").fontWeight(.semibold).padding(.horizontal,15).padding(.vertical,10).foregroundStyle(Color.black).background(amber,in:RoundedRectangle(cornerRadius:9))}.buttonStyle(.plain)
                    Button("Send to open Blender"){d.run(live:true)}
                }
                Spacer()
                Text("Python · bpy").foregroundStyle(.secondary)
            }.controlSize(.large)
        }
    }
    func card<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View{
        VStack(alignment:.leading,spacing:12){Text(title).font(.title3.bold());content()}.frame(maxWidth:.infinity,alignment:.leading).padding(18).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    var connections:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text("Connections").font(.largeTitle.bold())
                card("01   Files and scripts") {
                    Text("Save a self-contained Blender Python file in Inbox. Use a unique name with letters, digits, hyphens or underscores. Select it in the sidebar to review and run. The app reads a snapshot and never runs arrivals automatically.")
                    Text(store.dir("Inbox").path).font(.system(.body,design:.monospaced)).textSelection(.enabled).foregroundStyle(sea)
                    HStack {
                        Button("Open Inbox"){NSWorkspace.shared.open(store.dir("Inbox"))}
                        Button("Open results"){NSWorkspace.shared.open(store.dir("Results"))}
                        Button("Copy CLI path"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(Bundle.main.bundlePath+"/Contents/MacOS/code-to-blend",forType:.string)}
                    }
                    Text("CLI commands   submit FILE.py  ·  status ID  ·  inbox").font(.callout)
                    Text("For trusted automation, run FILE.py [BASE.blend] executes immediately in a separate Blender process.").font(.callout).foregroundStyle(.secondary)
                }
                card("02   Open Blender session") {
                    Text("Save a backup. In Blender Preferences → Add-ons → Install from Disk, select Connector.zip and enable it. Open the Text Editor and press N. For one session only, run Connect.py instead.")
                    Button("Reveal Connector.zip"){NSWorkspace.shared.activateFileViewerSelecting([resource("Connector.zip")])}
                    Button("Reveal Connect.py"){NSWorkspace.shared.activateFileViewerSelecting([resource("Connect.py")])}
                    Text("Use Send to open Blender here, then Review next script in Blender. Inspect the loaded text before clicking Run reviewed text. The live path edits the current file. It does not save a copy or use the background base file.")
                    Button("Show live queue"){NSWorkspace.shared.open(store.dir("Live"))}
                }
                card("03   Blender application") {
                    Text(d.blender.isEmpty ? "Choose Blender to start.":d.blender).textSelection(.enabled)
                    HStack{Button("Choose Blender…"){d.pickBlender()}; Link("Get Blender",destination:URL(string:"https://www.blender.org/download/")!)}
                }
            }
        }
    }
    var assistant:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18){
                Text("Local model").font(.largeTitle.bold())
                Text("Optional Python drafting with Qwen2.5-Coder. Only your prompt goes to Ollama on this Mac. Generated scripts go to the inbox for review.")
                card("Capacity check") {
                    Text("\(d.memory) GB memory    /    "+(d.free<0 ? "Disk unknown":"\(d.free) GB free")).font(.title2).foregroundStyle(sea)
                    Picker("Model",selection:$d.model) {
                        ForEach(Model.all){m in Text(m.id+"  ·  "+m.size).tag(m)}
                    }.disabled(d.request != nil)
                    Text("Suggested minimum: \(d.model.ram) GB total RAM, \(d.model.disk) GB free disk. "+d.model.advice(d.memory,d.free))
                    Text("These are estimates. Blender shares memory with the model. Start with 1.5B on a busy Mac.").foregroundStyle(.secondary)
                }
                card("Ollama  ·  localhost") {
                    HStack{
                        Link("Get Ollama for Mac",destination:URL(string:"https://ollama.com/download/mac")!)
                        Button("Check connection"){Task{await d.check()}}.disabled(d.request != nil)
                        if d.installed.contains(d.model.id){Label("Installed",systemImage:"checkmark.circle").foregroundStyle(sea)}
                        else {Button("Download model"){d.modelAction(false)}.disabled(!d.online || d.request != nil || d.free<d.model.disk || d.memory<d.model.ram)}
                    }
                    Text(d.network).foregroundStyle(.secondary).textSelection(.enabled)
                    TextField("Describe a small Blender task…",text:$d.prompt,axis:.vertical).lineLimit(3...8).textFieldStyle(.roundedBorder)
                    HStack{
                        Button("Draft script"){d.modelAction(true)}.buttonStyle(.bordered).disabled(!d.installed.contains(d.model.id) || d.request != nil || d.prompt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        if let task=d.request {ProgressView().controlSize(.small);Button("Cancel"){task.cancel()}}
                    }
                }
            }
        }.task{if d.request==nil{await d.check()}}
    }
    var body:some View {
        HStack(spacing:0){
            sidebar
            Group{if d.tab==0 {editor} else if d.tab==1 {connections} else if d.tab==3 {Inspection(d:d)} else if d.tab==4 {AssetShelf(d:d)} else if d.tab==6 {Planner(d:d)} else if d.tab==5 {CharacterLab(d:d)} else {assistant}}
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).padding(24)
        }.background(Color(red:0.06,green:0.072,blue:0.095)).preferredColorScheme(.dark).tint(sea)
            .frame(minWidth:900,minHeight:630).onReceive(timer){_ in d.refresh()}
            .alert("Code To Blend",isPresented:Binding(get:{!d.error.isEmpty},set:{if !$0{d.error=""}})){Button("OK") {d.error=""}}message:{Text(d.error)}
    }
}
@main struct CodeToBlend:App {
    init(){
        let args=Array(CommandLine.arguments.dropFirst())
        if let first=args.first,["run","submit","inbox","status","--help"].contains(first){exit(cli(args))}
    }
    var body:some Scene { Window("Code To Blend",id:"studio"){DeskView()}.defaultSize(width:1080,height:760) }
}
