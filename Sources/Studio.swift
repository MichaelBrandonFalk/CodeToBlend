import SwiftUI
import AppKit

struct Review:Decodable {
    struct Item:Decodable,Identifiable {
        var id:String{name}
        let name,kind:String
        let groups,materials:[String]
        let dimensions:[Double]
        let hidden:Bool
    }
    struct Shot:Decodable,Identifiable {
        var id:Int{frame}
        let image:String
        let frame:Int
        let notes:[String]
        let histogram:[Int]
        let bounds:[String:[Double]]
    }
    let camera:String?
    let missing,notes,collections:[String]
    let frames:[Int]
    let fps:Double
    let inventory:[Item]
    let shots:[Shot]
    init(folder:URL)throws {
        self=try JSONDecoder().decode(Review.self,from:Data(contentsOf:folder.appendingPathComponent("scene.json")))
        guard shots.count <= 3, shots.allSatisfy({
            ["Preview.png","Preview-1.png","Preview-2.png"].contains($0.image) &&
            $0.histogram.count == 24 && $0.histogram.allSatisfy { $0 >= 0 }
        }) else {throw CocoaError(.fileReadCorruptFile)}
    }
}

struct Bookmark:Codable,Identifiable,Equatable {
    var id=UUID()
    var label:String
    let folder:URL
    let collection:String
    var sha:String? = nil
    var replacement:URL? = nil
    var blend:URL{replacement ?? folder.appendingPathComponent("Scene.blend")}
}
struct Catalog {
    let url:URL
    func read()throws->[Bookmark] {
        guard fm.fileExists(atPath:url.path) else{return []}
        return try JSONDecoder().decode([Bookmark].self,from:Data(contentsOf:url))
    }
    func write(_ entries:[Bookmark])throws {
        try JSONEncoder().encode(entries).write(to:url,options:.atomic)
    }
}

func quoted(_ value:String)throws->String {
    let encoder=JSONEncoder()
    encoder.outputFormatting = .withoutEscapingSlashes
    return String(decoding:try encoder.encode(value),as:UTF8.self)
}
func appendCode(_ template:String,_ asset:Bookmark,_ offset:Double)throws->String {
    let assignments = ["SOURCE = None":"SOURCE = "+(try quoted(asset.blend.path)),
                       "COLLECTION = None":"COLLECTION = "+(try quoted(asset.collection)),
                       "OFFSET = 0":"OFFSET = "+String(offset)]
    return template.components(separatedBy:"\n").map{assignments[$0] ?? $0}.joined(separator:"\n")
}
struct Puppet {
    static let names=["Fox","Rabbit","Robot"]
    var index=0
    var head=1.0,eyes=1.0,tilt = -6.0,wave=32.0,hue=0.06
    var animated=true
    var title:String{Self.names[index]}
    mutating func reset(_ index:Int){
        self=Puppet(index:index)
        hue=[0.06,0.93,0.49][index]
        if index==1 {tilt=7;wave=50}
        if index==2 {tilt = -3;wave=68}
    }
    func generate(_ source:String)->String {
        let values=[head,eyes,tilt,wave,hue].map{String($0)}.joined(separator:", ")
        return source.components(separatedBy:"\n").map{line in
            if line.hasPrefix("PRESET = "){return "PRESET = '"+title+"'"}
            if line.hasPrefix("HEAD, EYES,"){return "HEAD, EYES, TILT, WAVE, HUE = "+values}
            if line.hasPrefix("ANIMATE = "){return "ANIMATE = "+(animated ? "True":"False")}
            return line
        }.joined(separator:"\n")
    }
}
@MainActor extension Desk {
    func edit(_ text:String,_ title:String,baseFile:URL?=nil)->Bool {
        guard source==original || confirm("Replace your edits?","Save your edits first to keep them.","Replace") else{return false}
        source=text;original=text;name=title;selected=nil;base=baseFile;preview=true;tab=0
        message="Review this script before running."
        return true
    }
    func inspect(_ folder:URL) {
        do {
            review=try Review(folder:folder)
            inspected=folder;tab=3
        } catch {self.error="No compatible report here. Choose Inspect .blend to create one."}
    }
    func inspectFile(){
        guard let file=choose("Inspect a saved Blender file","blend") else{return}
        if edit("# Inspect the chosen base file in a fresh run.\n","Inspect "+file.lastPathComponent,baseFile:file){run(live:false)}
    }
    func saveLibrary(_ values:[Bookmark]){
        do {try catalog.write(values); assets=values}
        catch {self.error=error.localizedDescription}
    }
    func draft(_ settings:Puppet) {
        do {
            let code=settings.generate(try readSource(resource("Character.py")))
            _=edit(code,settings.title+" character")
        }catch {self.error=error.localizedDescription}
    }
    func append(_ asset:Bookmark,to target:URL?,offset:Double,pack:Bool=false){
        do {
            if let sha=asset.sha,try fingerprint(asset.blend) != sha {
                self.error="Source changed. Use Relink to review and accept the new revision."
                return
            }
            if asset.sha==nil {
                var pinned=asset
                pinned.sha=try fingerprint(asset.blend)
                saveLibrary(assets.map{$0.id==asset.id ? pinned:$0})
            }
            var text=try appendCode(readSource(resource("Append.py")),asset,offset)
            if pack {text += "\n" + (try readSource(resource("Pack.py")))}
            _=edit(text,(pack ? "Pack ":"Append ")+asset.label,baseFile:target)
        }catch {self.error=error.localizedDescription}
    }
}

