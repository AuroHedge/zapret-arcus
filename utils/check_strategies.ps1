#Requires -Version 3.0
<#
    Strategy health checker for service.bat's strategy picker.

    Stops the running bypass (zapret service / standalone winws2), starts every
    embedded strategy (service.bat run_strategy <name>) in turn, probes YouTube and Discord through it with
    curl.exe, writes the results to utils\strategy_health.txt and restores the
    original bypass state in a finally block.

    Source is ASCII-only on purpose (Windows PowerShell 5.1 reads BOM-less UTF-8 as ANSI).

    -Mode scan|current     scan all embedded strategies (default) or only the one
                           currently registered for the zapret service
    -StrategyDir <path>    repo folder with service.bat (default: repo root); the
                           strategies are read from service.bat (:load_strategy_names)
    -CacheFile <path>      result file (default: <root>\utils\strategy_health.txt)
    -ProgressFile <path>   optional live progress file polled by tui.ps1 -Scan:
                           '#phase|<text>', '<name>|<badge>|<tone>' (appended as each
                           strategy is tested), '#error|<text>', '#done|<exitcode>'
    -YouTubeUrl <url>      probe URL for YouTube (default: generate_204)
    -DiscordUrl <url>      probe URL for Discord (default: API gateway)
    -TimeoutSec <n>        curl max time per probe in seconds (default 4)
    -StartWaitSec <n>      seconds to wait for winws2 after launching a strategy (default 5)
    -NoRestore             tests only: do not restore the original bypass state
    -DryRun                tests only: probe the current connection once, write nothing
    -Quiet                 do not print per-strategy progress lines

    Cache line format: <name>|<badge>|<tone>|<yt_ms>|<dc_ms>|<unix_ts>
    Badge examples:    YT 36  DC 41   (both work, ms)
                       YT 36  DC --   (Discord blocked)
                       blocked        (neither works)
                       start failed   (winws2 did not start within StartWaitSec)

    Exit codes: 0 = cache written (or DryRun ok), 1 = unexpected error, 2 = not elevated.
#>

param(
    [ValidateSet('scan', 'current')]
    [string]$Mode = 'scan',
    [string]$StrategyDir = '',
    [string]$CacheFile = '',
    [string]$ProgressFile = '',
    [string]$YouTubeUrl = 'https://www.youtube.com/generate_204',
    [string]$DiscordUrl = 'https://discord.com/api/v9/gateway',
    [int]$TimeoutSec = 4,
    [int]$StartWaitSec = 5,
    [switch]$NoRestore,
    [switch]$DryRun,
    [switch]$Quiet
)

# ---------------------------------------------------------------------------
# Pure helpers (dot-source testable)
# ---------------------------------------------------------------------------

function Get-StrategyFiles {
    # The 24 strategies live inside service.bat since follow-up 12. Names are
    # read from its :load_strategy_names block (call :add_strategy_name "<name>"),
    # in picker order; the returned names are bare (no .bat, no path).
    param([string]$Dir)
    if (-not $Dir) { $Dir = (Get-Location).Path }
    $bat = Join-Path $Dir 'service.bat'
    if (-not (Test-Path -LiteralPath $bat)) { return @() }
    $names = New-Object System.Collections.ArrayList
    $inBlock = $false
    try {
        foreach ($line in [IO.File]::ReadAllLines($bat)) {
            if (-not $inBlock) {
                if ($line.Trim() -ieq ':load_strategy_names') { $inBlock = $true }
                continue
            }
            if ($line -match '^\s*:') { break }
            if ($line -match '^\s*call\s+:add_strategy_name\s+"([^"]+)"\s*$') {
                [void]$names.Add($Matches[1])
            }
        }
    } catch {
        return @()
    }
    return @($names)
}

