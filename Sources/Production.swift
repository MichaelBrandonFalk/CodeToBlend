import SwiftUI
import AppKit
import CryptoKit

func fingerprint(_ url:URL)throws->String {
    let file=try FileHandle(forReadingFrom:url)
    defer {try? file.close()}
    var hash=SHA256()
    while let chunk=try file.read(upToCount:1048576),!chunk.isEmpty {hash.update(data:chunk)}
    return hash.finalize().map{String(format:"%02x",$0)}.joined()
}

struct Measure:Codable {
    let seconds,high,bytes,fps:Double
    let count:Int
    let mode:String
}
struct Plan:Identifiable,Codable {
    var id=UUID()
    var title:String
    var file:URL
    var first:Int
    var last:Int
    var profile="Draft"
    var hourly=0.0
    var minutes:Double? = nil
    var approved=false
    var stats:Measure?
    var status="Ready"
    var count:Int { first>=0 && last>=first && last<=1048574 ? last-first+1:0 }
    var folder:URL {store.dir("Shots").appendingPathComponent(id.uuidString).appendingPathComponent(profile+"-\(first)-\(last)")}
    var hours:Double {Double(count)*(stats?.seconds ?? 0)/3600}
    var gigabytes:Double {Double(count)*(stats?.bytes ?? 0)/1e9}
    var estimate:String {
        guard let m=stats else{return "Sample three frames to estimate time, disk and cost."}
        return String(format:"%.1f s at %.2f fps   ·   %.2f min typical / %.2f min high   ·   %.3f GB   ·   $%.2f",Double(count)/m.fps,m.fps,hours*60,Double(count)*m.high/60,gigabytes,hours*hourly)
    }
}
let planURL=store.root.appendingPathComponent("Shots.json")

