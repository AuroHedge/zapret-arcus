#Requires -Version 3.0
<#
    Keyboard TUI helper for service.bat.
    Source is ASCII-only on purpose (Windows PowerShell 5.1 reads BOM-less UTF-8 as ANSI).

    -Menu <file>      : interactive arrow-key menu. Exit code = 0-based index of the chosen
                        selectable row (rows in file order, directives and separators excluded).
    -RenderOnly       : with -Menu, prints one static frame to stdout and exits 0.
    -Width <cols>     : console width override (used for previews and tests; 0 = auto).
    -Key              : waits for a single key (returns immediately when input is redirected).
    -Confirm          : Yes/No prompt (exit 0 = Yes, 1 = No).
    -View <file>      : framed read-only text screen (red frame, scroll with Up/Down, any
                        other key/Esc/Q closes). In -RenderOnly mode prints the frame as-is;
                        when redirected prints the plain text lines without the frame.
    -Prompt <file>    : framed single-line input screen (menu file: #title, #subtitle,
                        #label, #hint). Prints the typed text to stdout and exits 0; Esc
                        (or Backspace on an empty field) exits 1 = Back; in -RenderOnly
                        mode prints the frame with a placeholder; when redirected echoes
                        the "#label" text and reads one line from stdin (empty = Back).
    -Scan <file>      : live health-scan screen (with -Menu as the base list). Polls the
                        progress file written by check_strategies.ps1 -ProgressFile while the
                        scan runs, shows one row per strategy filled in as results arrive,
                        shows the summary when '#done' appears and returns. In interactive
                        mode it starts check_strategies.ps1 -Mode scan hidden itself and owns
                        the red bordered "CHECKING STRATEGIES" frame (rows filled live with
                        green/yellow/red badges, summary held briefly, Esc ignored while the
                        scan runs). In -RenderOnly mode it prints one static scan frame built
                        from the file as-is; when input/output is redirected it runs the
                        scanner in the foreground as plain output.
    -Busy <ms>        : framed loading/hand-off screen. Interactive: shows the red frame
                        ("WORKING" title + -Subtitle/-Message text + animated spinner row)
                        while the background operation runs, and returns immediately when
                        the marker file -StopAt is created (or -Busy ms elapses; 0 = stay
                        until the marker). If the marker already exists when the script
                        starts, nothing is drawn and it returns at once. Piped/output
                        redirected: prints nothing (quiet, never waits) so non-interactive
                        output stays clean and ESC-free. -RenderOnly (or -ShowBusy) prints
                        one static plain frame (no ESC).
    -StopAt <file>    : marker file polled by -Busy; created by the caller when the
                        background operation finished. The script consumes (deletes) the
                        marker only after the screen has been cleared, so the caller can
                        simply wait for the marker to disappear before drawing again.
    -ShowBusy         : with -Busy, force the static frame even when output is redirected.
    -NoAnim           : disable the idle network chart animation (also: env TUI_NO_ANIM=1).

    Menu file format (one directive or row per line, UTF-8/ASCII):
        #title <text>
        #subtitle <text>
        #banner 2              optional "ZAPRET + ARCUS" art banner next to the frame (any value > 0)
        #section <text>
        <key>|<label>|<badge>|<tone>
        ---
    Tone: ok|off|warn|bad|info|none. Badge may be empty.
    Accent button: the row with key "check_health" and tone "info" is drawn as a cyan
    " [ Label ] " chip (on a dark-red background; on the white bar when selected) and
    its label column is 3 columns wider so the badge column stays aligned. Plain /
    -RenderOnly output shows the same chip as " [ Label ] " without colours.
    Height compaction (interactive console only): when the frame is taller than the
    window the blank spacers are dropped first, then only a window of rows around the
    selection is drawn.
    Escape / Q / Backspace returns the Back sentinel: the selectable row count
    (one past the last row), so no menu needs a dedicated Back row.
    #text <line>           plain text line (only in -View files; wrapped to the frame width).
#>
param(
    [string]$Menu,
    [switch]$RenderOnly,
    [switch]$Key,
    [switch]$Confirm,
    [string]$Title = 'Confirm',
    [string]$Subtitle = '',
    [string]$Scan = '',
    [string]$View = '',
    [string]$Prompt = '',
    [int]$Width = 0,
    [int]$Busy = 0,
    [string]$StopAt = '',
    [string]$Message = '',
    [switch]$ShowBusy,
    [switch]$NoAnim
)

$ErrorActionPreference = 'Stop'

$script:OrigOutEncoding = $null
$script:OrigBg = [ConsoleColor]::Black
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
try {
    $script:OrigOutEncoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = $script:Utf8NoBom
} catch { }
try { $script:OrigBg = [Console]::BackgroundColor } catch { }

function Sync-TuiOutEncoding {
    # Re-applies UTF-8 (code page 65001) to the shared console. The background
    # loading screen lives in the same console as service.bat, whose helper
    # functions call "chcp 437" while the screen is still up; that flips the
    # console code page under the screen and box-drawing glyphs would come out
    # as CP437 mojibake. Re-assigning [Console]::OutputEncoding calls
    # SetConsoleOutputCP(65001) again; it is cheap enough to run before a draw.
    try { [Console]::OutputEncoding = $script:Utf8NoBom } catch { }
}

# Box drawing and glyphs built from code points to keep this file ASCII.
$script:G = @{
    TL = [string][char]0x256D; TR = [string][char]0x256E
    BL = [string][char]0x2570; BR = [string][char]0x256F
    H  = [string][char]0x2500; V  = [string][char]0x2502
    Sep = [string][char]0x2500
    Diamond = [string][char]0x25C6
    Marker = [string][char]0x25B8
    Dot = [string][char]0x25CF
    Up = [string][char]0x2191
    Down = [string][char]0x2193
    Middot = [string][char]0x00B7
    Dash = [string][char]0x2014
    Full = [string][char]0x2588
}

# Highlight colours kept for Write-TuiAt's sweep/phase parameters. The home
# screen itself is static.
$script:ArtSweep = [ConsoleColor]::White
$script:ArtPeak = [ConsoleColor]::Red
# VT output (interactive only): when the console accepts ANSI escapes every draw is
# sent as one string per frame (\"\e[H\" + rows + \"\e[K\") instead of one property set
# per segment, which is ~50x faster in Windows PowerShell. Initialize-TuiVt probes it
# once in Invoke-TuiMenu; plain / redirected / RenderOnly output never enables VT.
$script:Vt = $false
$script:ArtTexts = @()
$script:IdleCache = $null
$script:IdleWorker = $null
# Cached VT strings (built once; the hot draw loops index these instead of calling
# Get-TuiSgr per segment). Esc = ESC char; SgrFg[n] / SgrBg[n] = full "\e[<code>m"
# sequences for ConsoleColor value n; SgrBoldFg[n] adds SGR 1 (bold).
$script:Esc = [string][char]27
$script:SgrFg = @()
$script:SgrBg = @()
$script:SgrBoldFg = @()
$fgCodes = @(30, 34, 32, 36, 31, 35, 33, 37, 90, 94, 92, 96, 91, 95, 93, 97)
$bgCodes = @(40, 44, 42, 46, 41, 45, 43, 47, 100, 104, 102, 106, 101, 105, 103, 107)
for ($ci = 0; $ci -lt 16; $ci++) {
    $script:SgrFg += ($script:Esc + '[' + $fgCodes[$ci] + 'm')
    $script:SgrBg += ($script:Esc + '[' + $bgCodes[$ci] + 'm')
    $script:SgrBoldFg += ($script:Esc + '[1;' + $fgCodes[$ci] + 'm')
}
$script:SgrFgReset = $script:Esc + '[0m'

# "ZAPRET" art banner: 6 letters, 5 rows each ('#' = solid block), 1 col gap between letters.
$script:ArtLetters = @(
    @('#######', '   ### ', '  ###  ', ' ###   ', '#######'),   # Z
    @(' ##### ', '##   ##', '#######', '##   ##', '##   ##'),   # A
    @('###### ', '##   ##', '###### ', '##     ', '##     '),   # P
    @('###### ', '##   ##', '###### ', '##   ##', '##   ##'),   # R
    @('#######', '##     ', '#####  ', '##     ', '#######'),   # E
    @('########', '   ##   ', '   ##   ', '   ##   ', '   ##   ')  # T
)

# "ARCUS" fork mark shown UNDER the ZAPRET wordmark, 3 terminal rows (half-block
# glyphs paint a 6-pixel-tall canvas), 30 cols, centered horizontally under the
# wordmark. ASCII table: F = full block, L = lower half, U = upper half,
# space = blank. Get-TuiArt maps the tokens to the real glyphs.
$script:ArtMark = @(
    ' LLL  LLLL   LLLL LL LL  LLLL ',
    'FFUFF FFLFL FFUUU FF FF FFFLL ',
    'FFUFF FF FF UFFFF UFFFU LLFFU '
)

# Red palette (console 16-color).
$script:C = @{
    Border     = [ConsoleColor]::Red
    BorderDim  = [ConsoleColor]::DarkRed
    Title      = [ConsoleColor]::White
    Subtitle   = [ConsoleColor]::Gray
    Section    = [ConsoleColor]::Red
    SectionBar = [ConsoleColor]::DarkRed
    Text       = [ConsoleColor]::Gray
    Sep        = [ConsoleColor]::DarkRed
    Footer     = [ConsoleColor]::Gray
    SelBg      = [ConsoleColor]::Red
    SelFg      = [ConsoleColor]::White
    Marker     = [ConsoleColor]::Red
    Tag        = [ConsoleColor]::DarkRed
    TagBold    = [ConsoleColor]::Red
    # 16-color console: "Red" is the bright red (value 12), "DarkRed" the dim red (4).
    # The wordmark is static: every row rests at bright red (no idle animation).
    # 5 ZAPRET rows + 1 blank row + 3 ARCUS mark rows.
    Art        = @(
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red,
        [ConsoleColor]::Red
    )
}

function Restore-TuiConsole {
    try { [Console]::ResetColor() } catch { }
    try {
        if ($script:OrigOutEncoding -ne $null) { [Console]::OutputEncoding = $script:OrigOutEncoding }
    } catch { }
}

function Get-TuiToneColor {
    param([string]$Tone)
    switch ($Tone.ToLowerInvariant()) {
        'ok'   { return [ConsoleColor]::Green }
        'off'  { return [ConsoleColor]::DarkGray }
        'warn' { return [ConsoleColor]::Yellow }
        'bad'  { return [ConsoleColor]::Red }
        'info' { return [ConsoleColor]::Cyan }
        default { return [ConsoleColor]::Gray }
    }
}

function Test-TuiAccentRow {
    # The Check Health row (key check_health, tone info) is drawn as a button:
    # a cyan " [ Label ] " chip on a dark-red background. Other info-toned rows
    # (e.g. the strategy being tested on the scan screen) keep the plain row
    # look with a cyan badge, so only this row gets the button treatment.
    param($Row)
    if ($null -eq $Row) { return $false }
    return ($Row.Tone -eq 'info' -and $Row.Key -eq 'check_health')
}

function Initialize-TuiVt {
    # Enables ENABLE_VIRTUAL_TERMINAL_PROCESSING (0x4) on the console output handle and
    # sets $script:Vt when the console accepts ANSI escapes. Safe to call repeatedly;
    # never throws. On hosts without a console (redirected output) $script:Vt stays false
    # and every draw keeps using the [Console] colour API.
    if ($script:VtTried) { return $script:Vt }
    $script:VtTried = $true
    try {
        if (-not ('TuiVtNative' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class TuiVtNative {
    [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetConsoleMode(IntPtr h, out uint m);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetConsoleMode(IntPtr h, uint m);
    public static bool Enable(int std) {
        IntPtr h = GetStdHandle(std); uint m;
        if (!GetConsoleMode(h, out m)) return false;
        if ((m & 4) != 0) return true;
        return SetConsoleMode(h, m | 4);
    }
}
"@
        }
        if ([Console]::IsOutputRedirected) { return $false }
        $script:Vt = [bool][TuiVtNative]::Enable(-11)
    } catch { $script:Vt = $false }
    return $script:Vt
}

function Get-TuiSgr {
    # SGR parameter string for an optional foreground/background (16-colour ConsoleColor,
    # mapped to the xterm 16-colour palette) and bold flag. Returns '' when nothing is set
    # so callers can skip the escape entirely.
    param($Fg = $null, $Bg = $null, [switch]$Bold)
    $s = ''
    if ($Bold) { $s = '1' }
    if ($null -ne $Fg) {
        $c = [int]$Fg
        $code = switch ($c) {
            0 { 30 } 1 { 34 } 2 { 32 } 3 { 36 } 4 { 31 } 5 { 35 } 6 { 33 } 7 { 37 }
            8 { 90 } 9 { 94 } 10 { 92 } 11 { 96 } 12 { 91 } 13 { 95 } 14 { 93 } default { 97 }
        }
        if ($s.Length -gt 0) { $s += ';' }
        $s += [string]$code
    }
    if ($null -ne $Bg) {
        $c = [int]$Bg
        $code = switch ($c) {
            0 { 40 } 1 { 44 } 2 { 42 } 3 { 46 } 4 { 41 } 5 { 45 } 6 { 43 } 7 { 47 }
            8 { 100 } 9 { 104 } 10 { 102 } 11 { 106 } 12 { 101 } 13 { 105 } 14 { 103 } default { 107 }
        }
        if ($s.Length -gt 0) { $s += ';' }
        $s += [string]$code
    }
    return $s
}

function Get-TuiEsc {
    return [string][char]27
}

function Format-TuiSegsAnsi {
    # Appends a segment line (@(text, fg[, bg[, bold]]) items) to a StringBuilder as SGR
    # runs. Bold segments use the bright-red TagBold colour (console bold emulation) and
    # a bold flag so they stay readable on terminals that honour SGR 1 as well.
    param([System.Text.StringBuilder]$Sb, $Segments, [switch]$Interactive)
    $sgrFg = $script:SgrFg
    $sgrBg = $script:SgrBg
    $sgrBoldFg = $script:SgrBoldFg
    $reset = $script:SgrFgReset
    $tagBold = [int]$script:C.TagBold
    foreach ($seg in $Segments) {
        $text = [string]($seg[0])
        if ($text.Length -eq 0) { continue }
        $fg = [int]$seg[1]
        $bold = ($seg.Count -gt 3 -and $seg[3])
        if ($bold) { $fg = $tagBold }
        if ($bold) { [void]$Sb.Append($sgrBoldFg[$fg]) } else { [void]$Sb.Append($sgrFg[$fg]) }
        if ($null -ne $seg[2]) { [void]$Sb.Append($sgrBg[[int]$seg[2]]) }
        [void]$Sb.Append($text)
        [void]$Sb.Append($reset)
    }
}

function Get-TuiArt {
    param([int]$Style = 2)
    # Returns the banner rows, all padded to the same width: the ZAPRET wordmark
    # (6 letters, 5 rows), one empty row, then the ARCUS half-block mark centered
    # UNDER it (3 rows).
    # Wordmark rows use '#' = solid block; the mark table uses ASCII tokens
    # F = full block, L = lower half, U = upper half, space = blank.
    $letters = $script:ArtLetters
    $full = $script:G.Full
    $low = [string][char]0x2584
    $up = [string][char]0x2580
    $word = New-Object System.Collections.ArrayList
    $ww = 0
    for ($r = 0; $r -lt 5; $r++) {
        $sb = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $letters.Count; $i++) {
            if ($i -gt 0) { [void]$sb.Append(' ') }
            [void]$sb.Append(([string]$letters[$i][$r]).Replace('#', $full))
        }
        $s = $sb.ToString().TrimEnd()
        if ($s.Length -gt $ww) { $ww = $s.Length }
        [void]$word.Add($s)
    }
    $mark = @()
    $mw = 0
    foreach ($row in $script:ArtMark) {
        $s = ([string]$row).Replace('F', $full).Replace('L', $low).Replace('U', $up).TrimEnd()
        if ($s.Length -gt $mw) { $mw = $s.Length }
        $mark += ,$s
    }
    $rows = New-Object System.Collections.ArrayList
    foreach ($s in $word) { [void]$rows.Add($s) }
    # One empty row between the ZAPRET wordmark and the ARCUS mark.
    [void]$rows.Add('')
    $padL = 0
    if ($mw -lt $ww) { $padL = [int][Math]::Floor(($ww - $mw) / 2) }
    else { $ww = $mw }
    foreach ($s in $mark) { [void]$rows.Add((' ' * $padL) + $s) }
    $w = 0
    foreach ($s in $rows) { if ($s.Length -gt $w) { $w = $s.Length } }
    for ($i = 0; $i -lt $rows.Count; $i++) { $rows[$i] = ([string]$rows[$i]).PadRight($w) }
    $script:ArtTexts = $rows.ToArray()
    return ,$script:ArtTexts
}

function Test-TuiKeyAvailable {
    # [Console]::KeyAvailable throws when input is redirected; treat that as "no key".
    try { return [Console]::KeyAvailable } catch { return $false }
}

function Wait-TuiMs {
    # Wall sleep with 1 ms resolution. Start-Sleep rounds every delay up to the
    # ~15.6 ms system timer tick (20 -> 31 ms, 32 -> 47 ms). Kept for callers that
    # need sub-tick sleeps.
    param([int]$Ms)
    if ($Ms -le 0) { return }
    try { [Threading.Thread]::Sleep($Ms); return } catch { }
    Start-Sleep -Milliseconds $Ms
}

function Get-TuiDefinition {
    param([string]$Path)
    $def = [pscustomobject]@{
        Title      = ''
        Subtitle   = ''
        Banner     = 0
        BadgeMinWidth = 0
        Rows       = New-Object System.Collections.ArrayList
        Selectable = New-Object System.Collections.ArrayList
        Text       = New-Object System.Collections.ArrayList
        Label      = ''
        Hint       = ''
    }
    if (-not (Test-Path -LiteralPath $Path)) { return $def }

    foreach ($raw in [System.IO.File]::ReadAllLines($Path, [System.Text.Encoding]::UTF8)) {
        $line = $raw.TrimEnd("`r")
        if ($line.Length -eq 0) { continue }
        if ($line.StartsWith('#title ')) { $def.Title = $line.Substring(7); continue }
        if ($line.StartsWith('#subtitle ')) { $def.Subtitle = $line.Substring(10); continue }
        if ($line.StartsWith('#label ')) { $def.Label = $line.Substring(7); continue }
        if ($line.StartsWith('#hint ')) { $def.Hint = $line.Substring(6); continue }
        if ($line.StartsWith('#text ')) {
            # Read-only screen line; "#text" alone is a blank line. Wrapping happens
            # per console width in Get-TuiViewDefinition.
            [void]$def.Text.Add($line.Substring(6))
            continue
        }
        if ($line.StartsWith('#banner')) {
            $val = $line.Substring(7).Trim()
            if ($val -match '^\d+$') { $def.Banner = [int]$val }
            continue
        }
        if ($line.StartsWith('#section ')) {
            [void]$def.Rows.Add([pscustomobject]@{ Kind = 'section'; Text = $line.Substring(9); Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 })
            continue
        }
        if ($line -eq '---') {
            [void]$def.Rows.Add([pscustomobject]@{ Kind = 'sep'; Text = ''; Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 })
            continue
        }
        $parts = $line.Split('|')
        $key   = $parts[0]
        $label = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        $badge = if ($parts.Count -gt 2) { $parts[2] } else { '' }
        $tone  = if ($parts.Count -gt 3 -and $parts[3]) { $parts[3] } else { 'none' }
        $row = [pscustomobject]@{
            Kind  = 'item'
            Text  = ''
            Key   = $key
            Label = $label
            Badge = $badge
            Tone  = $tone
            Index = $def.Selectable.Count
        }
        [void]$def.Rows.Add($row)
        [void]$def.Selectable.Add($row)
    }
    return $def
}

function Get-TuiHint {
    param([int]$Inner)
    $g = $script:G
    # Shortest usable hint first; widen when the frame allows it.
    $long = " $($g.Up)$($g.Down) Navigate  Enter Select  Esc Back "
    if ($long.Length + 1 -le $Inner) { return $long }
    return " Enter Select  Esc Back "
}

function Get-TuiFrameMetrics {
    param($Definition, [int]$Width = 0)
    $labelWidth = 0
    $badgeWidth = 0
    foreach ($r in $Definition.Rows) {
        if ($r.Kind -eq 'item') {
            # $labelWidth is the label column width: a plain row takes 3 + Label
            # columns (" marker label"), the accent button (Check Health) takes
            # " [ Label ] " = 6 + Label, i.e. 3 more, so the badge column aligns.
            $lw = $r.Label.Length
            if (Test-TuiAccentRow $r) { $lw += 3 }
            if ($lw -gt $labelWidth) { $labelWidth = $lw }
            if ($r.Badge.Length -gt $badgeWidth) { $badgeWidth = $r.Badge.Length }
        }
    }
    $minBadge = 0
    try { $minBadge = [int]$Definition.BadgeMinWidth } catch { $minBadge = 0 }
    if ($minBadge -gt $badgeWidth) { $badgeWidth = $minBadge }
    # Inner width: " marker label" + gap + " badge " (borders add 2 outside $inner).
    $needed = 2 + (3 + $labelWidth) + $(if ($badgeWidth -gt 0) { $badgeWidth + 2 } else { 0 })
    $titleLen = $Definition.Title.Length + 3
    $minHint = " $($script:G.Up)$($script:G.Down) Navigate  Enter Select  Esc Back ".Length + 1
    # Widen narrow menus to a common minimum so every screen has the same proportions.
    $minInner = 44
    $inner = [Math]::Max([Math]::Max($needed, $titleLen), [Math]::Max($minHint, $minInner))
    if ($Width -gt 0) {
        $maxInner = $Width - 2
        if ($maxInner -lt 24) { $maxInner = 24 }
        if ($inner -gt $maxInner) { $inner = $maxInner }
    }
    if ($inner -lt 24) { $inner = 24 }
    return [pscustomobject]@{ Inner = $inner; LabelWidth = $labelWidth; BadgeWidth = $badgeWidth }
}

function Get-TuiBannerLayout {
    param($Definition, [int]$Width, [int]$FrameWidth)
    # Returns Side | Stack | None and the art rows.
    $layout = [pscustomobject]@{ Mode = 'None'; Art = @(); ArtWidth = 0 }
    if ($Definition.Banner -le 0) { return $layout }
    $art = Get-TuiArt -Style $Definition.Banner
    $aw = 0
    foreach ($l in $art) { if ($l.Length -gt $aw) { $aw = $l.Length } }
    $w = $Width
    if ($w -le 0) { $w = 80 }
    $layout.Art = $art
    $layout.ArtWidth = $aw
    # Keep one spare column so the longest line never wraps in the console.
    if ($w -ge ($FrameWidth + 3 + $aw + 1)) { $layout.Mode = 'Side' }
    elseif ($w -ge ($aw + 1) -and $w -ge ($FrameWidth + 1)) { $layout.Mode = 'Stack' }
    return $layout
}

function Get-TuiCenteredSegs {
    param([string]$Text, [ConsoleColor]$Color, [int]$Width, [switch]$Bold)
    # Returns segments for one line of Width cols with Text centered.
    $segs = New-Object System.Collections.ArrayList
    if ($Text.Length -gt $Width) { $Text = $Text.Substring(0, $Width) }
    $padL = [int][Math]::Floor(($Width - $Text.Length) / 2)
    $padR = $Width - $Text.Length - $padL
    if ($padL -gt 0) { [void]$segs.Add(@((' ' * $padL), $Color, $null)) }
    if ($Text.Length -gt 0) {
        if ($Bold) { [void]$segs.Add(@($Text, $Color, $null, $true)) }
        else { [void]$segs.Add(@($Text, $Color, $null)) }
    }
    if ($padR -gt 0) { [void]$segs.Add(@((' ' * $padR), $Color, $null)) }
    return ,$segs
}

function Get-TuiCaption {
    param([string]$Subtitle, [int]$Width)
    # Banner text: the subtitle is centered below the logo (wrapped on word boundaries
    # to the logo width). There is no credit/tag line.
    $c = $script:C
    $textLines = New-Object System.Collections.ArrayList
    if ($Subtitle.Length -le $Width) {
        if ($Subtitle.Length -gt 0) { [void]$textLines.Add($Subtitle) }
    } else {
        $cur = ''
        foreach ($word in ($Subtitle -split ' ')) {
            if ($word.Length -eq 0) { continue }
            if ($cur.Length -eq 0) {
                $cur = $word
            } elseif (($cur.Length + 1 + $word.Length) -le $Width) {
                $cur = $cur + ' ' + $word
            } else {
                [void]$textLines.Add($cur)
                $cur = $word
            }
        }
        if ($cur.Length -gt 0) { [void]$textLines.Add($cur) }
    }
    $subRows = New-Object System.Collections.ArrayList
    foreach ($t in $textLines) {
        [void]$subRows.Add((Get-TuiCenteredSegs -Text ([string]$t) -Color $c.Subtitle -Width $Width))
    }
    return [pscustomobject]@{ Sub = $subRows.ToArray() }
}

function Get-TuiFrameParts {
    param($Definition, [int]$Selected = 0, [int]$Width = 0, [switch]$Interactive, [int]$Height = 0, [string]$Hint = '')
    $g = $script:G
    $c = $script:C
    $m = Get-TuiFrameMetrics -Definition $Definition -Width 0
    $frameWidth = $m.Inner + 2
    $layout = Get-TuiBannerLayout -Definition $Definition -Width $Width -FrameWidth $frameWidth
    if ($Definition.Banner -le 0 -or $layout.Mode -eq 'None') {
        # No banner shown: shrink the frame to the console width like before.
        $m = Get-TuiFrameMetrics -Definition $Definition -Width $Width
        $frameWidth = $m.Inner + 2
    }
    $inner = $m.Inner
    $badgeWidth = $m.BadgeWidth
    $artW = $layout.ArtWidth
    # When the banner is visible the subtitle moves under the logo as a caption.
    $showCaption = ($layout.Mode -ne 'None')

    # Height-aware compaction (interactive console only: Height > 0). The frame
    # must fit the console window (a 30-row window clamps rows > 30 onto row 30).
    # 1. Drop the two blank spacer lines when the frame would not fit.
    # 2. If still too tall, show a window of rows around the selection.
    $rowsToRender = @($Definition.Rows)
    $useBlankSpacers = $true
    if ($Height -gt 0) {
        $subLineCount = 0
        if ($Definition.Subtitle -and -not $showCaption) { $subLineCount = 1 }
        $rowCount = $rowsToRender.Count
        $baseLines = 1 + $subLineCount + $rowCount + 1
        if (($baseLines + 2) -gt $Height) { $useBlankSpacers = $false }
        if ($baseLines -gt $Height -and $rowCount -gt 0) {
            $visible = $Height - 1 - $subLineCount - 1
            if ($visible -lt 1) { $visible = 1 }
            if ($visible -lt $rowCount) {
                $selPos = -1
                for ($ri = 0; $ri -lt $rowCount; $ri++) {
                    if ($rowsToRender[$ri].Kind -eq 'item' -and $rowsToRender[$ri].Index -eq $Selected) { $selPos = $ri; break }
                }
                if ($selPos -lt 0) { $selPos = 0 }
                $start = $selPos - [int][Math]::Floor($visible / 2)
                if ($start -lt 0) { $start = 0 }
                if (($start + $visible) -gt $rowCount) { $start = $rowCount - $visible }
                if ($start -lt 0) { $start = 0 }
                $slice = New-Object System.Collections.ArrayList
                for ($ri = $start; $ri -lt ($start + $visible) -and $ri -lt $rowCount; $ri++) { [void]$slice.Add($rowsToRender[$ri]) }
                $rowsToRender = @($slice.ToArray())
            }
        }
    }

    # Width used to pad every physical line so the screen is a clean rectangle.
    $lineWidth = $frameWidth
    $framePadL = 0
    $artPadL = 0
    if ($layout.Mode -eq 'Stack') {
        $lineWidth = [Math]::Max($frameWidth, $artW)
        # Never exceed the console: leave one spare column so nothing wraps.
        if ($Width -gt 0 -and $lineWidth -gt ($Width - 1)) { $lineWidth = $Width - 1 }
        $framePadL = [int][Math]::Floor(($lineWidth - $frameWidth) / 2)
        $artPadL = [Math]::Floor(($lineWidth - $artW) / 2)
        if ($artPadL -lt 0) { $artPadL = 0 }
    }

    # Build frame as a list of line objects so it can be combined with the banner.
    # Each line: array of segments @(text, color[, bg]).
    $lines = New-Object System.Collections.ArrayList

    # Top border with title
    $titleText = if ($Definition.Title) { " $($Definition.Title) " } else { '' }
    $fill = $inner - 1 - $titleText.Length
    if ($fill -lt 0) { $titleText = $titleText.Substring(0, [Math]::Max(0, $inner - 1)); $fill = 0 }
    $segs = New-Object System.Collections.ArrayList
    [void]$segs.Add(@(($g.TL + $g.H), $c.Border, $null))
    if ($titleText.Length -gt 0) { [void]$segs.Add(@($titleText, $c.Title, $null)) }
    [void]$segs.Add(@((($g.H * $fill) + $g.TR), $c.Border, $null))
    [void]$lines.Add($segs)

    if ($Definition.Subtitle -and -not $showCaption) {
        $sub = ' ' + $Definition.Subtitle
        if ($sub.Length -gt $inner) { $sub = $sub.Substring(0, $inner) }
        $segs = New-Object System.Collections.ArrayList
        [void]$segs.Add(@($g.V, $c.BorderDim, $null))
        [void]$segs.Add(@($sub, $c.Subtitle, $null))
        [void]$segs.Add(@(((' ' * ($inner - $sub.Length)) + $g.V), $c.BorderDim, $null))
        [void]$lines.Add($segs)
    }
    if ($useBlankSpacers) {
        $segs = New-Object System.Collections.ArrayList
        [void]$segs.Add(@(($g.V + (' ' * $inner) + $g.V), $c.BorderDim, $null))
        [void]$lines.Add($segs)
    }

    foreach ($r in $rowsToRender) {
        $segs = New-Object System.Collections.ArrayList
        if ($r.Kind -eq 'section') {
            $text = ' ' + $g.Diamond + ' ' + $r.Text.ToUpperInvariant()
            if ($text.Length -gt $inner) { $text = $text.Substring(0, $inner) }
            $rest = (' ' * ($inner - $text.Length))
            [void]$segs.Add(@($g.V, $c.SectionBar, $null))
            [void]$segs.Add(@($text, $c.Section, $null))
            [void]$segs.Add(@(($rest + $g.V), $c.SectionBar, $null))
        } elseif ($r.Kind -eq 'sep') {
            [void]$segs.Add(@(($g.V + ' ' + ($g.Sep * ($inner - 2)) + ' ' + $g.V), $c.Sep, $null))
        } else {
            $isCurrent = ($r.Index -eq $Selected)
            $marker = if ($isCurrent) { $g.Marker } else { ' ' }
            $labelPart = ' ' + $marker + ' ' + $r.Label
            $rightWidth = if ($badgeWidth -gt 0) { $badgeWidth + 2 } else { 0 }
            $labelAvail = $inner - $rightWidth
            if ($labelPart.Length -gt $labelAvail) {
                $labelPart = $labelPart.Substring(0, [Math]::Max(0, $labelAvail))
            }
            $gap = [Math]::Max(0, $inner - $labelPart.Length - $rightWidth)
            $rightText = ''
            if ($badgeWidth -gt 0) {
                $rightText = ' ' + $r.Badge.PadRight($badgeWidth) + ' '
            }
            $plain = $labelPart + (' ' * $gap) + $rightText
            if ($plain.Length -lt $inner) { $plain += (' ' * ($inner - $plain.Length)) }
            if ($plain.Length -gt $inner) { $plain = $plain.Substring(0, $inner) }

            if (-not $Interactive) {
                # Static rendering: plain row, selected row stays readable without colors.
                # An accent row (tone info) is shown as a " [ LABEL ] " chip so the
                # Check Health button also reads as a button in plain/RenderOnly output.
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
                if (Test-TuiAccentRow $r) {
                    $chip = ' [' + ' ' + $r.Label + ' ' + ']'
                    $availChip = $inner - 1 - $rightWidth
                    if ($chip.Length -gt $availChip) { $chip = $chip.Substring(0, [Math]::Max(0, $availChip)) }
                    $gap = [Math]::Max(0, $inner - 1 - $chip.Length - $rightWidth)
                    $plain = ' ' + $chip + (' ' * $gap) + $rightText
                    if ($plain.Length -lt $inner) { $plain += (' ' * ($inner - $plain.Length)) }
                    if ($plain.Length -gt $inner) { $plain = $plain.Substring(0, $inner) }
                }
                [void]$segs.Add(@($plain, $c.Text, $null))
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
            } elseif ($isCurrent) {
                # Selected row: red background, white text, full-width highlight.
                # An accent button keeps its cyan " [ Label ] " chip on the red bar.
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
                if (Test-TuiAccentRow $r) {
                    $chipS = ' [' + ' ' + $r.Label + ' ' + ']'
                    $availS = $inner - 1 - $rightWidth
                    if ($chipS.Length -gt $availS) { $chipS = $chipS.Substring(0, [Math]::Max(0, $availS)) }
                    $gapS = [Math]::Max(0, $inner - 1 - $chipS.Length - $rightWidth)
                    [void]$segs.Add(@(' ', $c.SelFg, $c.SelBg))
                    [void]$segs.Add(@($chipS, (Get-TuiToneColor 'info'), $c.BorderDim))
                    [void]$segs.Add(@((' ' * $gapS), $c.SelFg, $c.SelBg))
                    if ($badgeWidth -gt 0) {
                        [void]$segs.Add(@(' ', $c.SelFg, $c.SelBg))
                        if ($r.Badge) {
                            [void]$segs.Add(@($r.Badge, (Get-TuiToneColor 'info'), $c.SelBg))
                            [void]$segs.Add(@(((' ' * ($badgeWidth - $r.Badge.Length)) + ' '), $c.SelFg, $c.SelBg))
                        } else {
                            [void]$segs.Add(@((' ' * ($badgeWidth + 1)), $c.SelFg, $c.SelBg))
                        }
                    }
                } else {
                    [void]$segs.Add(@($plain, $c.SelFg, $c.SelBg))
                }
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
            } else {
                # Non-selected row: marker bright red, gray label, badge by tone.
                # Accent rows (tone info) are buttons: cyan " [ Label ] " chip on a
                # dark-red background, cyan badge, no marker.
                $mk = ' ' + $marker + ' '
                $rest = $labelPart.Substring($mk.Length)
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
                if (Test-TuiAccentRow $r) {
                    $chipN = ' [' + ' ' + $r.Label + ' ' + ']'
                    $availN = $inner - 1 - $rightWidth
                    if ($chipN.Length -gt $availN) { $chipN = $chipN.Substring(0, [Math]::Max(0, $availN)) }
                    $gapN = [Math]::Max(0, $inner - 1 - $chipN.Length - $rightWidth)
                    [void]$segs.Add(@(' ', $c.Text, $null))
                    [void]$segs.Add(@($chipN, (Get-TuiToneColor 'info'), $c.BorderDim))
                    [void]$segs.Add(@((' ' * $gapN), $c.Text, $null))
                } else {
                    [void]$segs.Add(@($mk, $c.Text, $null))
                    [void]$segs.Add(@($rest, $c.Text, $null))
                    [void]$segs.Add(@((' ' * $gap), $c.Text, $null))
                }
                if ($badgeWidth -gt 0) {
                    [void]$segs.Add(@(' ', $c.Text, $null))
                    if ($r.Badge) {
                        [void]$segs.Add(@($r.Badge, (Get-TuiToneColor $r.Tone), $null))
                        [void]$segs.Add(@(((' ' * ($badgeWidth - $r.Badge.Length)) + ' '), $c.Text, $null))
                    } else {
                        [void]$segs.Add(@((' ' * ($badgeWidth + 1)), $c.Text, $null))
                    }
                }
                [void]$segs.Add(@($g.V, $c.BorderDim, $null))
            }
        }
        [void]$lines.Add($segs)
    }

    if ($useBlankSpacers) {
        $segs = New-Object System.Collections.ArrayList
        [void]$segs.Add(@(($g.V + (' ' * $inner) + $g.V), $c.BorderDim, $null))
        [void]$lines.Add($segs)
    }

    $hint = if ($Hint) { $Hint } else { Get-TuiHint -Inner $inner }
    if ($hint.Length -gt $inner) { $hint = $hint.Substring(0, $inner) }
    $fill = [Math]::Max(0, $inner - 1 - $hint.Length)
    $segs = New-Object System.Collections.ArrayList
    [void]$segs.Add(@(($g.BL + $g.H), $c.Border, $null))
    [void]$segs.Add(@($hint, $c.Footer, $null))
    [void]$segs.Add(@((($g.H * $fill) + $g.BR), $c.Border, $null))
    [void]$lines.Add($segs)

    # Banner text block: logo rows, blank line, subtitle rows. The "ZAPRET + ARCUS"
    # logo rows are FIRST, then the blank line and the subtitle rows. There is no
    # dividing rule and no credit/tag line.
    $cap = $null
    if ($showCaption) {
        $cap = Get-TuiCaption -Subtitle $Definition.Subtitle -Width $artW
    }
    $block = New-Object System.Collections.ArrayList
    if ($showCaption) {
        for ($a = 0; $a -lt $layout.Art.Count; $a++) { [void]$block.Add(@('art', $a)) }
        $subRows = @()
        if ($null -ne $cap) { $subRows = @($cap.Sub) }
        if ($subRows.Count -gt 0) {
            [void]$block.Add(@('blank', 0))
            foreach ($s in $subRows) { [void]$block.Add(@('segs', $s)) }
        }
    }
    # In Side mode the right-hand block sits in the free space to the right of the
    # frame, centered between the frame and the console edge (never closer than 3
    # columns to the frame), and is centered vertically against the frame.
    $artTop = 0
    $total = $lines.Count
    $artX = $frameWidth + 3
    if ($layout.Mode -eq 'Side') {
        if ($Width -gt 0) {
            $avail = $Width - $frameWidth - $artW
            if ($avail -gt 0) {
                # Frame keeps no trailing space here: the gap itself is the spacing.
                $artX = $frameWidth + [int][Math]::Floor($avail / 2)
                if ($artX -lt ($frameWidth + 3)) { $artX = $frameWidth + 3 }
            }
        }
        if ($block.Count -gt 0) {
            $total = [Math]::Max($lines.Count, $block.Count)
            $artTop = [int][Math]::Floor(($total - $block.Count) / 2)
            if ($artTop -lt 0) { $artTop = 0 }
        }
    }
    $blockH = $block.Count

    # Network-activity chart: the lower ~half of the right-hand column on the home
    # screen (Side layout only; Stack/None keep the plain banner block). The top
    # half holds the logo/rule/subtitle block centered in it. The chart is drawn live by the
    # idle worker (not part of the static frame / RenderOnly output).
    $chart = $null
    if ($showCaption -and $layout.Mode -eq 'Side') {
        $half = [int][Math]::Floor($total / 2)
        $chH = $total - 1 - $half
        if ($chH -ge 9 -and $half -ge ($block.Count + 1)) {
            $chart = [pscustomobject]@{
                X = $artX; Y = $half; W = $artW; H = $chH
                GraphH = ($chH - 6)   # rows: blank, title, rule, top, graph.., bottom, rx stat, tx stat
            }
            # Block moves to the top half, centered vertically within it.
            $artTop = [int][Math]::Floor(($half - $block.Count) / 2)
            if ($artTop -lt 1) { $artTop = 1 }
            $total = [Math]::Max($total, $artTop + $block.Count)
        }
    }
    return [pscustomobject]@{
        Mode = $layout.Mode; Layout = $layout; Art = $layout.Art; ArtWidth = $artW
        Lines = $lines; LineCount = $lines.Count; Cap = $cap; Block = $block; BlockH = $blockH
        ArtTop = $artTop; ArtX = $artX; Total = $total; Inner = $inner; FrameWidth = $frameWidth
        LineWidth = $lineWidth; FramePadL = $framePadL; ArtPadL = $artPadL; Chart = $chart
        Key = ("{0}|{1}|{2}|{3}|{4}|{5}" -f $layout.Mode, $artX, $artTop, $artW, $lineWidth, $total)
    }
}

function Get-TuiNetCounter {
    param([string]$IfName = '')
    # Fresh sampling context for the network chart (interface + last byte counters).
    # -IfName pins a specific adapter (tests); empty = pick the best one automatically.
    return [pscustomobject]@{ If = $null; IfName = $IfName; Rx = [long]0; Tx = [long]0; Stamp = [long]0; Started = $false; Failed = $false }
}

function Get-TuiNetSample {
    # One network-throughput sample (bytes/sec received and sent). The first call
    # picks the busiest up, non-loopback interface (Wireless/Ethernet preferred) and
    # only primes the counters; later calls return @{ Rx = <long>; Tx = <long> } rates
    # over the elapsed interval, or $null when no adapter is usable.
    param($Counter)
    if ($null -eq $Counter -or $Counter.Failed) { return $null }
    try {
        if ($null -eq $Counter.If) {
            $ifs = @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces())
            $best = $null; $bestScore = -1
            foreach ($i in $ifs) {
                if ($null -ne $Counter.IfName -and $Counter.IfName.Length -gt 0 -and $i.Name -ne $Counter.IfName) { continue }
                if ($i.OperationalStatus -ne 'Up') { continue }
                if ($i.NetworkInterfaceType -eq 'Loopback' -or $i.NetworkInterfaceType -eq 'Tunnel') { continue }
                $score = 0
                if ($i.NetworkInterfaceType -eq 'Wireless80211' -or $i.NetworkInterfaceType -eq 'Ethernet') { $score += 100 }
                try { if ($i.Speed -gt 0) { $score += 10 } } catch { }
                if ($score -gt $bestScore) { $bestScore = $score; $best = $i }
            }
            if ($null -eq $best) { $Counter.Failed = $true; return $null }
            $Counter.If = $best
        }
        $s = $Counter.If.GetIPv4Statistics()
        $rx = [long][UInt64]$s.BytesReceived
        $tx = [long][UInt64]$s.BytesSent
        $now = [long][Diagnostics.Stopwatch]::GetTimestamp()
        $freq = [double][Diagnostics.Stopwatch]::Frequency
        if ($Counter.Started) {
            $dt = ($now - [long]$Counter.Stamp) / $freq
            if ($dt -le 0.001) { return $null }
            $drx = $rx - [long]$Counter.Rx
            $dtx = $tx - [long]$Counter.Tx
            if ($drx -lt 0) { $drx = 0 }
            if ($dtx -lt 0) { $dtx = 0 }
            $Counter.Rx = $rx; $Counter.Tx = $tx; $Counter.Stamp = $now
            return @{ Rx = [long]($drx / $dt); Tx = [long]($dtx / $dt) }
        }
        $Counter.Started = $true
        $Counter.Rx = $rx; $Counter.Tx = $tx; $Counter.Stamp = $now
        return @{ Rx = [long]0; Tx = [long]0 }
    } catch {
        $Counter.Failed = $true
        return $null
    }
}

function Get-TuiNetStats {
    # Aggregates a chart sample list into the values shown above the graph.
    param($Hist)
    $n = 0; $rx = [long]0; $tx = [long]0; $peak = [long]0
    if ($null -ne $Hist) {
        for ($i = 0; $i -lt $Hist.Count; $i++) {
            $h = $Hist[$i]
            $n++
            $rx += [long]$h[0]; $tx += [long]$h[1]
            $v = [long]$h[0] + [long]$h[1]
            if ($v -gt $peak) { $peak = $v }
        }
    }
    $avgRx = 0; $avgTx = 0
    if ($n -gt 0) { $avgRx = [long]($rx / $n); $avgTx = [long]($tx / $n) }
    $curRx = 0; $curTx = 0
    if ($n -gt 0) { $curRx = [long]$Hist[$n - 1][0]; $curTx = [long]$Hist[$n - 1][1] }
    return [pscustomobject]@{ N = $n; CurRx = $curRx; CurTx = $curTx; AvgRx = $avgRx; AvgTx = $avgTx; Peak = $peak }
}

function Format-TuiRate {
    # Compact human readable byte/s: 0 B/s, 12.3 KB/s, 1.42 MB/s.
    param([long]$Bytes)
    if ($Bytes -lt 1024) { return ("{0} B/s" -f $Bytes) }
    if ($Bytes -lt 1048576) { return ("{0:N1} KB/s" -f ($Bytes / 1024.0)) }
    if ($Bytes -lt 1073741824) { return ("{0:N2} MB/s" -f ($Bytes / 1048576.0)) }
    return ("{0:N2} GB/s" -f ($Bytes / 1073741824.0))
}

function Write-TuiChart {
    # Draws the network-activity panel live in the lower right column (Side layout):
    #   blank / title / rule / graph rows / axis / RX / TX (+ peak).
    # The graph rows are a Braille dot canvas on a VT console (2 x 4 dots per cell, so
    # 2x horizontal and 4x vertical resolution): RX is a filled bright-red area rising
    # from the bottom, TX is a white line over it, and a faint dark-gray grid sits
    # behind (at 1/3 and 2/3 height). One sample is one dot column, newest at the
    # right edge, so every new sample glides the graph left by half a character; only
    # the last W*2 samples are visible. -Scale is the vertical full-scale value in
    # B/s (the sampler's decaying peak); 0 derives it from the samples. Without VT
    # the classic ASCII '#' (received) / 'o' (sent) bars are drawn instead (never in
    # RenderOnly / piped output, which do not draw the chart). Every row is padded to
    # W columns so the panel never disturbs the frame column. The worker runspace
    # loads this function from the main script (one implementation).
    param($Chart, $Hist, [long]$CurRx = 0, [long]$CurTx = 0, [long]$AvgRx = 0, [long]$AvgTx = 0, [long]$Peak = 0, [long]$UpSec = -1, [double]$Scale = 0)
    if ($null -eq $Chart) { return }
    $g = $script:G
    $c = $script:C
    $origBg = $script:OrigBg
    $w = [int]$Chart.W
    $gh = [int]$Chart.GraphH
    $h = [int]$Chart.H
    $x = [int]$Chart.X
    $y = [int]$Chart.Y
    if ($w -lt 8 -or $gh -lt 1) { return }
    $histN = 0
    if ($null -ne $Hist) { $histN = $Hist.Count }
    $cols = [Math]::Min($histN, $w - 1)
    $startIdx = $histN - $cols
    $peakV = [long]0
    for ($pi = 0; $pi -lt $histN; $pi++) {
        $pv = [long]$Hist[$pi][0] + [long]$Hist[$pi][1]
        if ($pv -gt $peakV) { $peakV = $pv }
    }
    if ($peakV -lt 1) { $peakV = [long]1 }
    $rows = New-Object System.Collections.ArrayList
    # row 0: blank
    [void]$rows.Add(@{ T = (' ' * $w); Fg = $c.Text; Ansi = $false })
    # row 1: title (bright red, like a section heading)
    $tTxt = ' NETWORK ACTIVITY'
    if ($tTxt.Length -gt $w) { $tTxt = $tTxt.Substring(0, $w) }
    [void]$rows.Add(@{ T = $tTxt.PadRight($w); Fg = $c.Section; Ansi = $false })
    # row 2: rule (dark red) under the title
    $rTxt = ' ' + ($g.Sep * [Math]::Max(1, $w - 1))
    if ($rTxt.Length -gt $w) { $rTxt = $rTxt.Substring(0, $w) }
    [void]$rows.Add(@{ T = $rTxt.PadRight($w); Fg = $c.Sep; Ansi = $false })
    # Graph rows top..bottom; the bottom graph row is the axis. Graph columns span
    # the whole panel width (newest sample at the right edge).
    $gTop = $rows.Count
    $useBraille = ($script:Vt -and $gh -ge 2)
    if ($useBraille) {
        # Braille dot canvas: the graph is the gh-1 rows above the axis row.
        # Dot bits: #1 #2 #4 #7 left column, #3 #5 #6 #8 right column; within a cell
        # row 0 is the top dot row and row 3 the bottom one.
        $grRows = $gh - 1
        $dx = $w * 2
        $dy = $grRows * 4
        $bits = @(0x01, 0x02, 0x04, 0x40, 0x08, 0x10, 0x20, 0x80)
        $rxM = New-Object 'int[]' ($grRows * $w)
        $txM = New-Object 'int[]' ($grRows * $w)
        $gdM = New-Object 'int[]' ($grRows * $w)
        # Faint grid: one dot row at 1/3 and one at 2/3 of the canvas height, both
        # dot columns of every cell (a fine dotted rule).
        for ($gg = 1; $gg -le 2; $gg++) {
            $dyt = [int][Math]::Floor($dy * $gg / 3)
            if ($dyt -lt 0 -or $dyt -ge $dy) { continue }
            $gy = $dyt -shr 2
            $yr = $dyt -band 3
            $gm = $bits[$yr] -bor $bits[4 + $yr]
            $go = $gy * $w
            for ($cx = 0; $cx -lt $w; $cx++) { $gdM[$go + $cx] = $gdM[$go + $cx] -bor $gm }
        }
        # Vertical full scale: the decaying peak when the sampler passes one,
        # otherwise the strongest plotted sample; never below 1 KB/s.
        $floor = 1024.0
        $full = [double]$Scale
        if ($full -le 0) {
            for ($gi = 0; $gi -lt $histN; $gi++) {
                $gv = [double]$Hist[$gi][0]
                $gt = [double]$Hist[$gi][1]
                if ($gt -gt $gv) { $gv = $gt }
                if ($gv -gt $full) { $full = $gv }
            }
            $full = $full * 1.06
        }
        if ($full -lt $floor) { $full = $floor }
        $prev = -1
        for ($dc = 0; $dc -lt $dx; $dc++) {
            $si = $histN - $dx + $dc
            $cx = $dc -shr 1
            $xb = $dc -band 1
            $hx = 0
            $hz = 0.0
            if ($si -ge 0) {
                $hz = [double]$Hist[$si][0] / $full * $dy
                if ($hz -gt $dy) { $hz = $dy }
                $hx = [int][Math]::Round($hz)
            }
            # RX: filled area from the baseline up to the sample's height.
            for ($k = 0; $k -lt $hx; $k++) {
                $dyt = $dy - 1 - $k
                $idx = ($dyt -shr 2) * $w + $cx
                $rxM[$idx] = $rxM[$idx] -bor $bits[($dyt -band 3) + 4 * $xb]
            }
            # TX: white line; every dot row between the previous and the current
            # sample is filled so the line stays connected on steep flanks. A zero
            # sample sits on the bottom dot row.
            $hz = 0.0
            if ($si -ge 0) {
                $hz = [double]$Hist[$si][1] / $full * $dy
                if ($hz -gt $dy) { $hz = $dy }
            }
            $hy = [int][Math]::Round($hz)
            if ($hy -le 0) { $prev = $dy - 1; continue }
            $y0 = $dy - $hy
            if ($y0 -lt 0) { $y0 = 0 }
            if ($y0 -gt ($dy - 1)) { $y0 = $dy - 1 }
            $ya = $y0
            $yb = $y0
            if ($prev -ge 0) {
                if ($prev -lt $ya) { $ya = $prev }
                if ($prev -gt $yb) { $yb = $prev }
            }
            for ($dyt = $ya; $dyt -le $yb; $dyt++) {
                $idx = ($dyt -shr 2) * $w + $cx
                $txM[$idx] = $txM[$idx] -bor $bits[($dyt -band 3) + 4 * $xb]
            }
            $prev = $y0
        }
        # One escape string per graph row: only colour changes emit SGR codes.
        # Layer priority per cell: TX (white) > RX (red) > grid (dark gray) > blank.
        $escRx = $script:Esc + '[38;5;196m'
        $escTx = $script:Esc + '[38;5;255m'
        $escGd = $script:Esc + '[38;5;236m'
        $escOff = $script:SgrFgReset
        for ($gy = 0; $gy -lt $grRows; $gy++) {
            $go = $gy * $w
            $sb = New-Object System.Text.StringBuilder
            $curCol = -1
            for ($cx = 0; $cx -lt $w; $cx++) {
                $idx = $go + $cx
                $mask = $txM[$idx]
                $col = 2
                if ($mask -eq 0) {
                    $mask = $rxM[$idx]
                    $col = 1
                    if ($mask -eq 0) {
                        $mask = $gdM[$idx]
                        $col = 3
                        if ($mask -eq 0) { $col = 0 }
                    }
                }
                if ($col -ne $curCol) {
                    if ($col -eq 0) { [void]$sb.Append($escOff) }
                    elseif ($col -eq 1) { [void]$sb.Append($escRx) }
                    elseif ($col -eq 2) { [void]$sb.Append($escTx) }
                    else { [void]$sb.Append($escGd) }
                    $curCol = $col
                }
                if ($col -eq 0) { [void]$sb.Append(' ') } else { [void]$sb.Append([char](0x2800 + $mask)) }
            }
            [void]$sb.Append($escOff)
            [void]$rows.Add(@{ T = $sb.ToString(); Fg = 0; Ansi = $true })
        }
        # bottom graph row: dark-red axis (kept only when it is inside the panel)
        if ($h -ge ($gTop + $gh)) {
            [void]$rows.Add(@{ T = (' ' + ('-' * ($w - 1))); Fg = $c.Sep; Ansi = $false })
        }
    } else {
        # ASCII fallback (non-VT console): '#' receive level, 'o' send level above it.
        $rowHasBar = New-Object 'bool[]' $gh
        for ($gy = 0; $gy -lt $gh; $gy++) { $rowHasBar[$gy] = $false }
        $grid = New-Object 'char[][]' $gh
        for ($gy = 0; $gy -lt $gh; $gy++) { $grid[$gy] = (' ' * $w).ToCharArray() }
        for ($ci = 0; $ci -lt $cols; $ci++) {
            $hi = $startIdx + $ci
            if ($hi -lt 0 -or $hi -ge $histN) { continue }
            $rv = [long]$Hist[$hi][0]; $tv = [long]$Hist[$hi][1]
            $rxH = [int][Math]::Floor(($rv / [double]$peakV) * $gh)
            $txH = [int][Math]::Floor(($tv / [double]$peakV) * $gh)
            if ($rv -gt 0 -and $rxH -lt 1) { $rxH = 1 }
            if ($tv -gt 0 -and $txH -lt 1) { $txH = 1 }
            if ($rxH -gt $gh) { $rxH = $gh }
            if ($txH -gt $gh) { $txH = $gh }
            $cx = 1 + $ci
            for ($gy = 0; $gy -lt $gh; $gy++) {
                $lvl = $gh - $gy
                if ($lvl -le $rxH) { $grid[$gy][$cx] = [char]'#'; $rowHasBar[$gy] = $true }
                elseif ($lvl -le $txH) { $grid[$gy][$cx] = [char]'o'; $rowHasBar[$gy] = $true }
            }
        }
        for ($gy = 0; $gy -lt $gh; $gy++) {
            $txt = (New-Object string ($grid[$gy], 0, $w))
            if ($gy -eq ($gh - 1)) { $txt = $txt.Substring(0, 1) + ('-' * ($w - 1)) }
            $barFg = $c.Text
            if ($rowHasBar[$gy]) { $barFg = $c.Section }
            $txtFg = $barFg
            if ($gy -eq ($gh - 1)) { $txtFg = $c.Sep }
            [void]$rows.Add(@{ T = $txt; Fg = $txtFg; Ansi = $false })
        }
    }
    # stats: RX / TX current + average, then peak + uptime when the panel has room.
    $rxS = ("  RX {0}  avg {1}" -f (Format-TuiRate $CurRx), (Format-TuiRate $AvgRx))
    $txS = ("  TX {0}  avg {1}" -f (Format-TuiRate $CurTx), (Format-TuiRate $AvgTx))
    if ($rxS.Length -gt $w) { $rxS = $rxS.Substring(0, $w) }
    if ($txS.Length -gt $w) { $txS = $txS.Substring(0, $w) }
    $pkS = $null
    if ($UpSec -ge 0) {
        $pkS = "  peak {0}  up {1}s" -f (Format-TuiRate $Peak), [int]$UpSec
        if ($UpSec -ge 60) { $pkS = "  peak {0}  up {1}m {2:00}s" -f (Format-TuiRate $Peak), [int]($UpSec / 60), ([int]$UpSec % 60) }
    }
    $stats = New-Object System.Collections.ArrayList
    [void]$stats.Add(@{ T = $rxS.PadRight($w); Fg = $c.Section; Ansi = $false })
    [void]$stats.Add(@{ T = $txS.PadRight($w); Fg = $c.Section; Ansi = $false })
    if ($null -ne $pkS) {
        if ($pkS.Length -gt $w) { $pkS = $pkS.Substring(0, $w) }
        [void]$stats.Add(@{ T = $pkS.PadRight($w); Fg = $c.Subtitle; Ansi = $false })
    }
    # Keep the rectangle inside H rows: drop the optional peak line first, then
    # trim graph rows (and the axis if needed) from the bottom for a very short panel.
    $avail = $h - $rows.Count
    if ($stats.Count -gt $avail) {
        while ($stats.Count -gt $avail -and $stats.Count -gt 0) { [void]$stats.RemoveAt($stats.Count - 1) }
    }
    $keepGraph = $h - $gTop - $stats.Count
    if ($keepGraph -lt 0) { $keepGraph = 0 }
    while (($rows.Count - $gTop) -gt $keepGraph) { $rows.RemoveAt($rows.Count - 1) }
    foreach ($s in $stats) { [void]$rows.Add($s) }
    if ($script:Vt) {
        # One escape string for the whole panel: absolute \e[<row>;<col>H per row,
        # SGR runs inside graph rows (truecolor Braille) and a 16-colour SGR for
        # title/rule/stats/ASCII graphs.
        $vtText = Format-TuiChartVt -Chart $Chart -Rows $rows
        Write-TuiAnsi -Text $vtText
    } else {
        try { [Console]::BackgroundColor = $origBg } catch { }
        for ($ri = 0; $ri -lt $rows.Count; $ri++) {
            $yy = $y + $ri
            $r = $rows[$ri]
            try { [Console]::SetCursorPosition($x, $yy) } catch { break }
            if ($r.Ansi) { continue }
            try { [Console]::ForegroundColor = $r.Fg } catch { }
            try { [Console]::BackgroundColor = $origBg } catch { }
            [Console]::Write([string]$r.T)
        }
        try { [Console]::BackgroundColor = $origBg } catch { }
    }
    $snap = New-Object System.Collections.ArrayList
    foreach ($r in $rows) { [void]$snap.Add([pscustomobject]@{ T = [string]$r.T; Fg = [int]$r.Fg; Ansi = [bool]$r.Ansi }) }
    $arr = $snap.ToArray()
    if ($script:Vt) {
        try {
            Add-Member -InputObject $arr -NotePropertyName VtText -NotePropertyValue ([string]$vtText) -ErrorAction Stop
            Add-Member -InputObject $arr -NotePropertyName VtKey -NotePropertyValue ('{0}|{1}' -f [int]$Chart.Y, [int]$Chart.H) -ErrorAction Stop
        } catch { }
    }
    return (,$arr)
}
function Format-TuiChartVt {
    # Pre-encodes a chart snapshot row list into one absolute-position VT string
    # (same bytes the VT branch of Write-TuiChart sends). Stored on the snapshot
    # as a NoteProperty so Write-TuiChartRows can replay the panel after a keypress
    # with a single console write instead of rebuilding every row.
    param($Chart, $Rows)
    if ($null -eq $Chart -or $null -eq $Rows) { return '' }
    $x = [int]$Chart.X; $y = [int]$Chart.Y
    $escAll = $script:Esc
    $sgrFg = $script:SgrFg
    $sb = New-Object System.Text.StringBuilder
    for ($ri = 0; $ri -lt $Rows.Count; $ri++) {
        $r = $Rows[$ri]
        [void]$sb.Append($escAll)
        [void]$sb.Append('[')
        [void]$sb.Append([string]($y + $ri + 1))
        [void]$sb.Append(';')
        [void]$sb.Append([string]($x + 1))
        [void]$sb.Append('H')
        if ($r.Ansi) {
            [void]$sb.Append($escAll)
            [void]$sb.Append('[0m')
            [void]$sb.Append([string]$r.T)
        } else {
            [void]$sb.Append($sgrFg[[int]$r.Fg])
            [void]$sb.Append([string]$r.T)
        }
        [void]$sb.Append($escAll)
        [void]$sb.Append('[0m')
    }
    return $sb.ToString()
}

function Write-TuiChartRows {
    # Repaints a snapshot returned by Write-TuiChart (same rows, same colours) into
    # the panel rectangle; used after a full frame redraw so the graph does not blank
    # while waiting for the worker's next sample.
    param($Chart, $Rows)
    if ($null -eq $Chart -or $null -eq $Rows) { return }
    $origBg = $script:OrigBg
    $x = [int]$Chart.X; $y = [int]$Chart.Y
    if ($script:Vt) {
        $cached = $null
        try { $cached = $Rows.VtText } catch { $cached = $null }
        if ($cached -is [string] -and $cached.Length -gt 0) {
            $key = ('{0}|{1}' -f [int]$Chart.Y, [int]$Chart.H)
            $have = ''
            try { $have = [string]$Rows.VtKey } catch { $have = '' }
            if ($have -ne $key) {
                # Snapshot came from another panel geometry: fall through to a rebuild.
                $cached = $null
            } else {
                Write-TuiAnsi -Text $cached
                return
            }
        }
        $sb = New-Object System.Text.StringBuilder
        $escAll = $script:Esc
        for ($ri = 0; $ri -lt $Rows.Count; $ri++) {
            $r = $Rows[$ri]
            [void]$sb.Append($escAll)
            [void]$sb.Append('[')
            [void]$sb.Append([string]($y + $ri + 1))
            [void]$sb.Append(';')
            [void]$sb.Append([string]($x + 1))
            [void]$sb.Append('H')
            if ($r.Ansi) {
                [void]$sb.Append($escAll)
                [void]$sb.Append('[0m')
                [void]$sb.Append([string]$r.T)
            } else {
                [void]$sb.Append($script:SgrFg[[int]$r.Fg])
                [void]$sb.Append([string]$r.T)
            }
            [void]$sb.Append($escAll)
            [void]$sb.Append('[0m')
        }
        Write-TuiAnsi -Text $sb.ToString()
        return
    }
    try { [Console]::BackgroundColor = $origBg } catch { }
    for ($ri = 0; $ri -lt $Rows.Count; $ri++) {
        $r = $Rows[$ri]
        try { [Console]::SetCursorPosition($x, ($y + $ri)) } catch { break }
        if ($r.Ansi) { continue }
        try { [Console]::ForegroundColor = [ConsoleColor][int]$r.Fg } catch { }
        try { [Console]::BackgroundColor = $origBg } catch { }
        [Console]::Write([string]$r.T)
    }
    try { [Console]::BackgroundColor = $origBg } catch { }
}
function Write-TuiFrameVt {
    # Interactive VT frame writer. Builds the whole frame as one string (cursor
    # addressed per row with \e[<row>;1H, SGR runs for the colours, \e[K to erase a
    # shorter row's tail) and sends it with one [Console]::Write: no per-segment
    # console property sets and no screen clear, so a keypress redraws in a few ms
    # instead of ~150 ms and never flickers.
    param($Parts)
    $p = $Parts
    $esc = $script:Esc
    $lines = $p.Lines
    $layout = $p.Layout
    $art = $p.Art
    $frameWidth = $p.FrameWidth
    $lineWidth = $p.LineWidth
    $artPadL = $p.ArtPadL
    $framePadL = $p.FramePadL
    $block = $p.Block
    $blockH = $p.BlockH
    $artTop = $p.ArtTop
    $artX = $p.ArtX
    $total = $p.Total
    $sgrFg = $script:SgrFg
    $reset = $script:SgrFgReset
    $sb = New-Object System.Text.StringBuilder
    $tmp = New-Object System.Text.StringBuilder
    $rowNo = 0
    if ($layout.Mode -eq 'Side') {
        for ($i = 0; $i -lt $total; $i++) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H')
            if ($i -lt $lines.Count) {
                [void]$tmp.Clear()
                Format-TuiSegsAnsi -Sb $tmp -Segments $lines[$i]
                $fl = Get-TuiSegmentsWidth $lines[$i]
                [void]$sb.Append($tmp.ToString())
                if ($fl -lt $frameWidth) { [void]$sb.Append(' ', $frameWidth - $fl) }
            } else {
                [void]$sb.Append(' ', $frameWidth)
            }
            $row = $i - $artTop
            if ($row -ge 0 -and $row -lt $blockH) {
                $gap = $artX - $frameWidth
                if ($gap -lt 0) { $gap = 0 }
                $item = $block[$row]
                if ($item[0] -eq 'art') {
                    $ai = [int]$item[1]
                    if ($gap -gt 0) { [void]$sb.Append(' ', $gap) }
                    [void]$sb.Append($sgrFg[[int]$script:C.Art[[Math]::Min($ai, $script:C.Art.Count - 1)]])
                    [void]$sb.Append($art[$ai])
                    [void]$sb.Append($reset)
                } elseif ($item[0] -eq 'segs') {
                    if ($gap -gt 0) { [void]$sb.Append(' ', $gap) }
                    [void]$tmp.Clear()
                    Format-TuiSegsAnsi -Sb $tmp -Segments $item[1]
                    [void]$sb.Append($tmp.ToString())
                }
            }
            [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
        # wipe rows below the new frame (a previous taller layout leaves leftovers)
        for ($k = 0; $k -lt 4; $k++) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H'); [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
    } elseif ($layout.Mode -eq 'Stack') {
        $left = ' ' * $artPadL
        for ($bi = 0; $bi -lt $blockH; $bi++) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H')
            $item = $block[$bi]
            if ($artPadL -gt 0) { [void]$sb.Append($left) }
            $used = 0
            if ($item[0] -eq 'art') {
                $ai = [int]$item[1]
                [void]$sb.Append($sgrFg[[int]$script:C.Art[[Math]::Min($ai, $script:C.Art.Count - 1)]])
                [void]$sb.Append($art[$ai])
                [void]$sb.Append($reset)
                $used = $art[$ai].Length
            } elseif ($item[0] -eq 'segs') {
                [void]$tmp.Clear()
                Format-TuiSegsAnsi -Sb $tmp -Segments $item[1]
                [void]$sb.Append($tmp.ToString())
                $used = Get-TuiSegmentsWidth $item[1]
            }
            $rem = $lineWidth - $artPadL - $used
            if ($rem -gt 0) { [void]$sb.Append(' ', $rem) }
            [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
        $rowNo++
        [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H'); [void]$sb.Append($esc); [void]$sb.Append('[K')
        foreach ($ln in $lines) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H')
            if ($framePadL -gt 0) { [void]$sb.Append(' ', $framePadL) }
            [void]$tmp.Clear()
            Format-TuiSegsAnsi -Sb $tmp -Segments $ln
            [void]$sb.Append($tmp.ToString())
            $len = Get-TuiSegmentsWidth $ln
            $rem = $lineWidth - $framePadL - $len
            if ($rem -gt 0) { [void]$sb.Append(' ', $rem) }
            [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
        for ($k = 0; $k -lt 4; $k++) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H'); [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
    } else {
        foreach ($ln in $lines) {
            $rowNo++
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]$rowNo); [void]$sb.Append(';1H')
            [void]$tmp.Clear()
            Format-TuiSegsAnsi -Sb $tmp -Segments $ln
            [void]$sb.Append($tmp.ToString())
            [void]$sb.Append($esc); [void]$sb.Append('[K')
        }
    }
    [void]$sb.Append($reset)
    Write-TuiAnsi -Text $sb.ToString()
}
function Write-TuiAnsi {
    # Single console write for an already-built escape string (VT mode only).
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return }
    try { [Console]::Write($Text) } catch { }
}

function Write-TuiFrame {
    param($Definition, [int]$Selected = 0, [int]$Width = 0, [switch]$Interactive, [int]$Height = 0, [string]$Hint = '')
    Sync-TuiOutEncoding
    $p = Get-TuiFrameParts -Definition $Definition -Selected $Selected -Width $Width -Interactive:$Interactive -Height $Height -Hint $Hint
    if ($script:Vt -and $Interactive) { Write-TuiFrameVt -Parts $p; return }
    $lines = $p.Lines
    $cap = $p.Cap
    $layout = $p.Layout
    $art = $p.Art
    $artW = $p.ArtWidth
    $frameWidth = $p.FrameWidth
    $lineWidth = $p.LineWidth
    $artPadL = $p.ArtPadL
    $framePadL = $p.FramePadL
    try { [Console]::ResetColor() } catch { }

    if ($layout.Mode -eq 'Side') {
        $block = $p.Block
        $blockH = $p.BlockH
        $artTop = $p.ArtTop
        $total = $p.Total
        for ($i = 0; $i -lt $total; $i++) {
            if ($i -lt $lines.Count) {
                Write-TuiSegments -Segments $lines[$i] -Interactive:$Interactive
                # pad the frame column to $frameWidth with neutral color
                $frameTextLen = Get-TuiSegmentsWidth $lines[$i]
                if ($frameTextLen -lt $frameWidth) {
                    Write-TuiPlain ((' ' * ($frameWidth - $frameTextLen)))
                }
            } else {
                Write-TuiPlain ((' ' * $frameWidth))
            }
            $row = $i - $artTop
            if ($row -ge 0 -and $row -lt $blockH) {
                $gap = $p.ArtX - $frameWidth
                if ($gap -lt 0) { $gap = 0 }
                $item = $block[$row]
                if ($item[0] -eq 'art') {
                    Write-TuiPlain (' ' * $gap)
                    Write-TuiArtRow -Text $art[$item[1]] -Row $item[1]
                } elseif ($item[0] -eq 'segs') {
                    Write-TuiPlain (' ' * $gap)
                    Write-TuiSegments -Segments $item[1] -Interactive:$Interactive
                }
            }
            try { [Console]::ResetColor() } catch { }
            [Console]::WriteLine()
        }
        if ($Interactive -and $null -ne $p.Chart) {
            # Empty network panel; the idle worker fills its graph rows live.
            try { Write-TuiChart -Chart $p.Chart -Hist $null -UpSec 0 } catch { }
        }
    } elseif ($layout.Mode -eq 'Stack') {
        $left = ' ' * $artPadL
        for ($bi = 0; $bi -lt $p.BlockH; $bi++) {
            $item = $p.Block[$bi]
            Write-TuiPlain $left
            $used = 0
            if ($item[0] -eq 'art') {
                Write-TuiArtRow -Text $art[$item[1]] -Row $item[1]
                $used = $art[$item[1]].Length
            } elseif ($item[0] -eq 'segs') {
                Write-TuiSegments -Segments $item[1] -Interactive:$Interactive
                $used = Get-TuiSegmentsWidth $item[1]
            }
            $rem = $lineWidth - $artPadL - $used
            if ($rem -gt 0) { Write-TuiPlain (' ' * $rem) }
            try { [Console]::ResetColor() } catch { }
            [Console]::WriteLine()
        }
        [Console]::WriteLine()
        foreach ($ln in $lines) {
            Write-TuiPlain ((' ' * $framePadL))
            Write-TuiSegments -Segments $ln -Interactive:$Interactive
            $len = Get-TuiSegmentsWidth $ln
            $rem = $lineWidth - $framePadL - $len
            if ($rem -gt 0) { Write-TuiPlain (' ' * $rem) }
            try { [Console]::ResetColor() } catch { }
            [Console]::WriteLine()
        }
    } else {
        foreach ($ln in $lines) {
            Write-TuiSegments -Segments $ln -Interactive:$Interactive
            try { [Console]::ResetColor() } catch { }
            [Console]::WriteLine()
        }
    }
    try { [Console]::ResetColor() } catch { }
}

function Clear-TuiScreen {
    # Same clear in every mode so the frame always starts at the same place and an
    # animated banner does not leave leftovers.
    if ($script:Vt) {
        $esc = [string][char]27
        try { [Console]::Write($esc + '[0m' + $esc + '[2J' + $esc + '[H') } catch { }
        return
    }
    try { [Console]::SetCursorPosition(0, 0) } catch { }
    try { [Console]::Clear() } catch { }
    try { [Console]::SetCursorPosition(0, 0) } catch { }
}

function Get-TuiBlockDraws {
    param($Parts)
    # Draw list for the banner block only (right column in Side mode, centered in Stack).
    $draws = New-Object System.Collections.ArrayList
    if ($Parts.Mode -eq 'None' -or $Parts.BlockH -le 0) { return ,$draws }
    if ($Parts.Mode -eq 'Side') {
        $col = $Parts.ArtX
        for ($bi = 0; $bi -lt $Parts.BlockH; $bi++) {
            $y = $Parts.ArtTop + $bi
            if ($y -lt 0) { continue }
            $item = $Parts.Block[$bi]
            if ($item[0] -eq 'art') {
                [void]$draws.Add(@{ Kind = 'art'; X = $col; Y = $y; Row = [int]$item[1]; Block = $bi })
            } elseif ($item[0] -eq 'segs') {
                [void]$draws.Add(@{ Kind = 'segs'; X = $col; Y = $y; Segs = $item[1]; Block = $bi })
            }
        }
    } else {
        # Stack layout: walk the block in order (logo rows, rule, blank, subtitle).
        $y = 0
        for ($bi = 0; $bi -lt $Parts.BlockH; $bi++) {
            $item = $Parts.Block[$bi]
            if ($item[0] -eq 'art') {
                [void]$draws.Add(@{ Kind = 'art'; X = $Parts.ArtPadL; Y = $y; Row = [int]$item[1]; Block = $bi })
            } elseif ($item[0] -eq 'segs') {
                [void]$draws.Add(@{ Kind = 'segs'; X = $Parts.ArtPadL; Y = $y; Segs = $item[1]; Block = $bi })
            }
            $y++
        }
    }
    return ,$draws
}

function Get-TuiBlockRole {
    param($Draw)
    # Classifies a banner-block draw: 'art' | 'rule' | 'tag' | 'sub' | 'other'.
    if ($Draw.Kind -eq 'art') { return 'art' }
    $text = ''
    $bold = $false
    foreach ($seg in $Draw.Segs) {
        $text += [string]$seg[0]
        if ($seg.Count -gt 3 -and $seg[3]) { $bold = $true }
    }
    if ($bold) { return 'tag' }
    $trim = $text.Trim()
    if ($trim.Length -gt 0 -and $trim.Replace($script:G.Sep, '').Length -eq 0) { return 'rule' }
    if ($trim.Length -gt 0) { return 'sub' }
    return 'other'
}

function Write-TuiAtVt {
    # VT twin of Write-TuiAt: builds one escape string for the item (position + SGR runs)
    # and writes it in a single call. Same colour rules as the console-API version.
    param($Draw, $TextOverride = $null, [bool]$UseSweep = $false, [int]$SweepCol = -1, $Phase = $null)
    $esc = $script:Esc
    $c = $script:C
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append([string]([int]$Draw.Y + 1)); [void]$sb.Append(';'); [void]$sb.Append([string]([int]$Draw.X + 1)); [void]$sb.Append('H')
    [void]$sb.Append($script:SgrFgReset)
    if ($Draw.Kind -eq 'art') {
        $text = if ($null -ne $TextOverride) { $TextOverride } else { $script:ArtTexts[$Draw.Row] }
        $base = $c.Art[[Math]::Min($Draw.Row, $c.Art.Count - 1)]
        $full = $script:G.Full
        if ($UseSweep) {
            # Only the halo columns (+-2 around SweepCol) need per-char work: everything
            # outside is one run of the resting colour (or the Phase colour).
            $rest = $base
            if ($null -ne $Phase) { $rest = $Phase }
            $n = $text.Length
            $escR = $script:SgrFg[[int]$rest]
            $escP = $script:SgrFg[[int]$script:ArtPeak]
            $escS = $script:SgrFg[[int]$script:ArtSweep]
            if ($SweepCol -lt -2 -or $SweepCol -gt ($n + 1)) {
                [void]$sb.Append($escR); [void]$sb.Append($text); [void]$sb.Append($script:SgrFgReset)
                Write-TuiAnsi -Text $sb.ToString()
                return
            }
            $lo = [Math]::Max(0, $SweepCol - 2)
            $hi = [Math]::Min($n - 1, $SweepCol + 2)
            $pos = 0
            if ($lo -gt 0) { [void]$sb.Append($escR); [void]$sb.Append($text.Substring(0, $lo)); $pos = $lo }
            $curCol = $rest
            while ($pos -le $hi) {
                $ch = $text[$pos]
                $col = $rest
                if ($ch -eq $full) {
                    $d = $pos - $SweepCol
                    if ($d -eq 0) { $col = $script:ArtSweep }
                    elseif ([Math]::Abs($d) -le 2) { $col = $script:ArtPeak }
                }
                if ($col -ne $curCol) {
                    if ($col -eq $script:ArtSweep) { [void]$sb.Append($escS) } elseif ($col -eq $script:ArtPeak) { [void]$sb.Append($escP) } else { [void]$sb.Append($escR) }
                    $curCol = $col
                }
                [void]$sb.Append([string]$ch)
                $pos++
            }
            if ($pos -lt $n) {
                if ($curCol -ne $rest) { [void]$sb.Append($escR) }
                [void]$sb.Append($text.Substring($pos))
            }
            [void]$sb.Append($script:SgrFgReset)
        } elseif ($null -ne $Phase) {
            [void]$sb.Append($script:SgrFg[[int]$Phase])
            [void]$sb.Append($text)
            [void]$sb.Append($script:SgrFgReset)
        } else {
            [void]$sb.Append($script:SgrFg[[int]$base])
            [void]$sb.Append($text)
            [void]$sb.Append($script:SgrFgReset)
        }
        Write-TuiAnsi -Text $sb.ToString()
        return
    }
    $segs = $Draw.Segs
    if ($null -ne $TextOverride) {
        $baseFg = $null; $boldFg = $null
        foreach ($seg in $segs) {
            if ($seg.Count -gt 3 -and $seg[3]) { if ($null -eq $boldFg) { $boldFg = $c.TagBold } }
            elseif ($null -eq $baseFg) { $baseFg = $seg[1] }
        }
        if ($null -eq $baseFg) { $baseFg = $c.Tag }
        if ($null -eq $boldFg) { $boldFg = $baseFg }
        $txt = [string]$TextOverride
        $lead = $txt.Length - $txt.TrimStart().Length
        $body = $txt.Trim()
        if ($lead -gt 0) {
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append((Get-TuiSgr -Fg $baseFg)); [void]$sb.Append('m')
            [void]$sb.Append($txt.Substring(0, $lead))
        }
        if ($body.Length -gt 0) {
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append((Get-TuiSgr -Fg $boldFg)); [void]$sb.Append('m')
            [void]$sb.Append($body)
        }
        $tail = $txt.Length - $lead - $body.Length
        if ($tail -gt 0) {
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append((Get-TuiSgr -Fg $baseFg)); [void]$sb.Append('m')
            [void]$sb.Append($txt.Substring($lead + $body.Length, $tail))
        }
    } elseif ($null -ne $Phase) {
        foreach ($seg in $segs) {
            $txt = [string]($seg[0])
            if ($txt.Length -eq 0) { continue }
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append((Get-TuiSgr -Fg $Phase)); [void]$sb.Append('m')
            [void]$sb.Append($txt)
        }
    } else {
        foreach ($seg in $segs) {
            $txt = [string]($seg[0])
            if ($txt.Length -eq 0) { continue }
            $fg = $seg[1]
            $bold = ($seg.Count -gt 3 -and $seg[3])
            if ($bold) { $fg = $c.TagBold }
            [void]$sb.Append($esc); [void]$sb.Append('['); [void]$sb.Append((Get-TuiSgr -Fg $fg -Bold:$bold)); [void]$sb.Append('m')
            [void]$sb.Append($txt)
        }
    }
    [void]$sb.Append($esc); [void]$sb.Append('[0m')
    Write-TuiAnsi -Text $sb.ToString()
}

function Write-TuiAt {
    # Draws one banner block item at its absolute screen position (no newline).
    #   -UseSweep / -SweepCol : white-core / red-halo highlight at column SweepCol.
    #   -Phase                : flat colour override for the logo row or a text line.
    param($Draw, $TextOverride = $null, [bool]$UseSweep = $false, [int]$SweepCol = -1, $Phase = $null)
    if ($script:Vt) { Write-TuiAtVt -Draw $Draw -TextOverride $TextOverride -UseSweep $UseSweep -SweepCol $SweepCol -Phase $Phase; return }
    try { [Console]::SetCursorPosition($Draw.X, $Draw.Y) } catch { return }
    $c = $script:C
    $origBg = $script:OrigBg
    if ($Draw.Kind -eq 'art') {
        $text = if ($null -ne $TextOverride) { $TextOverride } else { $script:ArtTexts[$Draw.Row] }
        $base = $c.Art[[Math]::Min($Draw.Row, $c.Art.Count - 1)]
        $full = $script:G.Full
        if ($UseSweep) {
            # Specular highlight (TTE "Highlight"): the logo stays on its red gradient;
            # a white-hot core with a bright-red halo runs across it. -Phase overrides the
            # resting colour. Runs of equal colour are written in one call so an
            # idle frame stays cheap.
            $rest = $base
            if ($null -ne $Phase) { $rest = $Phase }
            $run = ''
            $runCol = $null
            for ($x = 0; $x -le $text.Length; $x++) {
                if ($x -lt $text.Length) {
                    $col = $rest
                    $ch = $text[$x]
                    if ($ch -eq $full) {
                        $d = $x - $SweepCol
                        if ($d -eq 0) { $col = $script:ArtSweep }
                        elseif ([Math]::Abs($d) -le 2) { $col = $script:ArtPeak }
                    }
                } else {
                    $ch = ''
                    $col = $null
                }
                if ($run.Length -gt 0 -and ($x -eq $text.Length -or $col -ne $runCol)) {
                    try { [Console]::ForegroundColor = $runCol } catch { }
                    [Console]::Write($run)
                    $run = ''
                }
                if ($x -lt $text.Length) {
                    if ($run.Length -eq 0) { $runCol = $col }
                    $run += [string]$ch
                }
            }
        } elseif ($null -ne $Phase) {
            try { [Console]::ForegroundColor = $Phase } catch { }
            [Console]::Write($text)
        } else {
            try { [Console]::ForegroundColor = $base } catch { }
            [Console]::Write($text)
        }
    } elseif ($null -ne $TextOverride) {
        # Partial line (typewriter / growing rule): spans keep the base colour,
        # the visible glyph run gets the bold colour when the line has a bold segment.
        $segs = $Draw.Segs
        $baseFg = $null; $boldFg = $null
        foreach ($seg in $segs) {
            if ($seg.Count -gt 3 -and $seg[3]) {
                if ($null -eq $boldFg) { $boldFg = $c.TagBold }
            } elseif ($null -eq $baseFg) {
                $baseFg = $seg[1]
            }
        }
        if ($null -eq $baseFg) { $baseFg = $c.Tag }
        if ($null -eq $boldFg) { $boldFg = $baseFg }
        $txt = [string]$TextOverride
        $lead = $txt.Length - $txt.TrimStart().Length
        $body = $txt.Trim()
        try {
            [Console]::BackgroundColor = $origBg
            [Console]::ForegroundColor = $baseFg
            if ($lead -gt 0) { [Console]::Write($txt.Substring(0, $lead)) }
            if ($body.Length -gt 0) {
                [Console]::ForegroundColor = $boldFg
                [Console]::Write($body)
            }
            $tail = $txt.Length - $lead - $body.Length
            if ($tail -gt 0) {
                [Console]::ForegroundColor = $baseFg
                [Console]::Write($txt.Substring($lead + $body.Length, $tail))
            }
        } catch { }
    } elseif ($null -ne $Phase) {
        # Flat colour for a whole text line (-Phase).
        $segs = $Draw.Segs
        foreach ($seg in $segs) {
            $txt = [string]($seg[0])
            try {
                [Console]::BackgroundColor = $origBg
                [Console]::ForegroundColor = $Phase
            } catch { }
            [Console]::Write($txt)
        }
    } else {
        $segs = $Draw.Segs
        foreach ($seg in $segs) {
            $txt = [string]($seg[0])
            $fg = $seg[1]
            $bold = ($seg.Count -gt 3 -and $seg[3])
            if ($bold) { $fg = $c.TagBold }
            try {
                [Console]::BackgroundColor = $origBg
                [Console]::ForegroundColor = $fg
            } catch { }
            [Console]::Write($txt)
        }
    }
    try { [Console]::BackgroundColor = $origBg } catch { }
}

function Get-TuiIdleState {
    param([string]$Key, [string]$Mode, [int]$ArtWidth, $Draws, $Chart = $null)
    # Cached idle context for the home screen: the network chart panel and its
    # sample history (the banner itself is static - no constant animation).
    if ($null -ne $script:IdleCache -and $script:IdleCache.Key -eq $Key -and $script:IdleCache.Mode -eq $Mode) {
        return $script:IdleCache
    }
    $state = [pscustomobject]@{
        Key = $Key; Mode = $Mode; ArtWidth = $ArtWidth; Frame = 0; Chart = $Chart
        Net = (Get-TuiNetCounter); Hist = (New-Object System.Collections.ArrayList)
        Smooth = (New-Object System.Collections.ArrayList); EmaRx = 0.0; EmaTx = 0.0
        Peak = 0.0; Samples = 0; LastSample = -100000; LastChart = -100000; LastRows = $null
    }
    $script:IdleCache = $state
    return $state
}

# Network chart tuning. The worker runspace gets its own copy of Update-TuiChart
# (serialized helper), so the same literal defaults below are used by both the
# in-process fallback and the worker.
$script:TuiChartMax = 240
# Idle timing: 70 ms per frame. The home screen has no constant logo/rule animation
# any more; the frame clock only drives the live network chart (one sample per frame
# = one Braille dot column, so the graph glides left by half a character per frame).
$script:TuiFrameMs = 70
$script:TuiChartEvery = 1

function Update-TuiChart {
    # Samples the network counters when due (every IntervalFrames frames) and redraws
    # the chart panel when there is something new to show. The raw history (Hist)
    # feeds the stats rows; the graph plots an exponential moving average (Smooth)
    # against a slowly decaying peak, so a burst becomes a soft mound instead of a
    # wall and the panel does not rescale on every spike. Shared by the in-process
    # fallback and the background worker (it is serialized into the worker runspace,
    # so it must only call the helpers listed in Start-TuiIdleWorker).
    param($Chart, $State, [int]$Frame, [long]$NowMs, [int]$IntervalFrames = 1, [int]$MaxSamples = 0)
    if ($null -eq $Chart -or $null -eq $State) { return $false }
    if ($State.Chart -ne $Chart) { return $false }
    if ($IntervalFrames -lt 1) { $IntervalFrames = 1 }
    if (($Frame - $State.LastSample) -lt $IntervalFrames) { return $false }
    $State.LastSample = $Frame
    if ($MaxSamples -le 0) { $MaxSamples = 240 }
    $samp = $null
    try { $samp = Get-TuiNetSample $State.Net } catch { $samp = $null }
    if ($null -eq $samp) {
        if ($State.Samples -eq 0 -and $State.LastChart -lt 0) {
            # No adapter yet: draw the empty panel once so the layout is stable.
            $State.LastChart = $Frame
            try { $rows = Write-TuiChart -Chart $Chart -Hist $State.Smooth -UpSec ([int]($NowMs / 1000)) } catch { $rows = $null }
            if ($null -ne $rows) { $State.LastRows = $rows }
            return $true
        }
        return $false
    }
    [void]$State.Hist.Add(@([long]$samp.Rx, [long]$samp.Tx))
    while ($State.Hist.Count -gt $MaxSamples) { $State.Hist.RemoveAt(0) }
    # Exponential moving average for the plotted series: it rises quickly to a
    # burst (alpha 0.5) and eases down gently (alpha 0.25), so the curve has a
    # smooth lead-in and a long soft tail instead of vertical edges.
    $vr = [double]$samp.Rx
    $vt = [double]$samp.Tx
    $aR = 0.25
    if ($vr -gt $State.EmaRx) { $aR = 0.5 }
    $aT = 0.25
    if ($vt -gt $State.EmaTx) { $aT = 0.5 }
    $State.EmaRx = $State.EmaRx + $aR * ($vr - $State.EmaRx)
    $State.EmaTx = $State.EmaTx + $aT * ($vt - $State.EmaTx)
    [void]$State.Smooth.Add(@([long][Math]::Round($State.EmaRx), [long][Math]::Round($State.EmaTx)))
    while ($State.Smooth.Count -gt $MaxSamples) { $State.Smooth.RemoveAt(0) }
    $State.Samples = $State.Hist.Count
    # Decaying full-scale peak: follows a new high instantly, relaxes 5% per sample
    # (half-life ~0.9 s) otherwise, never below the 1 KB/s floor.
    $cur = $State.EmaRx
    if ($State.EmaTx -gt $cur) { $cur = $State.EmaTx }
    $pk = $State.Peak * 0.95
    if ($cur -gt $pk) { $pk = $cur }
    if ($pk -lt 1024.0) { $pk = 1024.0 }
    $State.Peak = $pk
    $st = Get-TuiNetStats $State.Hist
    $State.LastChart = $Frame
    $chartScale = $pk * 1.06
    $rows = Write-TuiChart -Chart $Chart -Hist $State.Smooth -CurRx $st.CurRx -CurTx $st.CurTx -AvgRx $st.AvgRx -AvgTx $st.AvgTx -Peak $st.Peak -UpSec ([int]($NowMs / 1000)) -Scale $chartScale
    if ($null -ne $rows) { $State.LastRows = $rows }
    return $true
}

function Initialize-TuiChart {
    # Prepares the network chart when the idle session starts: primes the interface
    # counters so the first real sample is meaningful, and (unless -SkipDraw, used
    # when the foreground already painted the panel as part of the frame) draws the
    # empty panel. The background worker takes over drawing on its first sample.
    param($Parts, $State, [long]$NowMs = 0, [switch]$SkipDraw)
    if ($null -eq $State -or $null -eq $State.Chart) { return }
    $chart = $State.Chart
    try { [void](Get-TuiNetSample $State.Net) } catch { }
    $State.LastSample = 0
    if ($SkipDraw) { $State.LastChart = 0; return }
    $State.LastChart = -1
    try {
        $st = Get-TuiNetStats $State.Hist
        $rows = Write-TuiChart -Chart $chart -Hist $State.Smooth -CurRx $st.CurRx -CurTx $st.CurTx -AvgRx $st.AvgRx -AvgTx $st.AvgTx -Peak $st.Peak -UpSec ([int]($NowMs / 1000))
        if ($null -ne $rows) { $State.LastRows = $rows }
    } catch { }
}

function Invoke-TuiWaitKeySync {
    # Fallback: run the idle chart in-process while polling for a key. Only used
    # when the background animation runspace cannot be created (the banner is
    # static: no logo/rule animation any more).
    param($Parts, $State, $Draws)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $lastPoll = -1000
    $T = [int]$script:TuiFrameMs
    $chart = if ($null -ne $Parts) { $Parts.Chart } else { $null }
    if ($null -ne $State -and $null -ne $chart -and $State.Samples -eq 0) { Initialize-TuiChart -Parts $Parts -State $State -NowMs 0 -SkipDraw }
    while ($true) {
        $now = $sw.ElapsedMilliseconds
        $frame = [int][Math]::Floor($now / $T)
        if ($frame -ne $State.Frame) {
            $State.Frame = $frame
            if ($null -ne $chart) {
                try { [void](Update-TuiChart -Chart $chart -State $State -Frame $frame -NowMs $now -IntervalFrames ([int]$script:TuiChartEvery) -MaxSamples ([int]$script:TuiChartMax)) } catch { }
            }
        }
        if (($now - $lastPoll) -ge 15) {
            $lastPoll = $now
            if (Test-TuiKeyAvailable) {
                try { return [Console]::ReadKey($true) } catch { return $null }
            }
        }
        [Threading.Thread]::Sleep(1)
    }
    return $null
}

function Start-TuiIdleWorker {
    # Background chart worker: a runspace with its own PowerShell instance samples
    # the live network counters every frame and redraws the network chart straight
    # to the console, so the foreground stays free to poll the keyboard (15 ms) and
    # react to keys instantly. The home screen has no constant logo/rule animation;
    # the worker only refreshes the chart. A synchronized control hash carries the
    # stop/active flags, busy handshake, frame/sample counters and the last error
    # back. The worker is persistent: the foreground pauses it before each repaint
    # (Suspend-TuiIdleWorker) and it resumes where it left off. The helper functions
    # it calls are serialized from this same script (single source of truth).
    # Returns the worker bundle or $null.
    param($Parts, $State)
    try {
        $chart = $null
        if ($null -ne $Parts.Chart) {
            $chart = @{ X = [int]$Parts.Chart.X; Y = [int]$Parts.Chart.Y; W = [int]$Parts.Chart.W; H = [int]$Parts.Chart.H; GraphH = [int]$Parts.Chart.GraphH }
        }
        # Serialize every function the worker calls (they live in this same file, so
        # there is only one implementation of each helper). Update-TuiChart is the
        # same sampling/smoothing code the in-process fallback uses.
        $helperNames = @(
            'Get-TuiNetCounter', 'Get-TuiNetSample', 'Get-TuiNetStats',
            'Format-TuiRate', 'Write-TuiChart', 'Format-TuiChartVt', 'Get-TuiSgr', 'Write-TuiAnsi',
            'Update-TuiChart'
        )
        $helperDefs = @{}
        foreach ($hn in $helperNames) {
            try {
                $fi = Get-Item ("function:" + $hn) -ErrorAction Stop
                $helperDefs[$hn] = [string]$fi.Definition
            } catch { }
        }
        $ctl = [hashtable]::Synchronized(@{
            Stop = $false; Done = $false; Active = $false; Busy = $false; Paused = $true
            Frame = 0; Samples = 0; Err = ''; NetErr = ''; ChartRows = $null
        })
        $rs = [runspacefactory]::CreateRunspace()
        $rs.Open()
        $ps = [powershell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript({
            param($ctl, $Chart, $Palette, $G, $HelperDefs, $FrameMs, $ChartEvery, $UseVt, $Esc, $SgrFg, $SgrBg, $SgrBoldFg, $SgrFgReset)
            $script:G = $G
            $script:C = $Palette
            $script:Vt = [bool]$UseVt
            $script:Esc = $Esc
            $script:SgrFg = $SgrFg
            $script:SgrBg = $SgrBg
            $script:SgrBoldFg = $SgrBoldFg
            $script:SgrFgReset = $SgrFgReset
            try { [Console]::OutputEncoding = (New-Object System.Text.UTF8Encoding($false)) } catch { }
            $script:OrigBg = [ConsoleColor]::Black
            try { $script:OrigBg = [Console]::BackgroundColor } catch { }
            foreach ($k in $HelperDefs.Keys) {
                try { Invoke-Expression ("function global:$k {`n" + [string]$HelperDefs[$k] + "`n}") } catch { $ctl.NetErr = "helpers: " + $_.Exception.Message }
            }
            try {
                $sw = [Diagnostics.Stopwatch]::StartNew()
                $T = [int]$FrameMs
                $every = [int]$ChartEvery
                $last = -1
                $state = [pscustomobject]@{ Net = (Get-TuiNetCounter); Hist = (New-Object System.Collections.ArrayList); Smooth = (New-Object System.Collections.ArrayList); EmaRx = 0.0; EmaTx = 0.0; Peak = 0.0; Samples = 0; LastSample = -100000; LastChart = -100000; LastRows = $null; Chart = $Chart }
                if ($null -ne $Chart) {
                    # Prime the interface counters; the empty panel was already painted
                    # by the foreground frame, the first live sample lands on the next frame.
                    try { [void](Get-TuiNetSample $state.Net) } catch { }
                    $state.LastSample = 0
                    $ctl.Samples = 0
                    if ($state.Net.Failed) { $ctl.NetErr = 'no adapter' }
                }
                # While paused (foreground repainting the frame) the animation clock is
                # frozen: resumes at the same phase instead of leaping ahead.
                $pausedAt = 0
                $offset = 0
                while (-not $ctl.Stop) {
                    if (-not $ctl.Active) {
                        if ($pausedAt -eq 0) { $pausedAt = $sw.ElapsedMilliseconds }
                        $last = -1
                        $ctl.Busy = $false
                        $ctl.Paused = $true
                        [Threading.Thread]::Sleep(4)
                        continue
                    }
                    $ctl.Paused = $false
                    if ($pausedAt -ne 0) {
                        $offset += ($sw.ElapsedMilliseconds - $pausedAt)
                        $pausedAt = 0
                    }
                    $now = $sw.ElapsedMilliseconds - $offset
                    # Frame clock: 70 ms/frame. One chart sample per ChartEvery frames.
                    $frame = [int][Math]::Floor($now / $T)
                    if ($frame -ne $last) {
                        $last = $frame
                        $ctl.Busy = $true
                        $ctl.Frame = $frame
                        # Network chart only: one new sample glides in per frame.
                        if ($null -ne $Chart -and ($frame - $state.LastSample) -ge $every) {
                            try { $okDraw = Update-TuiChart -Chart $Chart -State $state -Frame $frame -NowMs $now -IntervalFrames $every } catch { $ctl.NetErr = "chart: " + $_.Exception.Message }
                            $ctl.Samples = [int]$state.Samples
                            if ($null -ne $state.LastRows) { $ctl.ChartRows = $state.LastRows }
                        }
                        $ctl.Busy = $false
                    }
                    # Pacing: sleep in 1 ms steps until the remaining delay is inside
                    # one scheduler quantum (~15.6 ms), then yield with Sleep(0) so the
                    # frame lands on its 70 ms boundary instead of a whole tick late.
                    $rem = ($frame + 1) * $T - (($sw.ElapsedMilliseconds - $offset))
                    if ($rem -gt 16) { [Threading.Thread]::Sleep(1) }
                    elseif ($rem -gt 0) { [Threading.Thread]::Sleep(0) }
                }
            } catch { $ctl.Err = $_.Exception.Message; $ctl.Busy = $false }
            $ctl.Done = $true
        }).AddArgument($ctl).AddArgument($chart).AddArgument($script:C).AddArgument($script:G).AddArgument($helperDefs).AddArgument([int]$script:TuiFrameMs).AddArgument([int]$script:TuiChartEvery).AddArgument([bool]$script:Vt).AddArgument([string]$script:Esc).AddArgument($script:SgrFg).AddArgument($script:SgrBg).AddArgument($script:SgrBoldFg).AddArgument([string]$script:SgrFgReset)
        $handle = $ps.BeginInvoke()
        return [pscustomobject]@{ Key = ''; Ctl = $ctl; Ps = $ps; Handle = $handle; Rs = $rs; Counter = (Get-TuiNetCounter) }
    } catch {
        try { if ($null -ne $ps) { $ps.Dispose() } } catch { }
        try { if ($null -ne $rs) { $rs.Close(); $rs.Dispose() } } catch { }
        return $null
    }
}
function Stop-TuiIdleWorker {
    param($Worker)
    if ($null -eq $Worker) { return }
    try { $Worker.Ctl.Stop = $true } catch { }
    try { [void]$Worker.Ps.EndInvoke($Worker.Handle) } catch { }
    try { $Worker.Ps.Dispose() } catch { }
    try { $Worker.Rs.Close(); $Worker.Rs.Dispose() } catch { }
}

function Stop-TuiIdleSession {
    # Permanently stops the persistent idle worker (menu exit / layout change).
    if ($null -ne $script:IdleWorker) {
        Stop-TuiIdleWorker -Worker $script:IdleWorker
        $script:IdleWorker = $null
    }
}

function Suspend-TuiIdleWorker {
    # Pauses the worker and waits (briefly) until it is not mid-write, so the caller
    # can safely clear/repaint the frame.
    param($Worker)
    if ($null -eq $Worker) { return }
    try { $Worker.Ctl.Active = $false; $Worker.Ctl.Paused = $false } catch { }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 250) {
        $paused = $false
        try { $paused = ([bool]$Worker.Ctl.Paused -and -not [bool]$Worker.Ctl.Busy) } catch { }
        if ($paused) { break }
        [Threading.Thread]::Sleep(1)
    }
}

function Invoke-TuiWaitKey {
    # Waits for a key while the home-screen idle animation runs. Returns the key or $null.
    # The foreground only polls the keyboard (15 ms); a persistent background runspace
    # draws the animation (see Start-TuiIdleWorker) and is paused while the foreground
    # repaints the frame, so keys react immediately and the worker is started once per
    # menu (not once per key). Any failure degrades to the in-process loop and then to
    # a plain blocking ReadKey.
    param($Parts, [switch]$Animate)
    if (-not $Animate -or $null -eq $Parts -or $Parts.Mode -eq 'None' -or $Parts.BlockH -le 0) {
        try { return [Console]::ReadKey($true) } catch { return $null }
    }
    # Hosts without a console input handle (KeyAvailable throws) must never spin here.
    $canPoll = $true
    try { [void][Console]::KeyAvailable } catch { $canPoll = $false }
    if (-not $canPoll) {
        try { return [Console]::ReadKey($true) } catch { return $null }
    }
    $draws = Get-TuiBlockDraws -Parts $Parts
    $state = Get-TuiIdleState -Key $Parts.Key -Mode $Parts.Mode -ArtWidth $Parts.ArtWidth -Draws $draws -Chart $Parts.Chart
    if ($null -ne $Parts.Chart) { $state.Chart = $Parts.Chart }
    $wantKey = ("{0}|{1}" -f $Parts.Key, $Parts.Mode)
    $worker = $script:IdleWorker
    if ($null -ne $worker) {
        $dead = $false
        try { $dead = [bool]$worker.Ctl.Done } catch { $dead = $true }
        if ($dead -or $worker.Key -ne $wantKey) {
            Stop-TuiIdleWorker -Worker $worker
            $script:IdleWorker = $null
            $worker = $null
            $script:IdleCache = $null
            $state = Get-TuiIdleState -Key $Parts.Key -Mode $Parts.Mode -ArtWidth $Parts.ArtWidth -Draws $draws -Chart $Parts.Chart
        }
    }
    if ($null -eq $worker) {
        # The foreground primes the counters and paints the chart's empty panel (it
        # is the only console writer right now); the worker takes over from there.
        Initialize-TuiChart -Parts $Parts -State $state -NowMs 0
        $worker = Start-TuiIdleWorker -Parts $Parts -State $state
        if ($null -ne $worker) { $worker.Key = $wantKey }
        $script:IdleWorker = $worker
    } elseif ($null -ne $Parts.Chart) {
        # Fresh frame after a keypress: put the last graph back right away.
        $snap = $null
        try { $snap = $worker.Ctl.ChartRows } catch { $snap = $null }
        if ($null -ne $snap) { try { Write-TuiChartRows -Chart $Parts.Chart -Rows $snap } catch { } }
    }
    if ($null -eq $worker) {
        return (Invoke-TuiWaitKeySync -Parts $Parts -State $state -Draws $draws)
    }
    $key = $null
    try {
        $worker.Ctl.Busy = $false
        $worker.Ctl.Active = $true
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $lastPoll = -1000
        while ($true) {
            $now = $sw.ElapsedMilliseconds
            if (($now - $lastPoll) -ge 15) {
                $lastPoll = $now
                if (Test-TuiKeyAvailable) {
                    $key = [Console]::ReadKey($true)
                    break
                }
            }
            if ($worker.Ctl.Done) { break }
            [Threading.Thread]::Sleep(1)
        }
    } catch { } finally {
        Suspend-TuiIdleWorker -Worker $worker
    }
    if ($null -ne $key) { return $key }
    if ($worker.Ctl.Done -and "$($worker.Ctl.Err)".Length -gt 0) {
        # Worker crashed: finish the wait in-process rather than blocking on ReadKey.
        Stop-TuiIdleSession
        return (Invoke-TuiWaitKeySync -Parts $Parts -State $state -Draws $draws)
    }
    return $null
}

function Write-TuiPlain {
    param([string]$Text)
    if ($Text.Length -gt 0) { [Console]::Write($Text) }
}

function Write-TuiArtRow {
    param([string]$Text, [int]$Row)
    if ($null -eq $Text) { $Text = $script:ArtTexts[$Row] }
    $colors = $script:C.Art
    $col = $colors[[Math]::Min($Row, $colors.Count - 1)]
    try { [Console]::ForegroundColor = $col } catch { }
    [Console]::Write($Text)
}

function Write-TuiSegments {
    param($Segments, [switch]$Interactive)
    $origBg = $script:OrigBg
    # Segments are @(text, fg[, bg[, bold]]). Console APIs cannot set bold, so a bold
    # segment is drawn in bright red while its spaces stay dark red (invisible on the
    # black background, so the letters read as bold).
    foreach ($seg in $Segments) {
        $text = [string]($seg[0])
        $fg = $seg[1]
        $bg = $seg[2]
        $bold = ($seg.Count -gt 3 -and $seg[3])
        if ($bold) { $fg = $script:C.TagBold }
        try {
            if ($null -ne $bg) { [Console]::BackgroundColor = $bg } else { [Console]::BackgroundColor = $origBg }
            if ($null -ne $fg) { [Console]::ForegroundColor = $fg }
        } catch { }
        [Console]::Write($text)
    }
    try { [Console]::BackgroundColor = $origBg } catch { }
}

function Get-TuiSegmentsWidth {
    param($Segments)
    $n = 0
    foreach ($seg in $Segments) { $n += ([string]$seg[0]).Length }
    return $n
}

function Read-TuiFallback {
    param($Definition)
    # NOTE: must not use Write-Output here; it would pollute the function's return value.
    $count = $Definition.Selectable.Count
    if ($Definition.Title) { [Console]::WriteLine($Definition.Title) }
    if ($Definition.Subtitle) { [Console]::WriteLine($Definition.Subtitle) }
    [Console]::WriteLine('')
    if ($count -eq 0) {
        # Read-only screen (-View): plain text lines, no frame or decorations.
        foreach ($t in $Definition.Text) { [Console]::WriteLine($t) }
    }
    for ($i = 0; $i -lt $count; $i++) {
        $row = $Definition.Selectable[$i]
        $badge = if ($row.Badge) { " [$($row.Badge)]" } else { '' }
        [Console]::WriteLine(("  {0}. {1}{2}" -f ($i + 1), $row.Label, $badge))
    }
    [Console]::WriteLine('')
    $answer = $null
    try { $answer = [Console]::In.ReadLine() } catch { $answer = $null }
    # EOF / invalid input / row 0 all return the Back sentinel ($count).
    if ($null -eq $answer) { return $count }
    $answer = $answer.Trim()
    if ($answer -match '^\d+$') {
        $n = [int]$answer
        if ($n -ge 1 -and $n -le $count) { return ($n - 1) }
    }
    return $count
}

function Get-TuiConsoleWidth {
    param([int]$Override = 0)
    if ($Override -gt 0) { return $Override }
    try {
        $w = [Console]::WindowWidth
        if ($w -gt 0) { return $w }
    } catch { }
    return 80
}

function Get-TuiConsoleHeight {
    # Interactive console window height (rows). Returns 0 when the console has no
    # real window (redirected output / no console handle): callers then skip the
    # height-aware compaction and keep the plain static frame.
    try {
        if ([Console]::IsOutputRedirected) { return 0 }
        $h = [Console]::WindowHeight
        if ($h -gt 0) { return $h }
    } catch { }
    return 0
}

function Invoke-TuiMenu {
    param([string]$Path, [switch]$RenderOnlyMode)
    $def = Get-TuiDefinition -Path $Path
    $count = $def.Selectable.Count
    if ($count -eq 0) { return 0 }

    $interactive = (-not $RenderOnlyMode)
    if ($interactive) {
        try {
            if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $interactive = $false }
        } catch { $interactive = $false }
    }

    if ($RenderOnlyMode) {
        $w = Get-TuiConsoleWidth -Override $Width
        Write-TuiFrame -Definition $def -Selected 0 -Width $w
        return 0
    }

    if (-not $interactive) {
        return (Read-TuiFallback -Definition $def)
    }

    $selected = 0
    $oldCursor = $true
    try { $oldCursor = [Console]::CursorVisible } catch { }
    try {
        try { [Console]::CursorVisible = $false } catch { }
        # Interactive console: one big VT write per frame instead of one colour-API call
        # per segment (keypress redraw ~3 ms instead of ~150 ms).
        [void](Initialize-TuiVt)
        $w = Get-TuiConsoleWidth -Override $Width
        $animOn = ($def.Banner -gt 0 -and -not $NoAnim -and "$env:TUI_NO_ANIM" -ne '1')
        Clear-TuiScreen
        $first = $true
        while ($true) {
            # Pause any running idle worker before touching the screen; it resumes on
            # the next Invoke-TuiWaitKey call (no per-key runspace start/stop).
            Suspend-TuiIdleWorker -Worker $script:IdleWorker
            if (-not $first) { Clear-TuiScreen }
            $first = $false
            $w = Get-TuiConsoleWidth -Override $Width
            $h = Get-TuiConsoleHeight
            Write-TuiFrame -Definition $def -Selected $selected -Width $w -Interactive -Height $h
            $key = $null
            if ($animOn) {
                # Home screen: keep the banner alive while waiting for the next key.
                $parts = Get-TuiFrameParts -Definition $def -Selected $selected -Width $w -Interactive -Height $h
                if ($parts.Mode -ne 'None' -and $parts.BlockH -gt 0) {
                    $key = Invoke-TuiWaitKey -Parts $parts -Animate
                }
            }
            if ($null -eq $key) {
                try { $key = [Console]::ReadKey($true) } catch { $key = $null }
            }
            if ($null -eq $key) { return $count }
            $k = $key.Key
            $ch = $key.KeyChar
            if ($k -eq [ConsoleKey]::UpArrow -or $k -eq [ConsoleKey]::W) {
                $selected = ($selected - 1 + $count) % $count
            } elseif ($k -eq [ConsoleKey]::DownArrow -or $k -eq [ConsoleKey]::S) {
                $selected = ($selected + 1) % $count
            } elseif ($k -eq [ConsoleKey]::Home) {
                $selected = 0
            } elseif ($k -eq [ConsoleKey]::End) {
                $selected = $count - 1
            } elseif ($k -eq [ConsoleKey]::PageUp) {
                $selected = [Math]::Max(0, $selected - 5)
            } elseif ($k -eq [ConsoleKey]::PageDown) {
                $selected = [Math]::Min($count - 1, $selected + 5)
            } elseif ($k -eq [ConsoleKey]::Enter) {
                return $selected
            } elseif ($k -eq [ConsoleKey]::Escape -or $k -eq [ConsoleKey]::Backspace -or $ch -eq 'q' -or $ch -eq 'Q') {
                # Back sentinel: one past the last selectable row.
                return $count
            } elseif ($ch -ge '0' -and $ch -le '9') {
                $d = [int][char]$ch
                if ($d -eq 0) { $d = 10 }
                if ($d -ge 1 -and $d -le 9 -and $d -le $count) { $selected = $d - 1 }
            }
        }
    } finally {
        Stop-TuiIdleSession
        $script:IdleCache = $null
        try { [Console]::ResetColor() } catch { }
        try { [Console]::CursorVisible = $oldCursor } catch { }
        Clear-TuiScreen
    }
}

# ---------------------------------------------------------------------------
# Framed read-only text screen (-View) and framed single-line prompt (-Prompt)
# ---------------------------------------------------------------------------

function Get-TuiTextWidth {
    # Number of console cells a string occupies (CJK/fullwidth = 2, combining marks = 0).
    param([string]$Text)
    if (-not $Text) { return 0 }
    $w = 0
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $ch = $Text[$i]
        $code = [int]$ch
        if ($code -ge 0x0300 -and $code -le 0x036F) { continue }
        if (($code -ge 0x1100 -and $code -le 0x115F) -or ($code -ge 0x2E80 -and $code -le 0xA4CF -and $code -ne 0x303F) -or ($code -ge 0xAC00 -and $code -le 0xD7A3) -or ($code -ge 0xF900 -and $code -le 0xFAFF) -or ($code -ge 0xFE30 -and $code -le 0xFE4F) -or ($code -ge 0xFF00 -and $code -le 0xFF60) -or ($code -ge 0xFFE0 -and $code -le 0xFFE6)) {
            $w += 2
        } else {
            $w += 1
        }
    }
    return $w
}

function Split-TuiDisplayLine {
    # Cuts a physical line into display width-limited chunks, preferring the last
    # space in the chunk (the space is consumed) and never splitting a surrogate
    # pair. Trailing spaces at a wrap point are dropped; blank lines return one ''.
    param([string]$Text, [int]$MaxWidth)
    $out = New-Object System.Collections.ArrayList
    if ($null -eq $Text) { $Text = '' }
    if ($MaxWidth -lt 1) { $MaxWidth = 1 }
    $max = $MaxWidth
    if ($Text.Length -gt 0 -and $Text[0] -eq "`t") {
        # Tab-indented lines: expand every tab to 4 spaces so columns stay aligned.
        $Text = $Text.Replace("`t", '    ')
    }
    if ($Text.Length -eq 0) { [void]$out.Add(''); return $out }
    $pos = 0
    while ($pos -lt $Text.Length) {
        $w = 0
        $i = $pos
        $lastSpace = -1
        while ($i -lt $Text.Length) {
            $ch = $Text[$i]
            $code = [int]$ch
            $cw = 1
            if ($code -ge 0x0300 -and $code -le 0x036F) { $cw = 0 }
            elseif (($code -ge 0x1100 -and $code -le 0x115F) -or ($code -ge 0x2E80 -and $code -le 0xA4CF -and $code -ne 0x303F) -or ($code -ge 0xAC00 -and $code -le 0xD7A3) -or ($code -ge 0xF900 -and $code -le 0xFAFF) -or ($code -ge 0xFE30 -and $code -le 0xFE4F) -or ($code -ge 0xFF00 -and $code -le 0xFF60) -or ($code -ge 0xFFE0 -and $code -le 0xFFE6)) { $cw = 2 }
            if ($w + $cw -gt $max) { break }
            if ($ch -eq ' ') { $lastSpace = $i }
            $w += $cw
            $i++
        }
        if ($i -ge $Text.Length) {
            [void]$out.Add($Text.Substring($pos))
            break
        }
        # Prefer breaking at the last space when that keeps a reasonable chunk.
        $cut = $i
        $next = $i
        if ($lastSpace -gt $pos -and ($lastSpace - $pos) -ge [int][Math]::Floor($max / 2)) {
            $cut = $lastSpace
            $next = $lastSpace + 1
            while ($next -lt $Text.Length -and $Text[$next] -eq ' ') { $next++ }
        }
        if ($cut -le $pos) { $cut = [Math]::Min($Text.Length, $pos + 1); $next = $cut }
        if ($cut -gt $pos + 1 -and [char]::IsHighSurrogate($Text[$cut - 1]) -and [char]::IsLowSurrogate($Text[$cut])) { $cut--; $next = $cut }
        $chunk = $Text.Substring($pos, $cut - $pos).TrimEnd(' ')
        [void]$out.Add($chunk)
        $pos = $next
    }
    return $out
}

function Get-TuiViewDefinition {
    # Builds a read-only frame definition from a -View file: the text lines are
    # wrapped to the frame's inner width and turned into non-selectable item rows
    # so they render exactly like menu rows (inside the red frame, no badges).
    param($BaseDef, [int]$Width = 0)
    $def = [pscustomobject]@{
        Title      = [string]$BaseDef.Title
        Subtitle   = [string]$BaseDef.Subtitle
        Banner     = 0
        BadgeMinWidth = 0
        Rows       = New-Object System.Collections.ArrayList
        Selectable = New-Object System.Collections.ArrayList
        Text       = New-Object System.Collections.ArrayList
        Label      = ''
        Hint       = ''
    }
    if ($def.Title.Length -eq 0) { $def.Title = 'INFO' }
    $lines = @($BaseDef.Text)
    $inner = 0
    $m = Get-TuiFrameMetrics -Definition $def -Width 0
    $frameW = $m.Inner + 2
    if ($Width -gt 0 -and $frameW -gt $Width) { $frameW = $Width }
    $inner = $frameW - 2
    if ($inner -lt 8) { $inner = 8 }
    $avail = $inner - 3
    if ($avail -lt 4) { $avail = 4 }
    foreach ($raw in $lines) {
        $chunks = Split-TuiDisplayLine -Text ([string]$raw) -MaxWidth $avail
        foreach ($c in $chunks) {
            $r = [pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = [string]$c; Badge = ''; Tone = 'none'; Index = -2 }
            [void]$def.Rows.Add($r)
        }
    }
    if ($def.Rows.Count -eq 0) {
        [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = '(no output)'; Badge = ''; Tone = 'none'; Index = -2 })
    }
    return $def
}