function ConvertFrom-CurlProbeOutput {
    param([string]$Text)
    $result = @{ Code = 0; Ms = -1 }
    if (-not $Text) { return $result }
    $line = ($Text -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
    if (-not $line) { return $result }
    $parts = $line.Trim() -split '\s+'
    if ($parts.Count -lt 2) { return $result }
    $code = 0
    if (-not [int]::TryParse($parts[0], [ref]$code)) { return $result }
    $sec = 0.0
    if (-not [double]::TryParse($parts[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$sec)) {
        return $result
    }
    $result.Code = $code
    if ($code -gt 0) {
        $result.Ms = [int][Math]::Round($sec * 1000.0)
    } else {
        $result.Ms = 0
    }
    return $result
}

function Test-HttpOk {
    param([int]$Code)
    return ($Code -ge 200 -and $Code -le 399)
}

function Format-HealthBadge {
    param(
        [int]$YtMs = -1,
        [int]$DcMs = -1,
        [bool]$Started = $true,
        [int]$YtCode = 0,
        [int]$DcCode = 0
    )
    if (-not $Started) {
        return [pscustomobject]@{ Badge = 'start failed'; Tone = 'bad'; Verdict = 'startfail' }
    }
    $ytOk = (Test-HttpOk $YtCode)
    $dcOk = (Test-HttpOk $DcCode)
    $ytText = if ($ytOk) { [string][Math]::Max(0, $YtMs) } else { '--' }
    $dcText = if ($dcOk) { [string][Math]::Max(0, $DcMs) } else { '--' }
    if ($ytOk -and $dcOk) {
        return [pscustomobject]@{ Badge = "YT $ytText  DC $dcText"; Tone = 'ok'; Verdict = 'ok' }
    }
    if ($ytOk -or $dcOk) {
        return [pscustomobject]@{ Badge = "YT $ytText  DC $dcText"; Tone = 'warn'; Verdict = 'partial' }
    }
    return [pscustomobject]@{ Badge = 'blocked'; Tone = 'bad'; Verdict = 'blocked' }
}

function Read-HealthCache {
    param([string]$Path)
    $map = @{}
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $map }
    try {
        $lines = [IO.File]::ReadAllLines($Path)
    } catch {
        return $map
    }
    foreach ($line in $lines) {
        if (-not $line) { continue }
        $p = $line -split '\|'
        if ($p.Count -lt 6) { continue }
        $name = $p[0]
        $badge = $p[1]
        $tone = $p[2]
        $yt = 0; $dc = 0; [long]$ts = 0
        if (-not [int]::TryParse($p[3], [ref]$yt)) { continue }
        if (-not [int]::TryParse($p[4], [ref]$dc)) { continue }
        if (-not [long]::TryParse($p[5], [ref]$ts)) { continue }
        if (-not $name -or -not $badge) { continue }
        if ($tone -notin @('ok', 'warn', 'bad', 'info', 'off', 'none')) { continue }
        $map[$name] = @{ Badge = $badge; Tone = $tone; YtMs = $yt; DcMs = $dc; UnixTs = $ts }
    }
    return $map
}

function Write-HealthCache {
    param(
        [string]$Path,
        $Rows
    )
    $sb = New-Object System.Text.StringBuilder
    foreach ($row in $Rows) {
        [void]$sb.Append(('{0}|{1}|{2}|{3}|{4}|{5}' -f $row.Name, $row.Badge, $row.Tone, $row.YtMs, $row.DcMs, $row.UnixTs))
        [void]$sb.Append("`n")
    }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $tmp = "$Path.tmp"
    $enc = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($tmp, $sb.ToString(), $enc)
    if (Test-Path -LiteralPath $Path) {
        try {
            [IO.File]::Replace($tmp, $Path, $null)
        } catch {
            [IO.File]::Copy($tmp, $Path, $true)
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        }
    } else {
        Move-Item -LiteralPath $tmp -Destination $Path -Force
    }
}

# ---------------------------------------------------------------------------
# Live progress file (polled by tui.ps1 -Scan while the scan runs)
# ---------------------------------------------------------------------------

function Write-ProgressFileText {
    param([string]$Path, [string]$Text, [switch]$Append)
    if (-not $Path) { return }
    try {
        $dir = Split-Path -Parent $Path
        if ($dir -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
        $enc = New-Object System.Text.UTF8Encoding($false)
        if ($Append) {
            # Append through a FileStream opened with ReadWrite sharing so the
            # reader (tui.ps1) can poll the file while it is being written.
            $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Append, [IO.FileAccess]::Write, $share)
            try {
                $bytes = $enc.GetBytes($Text + "`n")
                $fs.Write($bytes, 0, $bytes.Length)
                $fs.Flush()
            } finally {
                $fs.Close()
            }
        } else {
            [IO.File]::WriteAllText($Path, $Text + "`n", $enc)
        }
    } catch { }
}

function Write-ProgressPhase {
    param([string]$Path, [string]$Text)
    Write-ProgressFileText -Path $Path -Append -Text ("#phase|{0}" -f $Text)
}

function Write-ProgressResult {
    param([string]$Path, [string]$Name, [string]$Badge, [string]$Tone)
    Write-ProgressFileText -Path $Path -Append -Text ("{0}|{1}|{2}" -f $Name, $Badge, $Tone)
}

function Write-ProgressDone {
    param([string]$Path, [int]$Code)
    Write-ProgressFileText -Path $Path -Append -Text ("#done|{0}" -f $Code)
}

function Write-ProgressError {
    param([string]$Path, [string]$Text)
    Write-ProgressFileText -Path $Path -Append -Text ("#error|{0}" -f $Text)
}

function Get-CurlPath {
    $p = Join-Path $env:SystemRoot 'System32\curl.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    return 'curl.exe'
}

function Invoke-UrlProbeOnce {
    param(
        [string]$Url,
        [int]$TimeoutSec = 4
    )
    $curl = Get-CurlPath
    $connect = [Math]::Min(3, $TimeoutSec)
    if ($connect -lt 1) { $connect = 1 }
    $argLine = "-q --noproxy * -s -o NUL -m $TimeoutSec --connect-timeout $connect -w `"%{http_code} %{time_total}`" `"$Url`""
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $curl
    $psi.Arguments = $argLine
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $false
    $proc = $null
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        $limit = ($TimeoutSec + 4) * 1000
        if (-not $proc.WaitForExit($limit)) {
            try { $proc.Kill() } catch { }
        }
        $text = ''
        try { $text = $outTask.Result } catch { $text = '' }
        $parsed = ConvertFrom-CurlProbeOutput -Text $text
        $code = $parsed.Code
        $ms = $parsed.Ms
        $ok = (Test-HttpOk $code) -and ($ms -ge 0) -and ($code -gt 0)
        return [pscustomobject]@{ Ok = $ok; Ms = $ms; Code = $code; WallMs = [int]$sw.ElapsedMilliseconds }
    } catch {
        return [pscustomobject]@{ Ok = $false; Ms = 0; Code = 0; WallMs = [int]$sw.ElapsedMilliseconds }
    } finally {
        if ($proc) { try { $proc.Dispose() } catch { } }
    }
}

