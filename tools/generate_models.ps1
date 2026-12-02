# Genera los .glb 3D (con textura PBR) de todas las imágenes de assets/3d_refs, una a una.
# Uso (desde la raíz del proyecto):
#   .\tools\generate_models.ps1                      # todo (ideal para dejar de noche)
#   .\tools\generate_models.ps1 -Only medic          # solo imágenes con "medic" en el nombre
#   .\tools\generate_models.ps1 -Force               # regenerar aunque ya exista
#   .\tools\generate_models.ps1 -Faces 5000 -Tex 512 # más liviano
# Requisito: ComfyUI abierto (127.0.0.1:8188). Los .glb ya generados se saltan.
# Si una imagen falla, se salta y sigue con la siguiente. Sin límite de tiempo.
# Log: tools/logs/generate_<fecha>.log   Reporte: assets/models/_report.txt
param(
    [string]$Only = "",
    [int]$Faces = -1,
    [int]$Tex = 1024,
    [switch]$Force
)
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

try { Invoke-RestMethod -Uri "http://127.0.0.1:8188/system_stats" -TimeoutSec 5 | Out-Null }
catch { Write-Host "ComfyUI no responde en 127.0.0.1:8188. Abrilo y volvé a ejecutar." -ForegroundColor Red; exit 1 }

# Evitar que Windows se suspenda mientras corre (se libera al cerrar este proceso).
Add-Type -Namespace Win -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
[void][Win.Power]::SetThreadExecutionState([uint32]2147483649)  # ES_CONTINUOUS | ES_SYSTEM_REQUIRED

New-Item -ItemType Directory -Force -Path "tools/logs" | Out-Null
$log = "tools/logs/generate_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
Write-Host "Log: $log"

$pyArgs = @("-u", "tools/img2glb.py", "assets/3d_refs", "--out", "assets/models", "--tex", $Tex)
if ($Only)        { $pyArgs += @("--only", $Only) }
if ($Faces -ge 0) { $pyArgs += @("--faces", $Faces) }
if ($Force)       { $pyArgs += "--force" }

python @pyArgs | Tee-Object -FilePath $log
[void][Win.Power]::SetThreadExecutionState([uint32]2147483648)  # ES_CONTINUOUS
