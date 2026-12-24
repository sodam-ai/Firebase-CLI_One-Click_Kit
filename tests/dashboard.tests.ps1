# Tests for the dashboard. No Pester. ASCII only.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tests\dashboard.tests.ps1 [-Only name]
# Every test runs on a COPY of the kit with redirected user folders and fake firebase/npm/node/winget.
param([string]$Only = '')
$ErrorActionPreference = 'Stop'
$Repo = Split-Path -Parent $PSScriptRoot
$KitName = "$([char]0xD0A4)$([char]0xD2B8) $([char]0xC2DC)$([char]0xD5D8) (1)"
$script:pass = 0
$script:failed = @()
$script:sandboxes = @()

function Assert($cond, [string]$msg) { if (-not $cond) { throw $msg } }
function AssertEq($actual, $expected, [string]$msg) { if ($actual -ne $expected) { throw "$msg (expected '$expected', got '$actual')" } }

function Test([string]$name, [scriptblock]$body) {
    if ($Only -and ($name -notlike "*$Only*")) { return }
    $script:sandboxes = @()
    try { & $body; $script:pass++; Write-Host "  ok   $name" }
    catch { $script:failed += $name; Write-Host "  FAIL $name -- $($_.Exception.Message)" }
    finally { foreach ($s in $script:sandboxes) { Remove-Sandbox $s } }
}

function New-Sandbox([string]$kitName = $KitName) {
    $base = Join-Path ([IO.Path]::GetTempPath()) ('fbkit-test-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    $kit = Join-Path $base $kitName
    $bin = Join-Path $base 'bin'
    $userDir = Join-Path $base 'user'
    foreach ($d in $kit, $bin, $userDir, "$base\appdata", "$base\local", "$base\pf", "$base\tmp", "$userDir\.config\configstore") {
        New-Item -ItemType Directory -Force -Path $d | Out-Null
    }
    foreach ($item in Get-ChildItem -LiteralPath $Repo -Force) {
        if (@('.git', '.omc', '.remember', '.superpowers', 'tests', 'docs') -contains $item.Name) { continue }
        if ($item.Name -like '*.log' -or $item.Name -like '*.pdf') { continue }
        Copy-Item -LiteralPath $item.FullName -Destination $kit -Recurse -Force
    }
    Copy-Item -Path (Join-Path $PSScriptRoot 'fakes\*.cmd') -Destination $bin
    $sys = $env:SystemRoot
    $sb = @{
        Base = $base; Root = $kit; Bin = $bin; User = $userDir
        AppData = "$base\appdata"; Local = "$base\local"; FakeLog = "$base\fake.log"
        Login = "$userDir\.config\configstore\firebase-tools.json"
        Procs = @()
        Env = @{
            PATH = "$bin;$sys\System32;$sys;$sys\System32\Wbem;$sys\System32\WindowsPowerShell\v1.0"
            APPDATA = "$base\appdata"; LOCALAPPDATA = "$base\local"; USERPROFILE = $userDir
            ProgramFiles = "$base\pf"; 'ProgramFiles(x86)' = "$base\pf"
            TEMP = "$base\tmp"; TMP = "$base\tmp"; FAKE_LOG = "$base\fake.log"
        }
    }
    Set-Content -LiteralPath $sb.Login -Value '{"user":{"email":"test@example.com"}}'
    $script:sandboxes += $sb
    # safety: never continue if a real firebase/npm could be picked up
    $w = Invoke-Cmd $sb 'where firebase & where npm'
    foreach ($line in ($w.out -split "`r?`n" | Where-Object { $_ })) {
        if ($line -notlike "*\$(Split-Path -Leaf $base)\bin\*") { throw "unsafe sandbox: $line" }
    }
    return $sb
}

# ends one process tree that this test run started; already gone is fine
function Stop-Mine($processId) {
    try { & "$env:SystemRoot\System32\taskkill.exe" /PID $processId /T /F 2>&1 | Out-Null } catch {}
}

function Remove-Sandbox($sb) {
    $needle = Split-Path -Leaf $sb.Base
    foreach ($c in Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*$needle*" }) {
        Stop-Mine $c.ProcessId
    }
    foreach ($p in $sb.Procs) { if (-not $p.HasExited) { Stop-Mine $p.Id } }
    try { Remove-Item -LiteralPath $sb.Base -Recurse -Force -ErrorAction Stop } catch {}
}

function New-Psi($sb, [hashtable]$extra, [string]$file, [string]$arguments) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = $arguments
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    foreach ($k in @('KIT_GUI', 'KIT_ANS_NODE', 'KIT_ANS_CONFIRM', 'KIT_ANS_BACKUP', 'FAKE_FAIL', 'FAKE_SLEEP', 'KIT_NO_BROWSER', 'KIT_NO_WINDOW', 'KIT_HIDE_WINDOW', 'KIT_READY_SECONDS', 'KIT_LIMIT_SECONDS', 'FAKE_PROJECT', 'FAKE_NODE', 'NoDefaultCurrentDirectoryInExePath')) {
        $psi.EnvironmentVariables.Remove($k)
    }
    foreach ($k in $sb.Env.Keys) { $psi.EnvironmentVariables[$k] = [string]$sb.Env[$k] }
    $psi.EnvironmentVariables['KIT_NO_REGPATH'] = '1'
    if ($extra) { foreach ($k in $extra.Keys) { $psi.EnvironmentVariables[$k] = [string]$extra[$k] } }
    $psi.WorkingDirectory = $sb.Root
    return $psi
}

# runs a command line through cmd with stdin closed; output goes to a file (no pipe deadlock)
function Invoke-Cmd($sb, [string]$line, [hashtable]$extra, [int]$timeoutSec = 60) {
    $out = Join-Path $sb.Base ('out-' + [Guid]::NewGuid().ToString('N').Substring(0, 6) + '.txt')
    $psi = New-Psi $sb $extra $env:ComSpec ('/d /c "' + $line + ' >"' + $out + '" 2>&1"')
    if ($line -like '*where *') { $psi.Arguments = '/d /c "(' + $line + ') >"' + $out + '" 2>&1"' }
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.StandardInput.Close()
    if (-not $p.WaitForExit($timeoutSec * 1000)) {
        Stop-Mine $p.Id
        throw "timeout after $timeoutSec s: $line"
    }
    $text = ''
    if (Test-Path -LiteralPath $out) { $text = [IO.File]::ReadAllText($out, [Text.Encoding]::GetEncoding(949)) }
    return @{ rc = $p.ExitCode; out = $text }
}