function Invoke-TuiView {
    # Framed read-only screen. Interactive: Up/Down/PgUp/PgDn/Home/End scroll,
    # any other key / Esc / Q closes. -RenderOnly: prints one full frame to
    # stdout (plain, no ESC). Redirected: prints the bare text lines.
    param([string]$Path, [switch]$RenderOnlyMode, [switch]$Bare)
    $baseDef = Get-TuiDefinition -Path $Path
    $bareMode = $Bare
    if (-not $bareMode -and -not $RenderOnlyMode) {
        try {
            if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $bareMode = $true }
        } catch { $bareMode = $true }
    }
    if ($bareMode) {
        foreach ($t in $baseDef.Text) { [Console]::WriteLine($t) }
        return 0
    }
    $w = Get-TuiConsoleWidth -Override $Width
    $def = Get-TuiViewDefinition -BaseDef $baseDef -Width $w
    if ($RenderOnlyMode) {
        Write-TuiFrame -Definition $def -Selected -1 -Width $w -Hint ' Read-only '
        return 0
    }
    $h = Get-TuiConsoleHeight
    $total = $def.Rows.Count
    $viewRows = $h - 3
    if ($viewRows -lt 1) { $viewRows = 1 }
    $top = 0
    $oldCursor = $true
    try { $oldCursor = [Console]::CursorVisible } catch { }
    try {
        try { [Console]::CursorVisible = $false } catch { }
        [void](Initialize-TuiVt)
        Clear-TuiScreen
        while ($true) {
            $start = 0
            $end = $total
            $overflowTop = $false
            $overflowBottom = $false
            if ($total -gt $viewRows -and $h -gt 0) {
                $start = [Math]::Max(0, [Math]::Min($top, $total - $viewRows))
                $end = [Math]::Min($total, $start + $viewRows)
                $overflowTop = ($start -gt 0)
                $overflowBottom = ($end -lt $total)
            }
            # Pass a row window: rotate so no visible row equals the selection.
            $ordered = New-Object System.Collections.ArrayList
            if (-not $overflowTop) { [void]$ordered.Add([pscustomobject]@{ Kind = 'sep'; Text = ''; Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 }) }
            for ($i = $start; $i -lt $end; $i++) { [void]$ordered.Add($def.Rows[$i]) }
            if (-not $overflowBottom) { [void]$ordered.Add([pscustomobject]@{ Kind = 'sep'; Text = ''; Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 }) }
            $win = [pscustomobject]@{
                Title = $def.Title; Subtitle = $def.Subtitle; Banner = 0; BadgeMinWidth = 0
                Rows = $ordered; Selectable = (New-Object System.Collections.ArrayList)
                Text = $def.Text; Label = ''; Hint = ''
            }
            $pct = 0
            if ($total -gt $viewRows) { $pct = [int][Math]::Round((100.0 * $start) / [double]($total - $viewRows)) }
            $hint = ' Up/Down Scroll  Any key Close '
            if ($total -gt $viewRows) { $hint = (" Up/Down Scroll  {0}%  Any key Close " -f $pct) }
            $lineExtra = 0
            try { $lineExtra = [int]$baseDef.Label } catch { $lineExtra = 0 }
            if ($lineExtra -gt 0) { $hint = ' Up/Down Scroll  Any key Close ' }
            Write-TuiFrame -Definition $win -Selected -1 -Width $w -Interactive -Height $h -Hint $hint
            # -Selected -1 never matches a row index, so every visible row renders as
            # a normal non-selected line; the window size is computed above.
            $key = $null
            try { $key = [Console]::ReadKey($true) } catch { $key = $null }
            if ($null -eq $key) { break }
            $k = $key.Key
            if ($k -eq [ConsoleKey]::UpArrow -or $k -eq [ConsoleKey]::W -or $k -eq [ConsoleKey]::PageUp) {
                $step = 1
                if ($k -eq [ConsoleKey]::PageUp) { $step = $viewRows }
                $top = [Math]::Max(0, $top - $step)
                Clear-TuiScreen
            } elseif ($k -eq [ConsoleKey]::DownArrow -or $k -eq [ConsoleKey]::S -or $k -eq [ConsoleKey]::PageDown) {
                $step = 1
                if ($k -eq [ConsoleKey]::PageDown) { $step = $viewRows }
                $maxTop = [Math]::Max(0, $total - $viewRows)
                $top = [Math]::Min($maxTop, $top + $step)
                Clear-TuiScreen
            } elseif ($k -eq [ConsoleKey]::Home) {
                $top = 0
                Clear-TuiScreen
            } elseif ($k -eq [ConsoleKey]::End) {
                $top = [Math]::Max(0, $total - $viewRows)
                Clear-TuiScreen
            } else {
                break
            }
        }
    } finally {
        try { [Console]::ResetColor() } catch { }
        try { [Console]::CursorVisible = $oldCursor } catch { }
        Clear-TuiScreen
    }
    return 0
}

