<#
Run the built `tty-example.exe` in a headless Tern on Windows and print what Tern and the
program did, for `scripts/windows-tern-check.py` on the Mac to judge.

The script starts `tern serve` with a configuration folder, a daemon socket and a control
endpoint of its own in a temporary folder, so no other Tern is read or changed and no sign-in
is asked for, and drives it with `tern ctl`. In Tern's pane it first runs this script again
as a hello probe (`-HelloProbe FILE`): it writes the program's `hello` query and a DA1 query
from a console in raw mode, as the SDK does, and keeps the bytes the console's input then
gives, as Tern wrote them into its ConPTY. Then it runs `scripts/windows-console-check.ps1`
around the program, which writes the console's modes before and after, the program's exit
code and its recording to files. While the program runs it reads the surface with
`tern ctl tree` until the counter shows, sends `+` with `tern ctl key`, reads the tree until
the counter moved, takes `tern ctl dump`, and sends `q`. Every Tern process it started is
ended, and the folder removed, however it ends.

It prints sections, each between `TERN-CHECK-BEGIN;NAME;` and `TERN-CHECK-END;NAME;`
lines, and steps as `TERN-CHECK-STEP;NAME;ok=BOOL;ms=N;` lines; a step that failed ends
the run. Without `-Exe` it asks `swift build --show-bin-path` in its checkout where the
program is; it never builds, so `swift build --product tty-example` comes first.
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Exe = "",
    [int]$StartSeconds = 420,
    [int]$StepSeconds = 60,
    [string]$HelloProbe = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

if ($HelloProbe) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

public static class TernHelloProbe
{
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateFileW(string name, uint access, uint share,
        IntPtr security, uint creation, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleMode(IntPtr handle, out uint mode);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleMode(IntPtr handle, uint mode);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint GetConsoleOutputCP();
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleOutputCP(uint page);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool WriteFile(IntPtr handle, byte[] bytes, uint count,
        out uint written, IntPtr overlapped);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool ReadConsoleW(IntPtr handle, char[] buffer, uint count,
        out uint read, IntPtr control);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);

    private static IntPtr Open(string device)
    {
        IntPtr handle = CreateFileW(device, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (handle == new IntPtr(-1))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateFile " + device);
        }
        return handle;
    }