function Invoke-UrlProbe {
    param(
        [string]$Url,
        [int]$TimeoutSec = 4
    )
    $r = Invoke-UrlProbeOnce -Url $Url -TimeoutSec $TimeoutSec
    # A fast failure is usually a transient DNS/connection blip, not a blocked
    # connection; retry up to two times with a short pause. Timeouts (slow
    # failures) are never retried.
    $attempt = 0
    while (-not $r.Ok -and $r.WallMs -lt 1500 -and $attempt -lt 2) {
        $attempt++
        [Threading.Thread]::Sleep(250)
        $r = Invoke-UrlProbeOnce -Url $Url -TimeoutSec $TimeoutSec
    }
    return $r
}

# ---------------------------------------------------------------------------
# State helpers
# ---------------------------------------------------------------------------

function Test-IsAdmin {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $pr = New-Object Security.Principal.WindowsPrincipal($id)
        return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-ZapretServiceState {
    $svc = Get-Service -Name 'zapret' -ErrorAction SilentlyContinue
    if (-not $svc) {
        return @{ Installed = $false; Running = $false }
    }
    return @{ Installed = $true; Running = ($svc.Status -eq 'Running') }
}

function Get-WinwsProcessList {
    $list = @()
    try {
        $list = @(Get-CimInstance Win32_Process -Filter "Name='winws2.exe' OR Name='winws.exe'" -ErrorAction Stop |
            Select-Object ProcessId, Name, CommandLine, ExecutablePath)
    } catch {
        try {
            $list = @(Get-Process -Name 'winws2', 'winws' -ErrorAction SilentlyContinue |
                ForEach-Object { [pscustomobject]@{ ProcessId = $_.Id; Name = $_.ProcessName + '.exe'; CommandLine = $null; ExecutablePath = $null } })
        } catch {
            $list = @()
        }
    }
    return $list
}

function Get-WinwsPids {
    $pids = @()
    foreach ($p in (Get-WinwsProcessList)) { $pids += [int]$p.ProcessId }
    return $pids
}

function Stop-AllWinws {
    try {
        Get-Process -Name 'winws', 'winws2' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    } catch { }
}

function Wait-ServiceStatus {
    param([string]$Name, [string]$Status, [int]$Seconds)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
        $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if (-not $svc) { return $false }
        if ([string]$svc.Status -eq $Status) { return $true }
        if ($Status -eq 'Stopped' -and [string]$svc.Status -eq 'StopPending') { }
        [Threading.Thread]::Sleep(200)
    }
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    return ([bool]$svc -and [string]$svc.Status -eq $Status)
}