function Get-TuiPromptDefinition {
    # Frame definition for the framed single-line input screen: the label and
    # hint are wrapped text rows; the current input is drawn on the last row.
    param($BaseDef, [string]$Value, [int]$Width = 0, [bool]$RenderOnly = $false)
    $title = [string]$BaseDef.Title
    if ($title.Length -eq 0) { $title = 'INPUT' }
    $def = [pscustomobject]@{
        Title = $title; Subtitle = [string]$BaseDef.Subtitle; Banner = 0; BadgeMinWidth = 0
        Rows = (New-Object System.Collections.ArrayList); Selectable = (New-Object System.Collections.ArrayList)
        Text = New-Object System.Collections.ArrayList; Label = ''; Hint = ''
    }
    $m = Get-TuiFrameMetrics -Definition $def -Width 0
    $frameW = $m.Inner + 2
    if ($Width -gt 0 -and $frameW -gt $Width) { $frameW = $Width }
    $inner = $frameW - 2
    if ($inner -lt 12) { $inner = 12 }
    $avail = $inner - 3
    if ($avail -lt 4) { $avail = 4 }
    foreach ($raw in @([string]$BaseDef.Label)) {
        if ($raw.Length -eq 0) { continue }
        foreach ($c in (Split-TuiDisplayLine -Text $raw -MaxWidth $avail)) {
            [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = [string]$c; Badge = ''; Tone = 'none'; Index = -2 })
        }
    }
    $shown = $Value
    if ($RenderOnly) { if ($shown.Length -eq 0) { $shown = '(type a value)' } }
    # Right-align the input inside the line ("label . . . input"); keep a marker.
    $shownW = Get-TuiTextWidth $shown
    $room = $avail - 2
    if ($room -lt 1) { $room = 1 }
    if ($shownW -gt $room) {
        # Keep the tail visible (cursor is at the end).
        while ($shown.Length -gt 0 -and (Get-TuiTextWidth $shown) -gt $room) { $shown = $shown.Substring(1) }
    }
    $pad = [Math]::Max(0, $room - (Get-TuiTextWidth $shown))
    $line = '>' + (' ' * $pad) + $shown
    [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = $line; Badge = ''; Tone = 'none'; Index = -2 })
    $hintText = [string]$BaseDef.Hint
    if ($hintText.Length -eq 0) { $hintText = 'Enter Confirm  Esc Back' }
    foreach ($c in (Split-TuiDisplayLine -Text $hintText -MaxWidth $avail)) {
        [void]$def.Rows.Add([pscustomobject]@{ Kind = 'sep'; Text = ''; Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 })
        [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = [string]$c; Badge = ''; Tone = 'none'; Index = -2 })
    }
    return $def
}