function Invoke-Bat($sb, [string]$bat, [hashtable]$extra) {
    $e = @{ KIT_GUI = '1' }
    if ($extra) { foreach ($k in $extra.Keys) { $e[$k] = $extra[$k] } }
    # Windows resets ProgramFiles for every new process, so set it inside cmd
    return Invoke-Cmd $sb ('set "ProgramFiles=' + $sb.Base + '\pf"&&"' + (Join-Path $sb.Root $bat) + '" --classic') $e
}

function Get-Calls($sb) {
    if (Test-Path -LiteralPath $sb.FakeLog) { return (Get-Content -LiteralPath $sb.FakeLog -Raw) }
    return ''
}


# ---------- server helpers ----------
function Start-Server($sb, [hashtable]$extra, [string]$screen = 'home') {
    $work = Join-Path $sb.Base ('work-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
    New-Item -ItemType Directory -Path $work | Out-Null
    $e = @{ KIT_NO_BROWSER = '1'; KIT_NO_WINDOW = '1' }
    if ($extra) { foreach ($k in $extra.Keys) { $e[$k] = $extra[$k] } }
    $srv = Join-Path $sb.Root 'lib\dash_server.ps1'
    $psi = New-Psi $sb $e "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" ('-NoProfile -ExecutionPolicy Bypass -File "' + $srv + '" -WorkDir "' + $work + '" -Screen ' + $screen)
    $p = [System.Diagnostics.Process]::Start($psi)
    $sb.Procs += $p
    $until = (Get-Date).AddSeconds(25)
    while (-not (Test-Path -LiteralPath "$work\listening")) {
        if ($p.HasExited -or (Get-Date) -gt $until) { throw 'server did not start' }
        Start-Sleep -Milliseconds 100
    }
    Start-Sleep -Milliseconds 100
    $port, $token = (Get-Content -LiteralPath "$work\listening" -Raw).Trim() -split ' '
    return @{ Proc = $p; Work = $work; Port = $port; Token = $token; Base = "http://127.0.0.1:$port" }
}

function Api($s, [string]$path, $body, [string]$token) {
    if (-not $PSBoundParameters.ContainsKey('token')) { $token = $s.Token }
    $req = [System.Net.HttpWebRequest]::Create($s.Base + $path)
    $req.Proxy = $null
    $req.Timeout = 30000
    $req.Headers.Add('X-Kit-Token', $token)
    if ($body -ne $null) {
        $req.Method = 'POST'
        $req.ContentType = 'application/json'
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $body -Compress))
        $req.ContentLength = $bytes.Length
        $os = $req.GetRequestStream(); $os.Write($bytes, 0, $bytes.Length); $os.Close()
    }
    try { $res = $req.GetResponse() } catch [System.Net.WebException] { $res = $_.Exception.Response; if (-not $res) { throw } }
    $sr = New-Object IO.StreamReader($res.GetResponseStream(), [Text.Encoding]::UTF8)
    $text = $sr.ReadToEnd(); $sr.Close()
    $json = $null
    if ($res.ContentType -like 'application/json*') { $json = ConvertFrom-Json -InputObject $text }
    $out = @{ code = [int]$res.StatusCode; text = $text; json = $json; csp = $res.Headers['Content-Security-Policy'] }
    $res.Close()
    return $out
}

function Wait-Exit($p, [int]$sec) { return $p.WaitForExit($sec * 1000) }

function Get-ServerProcs($sb) {
    $needle = Split-Path -Leaf $sb.Base
    return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*dash_server.ps1*" -and $_.CommandLine -like "*$needle*" })
}

function Invoke-Launch($sb, [hashtable]$extra, [string]$screen = 'home') {
    $l = Join-Path $sb.Root 'lib\dash_launch.ps1'
    return Invoke-Cmd $sb ('powershell -NoProfile -ExecutionPolicy Bypass -File "' + $l + '" -Screen ' + $screen) $extra 60
}

# ---------- Task 1: batch files in GUI mode ----------
Write-Host 'batch files'

Test 'uninstall: cancel returns 9 and changes nothing' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'no' }
    AssertEq $r.rc 9 'exit code'
    Assert (Test-Path -LiteralPath $sb.Login) 'login file must remain'
    Assert ((Get-Calls $sb) -notmatch 'npm uninstall') 'must not uninstall'
}

Test 'uninstall: success returns 0, backup kept, login file removed' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'Y' }
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Assert (-not (Test-Path -LiteralPath $sb.Login)) 'login file must be gone'
    Assert (Test-Path -LiteralPath (Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup')) 'backup missing'
}

Test 'uninstall: failed backup returns 8 before anything is removed' {
    $sb = New-Sandbox
    $dst = Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
    Set-Content -LiteralPath $dst -Value 'old'
    (Get-Item -LiteralPath $dst).IsReadOnly = $true
    try {
        $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'Y' }
        AssertEq $r.rc 8 "exit code`n$($r.out)"
        Assert (Test-Path -LiteralPath $sb.Login) 'login file must remain'
        Assert ((Get-Calls $sb) -notmatch 'npm uninstall|firebase logout') 'nothing may run after a failed backup'
    } finally { (Get-Item -LiteralPath $dst).IsReadOnly = $false }
}

Test 'uninstall: folder that cannot be deleted returns 10' {
    $sb = New-Sandbox
    $dir = Join-Path $sb.AppData 'firebase-tools'
    New-Item -ItemType Directory -Path $dir | Out-Null
    $lock = [IO.File]::Open((Join-Path $dir 'x.lock'), 'Create', 'ReadWrite', 'None')
    try {
        $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'N' }
        AssertEq $r.rc 10 "exit code`n$($r.out)"
    } finally { $lock.Close() }
}

Test 'uninstall: failed npm cache clean returns 10' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'N'; FAKE_FAIL = 'cache clean' }
    AssertEq $r.rc 10 "exit code`n$($r.out)"
}

Test 'uninstall: failed logout returns 10' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'N'; FAKE_FAIL = 'firebase logout' }
    AssertEq $r.rc 10 "exit code`n$($r.out)"
}

Test 'uninstall: program still present returns 5' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'N'; FAKE_FAIL = 'npm uninstall' }
    AssertEq $r.rc 5 "exit code`n$($r.out)"
}

Test 'install: success returns 0' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'INSTALL.bat'
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Assert ((Get-Calls $sb) -match 'npm install -g firebase-tools') 'install not called'
}

Test 'install: npm failure returns 3' {
    $sb = New-Sandbox
    $r = Invoke-Bat $sb 'INSTALL.bat' @{ FAKE_FAIL = 'npm install' }
    AssertEq $r.rc 3 "exit code`n$($r.out)"
}

Test 'install: no node and answer N returns 2, winget not called' {
    $sb = New-Sandbox
    Remove-Item -LiteralPath (Join-Path $sb.Bin 'node.cmd')
    $r = Invoke-Bat $sb 'INSTALL.bat' @{ KIT_ANS_NODE = 'N' }
    AssertEq $r.rc 2 "exit code`n$($r.out)"
    Assert ((Get-Calls $sb) -notmatch 'winget') 'winget must not run'
}

