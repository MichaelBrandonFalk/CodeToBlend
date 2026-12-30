"""Real background Blender plus simulated Ollama streaming. No model download."""
import os, subprocess, json, threading, tempfile, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
os.chdir(Path(__file__).resolve().parent.parent)
class Mock(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path=='/api/v1/models/download/status/job_test':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'{"status":"completed","job_id":"job_test"}')
            return
        if self.path=='/api/v1/models':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'{"models":[{"type":"embedding","key":"embed"},{"type":"llm","key":"local-code","size_bytes":3600000000}]}')
            return
        assert self.path=='/api/tags'
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'{"models":[{"name":"qwen2.5-coder:1.5b"},{"name":"test-code:latest"},{"name":"vectors"},{"name":"hosted:cloud"},{"name":"remote","remote_host":"https://example.org"}]}')
    def do_POST(self):
        req=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.path=='/api/v1/models/download':
            assert req['quantization']=='Q4_K_M' and req['model'].endswith('7B-Instruct-GGUF')
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'{"status":"downloading","job_id":"job_test","downloaded_bytes":45,"total_size_bytes":100}')
            return
        if self.path=='/api/show':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps(dict(capabilities=['embedding' if req['model']=='vectors' else 'completion'])).encode())
            return
        assert req['model']=='qwen2.5-coder:1.5b' and req['stream']
        self.send_response(200)
        self.end_headers()
        lines=[dict(status='pulling',completed=2,total=4),dict(status='success')] if self.path=='/api/pull' else [dict(response='```python\nimport bpy\n```',done=True)]
        for line in lines:self.wfile.write((json.dumps(line)+'\n').encode())
with HTTPServer(('127.0.0.1',0),Mock) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    root=Path('.build')
    root.mkdir(exist_ok=True)
    run=tempfile.mkdtemp(dir=root.resolve())
    subprocess.run(['swiftc','-parse-as-library','-module-cache-path','.build/cache','Sources/Core.swift','Tests/Smoke.swift','-o','.build/smoke'],check=True)
    subprocess.run(['.build/smoke',run,str(Path('Resources').resolve()),sys.argv[1],f'http://127.0.0.1:{server.server_port}/api/'],check=True)
    server.shutdown()
