#!/usr/bin/env python3
"""Visor lado a lado de tools/compare_out/<motor>/<asset>.glb con cámara sincronizada.

Uso: python tools/compare_view.py medic
Sirve solo en 127.0.0.1 (nada sale de tu PC, salvo la librería del visor que se baja de unpkg.com).
Ctrl+C para cerrar.
"""
import functools
import http.server
import sys
import threading
import webbrowser
from pathlib import Path

root = Path(__file__).parent / "compare_out"
args = [a for a in sys.argv[1:] if not a.startswith("--")]
no_open = "--no-open" in sys.argv
asset = args[0] if args else ""
glbs = sorted(root.glob(f"*/{asset}.glb")) if asset else sorted(root.glob("*/*.glb"))
if not glbs:
    sys.exit(f"No hay modelos para '{asset}' en {root}")

cells = "\n".join(
    f'<div class=c><span class=l>{g.parent.name}  ({g.stat().st_size // 1024} KB)</span>'
    f'<model-viewer src="{g.parent.name}/{g.name}" camera-controls environment-image="neutral" '
    f'shadow-intensity="1" camera-orbit="90deg 80deg auto"></model-viewer></div>'
    for g in glbs
)
html = f"""<!doctype html><meta charset=utf-8><title>comparar {asset}</title>
<script type="module" src="https://unpkg.com/@google/model-viewer/dist/model-viewer.min.js"></script>
<style>html,body{{margin:0;height:100%;background:#2b2b2b;color:#ddd;font:14px sans-serif}}
.g{{display:grid;grid-template-columns:repeat({len(glbs)},1fr);height:100%}}.c{{position:relative}}
model-viewer{{width:100%;height:100%}}.l{{position:absolute;top:6px;left:8px;z-index:2}}</style>
<div class=g>{cells}</div>
<script>
const mv=[...document.querySelectorAll('model-viewer')];let busy=false;
mv.forEach(m=>m.addEventListener('camera-change',e=>{{if(busy||e.detail.source!=='user-interaction')return;busy=true;
const o=m.getCameraOrbit(),t=m.getCameraTarget();mv.forEach(n=>{{if(n!==m){{n.cameraOrbit=`${{o.theta}}rad ${{o.phi}}rad ${{o.radius}}m`;n.cameraTarget=`${{t.x}}m ${{t.y}}m ${{t.z}}m`;n.jumpCameraToGoal();}}}});busy=false;}}));
</script>"""
(root / "_compare.html").write_text(html, encoding="utf-8")
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(root))
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 8766), handler)
print(f"Visor: http://127.0.0.1:8766/_compare.html  ({len(glbs)} modelos). Ctrl+C para cerrar.")
if not no_open:
    threading.Timer(0.5, lambda: webbrowser.open("http://127.0.0.1:8766/_compare.html")).start()
try:
    srv.serve_forever()
except KeyboardInterrupt:
    pass