Test 'install: node auto install ok returns 7' {
    $sb = New-Sandbox
    Remove-Item -LiteralPath (Join-Path $sb.Bin 'node.cmd')
    $r = Invoke-Bat $sb 'INSTALL.bat' @{ KIT_ANS_NODE = 'Y' }
    AssertEq $r.rc 7 "exit code`n$($r.out)"
}

Test 'install: node auto install failure returns 8' {
    $sb = New-Sandbox
    Remove-Item -LiteralPath (Join-Path $sb.Bin 'node.cmd')
    $r = Invoke-Bat $sb 'INSTALL.bat' @{ KIT_ANS_NODE = 'Y'; FAKE_FAIL = 'OpenJS' }
    AssertEq $r.rc 8 "exit code`n$($r.out)"
}


# ---------- Task 2: launcher and server ----------
Write-Host 'server'

Test 'server: wrong or missing token is refused' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    AssertEq (Api $s '/api/status' $null '').code 403 'no token'
    AssertEq (Api $s '/api/status' $null 'deadbeef').code 403 'wrong token'
}

Test 'server: status reports tools and login without the login content' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{} 'install'
    $r = Api $s '/api/status'
    AssertEq $r.code 200 'code'
    AssertEq $r.json.firebase '15.0.0' 'firebase version'
    AssertEq $r.json.node 'v22.0.0' 'node version'
    AssertEq $r.json.loggedIn $true 'logged in'
    AssertEq $r.json.hasProject $false 'no firebase.json'
    AssertEq $r.json.screen 'install' 'screen'
    AssertEq $r.json.kitDir $sb.Root 'kit folder'
    Assert ($r.text -notmatch 'test@example.com') 'login file content leaked'
}

Test 'server: ready appears only after the page first calls back' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    $p = Api $s ('/?k=' + $s.Token)
    AssertEq $p.code 200 'page'
    Assert ($p.csp -like "default-src 'none'*") 'CSP missing'
    Assert ($p.text -notmatch '__KIT_') 'placeholders left'
    Assert (-not (Test-Path -LiteralPath "$($s.Work)\ready")) 'ready too early'
    AssertEq (Api $s '/api/ping' @{}).code 200 'ping'
    Assert (Test-Path -LiteralPath "$($s.Work)\ready") 'ready missing after ping'
}

Test 'server: exits shortly after the window says bye' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    Api $s '/api/ping' @{} | Out-Null
    Api $s '/api/bye' @{} | Out-Null
    Assert (Wait-Exit $s.Proc 12) 'server still running'
    Assert (-not (Test-Path -LiteralPath $s.Work)) 'work folder left behind'
}

Test 'launcher: page that never calls back falls back with 1' {
    $sb = New-Sandbox
    $r = Invoke-Launch $sb @{ KIT_NO_BROWSER = '1'; KIT_READY_SECONDS = '4' }
    AssertEq $r.rc 1 "exit code`n$($r.out)"
    Start-Sleep -Seconds 3
    AssertEq @(Get-ServerProcs $sb).Count 0 'server must not stay'
}

Test 'launcher: second start says already open and starts nothing' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    Api $s '/api/ping' @{} | Out-Null
    $r = Invoke-Launch $sb @{ KIT_NO_BROWSER = '1' }
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Start-Sleep -Seconds 2
    AssertEq @(Get-ServerProcs $sb).Count 1 'only the first server'
}


# ---------- Task 3: jobs ----------
Write-Host 'jobs'

function Run-Job($s, $body) {
    $r = Api $s '/api/run' $body
    if ($r.code -ne 200) { return @{ code = $r.code; err = $r.json.err } }
    $off = 0; $text = ''; $until = (Get-Date).AddSeconds(60)
    while ($true) {
        $l = (Api $s "/api/log?from=$off").json
        $off = $l.off; $text += $l.text
        if (-not $l.running) { $l = (Api $s "/api/log?from=$off").json; $text += $l.text; return @{ code = 200; rc = $l.rc; text = $text; latest = $l.latest; mine = $l.mine } }
        if ((Get-Date) -gt $until) { throw 'job did not finish' }
        Start-Sleep -Milliseconds 200
    }
}

$actionTable = @(
    @{ act = 'logout'; line = 'firebase logout --non-interactive' },
    @{ act = 'whoami'; line = 'firebase login:list --non-interactive' },
    @{ act = 'update'; line = 'npm install -g firebase-tools' },
    @{ act = 'version'; line = 'firebase --version' },
    @{ act = 'node'; line = 'node -v' },
    @{ act = 'checknew'; line = 'npm view firebase-tools version' },
    @{ act = 'projects'; line = 'firebase projects:list --json --non-interactive' },
    @{ act = 'current'; line = 'firebase use --non-interactive' },
    @{ act = 'sites'; line = 'firebase hosting:sites:list --non-interactive' },
    @{ act = 'logs'; line = 'firebase functions:log --non-interactive' }
)

Test 'jobs: each button runs the matching command' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    foreach ($row in $actionTable) {
        $r = Run-Job $s @{ act = $row.act }
        AssertEq $r.code 200 "$($row.act) accepted"
        AssertEq $r.rc 0 "$($row.act) exit code"
        Assert ((Get-Calls $sb).Contains($row.line)) "$($row.act): missing call '$($row.line)'`n$(Get-Calls $sb)"
    }
    $r = Run-Job $s @{ act = 'use'; project = 'demo-project-1' }
    Assert ((Get-Calls $sb).Contains('firebase use demo-project-1 --non-interactive')) 'use'
    $r = Run-Job $s @{ act = 'where' }
    AssertEq $r.rc 0 'where'
    Assert ($r.text -like '*firebase.cmd*') 'where output'
}

Test 'jobs: deploy needs exact YES and a firebase.json' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    AssertEq (Run-Job $s @{ act = 'deploy'; confirm = 'YES' }).err 'no-project' 'no project'
    Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
    AssertEq (Run-Job $s @{ act = 'deploy' }).code 400 'no confirm'
    AssertEq (Run-Job $s @{ act = 'deploy'; confirm = 'yes' }).code 400 'lowercase'
    Assert ((Get-Calls $sb) -notmatch 'firebase deploy') 'deployed without YES'
    AssertEq (Run-Job $s @{ act = 'deploy'; confirm = 'YES' }).rc 0 'deploy'
    AssertEq (Run-Job $s @{ act = 'deploy-hosting'; confirm = 'YES' }).rc 0 'hosting'
    AssertEq (Run-Job $s @{ act = 'deploy-functions'; confirm = 'YES' }).rc 0 'functions'
    $c = Get-Calls $sb
    foreach ($l in 'firebase deploy --non-interactive', 'firebase deploy --only hosting --non-interactive', 'firebase deploy --only functions --non-interactive') {
        Assert ($c.Contains($l)) "missing '$l'`n$c"
    }
}

