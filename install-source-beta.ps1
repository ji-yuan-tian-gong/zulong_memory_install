[CmdletBinding()]
param(
    [string]$ManifestUrl = "https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/source-runtime-manifest.json",
    [string]$ManifestPath = "",
    [string]$ArchivePath = "",
    [string]$InstallDirectory = "",
    [string]$DataDirectory = "",
    [string[]]$Targets = @('codex'),
    [switch]$PlanOnly,
    [switch]$SkipHostInstall,
    [switch]$NoRuntimeStart,
    [switch]$KeepTemp
)

$ErrorActionPreference = 'Stop'
$script:TempPaths = New-Object System.Collections.Generic.List[string]

function Get-Sha256([string]$Path) {
    if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}

function Assert-Https([string]$Uri) {
    if ($Uri -notmatch '^https://') { throw "Only HTTPS URLs are accepted: $Uri" }
}

function Save-Download([string]$Uri, [string]$Destination) {
    Assert-Https $Uri
    $part = "$Destination.$([guid]::NewGuid().ToString('N')).part"
    [void]$script:TempPaths.Add($part)
    try {
        Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $part | Out-Null
        if (-not (Test-Path -LiteralPath $part -PathType Leaf)) { throw 'Download did not create a file.' }
        Move-Item -LiteralPath $part -Destination $Destination -Force
    }
    finally { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue }
}

function Get-Python312 {
    $candidates = @()
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) { $candidates += ,@($py.Source, '-3.12') }
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($python) { $candidates += ,@($python.Source) }
    foreach ($candidate in $candidates) {
        $exe = $candidate[0]
        $extra = @($candidate | Select-Object -Skip 1)
        try { $version = (& $exe @extra -c 'import sys; print(sys.version_info.major, sys.version_info.minor, sep=chr(46))').Trim() } catch { continue }
        if ($version -eq '3.12') { return [pscustomobject]@{ Exe = $exe; Args = $extra } }
    }
    throw 'Python 3.12 is required. Install it and rerun this installer.'
}