function Invoke-TuiPrompt {
    # Framed single-line text input. Returns the typed text on stdout (one line,
    # nothing else on success) and exit code 0; Esc / Q / Backspace on an empty
    # input returns the Back sentinel: exit code $count (the selectable row count,
    # i.e. 1 for this screen), so callers test "if errorlevel 1 ... Back".
    # -RenderOnly prints the static frame (no ESC). Redirected input echoes the
    # prompt text "#<label>" and reads one line from stdin (empty = Back).
    param([string]$Path, [switch]$RenderOnlyMode)
    $baseDef = Get-TuiDefinition -Path $Path
    if ($RenderOnlyMode) {
        $w = Get-TuiConsoleWidth -Override $Width
        $def = Get-TuiPromptDefinition -BaseDef $baseDef -Value '' -Width $w -RenderOnly $true
        Write-TuiFrame -Definition $def -Selected -1 -Width $w -Hint ' Enter Confirm  Esc Back '
        return 0
    }
    $interactive = $true
    try {
        if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $interactive = $false }
    } catch { $interactive = $false }
    if (-not $interactive) {
        [Console]::WriteLine('#' + $baseDef.Label)
        $line = $null
        try { $line = [Console]::In.ReadLine() } catch { $line = $null }
        if ($null -eq $line) { return 1 }
        $line = $line.Trim()
        if ($line.Length -eq 0) { return 1 }
        [Console]::WriteLine($line)
        return 0
    }
    $buf = New-Object System.Text.StringBuilder
    $oldCursor = $true
    try { $oldCursor = [Console]::CursorVisible } catch { }
    $maxLen = 128
    try {
        try { [Console]::CursorVisible = $false } catch { }
        [void](Initialize-TuiVt)
        while ($true) {
            Clear-TuiScreen
            $w = Get-TuiConsoleWidth -Override $Width
            $def = Get-TuiPromptDefinition -BaseDef $baseDef -Value $buf.ToString() -Width $w
            Write-TuiFrame -Definition $def -Selected -1 -Width $w -Interactive -Hint ' Enter Confirm  Esc Back '
            $key = $null
            try { $key = [Console]::ReadKey($true) } catch { $key = $null }
            if ($null -eq $key) { return 1 }
            $k = $key.Key
            if ($k -eq [ConsoleKey]::Enter) {
                $val = $buf.ToString().Trim()
                if ($val.Length -eq 0) { return 1 }
                try { [Console]::ResetColor() } catch { }
                Clear-TuiScreen
                [Console]::WriteLine($val)
                return 0
            }
            if ($k -eq [ConsoleKey]::Escape) { return 1 }
            if ($k -eq [ConsoleKey]::Backspace) {
                if ($buf.Length -eq 0) { return 1 }
                $buf.Length = $buf.Length - 1
                continue
            }
            $ch = $key.KeyChar
            if ($ch -eq [char]0) { continue }
            if ($ch -eq 'q' -or $ch -eq 'Q') { if ($buf.Length -eq 0) { return 1 } }
            if ([int]$ch -lt 32) { continue }
            if ([int]$ch -eq 127) { continue }
            if ($buf.Length -lt $maxLen) { [void]$buf.Append($ch) }
        }
    } finally {
        try { [Console]::ResetColor() } catch { }
        try { [Console]::CursorVisible = $oldCursor } catch { }
        Clear-TuiScreen
    }
}

