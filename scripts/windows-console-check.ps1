<#
Run the built `tty-example.exe` in a real Windows console and report what that did to it.

Run it inside a ConPTY, which Windows' OpenSSH server gives a session asked for with
`ssh -tt`; `scripts/windows-console-check.py` on the Mac does that and judges the output
(`mise run vm:windows-check` runs both). The script prints two marked lines, each on a line
of its own: TERN-CONSOLE-BEFORE with the console's input and output modes and its code
pages, and TERN-CONSOLE-AFTER with the same, the program's exit code and the milliseconds
the program ran. The program is attached to this console with nothing redirected, and
runs without the variables `Session.connect` reads, as `scripts/tty-example-check.py`
runs it. Without `-Exe` the script asks `swift build --show-bin-path` in its checkout
where the program is; it never builds.
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Exe = "",
    [int]$TimeoutSeconds = 60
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
    }
}

# Plain ASCII with no spaces, so a host that re-renders the line cannot split it.
function Format-ConsoleState($state) {
    "in=0x{0:x8};out=0x{1:x8};cpin={2};cpout={3};" -f $state.Input, $state.Output, $state.InputCodePage, $state.OutputCodePage
}

$info = New-Object System.Diagnostics.ProcessStartInfo
$info.FileName = $Exe
$info.UseShellExecute = $false
foreach ($name in $cleared) {
    [void]$info.EnvironmentVariables.Remove($name)
}

Write-Host ""
Write-Host ("TERN-CONSOLE-BEFORE;" + (Format-ConsoleState (Get-ConsoleState)))
Write-Host ""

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
Write-Host ""
Write-Host ("TERN-CONSOLE-AFTER;" + (Format-ConsoleState $after) + "exit=" + $exitText + ";ms=" + $clock.ElapsedMilliseconds + ";")
Write-Host ""
exit 0
