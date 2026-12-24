# Dashboard server for the Firebase One-Click Kit. Listens on 127.0.0.1 only. Keep this file ASCII.
# Started by dash_launch.ps1. Signal files in WorkDir: listening, ready, fail, busy, abort.
param(
    [Parameter(Mandatory = $true)][string]$WorkDir,
    [ValidateSet('home', 'install', 'uninstall')][string]$Screen = 'home'
)
$ErrorActionPreference = 'Stop'
# child cmd windows must not run programs that merely sit in the kit folder
$env:NoDefaultCurrentDirectoryInExePath = '1'
$root = Split-Path -Parent $PSScriptRoot
$script:lastPing = Get-Date
$script:byeAt = $null
$script:browser = $null
$script:quit = $false
$script:listener = $null
$script:mutex = $null
$script:child = $null
$script:childLog = $null
$script:childAct = $null
$script:childEnd = Get-Date
$script:runSeq = 0
$utf8Strict = New-Object Text.UTF8Encoding($false, $true)
$cp949 = [Text.Encoding]::GetEncoding(949)
Remove-Item Env:\KIT_GUI -ErrorAction SilentlyContinue

function Write-Mark([string]$name, [string]$text) {
    try { [IO.File]::WriteAllText((Join-Path $WorkDir $name), $text) } catch {}
}

# Current PATH first, then the registry entries (picks up a fresh Node.js install)
function Update-Path {
    if ($env:KIT_NO_REGPATH) { return }
    $all = New-Object System.Collections.ArrayList
    $reg = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    foreach ($part in (($env:Path + ';' + [Environment]::ExpandEnvironmentVariables($reg)) -split ';')) {
        if ($part -and (-not $all.Contains($part))) { [void]$all.Add($part) }
    }
    $env:Path = $all -join ';'
}

function Add-NpmPrefix {
    if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { return }
    $prefix = Get-ToolLine 'npm config get prefix'
    if (-not $prefix) { $prefix = Join-Path $env:APPDATA 'npm' }
    if (($env:Path -split ';') -notcontains $prefix) { $env:Path = $prefix + ';' + $env:Path }
}

# first output line of a tool, or $null; a tool that does not answer in time is ended
function Get-ToolLine([string]$line) {
    try {
        $psi = New-Object Diagnostics.ProcessStartInfo $env:ComSpec, ('/d /s /c "' + $line + ' 2>nul"')
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.StandardOutputEncoding = [Console]::OutputEncoding
        $p = [Diagnostics.Process]::Start($psi)
        $p.StandardInput.Close()
        $read = $p.StandardOutput.ReadToEndAsync()
        if (-not $p.WaitForExit(10000)) { Stop-Tree $p; return $null }
        if ($p.ExitCode -ne 0 -or -not $read.Wait(2000)) { return $null }
        $first = @($read.Result -split "`r?`n")[0]
        if (-not $first) { return $null }
        return $first.Trim()
    } catch { return $null }
}

function Get-ToolVersion([string]$name, [string]$arg) {
    if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { return $null }
    return (Get-ToolLine "$name $arg")
}

# only yes/no; the file content (tokens) never leaves this function
function Test-LoggedIn {
    $cfg = Join-Path $env:USERPROFILE '.config\configstore\firebase-tools.json'
    if (-not (Test-Path -LiteralPath $cfg)) { return $false }
    # locked means firebase is writing it right now, so it is in use
    try { $txt = [IO.File]::ReadAllText($cfg) } catch { return $true }
    return [bool]($txt -match '"user"' -or $txt -match '"tokens"')
}

function Get-Status {
    Update-Path
    Add-NpmPrefix
    return @{
        node = (Get-ToolVersion 'node' '-v')
        npm = (Get-ToolVersion 'npm' '-v')
        firebase = (Get-ToolVersion 'firebase' '--version')
        loggedIn = (Test-LoggedIn)
        hasProject = (Test-Path -LiteralPath (Join-Path $root 'firebase.json'))
        kitDir = $root
        screen = $Screen
        running = (Test-JobRunning)
        act = $script:childAct
    }
}