# ---------------------------------------------------------------------------
# Live health-scan screen (-Scan <progress-file>, used with -Menu <picker file>)
# ---------------------------------------------------------------------------

function ConvertFrom-TuiScanProgress {
    # Parses the live progress file written by check_strategies.ps1 -ProgressFile:
    #   #phase|<text>           current step (shown as the subtitle)
    #   <name>|<badge>|<tone>   one finished strategy (appended as each is tested)
    #   #error|<text>           error message
    #   #done|<exitcode>        scan finished
    # Missing/corrupt lines are ignored; never throws. Names are matched
    # case-insensitively (like service.bat does for the cache).
    param([string]$Path)
    $result = [pscustomobject]@{
        Results = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
        Order   = New-Object System.Collections.ArrayList
        Phase   = ''
        Error   = ''
        Done    = $false
        Code    = 0
    }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $result }
    $raw = ''
    try {
        # Share ReadWrite/Delete so the file can be polled while the scanner appends.
        $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $fs = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
        try {
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
            $raw = $sr.ReadToEnd()
        } finally { $fs.Close() }
    } catch { return $result }
    foreach ($rawLine in ($raw -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ($line.Length -eq 0) { continue }
        if ($line.StartsWith('#phase|')) { $result.Phase = $line.Substring(7); continue }
        if ($line.StartsWith('#error|')) { $result.Error = $line.Substring(7); continue }
        if ($line.StartsWith('#done|')) {
            $result.Done = $true
            $code = 0
            if ([int]::TryParse($line.Substring(6).Trim(), [ref]$code)) { $result.Code = $code }
            continue
        }
        $parts = $line.Split('|', 3)
        if ($parts.Count -ge 3 -and $parts[0].Length -gt 0) {
            $name = $parts[0]
            if (-not $result.Results.ContainsKey($name)) { [void]$result.Order.Add($name) }
            $result.Results[$name] = @{ Badge = $parts[1]; Tone = $parts[2] }
        }
    }
    return $result
}