Test 'jobs: uninstall needs exact YES and runs the kit batch file' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    AssertEq (Run-Job $s @{ act = 'uninstall'; confirm = 'yes' }).code 400 'lowercase'
    Assert (Test-Path -LiteralPath $sb.Login) 'removed without YES'
    $r = Run-Job $s @{ act = 'uninstall'; confirm = 'YES'; backup = $true }
    AssertEq $r.rc 0 "uninstall`n$($r.text)"
    Assert (-not (Test-Path -LiteralPath $sb.Login)) 'login file still there'
    Assert (Test-Path -LiteralPath (Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup')) 'backup missing'
}

Test 'jobs: install runs the kit batch file' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    $r = Run-Job $s @{ act = 'install' }
    AssertEq $r.rc 0 "install`n$($r.text)"
    Assert ((Get-Calls $sb) -match 'npm install -g firebase-tools') 'not installed'
}

Test 'jobs: bad project id and unknown action are refused' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    foreach ($bad in 'a&calc', 'ab', 'Demo', '', 'x" & echo pwned & "') {
        AssertEq (Run-Job $s @{ act = 'use'; project = $bad }).code 400 "project '$bad'"
    }
    AssertEq (Run-Job $s @{ act = 'format-disk' }).code 400 'unknown action'
    Assert ((Get-Calls $sb) -notmatch 'firebase use') 'use ran'
}

Test 'jobs: failure is reported with a non-zero code' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_FAIL = 'projects:list' }
    $r = Run-Job $s @{ act = 'projects' }
    AssertEq $r.code 200 'accepted'
    Assert ($r.rc -ne $null -and $r.rc -ne 0) 'failure shown as success'
}

Test 'jobs: only one at a time, install cannot be stopped, bye waits for it' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_SLEEP = 'install' }
    Api $s '/api/ping' @{} | Out-Null
    AssertEq (Api $s '/api/run' @{ act = 'install' }).code 200 'start'
    AssertEq (Api $s '/api/run' @{ act = 'version' }).code 409 'second job'
    AssertEq (Api $s '/api/stop' @{}).code 400 'stop install'
    Api $s '/api/bye' @{} | Out-Null
    Start-Sleep -Seconds 8
    Assert ((Get-Calls $sb) -match 'npm install -g firebase-tools') 'install never ran'
    Assert (Wait-Exit $s.Proc 40) 'server did not exit after the job'
    $log = Get-Content -LiteralPath (Join-Path $sb.Root 'firebase_install.log') -Raw
    Assert ($log -match 'Finished at') 'install was cut off'
}

Test 'jobs: a read job can be stopped' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_SLEEP = 'functions:log' }
    AssertEq (Api $s '/api/run' @{ act = 'logs' }).code 200 'start'
    AssertEq (Api $s '/api/stop' @{}).code 200 'stop'
    Start-Sleep -Seconds 1
    Assert (-not (Api $s '/api/log?from=0').json.running) 'still running'
}

Test 'jobs: a read job over the time limit is ended' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_SLEEP = 'functions:log'; KIT_LIMIT_SECONDS = '2' }
    $r = Run-Job $s @{ act = 'logs' }
    AssertEq $r.code 200 'accepted'
    Assert ($r.rc -ne $null -and $r.rc -ne 0) 'timed-out job shown as success'
}

Test 'jobs: log keeps both CP949 and UTF-8 lines' {
    $sb = New-Sandbox
    $ko = "$([char]0xC124)$([char]0xCE58)"
    $mix = Join-Path $sb.Base 'mix.bin'
    $bytes = [Text.Encoding]::GetEncoding(949).GetBytes("cp949 $ko`r`n") + [Text.Encoding]::UTF8.GetBytes("utf8 $ko`r`n")
    [IO.File]::WriteAllBytes($mix, [byte[]]$bytes)
    Set-Content -LiteralPath (Join-Path $sb.Bin 'firebase.cmd') -Value "@type `"$mix`""
    $s = Start-Server $sb
    $r = Run-Job $s @{ act = 'version' }
    Assert ($r.text.Contains("cp949 $ko")) "cp949 line broken: $($r.text)"
    Assert ($r.text.Contains("utf8 $ko")) "utf8 line broken: $($r.text)"
}

Test 'jobs: black window items open RUN.bat at that number, never in GUI mode' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ KIT_GUI = '1' }
    $want = @{ init = 9; serve = 13; emulators = 14; help = 20; custom = 25 }
    foreach ($k in $want.Keys) { AssertEq (Api $s '/api/terminal' @{ act = $k }).code 200 $k }
    $log = Get-Content -LiteralPath "$($s.Work)\terminal.log"
    foreach ($k in $want.Keys) {
        Assert (@($log | Where-Object { $_ -like "*RUN.bat`" --classic $($want[$k]) *gui=no*" }).Count -eq 1) "${k}: $($log -join '; ')"
    }
    AssertEq (Api $s '/api/terminal' @{ act = 'format-disk' }).code 400 'unknown item'
}

Test 'jobs: open accepts only the known targets' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    foreach ($k in 'web', 'docs', 'folder') { AssertEq (Api $s '/api/open' @{ kind = $k }).code 200 $k }
    AssertEq (Api $s '/api/open' @{ kind = 'url'; url = 'https://example.com' }).code 400 'free url'
}

Test 'jobs: a missing npm is not shown as success in the version check' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_FAIL = 'npm -v' }
    $r = Run-Job $s @{ act = 'node' }
    AssertEq $r.code 200 'accepted'
    Assert ($r.rc -ne 0) 'failure shown as success'
}

Test 'jobs: an update cannot be stopped half way' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{ FAKE_SLEEP = 'install' }
    AssertEq (Api $s '/api/run' @{ act = 'update' }).code 200 'start'
    AssertEq (Api $s '/api/stop' @{}).code 400 'stop update'
}

Test 'jobs: the current project is reported only when the tool printed one' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    AssertEq (Run-Job $s @{ act = 'current' }).rc 0 'exit code'
    Assert (-not (Api $s '/api/log?from=0').json.project) 'empty output must not count as a project'
    $sb2 = New-Sandbox
    $s2 = Start-Server $sb2 @{ FAKE_PROJECT = 'demo-project-1' }
    Run-Job $s2 @{ act = 'current' } | Out-Null
    AssertEq (Api $s2 '/api/log?from=0').json.project 'demo-project-1' 'project id'
}

