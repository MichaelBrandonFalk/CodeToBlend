import Foundation
@main struct Smoke {
    static func main() async throws {
        let args=CommandLine.arguments
        let root=URL(fileURLWithPath:args[1]).standardizedFileURL
        let store=Store(root:root)
        try store.setup()
        let resources=URL(fileURLWithPath:args[2]).standardizedFileURL
        let blender=URL(fileURLWithPath:args[3])
        let source=try readSource(resources.appendingPathComponent("Example.py"))
        let id=try store.submit(source)
        precondition(validID(id) && !validID("../escape"))
        let copy=try readSource(store.scripts().first!)
        precondition(source==copy)
        let runner=resources.appendingPathComponent("Runner.py")
        func run(_ code:String,_ key:String,_ base:URL?,_ expected:Bool) throws ->URL{
            let (p,dir)=try store.launch(code,id:key,blender:blender,runner:runner,base:base,preview:true)
            p.waitUntilExit()
            let ok=try store.finish(p,dir,key)
            guard ok==expected else {throw problem(dir.path)}
            print(try String(contentsOf:store.result(key),encoding:.utf8))
            return dir
        }
        let first=try run(copy,id,nil,true)
        let base=first.appendingPathComponent("Scene.blend")
        let before=try Data(contentsOf:base)
        let second=try run("import bpy\nassert bpy.data.objects['Orbit 1']\nbpy.data.objects['Orbit 1'].name='Revised'", "patch",base,true)
        let after=try Data(contentsOf:base)
        precondition(before==after && fm.fileExists(atPath:second.appendingPathComponent("Preview.png").path))
        _=try run("raise ValueError('intentional')","invalid",nil,false)
        let api=Ollama(endpoint:URL(string:args[4])!)
        let model=Model.all[0]
        let list=try await api.installed()
        precondition(list==[model.id,"test-code:latest","vectors"])
        let detected=try await api.scan(studio:false)
        precondition(detected.map{$0.id}==[model.id,"test-code:latest"])
        let lm=Ollama(endpoint:URL(string:args[4])!.deletingLastPathComponent())
        let llms=try await lm.scan(studio:true)
        precondition(llms.map{$0.id}==["local-code"] && llms.first!.studio)
        let untrusted=#"{"shape":"cube","motion":"spin","color":"import os","background":"navy"}"#
        precondition((try? Direction.script(untrusted,"# SETTINGS"))==nil)
        let valid=#"{"shape":"cube","motion":"spin","color":"red","background":"navy"}"#
        let script=try Direction.script(valid+"\nprint('extra')","# SETTINGS")
        precondition(!script.contains("extra"))
        precondition(cleanDraft("Notes\n```python\nimport bpy\n```\nmore")=="import bpy")
        _=try await api.request("pull",model:model){print($0)}
        let draft=try await api.request("generate",model:model,prompt:"test"){print($0)}
        precondition(draft.contains("import bpy") && !draft.contains("```"))
        precondition(model.advice(16,1).contains("storage") && model.advice(4,10).contains("memory"))
        print("PASS")
    }
}