function Get-TuiScanState {
    # Builds the scan-screen definition from the picker definition and the
    # progress snapshot. Rows are the picker strategy rows (item rows that are
    # not the Check Health button / the Back row), in picker order.
    param($BaseDef, $Progress, [string]$DefaultTitle = 'CHECKING STRATEGIES')
    $def = [pscustomobject]@{
        Title      = $DefaultTitle
        Subtitle   = ''
        Banner     = 0
        BadgeMinWidth = 16
        Rows       = New-Object System.Collections.ArrayList
        Selectable = New-Object System.Collections.ArrayList
    }
    $strategyRows = New-Object System.Collections.ArrayList
    if ($null -ne $BaseDef) {
        foreach ($r in $BaseDef.Rows) {
            if ($r.Kind -ne 'item') { continue }
            if ($r.Key -eq 'check_health' -or $r.Key -eq 'back') { continue }
            [void]$strategyRows.Add($r)
        }
    }
    # Current row: the first strategy without a result yet (only while running).
    $activeIndex = -1
    if (-not $Progress.Done) {
        for ($i = 0; $i -lt $strategyRows.Count; $i++) {
            if (-not $Progress.Results.ContainsKey($strategyRows[$i].Label)) { $activeIndex = $i; break }
        }
    }
    $okCount = 0; $warnCount = 0; $badCount = 0; $pendingCount = 0
    $idx = 0
    foreach ($r in $strategyRows) {
        $badge = 'waiting'
        $tone = 'off'
        if ($Progress.Results.ContainsKey($r.Label)) {
            $hit = $Progress.Results[$r.Label]
            $badge = [string]$hit.Badge
            $tone = [string]$hit.Tone
            switch ($tone) { 'ok' { $okCount++ } 'warn' { $warnCount++ } default { $badCount++ } }
        } elseif ($idx -eq $activeIndex) {
            $badge = 'testing...'
            $tone = 'info'
        } else {
            $pendingCount++
        }
        $row = [pscustomobject]@{
            Kind  = 'item'
            Text  = ''
            Key   = [string]$r.Key
            Label = [string]$r.Label
            Badge = $badge
            Tone  = $tone
            Index = $idx
        }
        [void]$def.Rows.Add($row)
        [void]$def.Selectable.Add($row)
        $idx++
    }
    # Subtitle: current phase while running; summary when done.
    if ($Progress.Done) {
        if ($Progress.Error) {
            $def.Subtitle = 'Error: ' + $Progress.Error
        } else {
            $def.Subtitle = ("Done: {0} OK, {1} warn, {2} bad" -f $okCount, $warnCount, $badCount)
        }
    } elseif ($Progress.Phase) {
        $def.Subtitle = $Progress.Phase
    }
    if ($def.Subtitle.Length -gt 80) { $def.Subtitle = $def.Subtitle.Substring(0, 80) }
    return $def
}