Test 'RUN.bat --classic number jumps to that item' {
    $sb = New-Sandbox
    $out = Join-Path $sb.Base 'menu.txt'
    $psi = New-Psi $sb @{} $env:ComSpec ('/d /s /c ""' + (Join-Path $sb.Root 'RUN.bat') + '" --classic 6 >"' + $out + '" 2>&1"')
    $p = [System.Diagnostics.Process]::Start($psi)
    $sb.Procs += $p
    Start-Sleep -Seconds 4
    # stdin stays open: the item waits at 'pause'. Kill only this process tree.
    Stop-Mine $p.Id
    $p.WaitForExit(5000) | Out-Null
    $fs = New-Object IO.FileStream($out, 'Open', 'Read', 'ReadWrite')
    $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::GetEncoding(949))
    $text = $sr.ReadToEnd(); $sr.Close()
    Assert ($text -match 'FIREBASE TOOLS VERSION') "item 6 not shown`n$text"
    Assert ($text -notmatch 'MAIN MENU') 'menu shown before the item'
}


# ---------- Task 4: the page ----------
Write-Host 'page'

function Get-Page { return [IO.File]::ReadAllText((Join-Path $Repo 'lib\dashboard.html'), [Text.Encoding]::UTF8) }

function Get-Tiles {
    return @([regex]::Matches((Get-Page), 'data-run="(\d+)" data-kind="(\w+)" data-act="([\w-]+)"') | ForEach-Object {
            @{ run = [int]$_.Groups[1].Value; kind = $_.Groups[2].Value; act = $_.Groups[3].Value }
        })
}

Test 'page: every RUN.bat menu number has a button' {
    $bat = [IO.File]::ReadAllText((Join-Path $Repo 'RUN.bat'), [Text.Encoding]::GetEncoding(949))
    $menu = @([regex]::Matches($bat, 'if "%CHOICE%"=="(\d+)" goto') | ForEach-Object { [int]$_.Groups[1].Value } | Where-Object { $_ -gt 0 })
    Assert ($menu.Count -ge 25) "menu numbers not found: $($menu.Count)"
    $tiles = @(Get-Tiles | ForEach-Object { $_.run })
    foreach ($n in $menu) { Assert ($tiles -contains $n) "menu item $n has no button" }
}

Test 'page: buttons open the matching RUN.bat number in the black window' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    $tiles = @(Get-Tiles | Where-Object { $_.kind -ne 'open' -and $_.act -notin 'login', 'reauth' })
    Assert ($tiles.Count -ge 20) "tiles: $($tiles.Count)"
    foreach ($tile in $tiles) {
        Remove-Item -LiteralPath "$($s.Work)\terminal.log" -ErrorAction SilentlyContinue
        AssertEq (Api $s '/api/terminal' @{ act = $tile.act }).code 200 "terminal $($tile.act)"
        $line = [string](Get-Content -LiteralPath "$($s.Work)\terminal.log")
        Assert ($line -like "*RUN.bat`" --classic $($tile.run) *") "$($tile.act) opens '$line', button says $($tile.run)"
    }
}

Test 'page: buttons that run inside the window are accepted by the server' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
    $tiles = @(Get-Tiles | Where-Object { $_.kind -in 'run', 'deploy' })
    Assert ($tiles.Count -ge 12) "tiles: $($tiles.Count)"
    foreach ($tile in $tiles) { AssertEq (Run-Job $s @{ act = $tile.act; confirm = 'YES' }).code 200 "run $($tile.act)" }
}

Test 'page: install and uninstall open their own batch file again' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    foreach ($k in 'install', 'uninstall') { AssertEq (Api $s '/api/terminal' @{ act = $k }).code 200 $k }
    $log = [string](Get-Content -LiteralPath "$($s.Work)\terminal.log")
    Assert ($log -like '*\INSTALL.bat" --classic *') $log
    Assert ($log -like '*UNINSTALL.bat" --classic *') $log
}

Test 'page: no external resources and no inline handlers' {
    $h = Get-Page
    Assert ($h -notmatch '(src|href)\s*=\s*["'']https?:') 'external src/href'
    Assert ($h -notmatch 'url\(\s*["'']?https?:') 'external css url'
    Assert ($h -notmatch '\son\w+\s*=\s*["'']') 'inline handler (CSP blocks it)'
    Assert ($h -notmatch 'innerHTML') 'server text must not be parsed as HTML'
    Assert ($h -match '<script nonce="__KIT_NONCE__">') 'script nonce'
}

# ---------- fewer steps: no typed words, no extra questions ----------
Write-Host 'fewer steps'

# classic window: type the answer a few seconds after the start, like a person would
function Invoke-Typed($sb, [string]$bat, [string]$answer) {
    $out = Join-Path $sb.Base 'typed.txt'
    $psi = New-Psi $sb @{} $env:ComSpec ('/d /s /c "set "ProgramFiles=' + $sb.Base + '\pf"&&"' + (Join-Path $sb.Root $bat) + '" --classic >"' + $out + '" 2>&1"')
    $p = [System.Diagnostics.Process]::Start($psi)
    $sb.Procs += $p
    Start-Sleep -Seconds 3
    $p.StandardInput.WriteLine($answer)
    $p.StandardInput.Close()
    if (-not $p.WaitForExit(60000)) { Stop-Mine $p.Id; throw "timeout: $bat" }
    return @{ rc = $p.ExitCode; out = [IO.File]::ReadAllText($out, [Text.Encoding]::GetEncoding(949)) }
}

# RUN.bat never ends on its own with redirected input: type, wait, then kill only our tree
function Invoke-Menu($sb, [int]$number, [string]$answer) {
    $psi = New-Psi $sb @{} $env:ComSpec ('/d /s /c ""' + (Join-Path $sb.Root 'RUN.bat') + '" --classic ' + $number + ' >nul 2>&1"')
    $p = [System.Diagnostics.Process]::Start($psi)
    $sb.Procs += $p
    Start-Sleep -Seconds 3
    $p.StandardInput.WriteLine($answer)
    $p.StandardInput.Flush()
    Start-Sleep -Seconds 4
    Stop-Mine $p.Id
}