function Stop-ZapretService {
    param($ServiceState)
    if (-not $ServiceState.Installed) { return }
    if ($ServiceState.Running) {
        try { & sc.exe stop zapret *> $null } catch { }
        [void](Wait-ServiceStatus -Name 'zapret' -Status 'Stopped' -Seconds 10)
    }
    Stop-AllWinws
    Start-Sleep -Milliseconds 300
}

function Restore-BypassState {
    param(
        $ServiceState,
        $WinwsSnapshot
    )
    Stop-AllWinws
    if ($ServiceState.Installed -and $ServiceState.Running) {
        try { & sc.exe start zapret *> $null } catch { }
        $ok = Wait-ServiceStatus -Name 'zapret' -Status 'Running' -Seconds 10
        if ($ok) {
            Write-Host '[OK] Restored: zapret service is running again.' -ForegroundColor Green
        } else {
            Write-Host '[WARN] Could not confirm that the zapret service restarted. Run "service.bat" and check status.' -ForegroundColor Yellow
        }
        return
    }
    if ($WinwsSnapshot -and @($WinwsSnapshot).Count -gt 0) {
        Write-Host '[INFO] Restoring previously running winws2 instances...' -ForegroundColor DarkGray
        foreach ($p in @($WinwsSnapshot)) {
            if (-not $p.ExecutablePath -or -not $p.CommandLine) { continue }
            $exe = $p.ExecutablePath
            $processArgs = $null
            if ($p.CommandLine -match '(?s)^\s*"[^"]*"\s*(.*)$') {
                $processArgs = $matches[1].Trim()
            } elseif ($p.CommandLine.StartsWith($exe, [StringComparison]::OrdinalIgnoreCase)) {
                $processArgs = $p.CommandLine.Substring($exe.Length).Trim()
            } elseif ($p.CommandLine -match '(?s)^\s*\S+\s*(.*)$') {
                $processArgs = $matches[1].Trim()
            }
            if (-not $processArgs) { continue }
            try {
                Start-Process -FilePath $exe -ArgumentList $processArgs -WorkingDirectory (Split-Path $exe -Parent) -WindowStyle Minimized | Out-Null
            } catch {
                Write-Host "[WARN] Failed to restore previous winws2 instance: $_" -ForegroundColor Yellow
            }
        }
        return
    }
    Write-Host '[INFO] No previous bypass was running; nothing to restore.' -ForegroundColor DarkGray
}