function Start-TuiScanProcess {
    # Starts check_strategies.ps1 -Mode scan with the progress file. When
    # -HideOutput is set the child's stdout/stderr are swallowed (the live
    # screen is the only output); otherwise the child inherits the console so
    # plain (piped) runs show the scanner's own progress lines.
    param([string]$ProgressPath, [switch]$HideOutput)
    $script = Join-Path $PSScriptRoot 'check_strategies.ps1'
    if (-not (Test-Path -LiteralPath $script)) { return $null }
    $root = Split-Path -Parent $PSScriptRoot
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $script + '" -Mode scan -ProgressFile "' + $ProgressPath + '"'
    if ($HideOutput) { $argLine += ' -Quiet' }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'powershell.exe'
    $psi.Arguments = $argLine
    $psi.WorkingDirectory = $root
    $psi.UseShellExecute = $false
    if ($HideOutput) {
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
    }
    try { return [System.Diagnostics.Process]::Start($psi) } catch { return $null }
}

function Invoke-TuiScan {
    # Shows the live scan screen until the progress file reports '#done' and
    # the scanner process has exited, keeps the summary on screen until a key
    # is pressed (bounded hold so it never blocks forever), then returns 0.
    # In -RenderOnly mode it prints one static scan frame from the progress
    # file as it is now (plain, no ESC) and returns 0. In piped/non-interactive
    # mode it runs the scanner in the foreground (plain output) and returns its
    # exit code. Esc during the scan is ignored on purpose: the scanner owns
    # the stopped zapret service and must finish its restore before returning.
    param([string]$BaseMenuPath, [string]$ProgressPath, [switch]$RenderOnlyMode)
    $baseDef = $null
    if ($BaseMenuPath) { $baseDef = Get-TuiDefinition -Path $BaseMenuPath }
    $interactive = (-not $RenderOnlyMode)
    if ($interactive) {
        try {
            if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $interactive = $false }
        } catch { $interactive = $false }
    }
    if ($RenderOnlyMode) {
        $prog = ConvertFrom-TuiScanProgress -Path $ProgressPath
        $def = Get-TuiScanState -BaseDef $baseDef -Progress $prog
        $w = Get-TuiConsoleWidth -Override $Width
        Write-TuiFrame -Definition $def -Selected -1 -Width $w -Hint ' Scan in progress '
        return 0
    }
    if (-not $interactive) {
        $proc = Start-TuiScanProcess -ProgressPath $ProgressPath
        if ($null -eq $proc) { return 1 }
        try { $proc.WaitForExit() } catch { }
        try { return [int]$proc.ExitCode } catch { return 0 }
    }
    $proc = Start-TuiScanProcess -ProgressPath $ProgressPath -HideOutput
    if ($null -eq $proc) { return 1 }
    $oldCursor = $true
    try { $oldCursor = [Console]::CursorVisible } catch { }
    try {
        try { [Console]::CursorVisible = $false } catch { }
        [void](Initialize-TuiVt)
        $w = Get-TuiConsoleWidth -Override $Width
        $h = Get-TuiConsoleHeight
        Clear-TuiScreen
        # The scanner was just started: it truncates/writes the progress file a
        # moment later. Ignore whatever an older scan left in the same file until
        # this run's first '#phase' line has appeared (bounded so a broken
        # scanner can never hang the screen).
        $startWait = [Diagnostics.Stopwatch]::StartNew()
        $fresh = $false
        while ($startWait.ElapsedMilliseconds -lt 3000) {
            try {
                if (Test-Path -LiteralPath $ProgressPath) {
                    $shareR = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
                    $fsR = New-Object System.IO.FileStream($ProgressPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $shareR)
                    try {
                        $srR = New-Object System.IO.StreamReader($fsR, [System.Text.Encoding]::UTF8)
                        $rawR = $srR.ReadToEnd()
                    } finally { $fsR.Close() }
                    if ($rawR.StartsWith('#phase|')) { $fresh = $true; break }
                }
            } catch { }
            $exitedNow = $false
            try { $exitedNow = [bool]$proc.HasExited } catch { $exitedNow = $true }
            if ($exitedNow) { break }
            [Threading.Thread]::Sleep(60)
        }
        $lastKey = ''
        $doneAt = -1
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            $prog = ConvertFrom-TuiScanProgress -Path $ProgressPath
            $exited = $false
            try { $exited = [bool]$proc.HasExited } catch { $exited = $true }
            $def = Get-TuiScanState -BaseDef $baseDef -Progress $prog
            $hint = if ($prog.Done) { ' Press any key to return ' } else { ' Scanning - please wait ' }
            # Fingerprint the whole visible state so the frame is redrawn only
            # when something changed (phase, badges, tones, done flag).
            $fp = New-Object System.Text.StringBuilder
            [void]$fp.Append($def.Subtitle); [void]$fp.Append('|'); [void]$fp.Append($hint)
            foreach ($r in $def.Rows) {
                [void]$fp.Append('|'); [void]$fp.Append($r.Badge); [void]$fp.Append('/'); [void]$fp.Append($r.Tone)
            }
            $key = $fp.ToString()
            if ($key -ne $lastKey) {
                $lastKey = $key
                Write-TuiFrame -Definition $def -Selected -1 -Width $w -Interactive -Height $h -Hint $hint
            }
            $keyPressed = $false
            try {
                while ([Console]::KeyAvailable) {
                    [void][Console]::ReadKey($true)
                    $keyPressed = $true
                }
            } catch { }
            if ($prog.Done -and $exited) {
                if ($doneAt -lt 0) { $doneAt = $sw.ElapsedMilliseconds }
                # Keep the summary (or the error message) on screen for a short
                # bounded hold; a key press returns immediately. Errors stay a
                # bit longer so the message can be read.
                $holdMs = 2500
                if ($prog.Code -ne 0 -or $prog.Error) { $holdMs = 8000 }
                if ($keyPressed) { break }
                if (($sw.ElapsedMilliseconds - $doneAt) -ge $holdMs) { break }
            }
            if ((-not $prog.Done) -and $exited -and $sw.ElapsedMilliseconds -gt 4000) {
                # Scanner died without writing '#done' (should not happen).
                break
            }
            [Threading.Thread]::Sleep(80)
        }
    } finally {
        try { [Console]::ResetColor() } catch { }
        try { [Console]::CursorVisible = $oldCursor } catch { }
        Clear-TuiScreen
    }
    try { $proc.WaitForExit(2000) | Out-Null } catch { }
    return 0
}

