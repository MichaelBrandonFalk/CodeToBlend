import Foundation

@main struct Connections {
    static func main() async throws {
        let home=fm.temporaryDirectory.appendingPathComponent("Test Home "+UUID().uuidString)
        defer {try? fm.removeItem(at:home)}
        func mock(_ location:String,_ body:String)throws->URL {
            let file=home.appendingPathComponent(location)
            try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try ("#!/bin/sh\n"+body+"\n").write(to:file,atomically:true,encoding:.utf8)
            try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:file.path)
            return file
        }
        let missing=await checkProvider(.chat,[])
        precondition(missing == .missing)
        let broken=try mock("brew/bin/codex","echo 'spawn ENOENT' >&2; exit 1")
        let login=try mock(".local/bin/codex","if [ \"$1\" != login ]; then echo codex-cli --ephemeral --skip-git-repo-check; exit 0; fi; echo 'Not logged in' >&2; exit 1")
        let ready=try mock(".nvm/versions/node/v22.0/bin/codex","echo codex-cli --ephemeral --skip-git-repo-check")
        let standalone=try mock("External Apps/Codex.app/Contents/Resources/codex","echo codex-cli --ephemeral --skip-git-repo-check")
        let cli=try mock("Custom Tools/codex","echo codex-cli --ephemeral --skip-git-repo-check")
        let tools=toolCandidates("codex",home:home.path,roots:[home.path+"/brew/bin"],apps:[home.path+"/External Apps/Codex.app"],preferred:cli.path)
        precondition(tools.map{$0.path}==[cli,standalone,broken,login,ready].map{$0.path})
        let brokenState=await checkProvider(.chat,[broken])
        let signedOut=await checkProvider(.chat,[broken,login])
        let recovered=await checkProvider(.chat,[broken,login,ready])
        precondition(brokenState == .broken && signedOut == .signIn(login) && recovered == .ready(ready))
        let claude=try mock(".local/bin/claude","if [ \"$1\" = --version ];then echo Claude;exit 0;fi;echo '{\"loggedIn\":false}';exit 1")
        let gemini=try mock(".volta/bin/gemini","echo 1.0")
        let c=await checkProvider(.claude,[claude])
        let g=await checkProvider(.gemini,[gemini])
        precondition(c == .signIn(claude) && g == .ready(gemini))
        precondition(ToolIssue.parse("usage limit") == .limit && ToolIssue.parse("connection refused") == .connection)
        print("Connection tests passed")
    }
}
