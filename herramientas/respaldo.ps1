# Respaldo automático: sube lo que haya en la carpeta del juego (aunque no
# tenga commit) a la rama "respaldo-pc" de GitHub. No toca tus archivos,
# ni tu rama, ni lo que tengas preparado en GitHub Desktop.
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

$git = (Get-Command git -ErrorAction SilentlyContinue).Source
if (-not $git) {
  $git = Get-ChildItem "$env:LOCALAPPDATA\GitHubDesktop\app-*\resources\app\git\cmd\git.exe" -ErrorAction SilentlyContinue |
         Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $git) { Write-Output "No encuentro git"; exit 1 }

$log = Join-Path $PSScriptRoot "respaldo.log"
function Anotar($t) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm') $t" | Add-Content $log }

try {
  & $git fetch -q origin 2>$null
  $padre = (& $git rev-parse -q --verify origin/respaldo-pc 2>$null)
  if (-not $padre) { $padre = (& $git rev-parse HEAD) }

  $idx = Join-Path $env:TEMP "respaldo-deposito.index"
  Copy-Item (Join-Path $repo ".git\index") $idx -Force
  $env:GIT_INDEX_FILE = $idx
  & $git add -A
  $arbol = (& $git write-tree)
  Remove-Item Env:GIT_INDEX_FILE

  $arbolPadre = (& $git rev-parse "$padre^{tree}")
  if ($arbol -eq $arbolPadre) { exit 0 }   # nada nuevo

  $rama = (& $git rev-parse --abbrev-ref HEAD)
  $msg = "Respaldo automatico $(Get-Date -Format 'yyyy-MM-dd HH:mm') (rama local: $rama)"
  $commit = (& $git -c user.name="Respaldo PC" -c user.email="respaldo@pc" commit-tree $arbol -p $padre -m $msg)
  & $git push -q origin "${commit}:refs/heads/respaldo-pc"
  Anotar "subido $commit"
} catch {
  Anotar "error: $_"
}