function Get-Manifest {
    $path = $ManifestPath
    if ([string]::IsNullOrWhiteSpace($path)) {
        $path = Join-Path ([IO.Path]::GetTempPath()) "zulong-source-manifest-$([guid]::NewGuid().ToString('N')).json"
        [void]$script:TempPaths.Add($path)
        Save-Download $ManifestUrl $path
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Manifest not found: $path" }
    try { $payload = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } catch { throw "Manifest is invalid JSON: $path" }
    if ([string]$payload.schema -ne 'zulong_source_runtime_release_v1' -or -not [bool]$payload.published -or [bool]$payload.native -or [string]$payload.python -ne '3.12') {
        throw 'Manifest is not a published Python 3.12 source-runtime beta.'
    }
    $artifact = $payload.artifact
    if ([string]$artifact.file_name -notmatch '\.zip$' -or [string]$artifact.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or [int64]$artifact.size_bytes -le 0) {
        throw 'Manifest artifact integrity metadata is incomplete.'
    }
    return $payload
}

function Get-TargetList([string[]]$Values) {
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($value in @($Values)) {
        foreach ($target in ([string]$value -split '[,;\s]+')) {
            $trimmed = $target.Trim()
            if (-not [string]::IsNullOrWhiteSpace($trimmed)) { [void]$result.Add($trimmed) }
        }
    }
    return @($result)
}

function Resolve-PrivatePath([string]$Value, [string]$Fallback) {
    $full = [IO.Path]::GetFullPath($(if ([string]::IsNullOrWhiteSpace($Value)) { $Fallback } else { $Value })).TrimEnd('\')
    $root = [IO.Path]::GetPathRoot($full).TrimEnd('\')
    if ([string]::IsNullOrWhiteSpace($full) -or $full.Equals($root, [StringComparison]::OrdinalIgnoreCase)) { throw 'InstallDirectory must be a private directory.' }
    return $full
}

try {
    if ($IsMacOS -or $IsLinux) { throw 'This installer is for Windows; use install-source-beta.sh on macOS.' }
    $python = Get-Python312
    $manifest = Get-Manifest
    $root = Resolve-PrivatePath $InstallDirectory (Join-Path $env:LOCALAPPDATA 'Zulong Memory Source Beta')
    $data = [IO.Path]::GetFullPath($(if ([string]::IsNullOrWhiteSpace($DataDirectory)) { Join-Path (Join-Path $env:LOCALAPPDATA 'ZulongMemory') 'data' } else { $DataDirectory }))
    if ($data.Equals($root, [StringComparison]::OrdinalIgnoreCase) -or $data.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) { throw 'DataDirectory must not overlap InstallDirectory.' }
    $targetList = Get-TargetList $Targets
    if ($targetList.Count -eq 0) { throw 'At least one host target is required.' }
    $archive = $ArchivePath
    if ([string]::IsNullOrWhiteSpace($archive)) {
        $archive = Join-Path ([IO.Path]::GetTempPath()) $manifest.artifact.file_name
        [void]$script:TempPaths.Add($archive)
        Save-Download ("{0}{1}" -f [string]$manifest.download_base_url, [string]$manifest.artifact.file_name) $archive
    }
    if (-not (Test-Path -LiteralPath $archive -PathType Leaf)) { throw "Archive not found: $archive" }
    $item = Get-Item -LiteralPath $archive
    if ([int64]$item.Length -ne [int64]$manifest.artifact.size_bytes -or (Get-Sha256 $archive) -ne ([string]$manifest.artifact.sha256).ToLowerInvariant()) { throw 'Source archive size or SHA-256 does not match the manifest.' }
    $plan = [ordered]@{ success = $true; plan_only = [bool]$PlanOnly; native = $false; version = [string]$manifest.version; python = '3.12'; archive = $archive; install_directory = $root; data_directory = $data; targets = @($targetList); aimami_proxy = 'disabled' }
    if ($PlanOnly) { $plan | ConvertTo-Json -Compress; exit 0 }

    $stage = Join-Path ([IO.Path]::GetTempPath()) "zulong-source-stage-$([guid]::NewGuid().ToString('N'))"
    [void]$script:TempPaths.Add($stage)
    New-Item -ItemType Directory -Force -Path $stage | Out-Null
    Expand-Archive -LiteralPath $archive -DestinationPath $stage -Force
    $payloadRoot = Get-ChildItem -LiteralPath $stage -Directory | Select-Object -First 1
    if (-not $payloadRoot) { throw 'Source archive has no payload root.' }
    $newRoot = "$root.new-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $root) | Out-Null
    Copy-Item -LiteralPath $payloadRoot.FullName -Destination $newRoot -Recurse -Force
    $venv = Join-Path $newRoot '.venv'
    & $python.Exe @($python.Args) -m venv $venv
    $venvPython = Join-Path $venv 'Scripts\python.exe'
    if (-not (Test-Path -LiteralPath $venvPython -PathType Leaf)) { throw 'Python 3.12 virtual environment was not created.' }
    & $venvPython -m pip install --require-hashes -r (Join-Path $newRoot 'requirements-dev.lock')
    & $venvPython -m pip install --no-deps --no-build-isolation $newRoot

    $backup = "$root.backup-$([guid]::NewGuid().ToString('N'))"
    if (Test-Path -LiteralPath $root) { Move-Item -LiteralPath $root -Destination $backup }
    Move-Item -LiteralPath $newRoot -Destination $root
    $env:ZULONG_MEMORY_DATA_DIR = $data
    $env:ZULONG_MEMORY_MODEL_ROOT = Join-Path $root 'models'
    $env:ZULONG_MEMORY_PLUGIN_DIR = $root
    $cli = Join-Path (Join-Path $root '.venv') 'Scripts\python.exe'
    try {
        & $cli -m zulong_memory_mcp.cli runtime install --data-dir $data | Out-Host
        if (-not $NoRuntimeStart) { & $cli -m zulong_memory_mcp.cli runtime start --data-dir $data | Out-Host }
        if (-not $SkipHostInstall) { foreach ($target in $targetList) { & $cli -m zulong_memory_mcp.cli host install --target $target --data-dir $data | Out-Host } }
        if (-not $NoRuntimeStart) { & $cli -m zulong_memory_mcp.cli doctor --all --data-dir $data | Out-Host }
    }
    catch {
        $failed = "$root.failed-$([guid]::NewGuid().ToString('N'))"
        Move-Item -LiteralPath $root -Destination $failed -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $backup) { Move-Item -LiteralPath $backup -Destination $root -Force }
        throw
    }
    [ordered]@{ success = $true; native = $false; version = [string]$manifest.version; install_directory = $root; data_directory = $data; targets = @($targetList); aimami_proxy = 'disabled' } | ConvertTo-Json -Compress
}
catch {
    if ($newRoot -and (Test-Path -LiteralPath $newRoot)) {
        Remove-Item -LiteralPath $newRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    [ordered]@{ success = $false; error = $_.Exception.Message; native = $false; rollback = 'previous installation is preserved until final swap' } | ConvertTo-Json -Compress
    exit 1
}
finally {
    if (-not $KeepTemp) { foreach ($path in $script:TempPaths) { Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue } }
}