Test 'fewer steps: uninstall needs only Y and leaves no login copy behind' {
    $sb = New-Sandbox
    $r = Invoke-Typed $sb 'UNINSTALL.bat' 'Y'
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Assert (-not (Test-Path -LiteralPath $sb.Login)) 'not removed'
    Assert (-not (Test-Path -LiteralPath (Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup'))) 'copy made without asking'
}

Test 'fewer steps: uninstall B keeps a settings copy, still one answer' {
    $sb = New-Sandbox
    $r = Invoke-Typed $sb 'UNINSTALL.bat' 'B'
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Assert (-not (Test-Path -LiteralPath $sb.Login)) 'not removed'
    Assert (Test-Path -LiteralPath (Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup')) 'backup missing'
}

Test 'fewer steps: uninstall with just Enter removes nothing' {
    $sb = New-Sandbox
    $r = Invoke-Typed $sb 'UNINSTALL.bat' ''
    AssertEq $r.rc 9 "exit code`n$($r.out)"
    Assert (Test-Path -LiteralPath $sb.Login) 'removed without consent'
}

Test 'fewer steps: install adds Node.js without asking' {
    $sb = New-Sandbox
    Remove-Item -LiteralPath (Join-Path $sb.Bin 'node.cmd')
    $r = Invoke-Typed $sb 'INSTALL.bat' ''
    AssertEq $r.rc 7 "exit code`n$($r.out)"
    Assert ((Get-Calls $sb) -match 'winget install') 'winget not called'
}

Test 'fewer steps: each deploy item needs only Y' {
    foreach ($row in @(@(15, 'firebase deploy'), @(16, 'firebase deploy --only hosting'), @(17, 'firebase deploy --only functions'))) {
        $sb = New-Sandbox
        Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
        Invoke-Menu $sb $row[0] 'Y'
        Assert ((Get-Calls $sb).Contains($row[1])) "item $($row[0]) did not deploy"
    }
}

Test 'fewer steps: deploy with just Enter sends nothing' {
    $sb = New-Sandbox
    Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
    Invoke-Menu $sb 15 ''
    Assert ((Get-Calls $sb) -notmatch 'firebase deploy') 'deployed without consent'
}

Test 'fewer steps: login opens firebase login directly' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    AssertEq (Api $s '/api/terminal' @{ act = 'login' }).code 200 'login'
    AssertEq (Api $s '/api/terminal' @{ act = 'reauth' }).code 200 'reauth'
    $log = @(Get-Content -LiteralPath "$($s.Work)\terminal.log")
    Assert ($log[0] -like 'firebase login || pause *') $log[0]
    Assert ($log[1] -like 'firebase login --reauth || pause *') $log[1]
}

Test 'fewer steps: the page asks for no typing' {
    $h = Get-Page
    Assert ($h -notmatch 'type="text"') 'a text box is left'
}

# ---------- Task 5: double click opens the dashboard ----------
Write-Host 'entry points'

function Start-Bat($sb, [string]$bat, [string]$arguments, [hashtable]$extra) {
    $out = Join-Path $sb.Base ('bat-' + [Guid]::NewGuid().ToString('N').Substring(0, 6) + '.txt')
    $e = @{ KIT_NO_BROWSER = '1'; KIT_NO_WINDOW = '1' }
    if ($extra) { foreach ($k in $extra.Keys) { $e[$k] = $extra[$k] } }
    $psi = New-Psi $sb $e $env:ComSpec ('/d /s /c ""' + (Join-Path $sb.Root $bat) + '" ' + $arguments + ' >"' + $out + '" 2>&1"')
    $p = [System.Diagnostics.Process]::Start($psi)
    $sb.Procs += $p
    return @{ Proc = $p; Out = $out }
}

function Read-Shared([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
    $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::GetEncoding(949))
    $text = $sr.ReadToEnd(); $sr.Close()
    return $text
}

# waits for the server started by a bat file and answers like the page would
function Get-LaunchedServer($sb) {
    $until = (Get-Date).AddSeconds(25)
    while ((Get-Date) -lt $until) {
        $proc = @(Get-ServerProcs $sb)
        if ($proc.Count -and ($proc[0].CommandLine -match '-WorkDir "([^"]+)"')) {
            $work = $Matches[1]
            if (Test-Path -LiteralPath "$work\listening") {
                Start-Sleep -Milliseconds 100
                $port, $token = (Get-Content -LiteralPath "$work\listening" -Raw).Trim() -split ' '
                return @{ Work = $work; Token = $token; Base = "http://127.0.0.1:$port" }
            }
        }
        Start-Sleep -Milliseconds 200
    }
    return $null
}

Test 'entry: each bat file opens the dashboard on its own screen' {
    $start = "$([char]0xC2DC)$([char]0xC791)$([char]0xD558)$([char]0xAE30).bat"
    foreach ($row in @(@('INSTALL.bat', 'install'), @('RUN.bat', 'home'), @('UNINSTALL.bat', 'uninstall'), @($start, 'home'))) {
        $sb = New-Sandbox
        $b = Start-Bat $sb $row[0] ''
        $s = Get-LaunchedServer $sb
        Assert ($s -ne $null) "$($row[0]): no dashboard`n$(Read-Shared $b.Out)"
        AssertEq (Api $s '/api/status').json.screen $row[1] "$($row[0]) screen"
        Api $s '/api/ping' @{} | Out-Null
        Assert (Wait-Exit $b.Proc 15) "$($row[0]): black window stays open`n$(Read-Shared $b.Out)"
        AssertEq $b.Proc.ExitCode 0 "$($row[0]) exit code"
        Assert ((Read-Shared $b.Out) -notmatch 'MAIN MENU|SAFE UNINSTALLER|ONE CLICK INSTALLER') "$($row[0]): old screen also ran"
    }
}

Test 'entry: --classic keeps the black window and starts no server' {
    $sb = New-Sandbox
    $b = Start-Bat $sb 'RUN.bat' '--classic'
    Start-Sleep -Seconds 4
    AssertEq @(Get-ServerProcs $sb).Count 0 'server started'
    Stop-Mine $b.Proc.Id
    Assert ((Read-Shared $b.Out) -match 'MAIN MENU') "no menu`n$(Read-Shared $b.Out)"
}

Test 'entry: without the dashboard files the old screen still works' {
    foreach ($missing in 'lib\dash_server.ps1', 'lib\dash_launch.ps1') {
        $sb = New-Sandbox
        Remove-Item -LiteralPath (Join-Path $sb.Root $missing)
        $b = Start-Bat $sb 'RUN.bat' ''
        Start-Sleep -Seconds 8
        Stop-Mine $b.Proc.Id
        Assert ((Read-Shared $b.Out) -match 'MAIN MENU') "${missing}: no menu`n$(Read-Shared $b.Out)"
    }
}

Test 'entry: the Korean launcher passes --classic to the other bat files' {
    $ps = [IO.File]::ReadAllText((Join-Path $Repo 'lib\start.ps1'), [Text.Encoding]::UTF8)
    $calls = @([regex]::Matches($ps, "Start-Process -FilePath \(Join-Path \`$Root '\w+\.bat'\)[^\r\n]*"))
    AssertEq $calls.Count 3 'calls'
    foreach ($c in $calls) { Assert ($c.Value -like '*-ArgumentList ''--classic''*') $c.Value }
}

Test 'entry: batch files keep CP949 with CRLF' {
    foreach ($f in Get-ChildItem -LiteralPath $Repo -Filter *.bat) {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        for ($i = 0; $i -lt $b.Length; $i++) {
            if ($b[$i] -eq 10 -and ($i -eq 0 -or $b[$i - 1] -ne 13)) { throw "$($f.Name): bare LF at $i" }
        }
        Assert (-not ($b.Length -gt 2 -and $b[0] -eq 0xEF)) "$($f.Name): BOM"
    }
}

Test 'window: Edge must not sign the temporary profile into the Microsoft account' {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Repo 'lib\dash_server.ps1'), [ref]$null, [ref]$null)
    $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-BrowserArgs' }, $true)
    Assert ($fn -ne $null) 'Get-BrowserArgs missing'
    Invoke-Expression $fn.Extent.Text
    $a = Get-BrowserArgs 'C:\w' 41000 'abc'
    Assert ($a -like '*--disable-features=msImplicitSignin*') $a
    Assert ($a -like '*--app=http://127.0.0.1:41000/?k=abc *') $a
    Assert ($a -like '*--user-data-dir="C:\w\profile"*') $a
}

# ---------- review findings ----------
Write-Host 'review findings'

function Set-Downloaded([string]$path) { Set-Content -LiteralPath $path -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3" }
function Test-Downloaded([string]$path) { return [bool](Get-Item -LiteralPath $path -Stream Zone.Identifier -ErrorAction SilentlyContinue) }

Test 'review: opening the dashboard unblocks only the kit files' {
    $sb = New-Sandbox
    $mine = Join-Path $sb.Root 'INSTALL.bat'
    $other = Join-Path $sb.Root 'someone-else.exe'
    Set-Content -LiteralPath $other -Value 'x'
    Set-Downloaded $mine
    Set-Downloaded $other
    Invoke-Launch $sb @{ KIT_NO_BROWSER = '1'; KIT_READY_SECONDS = '2' } | Out-Null
    Assert (-not (Test-Downloaded $mine)) 'kit file still blocked'
    Assert (Test-Downloaded $other) 'a file that is not part of the kit was unblocked'
}

Test 'review: the Korean launcher does not unblock whole folders' {
    $ps = [IO.File]::ReadAllText((Join-Path $Repo 'lib\start.ps1'), [Text.Encoding]::UTF8)
    Assert ($ps -notmatch '(?m)^.*-Recurse.*Unblock-File') 'recursive unblock left'
}

Test 'review: starting again after closing the window opens it again' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    Api $s '/api/ping' @{} | Out-Null
    Api $s '/api/bye' @{} | Out-Null
    $r = Invoke-Launch $sb @{ KIT_NO_BROWSER = '1' }
    AssertEq $r.rc 0 "exit code`n$($r.out)"
    Start-Sleep -Seconds 8
    Assert (-not $s.Proc.HasExited) 'server gone, the user is left with no window'
    Assert (Test-Path -LiteralPath "$($s.Work)\window.log") 'window was not reopened'
}

Test 'review: a second start does not add a window while one is open' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    Api $s '/api/ping' @{} | Out-Null
    Invoke-Launch $sb @{ KIT_NO_BROWSER = '1' } | Out-Null
    Start-Sleep -Seconds 2
    $opened = @(Get-Content -LiteralPath "$($s.Work)\window.log" -ErrorAction SilentlyContinue)
    AssertEq $opened.Count 1 'only the first window'
}

Test 'review: the new version check says which versions it compared' {
    $sb = New-Sandbox
    $s = Start-Server $sb
    $r = Run-Job $s @{ act = 'checknew' }
    AssertEq $r.latest '15.0.0' 'latest'
    AssertEq $r.mine '15.0.0' 'mine'
    Assert ((Get-Page) -match 'res\.latest') 'page ignores the answer'
}

Test 'review: before install, login and jobs say install first' {
    $sb = New-Sandbox
    Remove-Item -LiteralPath (Join-Path $sb.Bin 'firebase.cmd')
    $s = Start-Server $sb
    foreach ($row in @(@('/api/terminal', 'login'), @('/api/terminal', 'reauth'), @('/api/run', 'whoami'), @('/api/run', 'projects'))) {
        $r = Api $s $row[0] @{ act = $row[1] }
        AssertEq $r.code 400 "$($row[1]) code"
        AssertEq $r.json.err 'no-firebase' "$($row[1]) reason"
    }
    AssertEq (Api $s '/api/run' @{ act = 'checknew' }).code 200 'checknew needs npm only'
    Assert ((Get-Page) -match 'no-firebase') 'page has no words for it'
}

Test 'review: a logged out account is not reported as a green success' {
    $h = Get-Page
    Assert ($h -match "act==='whoami'&&S\.info&&!S\.info\.loggedIn") 'whoami'
    Assert ($h -notmatch 'id="cfBackup" checked') 'backup is pre-checked'
}

# ---------- pre-release check ----------
Write-Host 'pre-release check'

Test 'install still runs npm when the log file cannot be written' {
    $sb = New-Sandbox
    New-Item -ItemType Directory -Path (Join-Path $sb.Root 'firebase_install.log') | Out-Null
    $r = Invoke-Bat $sb 'INSTALL.bat' @{}
    Assert ((Get-Calls $sb) -match 'npm install -g firebase-tools') "npm install never ran`n$($r.out)"
    AssertEq $r.rc 0 'exit code'
}

Test 'uninstall still removes the program when the log file cannot be written' {
    $sb = New-Sandbox
    New-Item -ItemType Directory -Path (Join-Path $sb.Root 'firebase_uninstall.log') | Out-Null
    $r = Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES' }
    Assert ((Get-Calls $sb) -match 'npm uninstall -g firebase-tools') "npm uninstall never ran`n$($r.out)"
}

Test 'a second settings copy keeps the first one' {
    $sb = New-Sandbox
    $copy = Join-Path $sb.User 'firebase-kit-backup\firebase-tools.json.backup'
    Set-Content -LiteralPath $sb.Login -Value '{"user":{"email":"first@example.com"}}'
    Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'Y' } | Out-Null
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sb.Login) | Out-Null
    Set-Content -LiteralPath $sb.Login -Value '{}'
    Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'Y' } | Out-Null
    $all = @(Get-ChildItem -LiteralPath (Split-Path -Parent $copy) -Filter 'firebase-tools.json.backup*' | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw })
    Assert (($all -join ' ') -match 'first@example.com') 'the first copy was overwritten'
    AssertEq (Get-Content -LiteralPath $copy -Raw).Trim() '{}' 'the usual name holds the newest copy'
    Assert ((Get-Content -LiteralPath (Join-Path $Repo '.gitignore') -Raw) -match 'firebase-tools\.json\.backup\*') 'older copies must be ignored by git too'
}

