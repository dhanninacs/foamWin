param([string]$OutputDirectory)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/of14-shell.ps1" -Quiet
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $env:FOAM_RUN ('cfmesh-box-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) }
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path $OutputDirectory) { throw "Test output directory already exists: $OutputDirectory" }
New-Item -ItemType Directory -Path (Split-Path -Parent $OutputDirectory) -Force | Out-Null
Copy-Item "$env:WM_PROJECT_DIR/examples/cfMeshBox" $OutputDirectory -Recurse
$nativeCase = ConvertTo-OpenFOAMPath $OutputDirectory
Push-Location $nativeCase
try {
    & "$env:FOAM_APPBIN/cartesianMesh.exe" -case $nativeCase *> "$OutputDirectory/log.cartesianMesh"
    if ($LASTEXITCODE -ne 0) { throw "cartesianMesh failed. See $OutputDirectory/log.cartesianMesh" }
    & "$env:FOAM_APPBIN/checkMesh.exe" -case $nativeCase *> "$OutputDirectory/log.checkMesh"
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath "$OutputDirectory/log.checkMesh" -SimpleMatch 'Mesh OK.')) { throw 'cfMesh mesh check failed' }
    Write-Host "cfMesh cartesianMesh with boundary layers passed: $OutputDirectory"
    # The same mesh read by stokesmesh, and a structured one made by it from the same surface
    & "$env:FOAM_APPBIN/stokesmesh.exe" quality $nativeCase *> "$OutputDirectory/log.stokesmesh"
    if ($LASTEXITCODE -ne 0) { throw "stokesmesh failed. See $OutputDirectory/log.stokesmesh" }
    Write-Host 'stokesmesh read the mesh'
    # What checkMesh runs when it is typed in this shell
    checkMesh -case $nativeCase *> "$OutputDirectory/log.check"
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath "$OutputDirectory/log.check" -SimpleMatch 'Mesh OK.') -or
        -not (Select-String -LiteralPath "$OutputDirectory/log.check" -SimpleMatch 'Checked by stokesmesh')) {
        throw "The fast mesh check failed. See $OutputDirectory/log.check"
    }
    Write-Host 'checkMesh is the fast mesh check, and agrees'
    # A surface gone over by the cleaner stays closed
    $log = "$OutputDirectory/log.clean"
    & "$env:FOAM_APPBIN/stokesmesh.exe" surface-clean box.stl -o cleaned.stl --merge 1e-6 *> $log
    if ($LASTEXITCODE -eq 0) { & "$env:FOAM_APPBIN/stokesmesh.exe" surface-check cleaned.stl *>> $log }
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $log -SimpleMatch '"closed": true')) { throw "Cleaning the surface failed. See $log" }
    Write-Host 'stokesmesh cleaned a surface'
    # The other way round: a surface mesh first, then the volume filled from it. Gmsh fills the space
    if (Get-Command gmsh.exe -ErrorAction SilentlyContinue) {
        $walls = 'xMin,xMax,yMin,yMax,zMin,zMax'
        $log = "$OutputDirectory/log.fill"
        & "$env:FOAM_APPBIN/stokesmesh.exe" surface-remesh box.stl -o surface.stl --length 0.1 *> $log
        if ($LASTEXITCODE -eq 0) {
            & "$env:FOAM_APPBIN/stokesmesh.exe" fill filled --surface surface.stl --with poly-hexcore --walls $walls --layers 3 --first 0.01 *>> $log
        }
        if ($LASTEXITCODE -eq 0) { & "$env:FOAM_APPBIN/stokesmesh.exe" check filled *>> $log }
        if ($LASTEXITCODE -ne 0 -or -not (Select-String -LiteralPath $log -SimpleMatch 'Mesh OK.')) { throw "Filling from a surface mesh failed. See $log" }
        Write-Host 'stokesmesh filled a volume from its surface mesh'
    } else { Write-Host 'No Gmsh here: filling from a surface mesh was not tested' }
} finally { Pop-Location }
