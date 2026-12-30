"""Respond to the real app with bad syntax, then corrected geometry. Never contact a remote model."""
import json,subprocess,threading,os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
os.chdir(Path(__file__).resolve().parents[1])
calls=[]
class Mock(BaseHTTPRequestHandler):
    def reply(self,obj):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(obj).encode())
    def do_GET(self):
        if self.path=='/api/v1/models':
            return self.reply(dict(models=[dict(type="llm",key="test/writer")]))
        self.reply(dict(models=[]))
    def do_POST(self):
        req=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        assert self.path=='/v1/chat/completions'
        prompt=req['messages'][0]['content']
        calls.append(prompt)
        answer=['part("Bad","box")','import os',"""stage("#12203c","#050c25",25)
part("Windmill","cone","#f3d19e",[0,0,1.45],[1.5,1.5,2.9])
part("Rotor","group","#ffffff",[0,-0.41,2],[1,1,1])
part("Hub","sphere","#ffad44",[0,-0.1,0],[0.38,0.38,0.38],[0,0,0],"Rotor")
part("Sail1","box","#b62716",[0,0,0],[3.3,0.1,0.24],[0,0,0],"Rotor")
part("Sail2","box","#cf3517",[0,0,0],[0.24,0.1,3.3],[0,0,0],"Rotor")
move("Rotor",1,[0,-0.41,2],[0,0,0])
move("Rotor",72,[0,-0.41,2],[0,180,0])
part("Base","cylinder","#298865",[0,0,0],[4,4,0.16])
line("Rail","#aaaaaa",0.02,[[-1,-1,0],[-1,-1,0.6],[1,-1,0.6],[1,-1,0]])
mesh("Flag","#ffd500",[[-1,-1,0.6],[-1,-1,1],[-0.55,-1,0.8]],[[0,1,2]])
part("Wind","text","#ffffff",[0,-1.9,0.16],[1,0.1,0.23])
"""][len(calls)-1]
        self.reply(dict(choices=[dict(message=dict(content=answer),finish_reason="stop")]))
with HTTPServer(('127.0.0.1',0),Mock) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    subprocess.run(['.build/snapshot','7'],env=dict(os.environ,CTB_TEST_LOCAL='1',CTB_TEST_PORT=str(server.server_port)),check=True,timeout=130)
    assert len(calls)==3 and all('SCENE ERROR' in q for q in calls[1:])
    print('Two automatic repairs passed')