    // Puts the console in the raw mode the SDK sets (CTernTty.c), writes `query`, reads
    // what the input gives until `end` matches it or `milliseconds` pass, and restores the
    // modes and the code page.
    public static string Exchange(byte[] query, string end, int milliseconds)
    {
        IntPtr input = Open("CONIN$");
        IntPtr output = Open("CONOUT$");
        uint inputMode, outputMode;
        GetConsoleMode(input, out inputMode);
        GetConsoleMode(output, out outputMode);
        uint page = GetConsoleOutputCP();
        StringBuilder text = new StringBuilder();
        try
        {
            // Not ENABLE_LINE_INPUT, ENABLE_ECHO_INPUT or ENABLE_PROCESSED_INPUT; with
            // ENABLE_VIRTUAL_TERMINAL_INPUT, ENABLE_PROCESSED_OUTPUT and
            // ENABLE_VIRTUAL_TERMINAL_PROCESSING.
            SetConsoleMode(input, (inputMode & ~0x7u) | 0x200u);
            SetConsoleMode(output, outputMode | 0x1u | 0x4u);
            SetConsoleOutputCP(65001);
            uint written;
            WriteFile(output, query, (uint)query.Length, out written, IntPtr.Zero);
            DateTime deadline = DateTime.UtcNow.AddMilliseconds(milliseconds);
            char[] buffer = new char[4096];
            while (!Regex.IsMatch(text.ToString(), end))
            {
                int left = (int)(deadline - DateTime.UtcNow).TotalMilliseconds;
                if (left <= 0 || WaitForSingleObject(input, (uint)left) != 0)
                {
                    break;
                }
                uint read;
                if (!ReadConsoleW(input, buffer, (uint)buffer.Length, out read, IntPtr.Zero))
                {
                    break;
                }
                text.Append(buffer, 0, (int)read);
            }
        }
        finally
        {
            SetConsoleMode(input, inputMode);
            SetConsoleMode(output, outputMode);
            SetConsoleOutputCP(page);
            CloseHandle(input);
            CloseHandle(output);
        }
        return text.ToString();
    }
}
'@
    # The SDK's `hello` (Sources/TernCore/ProgramSession.swift), then DA1, the sentinel a
    # terminal that is not Tern answers too.
    $escape = [char]27
    $hello = '{"q":"hello","v":[1],"app":"windows-tern-check"}'
    $query = [System.Text.Encoding]::UTF8.GetBytes("$escape" + "_tsp;q;" + $hello + "$escape\" + "$escape[c")
    # Until the DA1 answer, `ESC [ ? ... c`.
    $answer = [TernHelloProbe]::Exchange($query, "\x1b\[\?[0-9;]*c", 5000)
    # As Python escapes bytes: printable ASCII as is, every other code point as \xNN or \uNNNN.
    $shown = -join ($answer.ToCharArray() | ForEach-Object {
            $code = [int]$_
            if ($code -eq 92) { "\\" }
            elseif ($code -ge 32 -and $code -lt 127) { [string]$_ }
            elseif ($code -lt 256) { "\x{0:x2}" -f $code }
            else { "\u{0:x4}" -f $code }
        })
    [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($HelloProbe), $shown)
    exit 0
}

# Rebuild $env:Path from the registry so tools installed after sshd started resolve.
$machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
$user = [Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = (@($machine, $user) | Where-Object { $_ }) -join ";"
if (-not $Exe) {
    Set-Location (Split-Path -Parent $PSScriptRoot)
    $bin = & swift build --show-bin-path | Select-Object -Last 1
    if ($LASTEXITCODE) { throw "swift build --show-bin-path failed with exit code $LASTEXITCODE" }
    $Exe = Join-Path $bin "tty-example.exe"
}
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) {
    throw "$Exe does not exist; build it with: swift build --product tty-example"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$tern = (Get-Command tern.exe -CommandType Application | Select-Object -First 1).Source
$ternCom = Join-Path (Split-Path -Parent $tern) "tern.com"
$consoleCheck = Join-Path $PSScriptRoot "windows-console-check.ps1"

# Tern's state, its daemon and its control endpoint, all in a folder of this run's own. The
# pane's command lines are batch files Tern's shell runs, so no path in them may hold a space.
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("tern-check-" + [guid]::NewGuid().ToString("N").Substring(0, 12))
New-Item -ItemType Directory -Path $root, "$root\config", "$root\out", "$root\logs" | Out-Null
foreach ($path in @($root, $Exe, $consoleCheck, $PSCommandPath)) {
    if ($path -match "\s") { throw "$path holds a space; the pane's command line cannot" }
}
$env:TERN_CONFIG_DIR = "$root\config"
$env:TERN_DAEMON_SOCKET = "$root\daemon.sock"
$env:STENCIL_LOG_DIR = "$root\logs"
# The guest has no GPU driver: Direct3D 11's software adapter, asked for as the CPU renderer,
# starts the session in a minute where the default took longer than the deadline.
$env:STENCIL_GPU = "cpu"
# The control endpoint is a free loopback port `serve` picks and prints, as
# `{"control":{"host":"127.0.0.1","port":N}}`: `tern help dev` allows a socket path too,
# but `serve` on one in the guest never listened.
$control = $null
$report = "$root\report.txt"
$record = "$root\record.jsonl"
$probe = "$root\hello-probe.txt"

function Write-Section([string]$name, $lines) {
    Write-Host "TERN-CHECK-BEGIN;$name;"
    $lines | ForEach-Object { Write-Host ([string]$_) }
    Write-Host "TERN-CHECK-END;$name;"
}

function Write-Step([string]$name, [bool]$ok, [System.Diagnostics.Stopwatch]$clock) {
    Write-Host ("TERN-CHECK-STEP;$name;ok=$($ok.ToString().ToLower());ms=$($clock.ElapsedMilliseconds);")
}

# The processes `id` started, and theirs, as they run now.
function Get-Descendants([int]$id) {
    $all = @(Get-CimInstance Win32_Process)
    $found = @()
    $parents = @($id)
    while ($parents.Count) {
        $children = @($all | Where-Object { $parents -contains [int]$_.ParentProcessId -and $found.ProcessId -notcontains $_.ProcessId })
        $found += $children
        $parents = @($children | ForEach-Object { [int]$_.ProcessId })
    }
    $found
}

# One `tern ctl` command; its output, standard error included, as lines.
function Invoke-Ctl {
    # Its standard error is text to keep, not an error to stop at.
    $ErrorActionPreference = "Continue"
    $output = & $ternCom ctl --control $control @args 2>&1 | ForEach-Object { [string]$_ }
    [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Lines = @($output | Where-Object { $_ -notmatch "INFO stencil_trace" }) }
}

# Types a command line into Tern's pane, as a batch file of this run's own: `run` takes one
# word, and Windows PowerShell drops the quotes a longer one would need on its way to tern.com.
function Invoke-Pane([string]$name, [string]$line) {
    $file = "$root\$name.cmd"
    [System.IO.File]::WriteAllText($file, "@$line`r`n")
    Invoke-Ctl run $file
}

# Waits up to $seconds for `test` to hold; whether it did.
function Wait-Until([int]$seconds, [scriptblock]$test) {
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        if (& $test) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return [bool](& $test)
}

# The steps, in order; whether every one passed. Each prints its own lines.
function Invoke-Steps {
    Write-Section "tern" @((& $ternCom --version 2>&1 | ForEach-Object { [string]$_ }), "exe=$tern")

    # `serve` draws on the CPU in a guest with no GPU driver, and takes minutes to start.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    # Its log at `info`, in serve.err; `tern ctl` keeps the default, which says little.
    $env:STENCIL_LOG = "info"
    $script:serve = Start-Process -FilePath $tern -ArgumentList @("serve", "--control", "0", "--out", "$root\out") `
        -RedirectStandardOutput "$root\serve.out" -RedirectStandardError "$root\serve.err" -PassThru -NoNewWindow
    Remove-Item Env:STENCIL_LOG
    $listening = Wait-Until $StartSeconds {
        $text = Get-Content -LiteralPath "$root\serve.out" -Raw -ErrorAction SilentlyContinue
        if ($text -match '"control":\{[^}]*"port":(\d+)') { $script:control = $Matches[1] }
        $serve.HasExited -or $script:control
    }
    $up = $listening -and $control -and (Wait-Until $StepSeconds { $serve.HasExited -or (Invoke-Ctl state).Ok }) -and -not $serve.HasExited
    Write-Step "serve" $up $clock
    Write-Section "serve-out" (Get-Content -LiteralPath "$root\serve.out" -ErrorAction SilentlyContinue)
    if (-not $up) { return $false }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $ready = Invoke-Ctl ready
    Write-Step "ready" $ready.Ok $clock
    Write-Section "ready" $ready.Lines
    if (-not $ready.Ok) { return $false }

    # The hello probe: what Tern writes into its ConPTY for a `hello` query.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $line = "powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -HelloProbe $probe"
    $typed = Invoke-Pane "hello-probe" $line
    $probed = $typed.Ok -and (Wait-Until $StepSeconds { Test-Path -LiteralPath $probe })
    Write-Step "hello-probe" $probed $clock
    Write-Section "hello-probe" @(if (Test-Path -LiteralPath $probe) { Get-Content -LiteralPath $probe -Raw } else { $typed.Lines })
    if (-not $probed) { return $false }
    [void](Wait-Until $StepSeconds { (Invoke-Ctl state).Lines -match '"busy":false' })

    # The program, around the console check, which writes the report and keeps the recording.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $line = "powershell -NoProfile -ExecutionPolicy Bypass -File $consoleCheck -Exe $Exe -Report $report -Record $record -TimeoutSeconds $($StepSeconds * 4)"
    $typed = Invoke-Pane "console-check" $line
    $shown = $typed.Ok -and (Wait-Until $StepSeconds {
            $script:tree = Invoke-Ctl tree
            ($script:tree.Lines -join "`n") -match "count: 0"
        })
    Write-Step "surface" $shown $clock
    Write-Section "tree-before" @(if ($script:tree) { $script:tree.Lines } else { $typed.Lines })
    if (-not $shown) { return $false }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $pressed = Invoke-Ctl key "+"
    $moved = $pressed.Ok -and (Wait-Until $StepSeconds {
            $script:tree = Invoke-Ctl tree
            ($script:tree.Lines -join "`n") -match "count: 1"
        })
    Write-Step "key" $moved $clock
    Write-Section "key-reply" $pressed.Lines
    Write-Section "tree-after" $script:tree.Lines
    Write-Section "dump" (Invoke-Ctl dump).Lines
    if (-not $moved) { return $false }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $pressed = Invoke-Ctl key q
    $ended = $pressed.Ok -and (Wait-Until $StepSeconds {
            (Test-Path -LiteralPath $report) -and ((Get-Content -LiteralPath $report -Raw) -match "TERN-CONSOLE-RECORD;")
        })
    Write-Step "quit" $ended $clock
    if (-not $ended) { return $false }
    return $true
}