function Get-InstalledStrategyName {
    try {
        $v = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\zapret' -Name 'zapret-discord-youtube' -ErrorAction Stop).'zapret-discord-youtube'
        if ($v) { return [string]$v }
    } catch { }
    return ''
}

function Start-StrategyBat {
    # Starts an embedded strategy through `service.bat run_strategy "<name>"`.
    param(
        [string]$Name,
        [string]$Dir,
        [int]$WaitSec = 5
    )
    $before = @(Get-WinwsPids)
    $env:NO_UPDATE_CHECK = '1'
    $proc = $null
    $batPath = Join-Path $Dir 'service.bat'
    try {
        $proc = Start-Process -FilePath 'cmd.exe' -ArgumentList "/d /s /c `"`"$batPath`" run_strategy `"$Name`"`"" -WorkingDirectory $Dir -PassThru -WindowStyle Hidden
    } catch {
        return @{ Started = $false; WinwsPid = 0; CmdProc = $null }
    }
    $newPid = 0
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $WaitSec) {
        foreach ($pidValue in @(Get-WinwsPids)) {
            if ($before -notcontains $pidValue) {
                $newPid = $pidValue
                break
            }
        }
        if ($newPid -gt 0) { break }
        # cmd.exe can exit right after "start winws2"; keep polling until the
        # deadline so a slightly delayed winws2 appearance is not a false failure.
        [Threading.Thread]::Sleep(150)
    }
    if ($newPid -le 0) {
        if ($proc -and -not $proc.HasExited) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
        }
        return @{ Started = $false; WinwsPid = 0; CmdProc = $null }
    }
    # Let winws2 install its filters before probing.
    [Threading.Thread]::Sleep(500)
    return @{ Started = $true; WinwsPid = $newPid; CmdProc = $proc }
}

function Stop-StrategyRun {
    param($Run)
    if (-not $Run) { return }
    if ($Run.WinwsPid -gt 0) {
        try { Stop-Process -Id $Run.WinwsPid -Force -ErrorAction SilentlyContinue } catch { }
    }
    if ($Run.CmdProc) {
        try {
            if (-not $Run.CmdProc.HasExited) { Stop-Process -Id $Run.CmdProc.Id -Force -ErrorAction SilentlyContinue }
        } catch { }
    }
    Stop-AllWinws
    [Threading.Thread]::Sleep(200)
}

function Invoke-StrategyProbe {
    param(
        [string]$Name,
        [string]$Dir,
        [string]$YouTubeUrl,
        [string]$DiscordUrl,
        [int]$TimeoutSec = 4,
        [int]$StartWaitSec = 5
    )
    $run = Start-StrategyBat -Name $Name -Dir $Dir -WaitSec $StartWaitSec
    try {
        if (-not $run.Started) {
            $fmt = Format-HealthBadge -Started $false
            return @{ Name = $Name; Badge = $fmt.Badge; Tone = $fmt.Tone; Verdict = $fmt.Verdict; YtMs = 0; DcMs = 0 }
        }
        $yt = Invoke-UrlProbe -Url $YouTubeUrl -TimeoutSec $TimeoutSec
        $dc = Invoke-UrlProbe -Url $DiscordUrl -TimeoutSec $TimeoutSec
        $fmt = Format-HealthBadge -Started $true -YtCode $yt.Code -DcCode $dc.Code -YtMs $yt.Ms -DcMs $dc.Ms
        $ytMs = if ($yt.Ok) { $yt.Ms } else { 0 }
        $dcMs = if ($dc.Ok) { $dc.Ms } else { 0 }
        return @{ Name = $Name; Badge = $fmt.Badge; Tone = $fmt.Tone; Verdict = $fmt.Verdict; YtMs = $ytMs; DcMs = $dcMs }
    } finally {
        Stop-StrategyRun -Run $run
    }
}

