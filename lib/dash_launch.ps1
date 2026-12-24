# Opens the dashboard window. Exit 0 = opened (or already open), exit 1 = use the black window instead.
param([ValidateSet('home', 'install', 'uninstall')][string]$Screen = 'home')
$ErrorActionPreference = 'Stop'
try {
    $lib = $PSScriptRoot
    $root = Split-Path -Parent $lib
    # remove the "downloaded from the internet" block, same as start.ps1 does
    # only our own files: the kit may sit directly in a folder full of other downloads
    foreach ($f in @('INSTALL.bat', 'RUN.bat', 'UNINSTALL.bat', '시작하기.bat', 'lib\dash_launch.ps1', 'lib\dash_server.ps1', 'lib\dashboard.html', 'lib\start.ps1')) {
        try { Unblock-File -LiteralPath (Join-Path $root $f) -ErrorAction Stop } catch {}
    }

    $work = Join-Path ([IO.Path]::GetTempPath()) ('fbkit-dash-' + [Guid]::NewGuid().ToString('N').Substring(0, 12))
    New-Item -ItemType Directory -Path $work | Out-Null
    Write-Host ''
    Write-Host '  대시보드 창을 여는 중입니다. 잠시만 기다려 주세요...'

    $server = Join-Path $lib 'dash_server.ps1'
    if (-not (Test-Path -LiteralPath $server)) { throw 'server-missing' }
    $argStr = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $server + '" -WorkDir "' + $work + '" -Screen ' + $Screen
    $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argStr -WindowStyle Hidden -PassThru

    $seconds = 30
    if ($env:KIT_READY_SECONDS) { $seconds = [int]$env:KIT_READY_SECONDS }
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) {
        if (Test-Path -LiteralPath (Join-Path $work 'ready')) { exit 0 }
        if (Test-Path -LiteralPath (Join-Path $work 'busy')) {
            Write-Host '  대시보드가 이미 열려 있습니다. 작업 표시줄에서 창을 확인해 주세요.'
            Start-Sleep -Seconds 4
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
            exit 0
        }
        if ((Test-Path -LiteralPath (Join-Path $work 'fail')) -or $p.HasExited) { break }
        Start-Sleep -Milliseconds 200
    }
    Set-Content -LiteralPath (Join-Path $work 'abort') -Value 'x' -ErrorAction SilentlyContinue
    Write-Host '  대시보드를 열지 못해 예전 방식(검은 창)으로 엽니다.'
    exit 1
} catch {
    Write-Host '  대시보드를 열지 못해 예전 방식(검은 창)으로 엽니다.'
    exit 1
}