$serve = $null
$spawned = @()
$tree = $null
$passed = $false
try {
    $passed = Invoke-Steps
}
finally {
    if (Test-Path -LiteralPath $report) { Write-Section "report" (Get-Content -LiteralPath $report) }
    if (Test-Path -LiteralPath $record) { Write-Section "record" (Get-Content -LiteralPath $record) }
    if ($serve) {
        $spawned = @(Get-Descendants $serve.Id)
        if (-not $serve.HasExited) {
            if ($control) { [void](Invoke-Ctl quit) }
            if (-not $serve.WaitForExit(15000)) {
                & taskkill.exe /T /F /PID $serve.Id 2>&1 | Out-Null
            }
        }
        $serve.WaitForExit()
        Write-Section "serve-log" (Get-Content -LiteralPath "$root\serve.err" -ErrorAction SilentlyContinue |
                Where-Object { $_ -notmatch "^[<>] " })
    }
    # What this run's Tern started and left running (its pane's programs, a daemon) is ended.
    $running = @(Get-CimInstance Win32_Process)
    $left = @($running | Where-Object {
            ($_.CommandLine -and $_.CommandLine.Contains($root)) -or
            ($spawned.ProcessId -contains $_.ProcessId)
        })
    foreach ($process in $left) { Stop-Process -Id $process.ProcessId -Force -ErrorAction SilentlyContinue }
    Write-Section "left-running" @($left | ForEach-Object { "$($_.ProcessId) $($_.Name)" })
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if (-not $passed) { exit 1 }
exit 0
