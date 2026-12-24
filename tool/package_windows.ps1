# Packs the finished Windows build into dist: an installer, and a zip that runs
# from any folder.
$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot/.."

$version = [regex]::Match((Get-Content pubspec.yaml -Raw), '(?m)^version: ([\d.]+)').Groups[1].Value
$app = 'build/windows/x64/runner/Release'
New-Item dist -ItemType Directory -Force | Out-Null

$exe = 'Project VortexQ8.exe'
if (Test-Path "$app/project_vortexq8.exe") {
    Move-Item "$app/project_vortexq8.exe" "$app/$exe" -Force
}
Copy-Item LICENSE "$app/LICENSE.txt"

# The C++ runtime, so that nothing else has to be installed first
$vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
$studio = & $vswhere -latest -products * -property installationPath
$runtime = Get-ChildItem -Recurse "$studio/VC/Redist/MSVC" -Filter *.dll |
    Where-Object { $_.FullName -match '\\x64\\Microsoft\.VC\d+\.(CRT|OpenMP)\\' } |
    Sort-Object FullName
if (-not $runtime) { throw 'The C++ runtime was not found.' }
$runtime | Copy-Item -Destination $app -Force

Compress-Archive "$app/*" dist/Project-VortexQ8-Windows-Portable.zip -Force

$iscc = (Get-Command iscc -ErrorAction SilentlyContinue)?.Source ??
    "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe"
if (-not (Test-Path $iscc)) { choco install innosetup --yes --no-progress }
& $iscc /Qp "/DVersion=$version" windows/installer.iss
if ($LASTEXITCODE) { throw 'The installer could not be made.' }
Get-ChildItem dist
