param(
    [Parameter(Mandatory=$true)][int]$ParentPid,
    [Parameter(Mandatory=$true)][string]$Archive,
    [Parameter(Mandatory=$true)][string]$InstallDir,
    [Parameter(Mandatory=$true)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$ExpectedHash,
    [switch]$ValidateOnly
)
$ErrorActionPreference = 'Stop'
$log = Join-Path (Split-Path -Parent $Archive) 'update.log'
$stage = $null
$backup = $null
$replaced = @()
try {
    if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ine $ExpectedHash) { throw 'Hash paket tidak cocok.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    $required = @('RumahSinggah.exe', 'RumahSinggah.pck')
    try {
        foreach ($name in $required) {
            $matches = @($zip.Entries | Where-Object { $_.FullName -ceq $name })
            if ($matches.Count -ne 1 -or $matches[0].Length -le 0) { throw "Paket tidak lengkap: $name" }
        }
        foreach ($entry in $zip.Entries) {
            if ($entry.FullName.Contains('..') -or $entry.FullName.Contains('/') -or $entry.FullName.Contains('\') -or $entry.FullName.Contains(':')) { throw 'Jalur arsip tidak valid.' }
        }
        if ($ValidateOnly) { Write-Output 'Paket Windows valid.'; exit 0 }
        $InstallDir = [IO.Path]::GetFullPath($InstallDir)
        if (!(Test-Path -LiteralPath (Join-Path $InstallDir 'RumahSinggah.exe'))) { throw 'Folder game tidak ditemukan.' }
        $running = Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
        if ($null -ne $running) {
            if ([IO.Path]::GetFullPath($running.Path) -ine (Join-Path $InstallDir 'RumahSinggah.exe')) { throw 'Proses game tidak cocok.' }
            if (!$running.WaitForExit(60000)) { throw 'Game belum ditutup. Coba lagi setelah menutup game.' }
        }
        $stage = Join-Path $InstallDir ('.update-' + [guid]::NewGuid().ToString('N'))
        $backup = Join-Path $stage 'backup'
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        foreach ($name in $required) {
            $target = Join-Path $InstallDir $name
            if ((Test-Path -LiteralPath $target) -and ((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Berkas game tidak boleh berupa link.' }
            $entry = $zip.GetEntry($name)
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $stage $name), $false)
        }
    } finally { $zip.Dispose() }
    foreach ($name in $required) {
        $target = Join-Path $InstallDir $name
        if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $target -Destination (Join-Path $backup $name) }
        $replaced += $name
        Copy-Item -LiteralPath (Join-Path $stage $name) -Destination $target -Force
    }
    Start-Process -FilePath (Join-Path $InstallDir 'RumahSinggah.exe') -WorkingDirectory $InstallDir
    'Pembaruan berhasil dipasang.' | Set-Content -LiteralPath $log
} catch {
    foreach ($name in $replaced) {
        $previous = Join-Path $backup $name
        if (Test-Path -LiteralPath $previous) { Copy-Item -LiteralPath $previous -Destination (Join-Path $InstallDir $name) -Force -ErrorAction SilentlyContinue }
    }
    $message = "Pembaruan gagal. Berkas sebelumnya dipertahankan. Simpan game berada di folder data pengguna.`n" + $_.Exception.Message
    $message | Set-Content -LiteralPath $log
    try {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show($message, 'Rumah Singgah') | Out-Null
    } catch {}
    exit 1
} finally {
    if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}