function Invoke-HealthScan {
    param(
        [string]$Mode = 'scan',
        [string]$StrategyDir,
        [string]$CacheFile,
        [string]$ProgressFile = '',
        [string]$YouTubeUrl = 'https://www.youtube.com/generate_204',
        [string]$DiscordUrl = 'https://discord.com/api/v9/gateway',
        [int]$TimeoutSec = 4,
        [int]$StartWaitSec = 5,
        [switch]$NoRestore,
        [switch]$DryRun,
        [switch]$Quiet
    )
    if ($ProgressFile) {
        # Fresh progress file for this run (tui.ps1 -Scan polls it).
        Write-ProgressFileText -Path $ProgressFile -Text '#phase|Starting health check...'
    }
    if ($DryRun) {
        $yt = Invoke-UrlProbe -Url $YouTubeUrl -TimeoutSec $TimeoutSec
        $dc = Invoke-UrlProbe -Url $DiscordUrl -TimeoutSec $TimeoutSec
        $fmt = Format-HealthBadge -Started $true -YtCode $yt.Code -DcCode $dc.Code -YtMs $yt.Ms -DcMs $dc.Ms
        Write-Host ("YouTube : {0}" -f $(if ($yt.Ok) { "$($yt.Ms) ms" } else { 'blocked' })) -ForegroundColor $(if ($yt.Ok) { 'Green' } else { 'Red' })
        Write-Host ("Discord : {0}" -f $(if ($dc.Ok) { "$($dc.Ms) ms" } else { 'blocked' })) -ForegroundColor $(if ($dc.Ok) { 'Green' } else { 'Red' })
        Write-Host ("Verdict : {0}  [{1}]" -f $fmt.Verdict, $fmt.Badge)
        if ($ProgressFile) { Write-ProgressDone -Path $ProgressFile -Code 0 }
        return 0
    }
    if (-not (Test-IsAdmin)) {
        Write-Host '[ERROR] Administrator rights required. Run service.bat as administrator.' -ForegroundColor Red
        if ($ProgressFile) {
            Write-ProgressError -Path $ProgressFile -Text 'Administrator rights required. Run service.bat as administrator.'
            Write-ProgressDone -Path $ProgressFile -Code 2
        }
        return 2
    }
    if (-not $StrategyDir) { $StrategyDir = Split-Path -Parent $PSScriptRoot }
    $allFiles = @(Get-StrategyFiles -Dir $StrategyDir)
    if ($allFiles.Count -eq 0) {
        Write-Host "[ERROR] No embedded strategies found in $StrategyDir\service.bat" -ForegroundColor Red
        if ($ProgressFile) {
            Write-ProgressError -Path $ProgressFile -Text "No embedded strategies found in $StrategyDir\service.bat"
            Write-ProgressDone -Path $ProgressFile -Code 1
        }
        return 1
    }
    $targets = @($allFiles)
    if ($Mode -eq 'current') {
        $cur = Get-InstalledStrategyName
        if ($cur) {
            $match = @($allFiles | Where-Object { $_ -ieq "$cur.bat" -or $_ -ieq $cur })
            if ($match.Count -gt 0) {
                $targets = @($match[0])
            } else {
                Write-Host "[ERROR] Installed strategy '$cur' was not found in $StrategyDir" -ForegroundColor Red
                if ($ProgressFile) {
                    Write-ProgressError -Path $ProgressFile -Text "Installed strategy '$cur' was not found in $StrategyDir"
                    Write-ProgressDone -Path $ProgressFile -Code 1
                }
                return 1
            }
        }
    }
    $serviceState = Get-ZapretServiceState
    $winwsSnapshot = @(Get-WinwsProcessList)
    $rows = New-Object System.Collections.ArrayList
    # Keep cached results for strategies not probed in 'current' mode.
    if ($Mode -eq 'current') {
        $old = Read-HealthCache -Path $CacheFile
        foreach ($k in $old.Keys) {
            $v = $old[$k]
            if ($targets -notcontains $k) {
                [void]$rows.Add(@{ Name = $k; Badge = $v.Badge; Tone = $v.Tone; YtMs = $v.YtMs; DcMs = $v.DcMs; UnixTs = $v.UnixTs })
            }
        }
    }
    $probed = New-Object System.Collections.ArrayList
    $oldService = $null
    $progressCode = 1
    try {
        if (-not $NoRestore) {
            Write-Host '[INFO] Stopping the current bypass before testing strategies...' -ForegroundColor DarkGray
            Write-ProgressPhase -Path $ProgressFile -Text 'Stopping the current bypass...'
        }
        Stop-ZapretService -ServiceState $serviceState
        $n = $targets.Count
        $i = 0
        foreach ($name in $targets) {
            $i++
            Write-ProgressPhase -Path $ProgressFile -Text ("Testing {0}/{1}: {2}" -f $i, $n, $name)
            if (-not $Quiet) {
                Write-Host -NoNewline ("[{0}/{1}] {2} ... " -f $i, $n, $name)
            }
            $res = Invoke-StrategyProbe -Name $name -Dir $StrategyDir -YouTubeUrl $YouTubeUrl -DiscordUrl $DiscordUrl -TimeoutSec $TimeoutSec -StartWaitSec $StartWaitSec
            Write-ProgressResult -Path $ProgressFile -Name $res.Name -Badge $res.Badge -Tone $res.Tone
            $ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            [void]$probed.Add(@{ Name = $res.Name; Badge = $res.Badge; Tone = $res.Tone; Verdict = $res.Verdict; YtMs = $res.YtMs; DcMs = $res.DcMs; UnixTs = $ts })
            if (-not $Quiet) {
                $color = switch ($res.Tone) { 'ok' { 'Green' } 'warn' { 'Yellow' } default { 'Red' } }
                Write-Host ("{0} ({1})" -f $res.Badge, $res.Verdict) -ForegroundColor $color
            }
        }
        # Order rows like the picker list (all cached rows keep their old order, probed rows follow file order).
        $ordered = New-Object System.Collections.ArrayList
        foreach ($name in $allFiles) {
            $hit = $probed | Where-Object { $_.Name -eq $name } | Select-Object -First 1
            if ($hit) { [void]$ordered.Add($hit); continue }
            $hit = $rows | Where-Object { $_.Name -eq $name } | Select-Object -First 1
            if ($hit) { [void]$ordered.Add($hit) }
        }
        Write-HealthCache -Path $CacheFile -Rows $ordered
        Write-Host ("[OK] Saved health results to {0}" -f $CacheFile) -ForegroundColor Green
        Write-ProgressPhase -Path $ProgressFile -Text 'Restoring the bypass...'
        $progressCode = 0
        return 0
    } finally {
        if (-not $NoRestore) {
            Restore-BypassState -ServiceState $serviceState -WinwsSnapshot $winwsSnapshot
        } else {
            Stop-AllWinws
        }
        Write-ProgressDone -Path $ProgressFile -Code $progressCode
    }
}

# ---------------------------------------------------------------------------
# Entry point (skipped when dot-sourced)
# ---------------------------------------------------------------------------

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if (-not $StrategyDir) { $StrategyDir = Split-Path -Parent $PSScriptRoot }
        if (-not $CacheFile) { $CacheFile = Join-Path $PSScriptRoot 'strategy_health.txt' }
        $code = Invoke-HealthScan -Mode $Mode -StrategyDir $StrategyDir -CacheFile $CacheFile -ProgressFile $ProgressFile -YouTubeUrl $YouTubeUrl -DiscordUrl $DiscordUrl -TimeoutSec $TimeoutSec -StartWaitSec $StartWaitSec -NoRestore:$NoRestore -DryRun:$DryRun -Quiet:$Quiet
        exit $code
    } catch {
        Write-Host ("[ERROR] {0}" -f $_.Exception.Message) -ForegroundColor Red
        if ($ProgressFile) {
            Write-ProgressError -Path $ProgressFile -Text $_.Exception.Message
            Write-ProgressDone -Path $ProgressFile -Code 1
        }
        exit 1
    }
}
