#!/usr/bin/env python3
"""Local drop-zone to test the trained model on images.

    /tmp/gdtrain/bin/python predict_server.py
    open http://localhost:8010
"""
import http.server, socketserver, json, base64
import cv2, numpy as np
from ultralytics import YOLO

MODEL_PATH = "/Users/panna/code/hobby/goal-digger/training/runs/ball/weights/best.pt"
model = YOLO(MODEL_PATH)
print(f"loaded {MODEL_PATH}")

PAGE = """<!doctype html><html><head><meta charset=utf-8><title>ball detector test</title>
<style>
 body{margin:0;font-family:-apple-system,system-ui,sans-serif;background:#1a1a1a;color:#eee;}
 #drop{margin:24px auto;max-width:900px;border:2px dashed #555;border-radius:12px;padding:40px;
   text-align:center;color:#aaa;cursor:pointer;}
 #drop.over{border-color:#4fc3f7;color:#4fc3f7;background:#222;}
 #bar{max-width:900px;margin:0 auto;display:flex;gap:14px;align-items:center;}
 img{max-width:900px;display:block;margin:16px auto;border-radius:10px;}
 #dets{max-width:900px;margin:8px auto;font-size:14px;}
 .d{color:#00e676;} input[type=range]{vertical-align:middle;}
</style></head><body>
<div id=bar><h3>goal-digger &mdash; model test</h3>
 <label>conf <span id=cv>0.25</span> <input id=conf type=range min=0.05 max=0.9 step=0.05 value=0.25></label>
 <button onclick="document.getElementById('f').click()">Choose image</button></div>
<div id=drop>Drop an image here (or click Choose image)</div>
<input id=f type=file accept=image/* style=display:none>
<div id=dets></div>
<img id=out style=display:none>
<script>
const drop=document.getElementById('drop'),f=document.getElementById('f'),
      out=document.getElementById('out'),dets=document.getElementById('dets'),
      conf=document.getElementById('conf'),cv=document.getElementById('cv');
conf.oninput=()=>cv.textContent=conf.value;
['dragover','dragenter'].forEach(e=>drop.addEventListener(e,ev=>{ev.preventDefault();drop.classList.add('over');}));
['dragleave','drop'].forEach(e=>drop.addEventListener(e,ev=>{ev.preventDefault();drop.classList.remove('over');}));
drop.addEventListener('drop',ev=>{if(ev.dataTransfer.files[0])send(ev.dataTransfer.files[0]);});
drop.addEventListener('click',()=>f.click());
f.addEventListener('change',()=>{if(f.files[0])send(f.files[0]);});
function send(file){
  dets.textContent='running...';
  fetch('/predict',{method:'POST',headers:{'X-Conf':conf.value},body:file})
   .then(r=>r.json()).then(j=>{
     out.src='data:image/jpeg;base64,'+j.image; out.style.display='block';
     dets.innerHTML='<b>'+j.dets.length+' detection(s):</b> '+
       j.dets.map(d=>'<span class=d>ball '+(d.conf*100|0)+'%</span>').join(' · ');
   }).catch(e=>dets.textContent='error: '+e);
}
</script></body></html>"""


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self.send_response(200); self.send_header("Content-Type", "text/html"); self.end_headers()
            self.wfile.write(PAGE.encode())
        else:
            self.send_response(404); self.end_headers()

    def do_POST(self):
        if self.path != "/predict":
            self.send_response(404); self.end_headers(); return
        n = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(n)
        conf = float(self.headers.get("X-Conf", "0.25"))
        img = cv2.imdecode(np.frombuffer(raw, np.uint8), cv2.IMREAD_COLOR)
        res = model.predict(img, conf=conf, verbose=False)[0]
        annotated = res.plot()
        ok, buf = cv2.imencode(".jpg", annotated)
        dets = [{"conf": float(b.conf[0]), "xyxy": [float(x) for x in b.xyxy[0]]} for b in res.boxes]
        body = json.dumps({"image": base64.b64encode(buf).decode(), "dets": dets}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


socketserver.TCPServer.allow_reuse_address = True
with socketserver.TCPServer(("", 8010), H) as httpd:
    print("predict server at http://localhost:8010")
    httpd.serve_forever()
