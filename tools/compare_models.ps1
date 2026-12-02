# Corre varios motores sobre LA MISMA imagen y deja los .glb en tools/compare_out/<motor>/ para compararlos.
# Uso:
#   .\tools\compare_models.ps1 -Image assets\3d_refs\characters\medic_front_apose.jpg
#   .\tools\compare_models.ps1 -Image ...medic_front_apose.jpg -Engines trellis,pixal,pixal-mv
#   .\tools\compare_models.ps1 -Image ... -Engines pixal-mv-bf16 -Faces 20000 -Tex 2048
# Motores: trellis, trellis-bf16, pixal, pixal-mv, pixal-mv-bf16, hunyuan (ver tools/img2glb.py)
# Para pixal-mv pone al lado de la imagen frontal las vistas: ..._back_apose.jpg, ..._left..., ..._right...
# Si un motor falla (por ejemplo, sin memoria), sigue con el siguiente. Sin límite de tiempo.
# Al final abre el visor lado a lado (cámara sincronizada).
param(
    [Parameter(Mandatory = $true)][string]$Image,
    [string[]]$Engines = @("trellis", "pixal", "pixal-mv"),
    [int]$Faces = -1,
    [int]$Tex = 1024,
    [int]$Upres = 1024,
    [switch]$NoViewer
)
$Engines = @($Engines | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

try { Invoke-RestMethod -Uri "http://127.0.0.1:8188/system_stats" -TimeoutSec 5 | Out-Null }
catch { Write-Host "ComfyUI no responde en 127.0.0.1:8188. Abrilo y volvé a ejecutar." -ForegroundColor Red; exit 1 }

Add-Type -Namespace Win -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
[void][Win.Power]::SetThreadExecutionState([uint32]2147483649)

$asset = [IO.Path]::GetFileNameWithoutExtension($Image) -replace '_(front_apose|turnaround|side|front)$', ''
foreach ($e in $Engines) {
    Write-Host "`n=== $e ===" -ForegroundColor Cyan
    $pyArgs = @("-u", "tools/img2glb.py", $Image, "--engine", $e, "--out", "tools/compare_out/$e",
                "--tex", $Tex, "--upres", $Upres, "--force")
    if ($Faces -ge 0) { $pyArgs += @("--faces", $Faces) }
    python @pyArgs
}
[void][Win.Power]::SetThreadExecutionState([uint32]2147483648)

if (-not $NoViewer) { python tools/compare_view.py $asset }
