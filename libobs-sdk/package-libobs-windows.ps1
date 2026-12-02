[CmdletBinding()]
param(
    [string]$BuildDir,
    [string]$DepsDir
)

$ErrorActionPreference = 'Stop'
$repoDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $BuildDir) { $BuildDir = Join-Path $repoDir 'build_host_win_33_0_3' }
if (-not $DepsDir) { $DepsDir = Join-Path $repoDir '.deps/obs-deps-2026-10-23-x64' }
$BuildDir = (Resolve-Path -LiteralPath $BuildDir).Path
$DepsDir = (Resolve-Path -LiteralPath $DepsDir).Path
$config = 'RelWithDebInfo'
$archiveName = 'libobs-33.0.3-windows-x64.zip'
$releaseDir = Join-Path $BuildDir 'release'
$workDir = Join-Path $releaseDir ('.package.' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $workDir 'sdk'

if (-not (Select-String -LiteralPath "$BuildDir/CMakeCache.txt" -Quiet -Pattern '^CMAKE_GENERATOR_PLATFORM:[^=]+=x64(?:,|$)')) {
    throw 'Expected a configured Windows x64 build.'
}

function Install-ObsComponent {
    param([string]$Directory, [string]$Component)

    cmake --install "$Directory" --config $config --component $Component --prefix "$stage"
    if ($LASTEXITCODE -ne 0) { throw "CMake install failed for $Directory ($Component)." }
}

New-Item -ItemType Directory -Path $stage -Force | Out-Null
try {
    Install-ObsComponent "$BuildDir/libobs" 'Development'
    Install-ObsComponent "$BuildDir/deps/w32-pthreads" 'Development'
    Install-ObsComponent $BuildDir 'Runtime'

    $excludedModules = @('frontend-tools', 'aja-output-ui', 'decklink-output-ui',
                         'decklink-captions', 'obs-websocket', 'obs-vst', 'obs-browser')
    foreach ($module in $excludedModules) {
        $moduleDir = "$stage/core/$module"
        if (Test-Path -LiteralPath $moduleDir) {
            Remove-Item -LiteralPath $moduleDir -Recurse -Force
        }
    }

    $bin = "$stage/bin/64bit"
    Get-ChildItem -LiteralPath "$DepsDir/bin" -Filter '*.dll' -File |
        Where-Object { $_.Name -notmatch '^Qt[56]' } |
        Copy-Item -Destination $bin
    Copy-Item -LiteralPath "$DepsDir/include/simde" -Destination "$stage/include" -Recurse
    New-Item -ItemType Directory -Path "$stage/licenses" | Out-Null
    Copy-Item -LiteralPath "$DepsDir/licenses" -Destination "$stage/licenses/obs-deps" -Recurse
    Copy-Item -LiteralPath "$repoDir/COPYING" -Destination "$stage/licenses/OBS-COPYING"

    $requiredFiles = @('bin/64bit/obs.dll', 'bin/64bit/libobs-d3d11.dll',
                       'bin/64bit/libobs-opengl.dll', 'bin/64bit/obs-ffmpeg-mux.exe',
                       'cmake/libobsConfig.cmake', 'cmake/w32-pthreadsConfig.cmake',
                       'data/libobs/default.effect', 'include/simde/simde-common.h')
    foreach ($file in $requiredFiles) {
        if (-not (Test-Path -LiteralPath "$stage/$file" -PathType Leaf)) {
            throw "Missing SDK file: $file"
        }
    }
    foreach ($module in @('image-source', 'obs-ffmpeg', 'obs-outputs', 'obs-x264')) {
        if (-not (Test-Path -LiteralPath "$stage/core/$module/$module.dll" -PathType Leaf)) {
            throw "Missing plugin binary: $module"
        }
    }
    if (Get-ChildItem -LiteralPath $stage -Recurse -File -Filter 'Qt*.dll') {
        throw 'Qt DLL found in staged SDK.'
    }

    $archive = Join-Path $workDir $archiveName
    tar.exe -a -cf "$archive" -C "$stage" .
    if ($LASTEXITCODE -ne 0) { throw 'SDK archive creation failed.' }
    $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $archiveName" | Set-Content -LiteralPath "$archive.sha256" -Encoding ascii
    Move-Item -LiteralPath $archive, "$archive.sha256" -Destination $releaseDir -Force
    Write-Output "$releaseDir/$archiveName", "$releaseDir/$archiveName.sha256"
} finally {
    Remove-Item -LiteralPath $workDir -Recurse -Force
}