# ---------------------------------------------------------------------------
# Framed busy / loading screen (-Busy <ms>, -StopAt <marker>, -Message <text>)
# ---------------------------------------------------------------------------

function Get-TuiBusyDefinition {
    # Builds the busy-frame definition: red frame titled $Title, optional subtitle,
    # the message wrapped to the frame's inner width and one spinner row whose
    # label is supplied by the caller (redrawn every animation frame).
    param([string]$Title, [string]$Subtitle, [string]$Message, [string]$Spinner, [int]$Width = 0)
    $t = [string]$Title
    if ($t.Length -eq 0) { $t = 'WORKING' }
    $def = [pscustomobject]@{
        Title      = $t
        Subtitle   = [string]$Subtitle
        Banner     = 0
        BadgeMinWidth = 0
        Rows       = New-Object System.Collections.ArrayList
        Selectable = New-Object System.Collections.ArrayList
        Text       = New-Object System.Collections.ArrayList
        Label      = ''
        Hint       = ''
    }
    $m = Get-TuiFrameMetrics -Definition $def -Width 0
    $frameW = $m.Inner + 2
    if ($Width -gt 0 -and $frameW -gt $Width) { $frameW = $Width }
    $inner = $frameW - 2
    if ($inner -lt 12) { $inner = 12 }
    $avail = $inner - 3
    if ($avail -lt 4) { $avail = 4 }
    if ($Message.Length -gt 0) {
        foreach ($raw in ($Message -split "`r?`n")) {
            foreach ($c in (Split-TuiDisplayLine -Text ([string]$raw) -MaxWidth $avail)) {
                [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = [string]$c; Badge = ''; Tone = 'none'; Index = -2 })
            }
        }
        [void]$def.Rows.Add([pscustomobject]@{ Kind = 'sep'; Text = ''; Key = ''; Label = ''; Badge = ''; Tone = ''; Index = -1 })
    }
    [void]$def.Rows.Add([pscustomobject]@{ Kind = 'item'; Text = ''; Key = ''; Label = [string]$Spinner; Badge = ''; Tone = 'none'; Index = -2 })
    return $def
}

function Invoke-TuiBusy {
    # Framed loading screen. Interactive: red frame titled $Title with -Subtitle
    # and -Message text and an animated spinner; returns when the marker file
    # -StopAt exists (or -MaxMs elapses; 0 = wait for the marker only, with a
    # long safety cap). Piped / redirected output: prints nothing and returns
    # immediately so non-interactive output stays clean and ESC-free.
    # -RenderOnlyMode or -ShowStatic: prints one static plain frame (no ESC).
    param(
        [int]$MaxMs = 0,
        [string]$StopAtPath = '',
        [string]$Msg = '',
        [string]$SubTitle = '',
        [string]$BusyTitle = 'WORKING',
        [switch]$RenderOnlyMode,
        [switch]$ShowStatic
    )
    if ($RenderOnlyMode -or $ShowStatic) {
        $w = Get-TuiConsoleWidth -Override $Width
        $def = Get-TuiBusyDefinition -Title $BusyTitle -Subtitle $SubTitle -Message $Msg -Spinner ('[|] ' + 'Please wait...') -Width $w
        Write-TuiFrame -Definition $def -Selected -1 -Width $w -Hint ' Please wait '
        return 0
    }
    # The caller already finished while this script was still starting: consume
    # the stop marker and leave without drawing anything (no frame flash).
    if ($StopAtPath -and (Test-Path -LiteralPath $StopAtPath)) {
        try { Remove-Item -LiteralPath $StopAtPath -Force -ErrorAction SilentlyContinue } catch { }
        return 0
    }
    $interactive = $true
    try {
        if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $interactive = $false }
    } catch { $interactive = $false }
    if (-not $interactive) {
        # Quiet path (console present but stdout redirected, e.g. "service.bat > out.txt"):
        # never draw, never wait. Leave a tiny ack so the caller's :tui_busy_stop can
        # drop its stop marker instead of waiting for a screen that already exited.
        if ($StopAtPath) {
            try { [System.IO.File]::WriteAllText($StopAtPath + '.ack', '1') } catch { }
        }
        return 0
    }
    $capMs = 600000
    if ($MaxMs -le 0) { $MaxMs = $capMs }
    $frames = @('|', '/', '-', '\')
    $oldCursor = $true
    try { $oldCursor = [Console]::CursorVisible } catch { }
    try {
        # No Initialize-TuiVt here: compiling the VT helper costs ~2 s and the
        # busy screen does not need it. Draw the frame once with the console
        # colour API (never emits ESC) and then repaint only the spinner row in
        # place, so the animation is cheap and flicker-free.
        try { [Console]::CursorVisible = $false } catch { }
        $w = Get-TuiConsoleWidth -Override $Width
        $h = Get-TuiConsoleHeight
        Clear-TuiScreen
        $spinText = '[' + $frames[0] + '] Please wait...'
        $def = Get-TuiBusyDefinition -Title $BusyTitle -Subtitle $SubTitle -Message $Msg -Spinner $spinText -Width $w
        Write-TuiFrame -Definition $def -Selected -1 -Width $w -Interactive -Height $h -Hint ' Please wait '
        # Locate the physical row that holds the spinner label.
        $spinRow = -1
        $parts0 = Get-TuiFrameParts -Definition $def -Selected -1 -Width $w -Interactive -Height $h -Hint ' Please wait '
        $lines0 = $parts0.Lines
        for ($i = 0; $i -lt $lines0.Count; $i++) {
            $joined = ''
            foreach ($sg in $lines0[$i]) { $joined += [string]$sg[0] }
            if ($joined.IndexOf('Please wait...') -ge 0) { $spinRow = $i; break }
        }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $lastFrame = 0
        while ($true) {
            $now = $sw.ElapsedMilliseconds
            $fi = [int][Math]::Floor($now / 110) % $frames.Count
            if ($fi -ne $lastFrame) {
                $lastFrame = $fi
                $def = Get-TuiBusyDefinition -Title $BusyTitle -Subtitle $SubTitle -Message $Msg -Spinner ('[' + $frames[$fi] + '] Please wait...') -Width $w
                $parts = Get-TuiFrameParts -Definition $def -Selected -1 -Width $w -Interactive -Height $h -Hint ' Please wait '
                $lines = $parts.Lines
                if ($spinRow -ge 0 -and $spinRow -lt $lines.Count) {
                    Sync-TuiOutEncoding
                    try { [Console]::SetCursorPosition(0, $spinRow) } catch { }
                    Write-TuiSegments -Segments $lines[$spinRow] -Interactive
                    try { [Console]::ResetColor() } catch { }
                } else {
                    Clear-TuiScreen
                    Write-TuiFrame -Definition $def -Selected -1 -Width $w -Interactive -Height $h -Hint ' Please wait '
                }
            }
            if ($StopAtPath -and (Test-Path -LiteralPath $StopAtPath)) { break }
            if ($now -ge $MaxMs) { break }
            # Drain stray key presses so they do not leak into the next screen.
            try {
                $drained = 0
                while ([Console]::KeyAvailable -and $drained -lt 32) { [void][Console]::ReadKey($true); $drained++ }
            } catch { }
            [Threading.Thread]::Sleep(25)
        }
    } finally {
        try { [Console]::ResetColor() } catch { }
        try { [Console]::CursorVisible = $oldCursor } catch { }
        Clear-TuiScreen
        # Remove the stop marker last: the caller waits for the marker to vanish
        # and then draws the next screen, so the clear must happen before it.
        if ($StopAtPath) {
            try { Remove-Item -LiteralPath $StopAtPath -Force -ErrorAction SilentlyContinue } catch { }
        }
    }
    return 0
}

$code = 0
try {
    if ($Key) {
        $interactiveKey = $true
        try {
            if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { $interactiveKey = $false }
        } catch { $interactiveKey = $false }
        if ($interactiveKey) {
            try { [void][Console]::ReadKey($true) } catch { }
        }
        $code = 0
    } elseif ($Confirm) {
        $lines = New-Object System.Collections.ArrayList
        [void]$lines.Add("#title $Title")
        if ($Subtitle) { [void]$lines.Add("#subtitle $Subtitle") }
        [void]$lines.Add('')
        [void]$lines.Add('yes|Yes||ok')
        [void]$lines.Add('no|No||none')
        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("zapret_tui_confirm_{0}.txt" -f $PID)
        [System.IO.File]::WriteAllLines($tmp, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
        try {
            $sel = Invoke-TuiMenu -Path $tmp
        } finally {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
        if ($sel -eq 0) { $code = 0 } else { $code = 1 }
    } elseif ($View) {
        if ($RenderOnly) {
            $code = Invoke-TuiView -Path $View -RenderOnlyMode
        } else {
            $code = Invoke-TuiView -Path $View
        }
    } elseif ($Prompt) {
        if ($RenderOnly) {
            $code = Invoke-TuiPrompt -Path $Prompt -RenderOnlyMode
        } else {
            $code = Invoke-TuiPrompt -Path $Prompt
        }
    } elseif ($Scan) {
        if ($RenderOnly) {
            $code = Invoke-TuiScan -BaseMenuPath $Menu -ProgressPath $Scan -RenderOnlyMode
        } else {
            $code = Invoke-TuiScan -BaseMenuPath $Menu -ProgressPath $Scan
        }
    } elseif ($Menu) {
        if ($RenderOnly) {
            $code = Invoke-TuiMenu -Path $Menu -RenderOnlyMode
        } else {
            $code = Invoke-TuiMenu -Path $Menu
        }
    } elseif ($PSBoundParameters.ContainsKey('Busy') -or $ShowBusy) {
        $busyTitle = 'WORKING'
        if ($Title -and $Title -ne 'Confirm') { $busyTitle = $Title }
        $code = Invoke-TuiBusy -MaxMs $Busy -StopAtPath $StopAt -Msg $Message -SubTitle $Subtitle -BusyTitle $busyTitle -RenderOnlyMode:$RenderOnly -ShowStatic:$ShowBusy
    } else {
        $code = 1
    }
} finally {
    Restore-TuiConsole
}
exit $code