Test 'the settings copy is never inside the folder that gets deployed' {
    $sb = New-Sandbox
    Invoke-Bat $sb 'UNINSTALL.bat' @{ KIT_ANS_CONFIRM = 'YES'; KIT_ANS_BACKUP = 'Y' } | Out-Null
    AssertEq @(Get-ChildItem -LiteralPath $sb.Root -Recurse -Force -Filter 'firebase-tools.json*').Count 0 'login data inside the kit folder'
}

# harmless stand-ins: each one only notes that it was run
function Add-Planted($sb) {
    foreach ($n in 'firebase', 'npm', 'node') {
        Set-Content -LiteralPath (Join-Path $sb.Root "$n.cmd") -Encoding ASCII -Value "@echo off`r`necho $n>>`"%~dp0planted.txt`""
    }
}

Test 'the batch files do not run a tool file planted in the kit folder' {
    foreach ($bat in 'INSTALL.bat', 'UNINSTALL.bat') {
        $sb = New-Sandbox
        Add-Planted $sb
        Invoke-Bat $sb $bat @{ KIT_ANS_CONFIRM = 'YES' } | Out-Null
        Assert (-not (Test-Path -LiteralPath (Join-Path $sb.Root 'planted.txt'))) "$bat ran a planted file"
        Assert ((Get-Calls $sb) -match 'npm') "$bat did not reach the real npm"
    }
}

Test 'the window does not run a tool file planted in the kit folder' {
    $sb = New-Sandbox
    Add-Planted $sb
    $s = Start-Server $sb
    Api $s '/api/status' | Out-Null
    AssertEq (Run-Job $s @{ act = 'checknew' }).code 200 'checknew'
    Assert (-not (Test-Path -LiteralPath (Join-Path $sb.Root 'planted.txt'))) 'a planted file was run'
}

Test 'every batch file turns off current-folder program lookup first' {
    foreach ($f in Get-ChildItem -LiteralPath $Repo -Filter '*.bat') {
        $t = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::GetEncoding(949))
        $at = $t.IndexOf('set "NoDefaultCurrentDirectoryInExePath=1"')
        Assert ($at -ge 0 -and $at -lt 400) "$($f.Name) does not set it at the top"
    }
}

Test 'install warns when Node is older than firebase-tools needs' {
    foreach ($row in @(@('v20.11.0', $true), @('v22.0.0', $false))) {
        $sb = New-Sandbox
        $r = Invoke-Bat $sb 'INSTALL.bat' @{ FAKE_NODE = $row[0] }
        AssertEq ($r.out -match '22 or newer') $row[1] "warning for $($row[0])"
    }
}

Test 'a folder name with & is not run as a command' {
    $sb = New-Sandbox 'a & b (1)'
    $r = Invoke-Bat $sb 'INSTALL.bat' @{}
    Assert ($r.out.Contains($sb.Root)) "the folder line is broken`n$($r.out)"
    Assert ((Get-Content -LiteralPath (Join-Path $sb.Root 'firebase_install.log') -Raw).Contains($sb.Root)) 'the log line is broken'
}

Test 'status still answers when a tool hangs' {
    $sb = New-Sandbox
    Set-Content -LiteralPath (Join-Path $sb.Bin 'firebase.cmd') -Encoding ASCII -Value "@echo off`r`nping -n 40 127.0.0.1 >nul"
    $s = Start-Server $sb @{}
    $r = Api $s '/api/status'
    AssertEq $r.code 200 'status'
}

Test 'status still answers while the login file is locked' {
    $sb = New-Sandbox
    $s = Start-Server $sb @{}
    $fs = New-Object IO.FileStream($sb.Login, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { $r = Api $s '/api/status' } finally { $fs.Close() }
    AssertEq $r.code 200 'status'
}

Test 'black window opens when the folder name has [ ]' {
    $sb = New-Sandbox '[dev] kit [1]'
    $s = Start-Server $sb @{ KIT_NO_WINDOW = ''; KIT_HIDE_WINDOW = '1' }
    $r = Api $s '/api/terminal' @{ act = 'node' }
    AssertEq $r.code 200 'terminal'
    Start-Sleep -Seconds 2
    $leaf = Split-Path -Leaf $sb.Base
    $c = @(Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -like "*$leaf*--classic 7*" })
    Assert ($c.Count -ge 1) 'no black window process'
}

Test 'use and deploy refuse a project id that looks like an option' {
    $sb = New-Sandbox
    Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
    $s = Start-Server $sb @{}
    AssertEq (Api $s '/api/run' @{ act = 'use'; project = '--clear' }).code 400 'use --clear'
    AssertEq (Api $s '/api/run' @{ act = 'deploy'; confirm = 'YES'; project = '--force' }).code 400 'deploy --force'
    AssertEq (Api $s '/api/run' @{ act = 'deploy'; confirm = 'YES'; project = 'a b&calc' }).code 400 'deploy injection'
    Assert ((Get-Calls $sb) -notmatch 'firebase (use|deploy)') 'nothing must run'
}

Test 'deploy goes to the project shown on the confirm screen' {
    $sb = New-Sandbox
    Set-Content -LiteralPath (Join-Path $sb.Root 'firebase.json') -Value '{}'
    $s = Start-Server $sb @{}
    Run-Job $s @{ act = 'deploy-hosting'; confirm = 'YES'; project = 'demo-project-1' } | Out-Null
    Assert ((Get-Calls $sb) -match 'deploy --only hosting --non-interactive --project demo-project-1') "calls:`n$(Get-Calls $sb)"
    Assert ((Get-Page) -match 'x\.project=c\.project') 'the page must send the project it showed'
}

Test 'page: stop, missing tool and busy check are reported honestly' {
    $h = Get-Page
    Assert ($h -match "done\('projects',res,stopped\)") 'stopping the project list must say stopped'
    Assert ($h -match "act==='checknew'&&res\.rc===0&&res\.latest&&!res\.mine") 'checking for a new version without the tool must not say success'
    Assert ($h -match "err==='busy'&&tries<") 'the confirm screen must try again while the last check is finishing'
}

Test 'published PDFs carry no link into this PC' {
    foreach ($f in Get-ChildItem -LiteralPath $Repo -Filter *.pdf) {
        $raw = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($f.FullName))
        Assert (-not $raw.Contains('file:///')) "$($f.Name) has a local file link"
    }
}

# ---------- summary ----------
Write-Host ''
Write-Host ("passed {0}, failed {1}" -f $script:pass, $script:failed.Count)
if ($script:failed.Count) { exit 1 }
exit 0
