<#
Run the built `tty-example.exe` in a real Windows console and report what that did to it.

Run it inside a ConPTY, which Windows' OpenSSH server gives a session asked for with
`ssh -tt`; `scripts/windows-console-check.py` on the Mac does that and judges the output
(`mise run vm:windows-check` runs both). The script prints three marked lines, each on a line
of its own: TERN-CONSOLE-BEFORE with the console's input and output modes, its code pages
and the modes of the process's standard input and output handles (`none` when one is not a
console's), the handles the program inherits as its file descriptors 0 and 1;
TERN-CONSOLE-AFTER with the same, the program's exit code and the milliseconds the program
ran; and TERN-CONSOLE-RECORD with the program's own recording of its session
(`TERN_TSP_RECORD`, a temporary file this script removes), as base64: the recorder opens
only once the program has opened the terminal, so the program's `hello` in it shows the
program's console code ran. The program is attached to this console with nothing
redirected, and runs without the other variables `Session.connect` reads, as
`scripts/tty-example-check.py` runs it. Without `-Exe` the script asks
`swift build --show-bin-path` in its checkout where the program is; it never builds, so
`swift build --product tty-example` comes first.

In a console whose text nobody reads whole, such as a Tern pane that
`scripts/windows-tern-check.ps1` drives, `-Report FILE` also writes the three marked lines
to FILE, and `-Record FILE` keeps the program's whole recording there instead of removing it.
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Exe = "",
    [int]$TimeoutSeconds = 60,
    [string]$Report = "",
    [string]$Record = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# What `connect` reads of the environment; scripts/tty-example-check.py clears the same.
$cleared = @("STY", "TERN_TSP", "TERN_TSP_RECORD", "TMUX", "TMUX_PANE", "TTY_EXAMPLE_BODY_BYTES", "ZELLIJ")

if (-not $Exe) {
    # Rebuild $env:Path from the registry so tools installed after sshd started resolve.
    $machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ";"
    Set-Location (Split-Path -Parent $PSScriptRoot)
    $bin = & swift build --show-bin-path | Select-Object -Last 1
    if ($LASTEXITCODE) { throw "swift build --show-bin-path failed with exit code $LASTEXITCODE" }
    $Exe = Join-Path $bin "tty-example.exe"
}
if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) {
    throw "$Exe does not exist; build it with: swift build --product tty-example"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path

Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class TernConsoleProbe
{
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateFileW(string name, uint access, uint share,
        IntPtr security, uint creation, uint flags, IntPtr template);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleMode(IntPtr handle, out uint mode);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint GetConsoleCP();

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern uint GetConsoleOutputCP();

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetStdHandle(int which);

    // The mode of a standard handle (-10 input, -11 output), the handles a child
    // inherits as its file descriptors 0 and 1, or -1 when it is not a console's.
    public static long StdMode(int which)
    {
        IntPtr handle = GetStdHandle(which);
        uint mode = 0;
        if (handle == IntPtr.Zero || handle == new IntPtr(-1) || !GetConsoleMode(handle, out mode))
        {
            return -1;
        }
        return mode;
    }

    // The mode of the console's input buffer ("CONIN$") or screen buffer ("CONOUT$").
    public static uint Mode(string device)
    {
        // GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, OPEN_EXISTING.
        IntPtr handle = CreateFileW(device, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (handle == new IntPtr(-1))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "CreateFile " + device);
        }
        try
        {
            uint mode;
            if (!GetConsoleMode(handle, out mode))
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), "GetConsoleMode " + device);
            }
            return mode;
        }
        finally
        {
            CloseHandle(handle);
        }
    }

    public static uint InputCodePage()
    {
        uint page = GetConsoleCP();
        if (page == 0)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "GetConsoleCP");
        }
        return page;
    }

    public static uint OutputCodePage()
    {
        uint page = GetConsoleOutputCP();
        if (page == 0)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "GetConsoleOutputCP");
        }
        return page;
    }
}
'@

function Get-ConsoleState {
    [pscustomobject]@{
        Input = [TernConsoleProbe]::Mode('CONIN$')
        Output = [TernConsoleProbe]::Mode('CONOUT$')
        InputCodePage = [TernConsoleProbe]::InputCodePage()
        OutputCodePage = [TernConsoleProbe]::OutputCodePage()
        StdInput = [TernConsoleProbe]::StdMode(-10)
        StdOutput = [TernConsoleProbe]::StdMode(-11)
    }
}

# A standard handle's mode as hex, or "none" when it is not a console's.
function Format-StdMode([long]$mode) {
    if ($mode -lt 0) { "none" } else { "0x{0:x8}" -f $mode }
}

# Plain ASCII with no spaces, so a host that re-renders the line cannot split it.
function Format-ConsoleState($state) {
    ("in=0x{0:x8};out=0x{1:x8};cpin={2};cpout={3};" -f $state.Input, $state.Output, $state.InputCodePage, $state.OutputCodePage) +
        "sin=" + (Format-StdMode $state.StdInput) + ";sout=" + (Format-StdMode $state.StdOutput) + ";"
}

# The program's recording of the session (`TERN_TSP_RECORD`): the recorder opens it only
# once the program has opened the terminal, and writes the program's `hello` first.
$record = if ($Record) { [System.IO.Path]::GetFullPath($Record) } else { [System.IO.Path]::GetTempFileName() }
if ($Report) {
    $Report = [System.IO.Path]::GetFullPath($Report)
    [System.IO.File]::WriteAllText($Report, "")
}

# A marked line, on a line of its own, and in the report when there is one.
function Write-Marked([string]$line) {
    Write-Host ""
    Write-Host $line
    Write-Host ""
    if ($Report) { [System.IO.File]::AppendAllText($Report, $line + "`n") }
}

$info = New-Object System.Diagnostics.ProcessStartInfo
$info.FileName = $Exe
$info.UseShellExecute = $false
foreach ($name in $cleared) {
    [void]$info.EnvironmentVariables.Remove($name)
}
$info.EnvironmentVariables["TERN_TSP_RECORD"] = $record

try {
    Write-Marked ("TERN-CONSOLE-BEFORE;" + (Format-ConsoleState (Get-ConsoleState)))

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $process = [System.Diagnostics.Process]::Start($info)
    if ($process.WaitForExit($TimeoutSeconds * 1000)) {
        $exitText = [string]$process.ExitCode
    }
    else {
        $process.Kill()
        $process.WaitForExit()
        $exitText = "timeout"
    }
    $clock.Stop()
    $process.Dispose()

    $after = Get-ConsoleState
    Write-Marked ("TERN-CONSOLE-AFTER;" + (Format-ConsoleState $after) + "exit=" + $exitText + ";ms=" + $clock.ElapsedMilliseconds + ";")

    # The first 8 KiB of the recording as base64, so no byte of it is one a console treats
    # as an escape; the program's `hello` is its first line.
    $bytes = [System.IO.File]::ReadAllBytes($record)
    $kept = [Math]::Min($bytes.Length, 8192)
    Write-Marked ("TERN-CONSOLE-RECORD;bytes=" + $bytes.Length + ";b64=" + [Convert]::ToBase64String($bytes, 0, $kept) + ";")
}
finally {
    if (-not $Record) { Remove-Item -LiteralPath $record -Force -ErrorAction SilentlyContinue }
}
exit 0