struct FrameView:View {
    let folder:URL
    let shot:Review.Shot
    let selection:String
    var body:some View {
        if let image=NSImage(contentsOf:folder.appendingPathComponent(shot.image)){
            Image(nsImage:image).resizable().aspectRatio(contentMode:.fit)
                .overlay(GeometryReader {g in
                    if let b=shot.bounds[selection],b.count==4 {
                        let x=max(0,min(1,b[0])),y=max(0,min(1,b[1]))
                        Rectangle().strokeBorder(amber,lineWidth:2)
                            .frame(width:max(0,min(b[2],1)-x)*g.size.width,height:max(0,min(b[3],1)-y)*g.size.height)
                            .offset(x:x*g.size.width,y:y*g.size.height)
                    }
                }).clipShape(RoundedRectangle(cornerRadius:10))
        } else {Text("Preview file missing. Inspect the scene again.")}
    }
}

struct Inspection:View {
    @ObservedObject var d:Desk
    @State var query=""
    @State var selection=""
    @State var group=""
    @State var label=""
    @State var frame=0
    @State var saved=false
    func detail(_ report:Review,_ folder:URL)->some View{
        let shot=report.shots.indices.contains(frame) ? report.shots[frame]:report.shots.first
        let items=report.inventory.filter{query.isEmpty || ($0.name+" "+$0.kind+" "+$0.groups.joined(separator:" ")).localizedCaseInsensitiveContains(query)}
        let row=report.inventory.first{$0.name==selection}
        let notes=report.notes+(shot?.notes ?? [])
        let file=folder.appendingPathComponent("Scene.blend")
        return HStack(alignment:.top,spacing:16) {
            VStack(alignment:.leading,spacing:10) {
                Text("OBJECTS  ·  \(report.inventory.count)").font(.caption.bold()).foregroundStyle(sea)
                TextField("Filter by name, type or group",text:$query).textFieldStyle(.roundedBorder)
                ScrollView{
                    LazyVStack(spacing:3) {
                        ForEach(items){ ob in
                            Button{selection=selection==ob.name ? "":ob.name} label:{
                                HStack {
                                    Image(systemName:ob.kind=="LIGHT" ? "lightbulb" : ob.kind=="CAMERA" ? "camera" : ob.kind=="EMPTY" ? "move.3d":"cube")
                                    Text(ob.name).lineLimit(1)
                                    Spacer()
                                    if ob.hidden{Image(systemName:"eye.slash")}
                                }.padding(6).background(selection==ob.name ? sea.opacity(0.2):.clear,in:RoundedRectangle(cornerRadius:6))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if let ob=row {
                    Divider()
                    Text(ob.kind+"   "+ob.name).font(.headline)
                    Text(ob.dimensions.map{String(format:"%.2f",$0)}.joined(separator:" × ")+" BU")
                    Text((ob.groups+ob.materials).joined(separator:" · ")).lineLimit(4).foregroundStyle(.secondary)
                    if let box=shot?.bounds[ob.name] {
                        Text(box.isEmpty ? "Outside camera" : box.contains(where:{$0<0 || $0>1}) ? "Bounds cross frame edge" : "Bounds in frame").foregroundStyle(amber)
                    }
                }
            }.padding(12).frame(width:215).background(panel,in:RoundedRectangle(cornerRadius:10))
            ScrollView{
                VStack(alignment:.leading,spacing:12) {
                    Text("\(report.camera ?? "No camera")  /  \(report.frames.first ?? 0)–\(report.frames.last ?? 0)  /  \(report.fps,specifier:"%.2f") fps").font(.system(.callout,design:.monospaced))
                    if let current=shot {
                        FrameView(folder:folder,shot:current,selection:selection)
                        Picker("Frame",selection:$frame){
                            ForEach(Array(report.shots.enumerated()),id:\.offset){i,item in Text("\(item.frame)").tag(i)}
                        }.pickerStyle(.segmented)
                        HStack(alignment:.bottom,spacing:3) {
                            Text("LUMA").font(.caption2).fixedSize().foregroundStyle(.secondary)
                            ForEach(Array(current.histogram.enumerated()),id:\.offset){_,value in
                                Rectangle().fill(sea).frame(height:1+30*sqrt(Double(value)/Double(max(1,current.histogram.max() ?? 1))))
                            }
                        }.frame(height:32)
                    } else {Text("No rendered preview. Enable Render preview and check the camera.").foregroundStyle(amber)}
                    if notes.isEmpty && shot != nil {
                        Label("No automatic warnings on this frame",systemImage:"checkmark.circle").foregroundStyle(sea)
                    }
                    ForEach(notes+report.missing,id:\.self){Text($0).foregroundStyle(amber).textSelection(.enabled)}
                    Divider()
                    if !report.collections.isEmpty {
                        Text("Save a collection to the library").font(.headline)
                        Picker("Collection",selection:$group){
                            Text("Choose…").tag("")
                            ForEach(report.collections,id:\.self){Text($0).tag($0)}
                        }
                        HStack {
                            TextField("Label (optional)",text:$label).textFieldStyle(.roundedBorder)
                            Button(saved ? "Saved":"Bookmark"){
                                d.saveLibrary(d.assets+[Bookmark(label:label.isEmpty ? group:label,folder:folder,collection:group,sha:try? fingerprint(file))])
                                saved=d.assets.contains{$0.folder==folder && $0.collection==group}
                            }.disabled(group.isEmpty || saved)
                        }.onChange(of:group){_,_ in saved=false}
                    }else {Text("To reuse geometry, place it in a named Blender collection and inspect the saved file.").foregroundStyle(.secondary)}
                    HStack{
                        Button("Plan shot"){d.addShot(file,report.frames)}.disabled(d.task != nil)
                        Button("Open scene"){NSWorkspace.shared.open(file)}
                        Button("Use as base"){d.base=file;d.tab=0;d.message="Base selected. Check the editor before running."}
                        Button("Report"){NSWorkspace.shared.open(folder.appendingPathComponent("scene.json"))}
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("Scene inspector").font(.title.bold())
                Spacer()
                Button("Open report…"){if let f=choose("Choose scene.json from a run","json"){d.inspect(f.deletingLastPathComponent())}}
                Button("Inspect .blend…"){d.inspectFile()}.disabled(d.task != nil)
            }
            if let report=d.review,let folder=d.inspected{
                detail(report,folder)
            } else {
                Text("Open a saved Blender file or run a script in the background. Select an object to outline its estimated bounds and check the preview frames for warnings.").foregroundStyle(.secondary)
                Button("Browse past runs"){NSWorkspace.shared.open(store.dir("Runs"))}
                Spacer()
            }
        }.onChange(of:d.inspected){_,_ in frame=0;group="";selection="";saved=false;label="";query=""}
    }
}

struct AssetShelf:View {
    @ObservedObject var d:Desk
    @State var filter=""
    @State var offset=0.0
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{
                Text("Asset library").font(.title.bold())
                Spacer()
                Button("Inspect .blend…"){d.inspectFile()}.disabled(d.task != nil)
            }
            Text("Append a collection or create a packed copy. Review and run the generated script, then move the new Scene.blend. Relink a bookmark if its source moves.").foregroundStyle(.secondary)
            HStack{
                TextField("Find a collection",text:$filter).textFieldStyle(.roundedBorder)
                Text("X offset")
                TextField("0",value:$offset,format:.number).frame(width:74).textFieldStyle(.roundedBorder)
            }
            ScrollView{
                LazyVGrid(columns:[GridItem(.adaptive(minimum:270))],alignment:.leading,spacing:16){
                    ForEach(d.assets.filter{filter.isEmpty || ($0.label+" "+$0.collection).localizedCaseInsensitiveContains(filter)}){asset in
                        VStack(alignment:.leading,spacing:8){
                            if asset.replacement==nil,let image=NSImage(contentsOf:asset.folder.appendingPathComponent("Preview.png")){
                                Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:160)
                            }
                            Text(asset.label).font(.headline)
                            Text(asset.blend.lastPathComponent+"  /  "+asset.collection).help(asset.blend.path).foregroundStyle(.secondary)
                            if fm.fileExists(atPath:asset.blend.path) {
                                HStack {
                                    Button("Append to…"){if let target=choose("Choose the destination scene","blend"){d.append(asset,to:target,offset:offset)}}
                                    Button("New scene"){d.append(asset,to:nil,offset:offset)}
                                }
                                Button("Create packed copy"){d.append(asset,to:nil,offset:0,pack:true)}
                            }else{Text("Missing source file").foregroundStyle(amber)}
                            HStack{
                                Button("Relink…"){d.relink(asset)}
                                Button("Reveal"){NSWorkspace.shared.activateFileViewerSelecting([asset.blend])}
                                Spacer()
                                Button("Unbookmark"){d.saveLibrary(d.assets.filter{$0.id != asset.id})}
                            }.buttonStyle(.link)
                        }.padding(15).background(panel,in:RoundedRectangle(cornerRadius:12))
                    }
                }
                if d.assets.isEmpty {
                    Button("Create your first character"){d.tab=5}.controlSize(.large).padding(36)
                }
            }
        }
    }
}
struct CharacterLab:View {
    @ObservedObject var d:Desk
    @State var p=Puppet()
    func line(_ name:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View{
        HStack{
            Text(name).frame(width:100,alignment:.leading)
            Slider(value:value,in:range)
            Text(String(format:"%.2f", value.wrappedValue)).monospacedDigit().frame(width:60)
        }
    }
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                Text("Character studio").font(.title.bold())
                Text("Select a starting design, then tune the script. The reference images show the defaults. Run the script to see your changes.").foregroundStyle(.secondary)
                HStack(spacing:12){
                    ForEach(Puppet.names.indices,id:\.self){i in
                        Button{p.reset(i)} label:{
                            VStack {
                                if let image=NSImage(contentsOf:resource(Puppet.names[i]+".png")) {
                                    Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:152)
                                }
                                Text(Puppet.names[i]).font(.headline).foregroundStyle(p.index==i ? sea:.white)
                            }.padding(9).background(panel,in:RoundedRectangle(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).stroke(p.index==i ? sea:Color.clear,lineWidth:2))
                        }.buttonStyle(.plain)
                    }
                }
                VStack(spacing:10){
                    line("Head size",$p.head,0.82...1.18)
                    line("Eye size",$p.eyes,0.7...1.35)
                    line("Head tilt °",$p.tilt,-20...20)
                    line("Arm raise °",$p.wave,0...75)
                    line("Coat hue",$p.hue,0...1)
                    RoundedRectangle(cornerRadius:3).fill(Color(hue:p.hue,saturation:0.88,brightness:0.86)).frame(height:6)
                }.padding(16).background(panel,in:RoundedRectangle(cornerRadius:12))
                Toggle("Animate breathing, blink and wave • 3 seconds",isOn:$p.animated)
                HStack{
                    Button("Create editable script"){d.draft(p)}.controlSize(.large)
                    Button("Reset"){p.reset(p.index)}
                }
                Text("In Blender, select the Controls empty and open Object Properties → Custom Properties to fine-tune the pose.").foregroundStyle(.secondary)
            }
        }
    }
}