function Test-JobRunning { return ($script:child -ne $null -and -not $script:child.HasExited) }

function Find-Browser {
    foreach ($p in @(
            "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
            "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
            "$env:LOCALAPPDATA\Microsoft\Edge\Application\msedge.exe",
            "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
            "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
            "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}

# msImplicitSignin off: otherwise Edge signs this temporary profile into the Windows account and syncs
function Get-BrowserArgs([string]$dir, [int]$port, [string]$token) {
    return ('--app=http://127.0.0.1:' + $port + '/?k=' + $token + ' --user-data-dir="' + (Join-Path $dir 'profile') +
        '" --no-first-run --no-default-browser-check --disable-features=msImplicitSignin --window-size=1100,860')
}

function Open-Window {
    if ($env:KIT_NO_BROWSER) { Add-Content -LiteralPath (Join-Path $WorkDir 'window.log') -Value 'open'; return }
    $script:browser = Start-Process -FilePath $exe -ArgumentList (Get-BrowserArgs $WorkDir $port $token) -PassThru
}

# a second start leaves a flag: reopen only when our window is really gone
function Test-Reopen {
    if (-not (Test-Path -LiteralPath $reopenFlag)) { return }
    Remove-Item -LiteralPath $reopenFlag -Force -ErrorAction SilentlyContinue
    if ($script:byeAt -or ($script:browser -and $script:browser.HasExited)) {
        Open-Window
        $script:byeAt = $null; $script:lastPing = Get-Date
    }
}

function Stop-Tree($p) {
    if ($p -ne $null -and -not $p.HasExited) {
        try { & "$env:SystemRoot\System32\taskkill.exe" /PID $p.Id /T /F | Out-Null } catch {}
    }
}

# ---------- jobs: a fixed list only, the page never sends a command line ----------
$readJobs = @{
    'whoami' = 'firebase login:list --non-interactive'
    'logout' = 'firebase logout --non-interactive'
    'version' = 'firebase --version'
    'node' = '(call node -v && call npm -v && call firebase --version)'
    'checknew' = 'npm view firebase-tools version'
    'projects' = 'firebase projects:list --json --non-interactive'
    'current' = 'firebase use --non-interactive'
    'sites' = 'firebase hosting:sites:list --non-interactive'
    'logs' = 'firebase functions:log --non-interactive'
    'where' = 'where firebase'
}
$deployJobs = @{
    'deploy' = 'firebase deploy --non-interactive'
    'deploy-hosting' = 'firebase deploy --only hosting --non-interactive'
    'deploy-functions' = 'firebase deploy --only functions --non-interactive'
}
# RUN.bat menu number for each button (the black window still asks its own questions)
$terminalItems = @{
    'logout' = 2; 'whoami' = 3; 'update' = 5; 'version' = 6; 'node' = 7; 'checknew' = 8
    'init' = 9; 'projects' = 10; 'use' = 11; 'current' = 12; 'serve' = 13; 'emulators' = 14; 'deploy' = 15
    'deploy-hosting' = 16; 'deploy-functions' = 17; 'sites' = 18; 'logs' = 19; 'help' = 20; 'where' = 24; 'custom' = 25
}
# not Start-Process: its -WorkingDirectory reads [ ] in a folder name as wildcards
function Start-Console([string]$arguments) {
    $psi = New-Object Diagnostics.ProcessStartInfo $env:ComSpec, $arguments
    $psi.WorkingDirectory = $root
    if ($env:KIT_HIDE_WINDOW) { $psi.WindowStyle = 'Hidden' }
    [Diagnostics.Process]::Start($psi) | Out-Null
}

$terminalBats = @{ 'install' = 'INSTALL.bat'; 'uninstall' = 'UNINSTALL.bat' }
# these close their window by themselves when they succeed
$terminalDirect = @{ 'login' = 'firebase login'; 'reauth' = 'firebase login --reauth' }

function Test-Missing([string]$act) {
    $needs = @('login', 'reauth', 'whoami', 'logout', 'version', 'projects', 'use', 'current', 'sites', 'logs', 'where') + @($deployJobs.Keys)
    if ($needs -cnotcontains $act) { return $false }
    Update-Path
    Add-NpmPrefix
    return (-not (Get-Command firebase -CommandType Application, ExternalScript -ErrorAction SilentlyContinue))
}

function Start-Run([string]$act, [string]$line, [hashtable]$extra, [int]$limit) {
    Update-Path
    Add-NpmPrefix
    $script:runSeq++
    $script:childLog = Join-Path $WorkDir ('run-' + $script:runSeq + '.log')
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $psi.Arguments = '/d /s /c "' + $line + ' >"' + $script:childLog + '" 2>&1"'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.WorkingDirectory = $root
    if ($extra) { foreach ($k in $extra.Keys) { $psi.EnvironmentVariables[$k] = [string]$extra[$k] } }
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.StandardInput.Close()
    $script:child = $p
    $script:childAct = $act
    $script:childEnd = (Get-Date).AddSeconds($limit)
}

# returns an error word, or '' when the job started
function Invoke-Run($body) {
    $act = [string]$body.act
    $readLimit = 120
    if ($env:KIT_LIMIT_SECONDS) { $readLimit = [int]$env:KIT_LIMIT_SECONDS }
    $confirmed = ([string]$body.confirm -ceq 'YES')
    if ($readJobs.ContainsKey($act)) { Start-Run $act $readJobs[$act] $null $readLimit; return '' }
    if ($act -ceq 'update') { Start-Run $act 'npm install -g firebase-tools' $null 1800; return '' }
    if ($act -ceq 'use') {
        $id = [string]$body.project
        if ($id -cnotmatch '^[a-z0-9][a-z0-9-]{3,39}\z') { return 'project' }
        Start-Run $act "firebase use $id --non-interactive" $null $readLimit; return ''
    }
    if ($deployJobs.ContainsKey($act)) {
        if (-not $confirmed) { return 'confirm' }
        if (-not (Test-Path -LiteralPath (Join-Path $root 'firebase.json'))) { return 'no-project' }
        $line = $deployJobs[$act]
        $id = [string]$body.project
        if ($id) {
            # deploy exactly where the confirm screen said, even if another window changed it
            if ($id -cnotmatch '^[a-z0-9][a-z0-9-]{3,39}\z') { return 'project' }
            $line += " --project $id"
        }
        Start-Run $act $line $null 1800; return ''
    }
    if ($act -ceq 'install') {
        $node = 'N'; if ($body.nodeAuto) { $node = 'Y' }
        Start-Run $act ('"' + (Join-Path $root 'INSTALL.bat') + '" --classic') @{ KIT_GUI = '1'; KIT_ANS_NODE = $node } 1800; return ''
    }
    if ($act -ceq 'uninstall') {
        if (-not $confirmed) { return 'confirm' }
        $backup = 'N'; if ($body.backup) { $backup = 'Y' }
        Start-Run $act ('"' + (Join-Path $root 'UNINSTALL.bat') + '" --classic') @{ KIT_GUI = '1'; KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = $backup } 1800; return ''
    }
    return 'act'
}

function Test-JobLimit {
    if ((Test-JobRunning) -and ((Get-Date) -gt $script:childEnd)) { Stop-Tree $script:child }
}

# node tools write UTF-8, the batch files write CP949: decide line by line
function Convert-LogLine([byte[]]$bytes) {
    try { return $utf8Strict.GetString($bytes) } catch { return $cp949.GetString($bytes) }
}

# 'firebase use' prints the id on its own line; notices may follow it
function Find-ProjectId {
    $found = $null
    foreach ($line in [IO.File]::ReadAllLines($script:childLog)) {
        if ($line.Trim() -cmatch '^[a-z0-9-]{4,40}\z') { $found = $line.Trim() }
    }
    return $found
}

function Read-Log([long]$from) {
    $text = New-Object Text.StringBuilder
    $off = $from
    $running = Test-JobRunning
    if ($script:childLog -and (Test-Path -LiteralPath $script:childLog)) {
        $fs = New-Object IO.FileStream($script:childLog, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            if ($from -ge 0 -and $from -lt $fs.Length) {
                [void]$fs.Seek($from, [IO.SeekOrigin]::Begin)
                $buf = New-Object byte[] ([int]($fs.Length - $from))
                $read = $fs.Read($buf, 0, $buf.Length)
                $end = $read
                if ($running -and $read -gt 0) { $end = [Array]::LastIndexOf($buf, [byte]10, $read - 1) + 1 }
                $start = 0
                while ($start -lt $end) {
                    $nl = [Array]::IndexOf($buf, [byte]10, $start, $end - $start)
                    $stop = $end; if ($nl -ge 0) { $stop = $nl + 1 }
                    $line = New-Object byte[] ($stop - $start)
                    [Array]::Copy($buf, $start, $line, 0, $line.Length)
                    [void]$text.Append((Convert-LogLine $line))
                    $start = $stop
                }
                $off = $from + $end
            }
        } finally { $fs.Close() }
    }
    $rc = $null
    if ($script:child -ne $null -and -not $running) { $rc = $script:child.ExitCode }
    $project = $null
    if ($script:childAct -ceq 'current' -and $rc -ne $null -and $rc -eq 0) { $project = Find-ProjectId }
    $latest = $null; $mine = $null
    if ($script:childAct -ceq 'checknew' -and $rc -ne $null -and $rc -eq 0) {
        $latest = [string](@([IO.File]::ReadAllLines($script:childLog) | Where-Object { $_ -match '^\d+\.\d+\.\d+' }) | Select-Object -Last 1)
        $mine = [string](Get-ToolVersion 'firebase' '--version')
    }
    return @{ off = $off; text = $text.ToString(); running = $running; rc = $rc; act = $script:childAct; project = $project; latest = $latest; mine = $mine }
}

# returns $false when the button has no black window
function Open-Terminal([string]$act) {
    if ($terminalDirect.ContainsKey($act)) {
        $line = $terminalDirect[$act] + ' || pause'
        if ($env:KIT_NO_WINDOW) {
            $gui = 'no'; if ($env:KIT_GUI) { $gui = 'yes' }
            Add-Content -LiteralPath (Join-Path $WorkDir 'terminal.log') -Value ($line + ' gui=' + $gui)
            return $true
        }
        Update-Path
        Add-NpmPrefix
        Start-Console ('/s /c "' + $line + '"')
        return $true
    }
    if ($terminalBats.ContainsKey($act)) { $bat = Join-Path $root $terminalBats[$act]; $rest = '--classic' }
    elseif ($terminalItems.ContainsKey($act)) { $bat = Join-Path $root 'RUN.bat'; $rest = '--classic ' + $terminalItems[$act] }
    else { return $false }
    if ($env:KIT_NO_WINDOW) {
        $gui = 'no'; if ($env:KIT_GUI) { $gui = 'yes' }
        Add-Content -LiteralPath (Join-Path $WorkDir 'terminal.log') -Value ('"' + $bat + '" ' + $rest + ' gui=' + $gui)
        return $true
    }
    Start-Console ('/s /k ""' + $bat + '" ' + $rest + '"')
    return $true
}

function Open-Target([string]$kind) {
    $map = @{ web = 'https://console.firebase.google.com/'; docs = 'https://firebase.google.com/docs/cli'; folder = $root }
    if (-not $map.ContainsKey($kind)) { return $false }
    if (-not $env:KIT_NO_WINDOW) {
        if ($kind -eq 'folder') { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $root + '"') }
        else { Start-Process -FilePath $map[$kind] }
    }
    return $true
}

function Send-Reply($ctx, [string]$body, [string]$type, [int]$code, [string]$csp) {
    $b = [Text.Encoding]::UTF8.GetBytes($body)
    $r = $ctx.Response
    $r.StatusCode = $code
    $r.ContentType = $type + '; charset=utf-8'
    $r.Headers.Add('Cache-Control', 'no-store')
    $r.Headers.Add('X-Content-Type-Options', 'nosniff')
    if ($csp) { $r.Headers.Add('Content-Security-Policy', $csp) }
    $r.ContentLength64 = $b.Length
    $r.OutputStream.Write($b, 0, $b.Length)
    $r.OutputStream.Close()
}

function Send-Json($ctx, $obj, [int]$code = 200) {
    Send-Reply $ctx (ConvertTo-Json -InputObject $obj -Compress -Depth 6) 'application/json' $code ''
}

function Read-Body($req) {
    $sr = New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)
    $t = $sr.ReadToEnd()
    if ($t) { return (ConvertFrom-Json -InputObject $t) }
    return $null
}

function Invoke-Api($ctx, [string]$path, $req) {
    $get = ($req.HttpMethod -eq 'GET')
    if ($path -eq '/api/status' -and $get) { Send-Json $ctx (Get-Status); return }
    if ($path -eq '/api/log' -and $get) {
        $from = [long]0
        [void][long]::TryParse([string]$req.QueryString['from'], [ref]$from)
        Send-Json $ctx (Read-Log $from); return
    }
    if ($req.HttpMethod -ne 'POST') { Send-Json $ctx @{ err = 'method' } 405; return }
    if ($path -eq '/api/ping') {
        $script:lastPing = Get-Date; $script:byeAt = $null
        if (-not (Test-Path -LiteralPath (Join-Path $WorkDir 'ready'))) { Write-Mark 'ready' 'ok' }
        Send-Json $ctx @{ ok = $true }; return
    }
    if ($path -eq '/api/bye') { $script:byeAt = Get-Date; Send-Json $ctx @{ ok = $true }; return }
    if ($path -eq '/api/quit') { $script:quit = $true; Send-Json $ctx @{ ok = $true }; return }
    $body = Read-Body $req
    if ($path -eq '/api/run') {
        if (Test-JobRunning) { Send-Json $ctx @{ err = 'busy' } 409; return }
        if (Test-Missing ([string]$body.act)) { Send-Json $ctx @{ err = 'no-firebase' } 400; return }
        $err = Invoke-Run $body
        if ($err) { Send-Json $ctx @{ err = $err } 400 } else { Send-Json $ctx @{ ok = $true } }
        return
    }
    if ($path -eq '/api/stop') {
        if ((Test-JobRunning) -and (@('install', 'uninstall', 'update') -contains $script:childAct)) { Send-Json $ctx @{ err = 'no-stop' } 400; return }
        Stop-Tree $script:child
        Send-Json $ctx @{ ok = $true }; return
    }
    if ($path -eq '/api/terminal') {
        if (@('login', 'reauth') -ccontains [string]$body.act -and (Test-Missing ([string]$body.act))) { Send-Json $ctx @{ err = 'no-firebase' } 400; return }
        if (Open-Terminal ([string]$body.act)) { Send-Json $ctx @{ ok = $true } } else { Send-Json $ctx @{ err = 'act' } 400 }
        return
    }
    if ($path -eq '/api/open') {
        if (Open-Target ([string]$body.kind)) { Send-Json $ctx @{ ok = $true } } else { Send-Json $ctx @{ err = 'kind' } 400 }
        return
    }
    Send-Json $ctx @{ err = 'route' } 404
}

function Test-Exit {
    if (Test-Path -LiteralPath (Join-Path $WorkDir 'abort')) { return $true }
    if (Test-JobRunning) { return $false }
    if ($script:quit) { return $true }
    $now = Get-Date
    if ($script:byeAt -and (($now - $script:byeAt).TotalSeconds -gt 6)) { return $true }
    if ($script:browser -and $script:browser.HasExited -and (($now - $script:lastPing).TotalSeconds -gt 15)) { return $true }
    if (($now - $script:lastPing).TotalSeconds -gt 300) { return $true }
    return $false
}

$owned = $false
try {
    $sha = [Security.Cryptography.SHA1]::Create()
    $hash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($root.ToLowerInvariant())) | ForEach-Object { $_.ToString('x2') })
    $script:mutex = New-Object Threading.Mutex($true, ('Local\FirebaseKitDashboard_' + $hash), [ref]$owned)
    $reopenFlag = Join-Path ([IO.Path]::GetTempPath()) ('fbkit-dash-reopen-' + $hash)
    if (-not $owned) {
        # ask the running one to show its window; if it is just ending, take over instead
        Set-Content -LiteralPath $reopenFlag -Value 'x' -ErrorAction SilentlyContinue
        for ($i = 0; $i -lt 30 -and -not $owned -and (Test-Path -LiteralPath $reopenFlag); $i++) {
            try { $owned = $script:mutex.WaitOne(200) } catch [Threading.AbandonedMutexException] { $owned = $true }
        }
        if (-not $owned) { Write-Mark 'busy' 'busy'; exit 0 }
    }
    Remove-Item -LiteralPath $reopenFlag -Force -ErrorAction SilentlyContinue

    $page = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'dashboard.html'), [Text.Encoding]::UTF8)
    $exe = $null
    if (-not $env:KIT_NO_BROWSER) { $exe = Find-Browser; if (-not $exe) { throw 'no-browser' } }

    $tb = New-Object byte[] 16
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($tb)
    $token = -join ($tb | ForEach-Object { $_.ToString('x2') })
    $port = 0
    for ($i = 0; $i -lt 40 -and -not $script:listener; $i++) {
        $try = Get-Random -Minimum 20000 -Maximum 60000
        $l = New-Object System.Net.HttpListener
        $l.Prefixes.Add("http://127.0.0.1:$try/")
        try { $l.Start(); $script:listener = $l; $port = $try } catch { $l.Close() }
    }
    if (-not $script:listener) { throw 'no-port' }
    Update-Path
    Add-NpmPrefix
    Write-Mark 'listening' "$port $token"
    Open-Window

    while ($true) {
        $ar = $script:listener.BeginGetContext($null, $null)
        $got = $false
        while (-not $got) {
            $got = $ar.AsyncWaitHandle.WaitOne(500)
            Test-JobLimit
            Test-Reopen
            if (-not $got -and (Test-Exit)) { break }
        }
        if (-not $got) { break }
        $ctx = $script:listener.EndGetContext($ar)
        try {
            $req = $ctx.Request
            $path = $req.Url.AbsolutePath
            $k = $req.QueryString['k']
            if (-not $k) { $k = $req.Headers['X-Kit-Token'] }
            if (($req.Headers['Host'] -ne "127.0.0.1:$port") -or ($k -cne $token)) {
                Send-Json $ctx @{ err = 'auth' } 403
            } elseif ($path -eq '/') {
                $nonce = [Guid]::NewGuid().ToString('N')
                $html = $page.Replace('__KIT_TOKEN__', $token).Replace('__KIT_NONCE__', $nonce)
                $csp = "default-src 'none'; script-src 'nonce-$nonce'; style-src 'unsafe-inline'; img-src data:; connect-src 'self'; base-uri 'none'; form-action 'none'"
                Send-Reply $ctx $html 'text/html' 200 $csp
            } elseif ($path.StartsWith('/api/')) {
                Invoke-Api $ctx $path $req
            } else {
                Send-Reply $ctx '' 'text/plain' 404 ''
            }
        } catch {
            try { Send-Json $ctx @{ err = 'server' } 500 } catch {}
        }
        if ($script:quit -and -not (Test-JobRunning)) { break }
    }
} catch {
    Write-Mark 'fail' ([string]$_.Exception.Message)
} finally {
    if ($owned) {
        try { if ($script:listener) { $script:listener.Stop(); $script:listener.Close() } } catch {}
        try { if (@('install', 'uninstall', 'update') -notcontains $script:childAct -and -not $deployJobs.ContainsKey([string]$script:childAct)) { Stop-Tree $script:child } } catch {}
        try { Stop-Tree $script:browser } catch {}
        try { Start-Sleep -Milliseconds 800; Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
        try { $script:mutex.ReleaseMutex() } catch {}
    }
}
