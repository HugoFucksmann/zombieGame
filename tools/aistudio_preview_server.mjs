import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const PORT = Number(process.env.PORT || 3000);
const HOST = '0.0.0.0';
const ROOT = process.cwd();

function countFiles(relDir, ext) {
  const fullDir = path.join(ROOT, relDir);
  if (!fs.existsSync(fullDir)) return 0;
  let total = 0;
  for (const entry of fs.readdirSync(fullDir, { withFileTypes: true })) {
    const rel = path.join(relDir, entry.name);
    if (entry.isDirectory()) {
      total += countFiles(rel, ext);
    } else if (!ext || entry.name.endsWith(ext)) {
      total += 1;
    }
  }
  return total;
}

function listDirNames(relDir) {
  const fullDir = path.join(ROOT, relDir);
  if (!fs.existsSync(fullDir)) return [];
  return fs.readdirSync(fullDir, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .map((d) => d.name)
    .sort();
}

function escapeHtml(str) {
  return String(str)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function renderHtml() {
  const modules = listDirNames('features');
  const sections = countFiles('data/progression/sections', '.tres');
  const weapons = countFiles('data/weapons', '.tres');
  const mods = countFiles('data/mods', '.tres');
  const equipment = countFiles('data/equipment', '.tres');
  const mutants = countFiles('data/mutants', '.tres');
  const glbModels = countFiles('assets/models_v3', '.glb');
  const gdScripts = countFiles('core', '.gd') + countFiles('features', '.gd') + countFiles('scenes', '.gd');
  const unitTests = countFiles('tests/unit', '.gd');

  return `<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>mutantGame · Godot 4.7 Workspace</title>
  <style>
    :root { color-scheme: dark; }
    body {
      margin: 0;
      font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: #0e1114;
      color: #e6e4dc;
      line-height: 1.5;
    }
    .wrap { max-width: 860px; margin: 36px auto; padding: 0 20px; }
    .card {
      background: #161b20;
      border: 1px solid #2b343e;
      border-radius: 10px;
      padding: 20px 24px;
      margin-bottom: 16px;
    }
    h1 { margin: 0 0 6px; font-size: 22px; color: #f1e8d6; }
    h2 { margin: 0 0 12px; font-size: 15px; text-transform: uppercase; letter-spacing: 0.06em; color: #9db0c2; }
    .sub { color: #9aa5b1; font-size: 14px; margin: 0; }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(160px, 1fr));
      gap: 12px;
      margin-top: 12px;
    }
    .stat {
      background: #101418;
      border: 1px solid #242c35;
      border-radius: 8px;
      padding: 12px;
    }
    .stat strong { display: block; font-size: 20px; color: #e2b86b; }
    .stat span { font-size: 12px; color: #9aa5b1; }
    code {
      background: #0b0e11;
      border: 1px solid #27303a;
      padding: 2px 6px;
      border-radius: 4px;
      font-size: 13px;
      color: #c7d9ea;
    }
    ul { margin: 8px 0 0; padding-left: 18px; color: #cfd6dc; }
  </style>
</head>
<body>
  <main class="wrap">
    <section class="card">
      <h1>mutantGame (Godot 4.7 · Jolt Physics)</h1>
      <p class="sub">Servidor ligero de vista previa en AI Studio. El juego nativo se ejecuta en Godot 4.7+ (<code>res://scenes/game_sandbox.tscn</code>).</p>
    </section>

    <section class="card">
      <h2>Estado del repositorio</h2>
      <div class="grid">
        <div class="stat"><strong>${modules.length}</strong><span>Módulos (<code>${escapeHtml(modules.join(', '))}</code>)</span></div>
        <div class="stat"><strong>${gdScripts}</strong><span>Scripts GDScript</span></div>
        <div class="stat"><strong>${unitTests}</strong><span>Suites unitarias</span></div>
        <div class="stat"><strong>${glbModels}</strong><span>Modelos .glb</span></div>
        <div class="stat"><strong>${sections} / ${weapons}</strong><span>Secciones árbol / Armas</span></div>
        <div class="stat"><strong>${mods} / ${equipment} / ${mutants}</strong><span>Mods / Equipo / Mutados</span></div>
      </div>
    </section>

    <section class="card">
      <h2>Cómo probar el juego y los tests en PC</h2>
      <ul>
        <li>Tests headless: <code>godot --headless --script res://tests/run_tests.gd</code></li>
        <li>Escena principal: <code>res://scenes/game_sandbox.tscn</code></li>
      </ul>
    </section>
  </main>
</body>
</html>`;
}

const server = http.createServer((req, res) => {
  if (req.url === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify({ ok: true, runtime: 'godot-workspace-preview' }));
    return;
  }
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
  res.end(renderHtml());
});

server.listen(PORT, HOST, () => {
  console.log(`[AI Studio Preview] Godot workspace status server listening on http://${HOST}:${PORT}`);
});