@MainActor extension Desk {
    func addShot(_ file:URL,_ frames:[Int]=[]) {
        plans.append(Plan(title:file.deletingPathExtension().lastPathComponent,file:file,first:frames.first ?? 1,last:frames.last ?? 1))
        tab=6
    }
    func startShots(_ ids:[UUID],sample:Bool=false) {
        guard task==nil,let id=ids.first,let p=plans.first(where:{$0.id==id}) else{return}
        if blender.isEmpty {pickBlender();if blender.isEmpty{return}}
        guard p.first>=0,p.last>=p.first,p.last<=1048574,p.hourly.isFinite,p.hourly>=0 else{error="Check frame range and hourly cost.";return}
        guard sample || p.approved else{error="Approve this shot first.";return}
        do {
            let dir=p.folder
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            let log=dir.appendingPathComponent(UUID().uuidString+".log")
            try Data().write(to:log)
            let handle=try FileHandle(forWritingTo:log)
            defer {try? handle.close()}
            let proc=Process()
            proc.executableURL=URL(fileURLWithPath:blender)
            proc.arguments=["-b","--factory-startup","--disable-autoexec","--python-exit-code","1","-P",resource("Sequence.py").path,"--",dir.path,p.file.path,String(p.first),String(p.last),p.profile,sample ? "sample":"all"]
            proc.standardOutput=handle;proc.standardError=handle
            proc.terminationHandler={ process in
                DispatchQueue.main.async {
                    self.task=nil
                    guard let i=self.plans.firstIndex(where:{$0.id==id}) else{return}
                    guard process.terminationStatus==0,let data=try? Data(contentsOf:dir.appendingPathComponent("summary.json")),let stats=try? JSONDecoder().decode(Measure.self,from:data) else {
                        self.plans[i].status="Stopped • check log"
                        let tail=(try? String(contentsOf:log,encoding:.utf8))?.split(separator:"\n").last(where:{$0.contains("Error:")})
                        self.error=tail.map(String.init) ?? "Queue stopped. Check the log in the shot folder."
                        return
                    }
                    self.plans[i].stats=stats
                    self.plans[i].status=sample ? "Sampled":"Rendered"
                    self.startShots(Array(ids.dropFirst()),sample:sample)
                }
            }
            try proc.run()
            task=proc
            if let i=plans.firstIndex(where:{$0.id==id}) {plans[i].status=sample ? "Sampling…":"Rendering…"}
        }catch{self.error=error.localizedDescription}
    }
    func relink(_ asset:Bookmark){
        guard let url=choose("Select a replacement .blend for "+asset.collection,"blend") else{return}
        do {
            let sha=try fingerprint(url)
            let match=sha==asset.sha ? "Exact source match":"Different or unverified file"
            guard confirm("Relink "+asset.label+"?",match+"\n"+url.path+"\nCollection: "+asset.collection+"\nSHA-256: "+sha,"Relink") else{return}
            var changed=asset
            changed.replacement=url;changed.sha=sha
            saveLibrary(assets.map{$0.id==asset.id ? changed:$0})
        }catch{self.error=error.localizedDescription}
    }
    func rig(_ style:String) {
        guard let file=choose("Choose the scene for this rig","blend") else{return}
        do {
            let script=try readSource(resource("Rig.py")).replacingOccurrences(of:"STYLE = 'Orbit'",with:"STYLE = '"+style+"'")
            _=edit(script,style+" camera",baseFile:file)
        }catch{self.error=error.localizedDescription}
    }
}
struct ShotCard:View {
    @ObservedObject var d:Desk
    @Binding var p:Plan
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            HStack {
                TextField("Shot name",text:$p.title).font(.headline)
                Text(p.status).foregroundStyle(sea)
                Button("Duplicate"){
                    var copy=p
                    copy.id=UUID();copy.stats=nil;copy.approved=false;copy.status="Ready"
                    d.plans.append(copy)
                }
                Button("Remove"){
                    let id=p.id
                    d.plans.removeAll{$0.id==id}
                }.help("Keep all rendered files")
            }
            Text(p.file.lastPathComponent).foregroundStyle(.secondary).help(p.file.path)
            HStack {
                Picker("Profile",selection:$p.profile){Text("Draft").tag("Draft");Text("Final").tag("Final")}.pickerStyle(.segmented).frame(width:188)
                Text("Frames")
                TextField("First",value:$p.first,format:.number.grouping(.never)).frame(width:65)
                Text("–")
                TextField("Last",value:$p.last,format:.number.grouping(.never)).frame(width:65)
                Spacer()
                Text("$/hr")
                TextField("0",value:$p.hourly,format:.number).frame(width:66)
            }
            HStack {
                Text("Time budget (min)")
                TextField("Optional",value:$p.minutes,format:.number).frame(width:82)
                if let limit=p.minutes,limit>0,let m=p.stats,Double(p.count)*m.high>limit*60 {
                    Label("High estimate exceeds budget",systemImage:"clock.badge.exclamationmark").foregroundStyle(amber)
                }
            }
            Text(p.estimate).font(.callout).monospacedDigit().foregroundStyle(p.stats==nil ? Color.secondary:sea)
            HStack{
                Button("Sample"){d.startShots([p.id],sample:true)}
                Toggle("Approved",isOn:$p.approved)
                Button("Render / resume"){d.startShots([p.id])}.disabled(!p.approved)
                Button("Output"){NSWorkspace.shared.open(p.folder)}.disabled(!fm.fileExists(atPath:p.folder.path))
                Spacer()
                Text("\(p.count) frames").foregroundStyle(.secondary)
            }
        }.textFieldStyle(.roundedBorder).padding(16).background(panel,in:RoundedRectangle(cornerRadius:12))
        .onChange(of:p.folder){_,_ in p.stats=nil;p.approved=false;p.status="Ready"}
    }
}
struct Planner:View {
    @ObservedObject var d:Desk
    var body:some View {
        let approved=d.plans.filter{$0.approved}
        let space=approved.reduce(0.0){$0+$1.gigabytes}
        let hours=approved.reduce(0.0){$0+$1.hours}
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Shot planner").font(.title.bold())
                Spacer()
                Button("Add .blend…"){if let u=choose("Choose shot","blend"){d.addShot(u)}}.disabled(d.task != nil)
                Menu("Camera rig"){ForEach(["Orbit","Dolly","Track"],id:\.self){style in Button(style){d.rig(style)}}}.fixedSize().disabled(d.task != nil)
            }
            Text("Draft uses half-size EEVEE. Final uses the saved engine and resolution. Set the frame range, sample, then approve to queue a PNG sequence.").foregroundStyle(.secondary)
            HStack {
                VStack(alignment:.leading) {
                    Text("\(approved.count) approved  ·  \(hours*60,specifier:"%.2f") min  ·  \(space,specifier:"%.2f") GB  ·  $\(approved.reduce(0.0){$0+$1.hours*$1.hourly},specifier:"%.2f")").font(.headline)
                    Text(approved.contains{$0.stats==nil} ? "Totals exclude unsampled shots":"Frame estimates only • \(d.free) GB free").foregroundStyle(amber)
                }
                Spacer()
                if let proc=d.task {
                    ProgressView().controlSize(.small)
                    Button("Stop"){if proc.isRunning {proc.terminate()}}
                }else{
                    Button("Render approved"){d.startShots(approved.map{$0.id})}.disabled(approved.isEmpty).buttonStyle(.borderedProminent).tint(amber)
                }
            }.padding(14).background(panel,in:RoundedRectangle(cornerRadius:10))
            if d.free>=0 && space>Double(d.free) {Text("Planned frames may exceed available disk space.").foregroundStyle(amber)}
            ScrollView{
                VStack(spacing:12){
                    if d.plans.isEmpty {
                        Text("Add a saved scene, or choose Plan shot in Inspector to use its full range.").padding(26)
                    }
                    ForEach($d.plans){$plan in ShotCard(d:d,p:$plan)}
                }.disabled(d.task != nil)
            }
        }
    }
}
