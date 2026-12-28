import Foundation

let fm = FileManager.default
func problem(_ message:String) -> NSError {
    NSError(domain:"CodeToBlend",code:1,userInfo:[NSLocalizedDescriptionKey:message])
}
func validID(_ id:String) -> Bool {
    id.range(of:"^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$",options:.regularExpression) != nil
}
struct Store {
    let root:URL
    init(root:URL = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Code To Blend")) {
        self.root=root
    }
    func dir(_ name:String)->URL { root.appendingPathComponent(name,isDirectory:true) }
    func setup() throws {
        for d in ["Inbox","Runs","Results","Live"] {
            try fm.createDirectory(at:dir(d),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        }
    }
    func result(_ id:String)->URL { dir("Results").appendingPathComponent(id+".json") }
    func update(_ id:String,_ status:String,_ message:String,_ folder:URL?=nil) throws {
        guard validID(id) else {throw problem("Use a simple filename without spaces.")}
        var obj=["status":status,"id":id,"message":message]
        if let folder { obj["folder"]=folder.path }
        try JSONSerialization.data(withJSONObject:obj,options:[.prettyPrinted,.sortedKeys]).write(to:result(id),options:.atomic)
    }
    func submit(_ source:String) throws -> String {
        let id=UUID().uuidString
        try update(id,"pending","Waiting for review in Code To Blend")
        try source.write(to:dir("Inbox").appendingPathComponent(id+".py"),atomically:true,encoding:.utf8)
        return id
    }
    func scripts() -> [URL] {
        let props:Set<URLResourceKey>=[.isRegularFileKey,.isSymbolicLinkKey,.contentModificationDateKey]
        return ((try? fm.contentsOfDirectory(at:dir("Inbox"),includingPropertiesForKeys:Array(props))) ?? []).filter {
            guard $0.pathExtension=="py",validID($0.deletingPathExtension().lastPathComponent),
                let v=try? $0.resourceValues(forKeys:props) else {return false}
            return v.isRegularFile==true && v.isSymbolicLink==false
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    func launch(_ code:String, id:String, blender:URL, runner:URL, base:URL?, preview:Bool) throws -> (Process,URL) {
        let output=dir("Runs").appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:output,withIntermediateDirectories:false)
        try code.write(to:output.appendingPathComponent("script.py"),atomically:true,encoding:.utf8)
        let log=output.appendingPathComponent("Blender.log")
        try Data().write(to:log)
        let file=try FileHandle(forWritingTo:log)
        defer { try? file.close() }
        let task=Process()
        task.executableURL=blender
        task.arguments=["-b","--factory-startup","--disable-autoexec","--python-exit-code","1","-P",runner.path,"--",output.path,base?.path ?? "",preview ? "yes":"no"]
        task.standardOutput=file
        task.standardError=file
        try update(id,"running","Blender is running",output)
        do { try task.run() } catch {
            try update(id,"failed",error.localizedDescription,output)
            throw error
        }
        return (task,output)
    }
    func finish(_ process:Process, _ folder:URL, _ id:String) throws -> Bool {
        let ok=process.terminationStatus==0 && ["Scene.blend","complete"].allSatisfy {
            fm.fileExists(atPath:folder.appendingPathComponent($0).path)
        }
        try update(id,ok ? "complete":"failed",ok ? "Saved Scene.blend":"Check Blender.log",folder)
        return ok
    }
}
func readSource(_ url:URL)throws->String {
    let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
    guard info.isRegularFile==true, info.isSymbolicLink != true, (info.fileSize ?? 0)<=2_000_000 else {
        throw problem("Choose a regular UTF-8 script up to 2 MB.")
    }
    return try String(contentsOf:url,encoding:.utf8)
}
func cli(_ args:[String]) -> Int32 {
    let store=Store()
    do {
        try store.setup()
        if (args.count==2 || args.count==3) && args[0]=="run" {
            let executable=ProcessInfo.processInfo.environment["CTB_BLENDER"] ?? findBlender()
            guard !executable.isEmpty else {throw problem("Choose Blender in the app or set CTB_BLENDER.")}
            let source=try readSource(URL(fileURLWithPath:args[1]))
            let base=args.count==3 ? URL(fileURLWithPath:args[2]).standardizedFileURL:nil
            let id=UUID().uuidString
            let runner=Bundle.main.resourceURL!.appendingPathComponent("Runner.py")
            let (process,folder)=try store.launch(source,id:id,blender:URL(fileURLWithPath:executable),runner:runner,base:base,preview:true)
            process.waitUntilExit()
            let ok=try store.finish(process,folder,id)
            print(try String(contentsOf:store.result(id),encoding:.utf8))
            return ok ? 0:1
        } else if args.count==2 && args[0]=="submit" {
            let source=try readSource(URL(fileURLWithPath:args[1]))
            print(try store.submit(source))
        } else if args.count==2 && args[0]=="status" && validID(args[1]) {
            print(try String(contentsOf:store.result(args[1]),encoding:.utf8))
        } else if args==["inbox"] {print(store.dir("Inbox").path)}
        else { print("code-to-blend submit FILE.py | status ID | inbox | run TRUSTED.py [BASE.blend]"); return args==["--help"] ? 0:64 }
        return 0
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));return 1}
}
struct Model:Identifiable,Hashable {
    let id:String
    let size:String
    let ram:Int
    let disk:Int
    static let all=[Model(id:"qwen2.5-coder:1.5b",size:"986 MB",ram:8,disk:3),
                    Model(id:"qwen2.5-coder:7b",size:"4.7 GB",ram:16,disk:8)]
    func advice(_ memory:Int,_ free:Int)->String {
        if free<0 {return "Free disk space is unknown. Check storage first."}
        if free<disk {return "Low storage. Free at least \(disk-free) GB more."}
        if memory<ram {return "Below our \(ram) GB memory guideline. Try the smaller model."}
        if memory==ram {return "Tight fit. Close heavy apps before generating."}
        return "Meets the estimated hardware budget."
    }
}
struct Ollama {
    let endpoint:URL
    init(endpoint:URL=URL(string:"http://127.0.0.1:11434/api/")!){self.endpoint=endpoint}
    static let session:URLSession = {
        let config=URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary=[:]
        config.timeoutIntervalForRequest=180
        config.timeoutIntervalForResource=7200
        return URLSession(configuration:config)
    }()
    func installed() async throws->[String] {
        let (data,response)=try await Self.session.data(for:URLRequest(url:endpoint.appendingPathComponent("tags"),timeoutInterval:4))
        guard (response as? HTTPURLResponse)?.statusCode==200,
              let obj=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let models=obj["models"] as? [[String:Any]] else {throw problem("Ollama did not return a model list.")}
        return models.compactMap{$0["name"] as? String}
    }
    func request(_ route:String,model:Model,prompt:String="",progress:@escaping (String) async ->Void) async throws->String {
        var payload:[String:Any]=["model":model.id,"stream":true]
        if route=="generate" {
            payload["prompt"]=prompt
            payload["system"]="Return only self-contained Blender 4.5 bpy Python. No markdown, shell, network, file operations, saving or rendering. Start in an empty file. Provide a camera, lights and editable named geometry."
            payload["options"]=["num_ctx":4096,"num_predict":1800,"temperature":0.18]
            payload["keep_alive"]=0
        }
        var req=URLRequest(url:endpoint.appendingPathComponent(route))
        req.httpMethod="POST"
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.httpBody=try JSONSerialization.data(withJSONObject:payload)
        let (bytes,res)=try await Self.session.bytes(for:req)
        var code="",done=false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let obj=try JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any] else {continue}
            if let err=obj["error"] as? String {throw problem(err)}
            if let text=obj["response"] as? String {code+=text}
            if let status=obj["status"] as? String {
                var label=status
                if let total=obj["total"] as? Double,let n=obj["completed"] as? Double,total>0 {
                    label+=" \(Int(100*n/total))%"
                }
                await progress(label)
                if status=="success" {done=true}
            }
            if obj["done"] as? Bool == true {
                if (obj["done_reason"] as? String)=="length" {throw problem("Response too long. Try a smaller task.")}
                done=true
            }
        }
        guard (res as? HTTPURLResponse)?.statusCode==200,done else {throw problem("Incomplete Ollama response. Check the service and try again.")}
        return code.components(separatedBy:"\n").filter{!$0.trimmingCharacters(in:.whitespaces).hasPrefix("```")}.joined(separator:"\n")
    }
}

func findBlender()->String {
    if let path=UserDefaults.standard.string(forKey:"blender"),fm.isExecutableFile(atPath:path){return path}
    for folder in [fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),URL(fileURLWithPath:"/Applications")] {
        let apps=(try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        for app in apps.sorted(by:{$0.path>$1.path}) where app.lastPathComponent.hasPrefix("Blender") {
            let path=app.appendingPathComponent("Contents/MacOS/Blender").path
            if fm.isExecutableFile(atPath:path) {return path}
        }
    }
    return ""
}

