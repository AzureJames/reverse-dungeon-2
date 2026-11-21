<#
.SYNOPSIS
Runs the headless GDScript test suite.

.DESCRIPTION
Auto-discovers tests/test_*.gd and runs each in its own Godot --headless
process, printing one PASS/FAIL line per test and exiting non-zero if any fail.
Set $env:GODOT to the full path of the Godot console binary to override the
fallback path below. See README.md for setup.

.PARAMETER Filter
Optional filename substring to run a subset, e.g. -Filter reserve_pop.

.PARAMETER Import
Run --import first. Needed on a fresh clone or after adding/changing assets.

.PARAMETER VerboseOutput
Also print each test's own Godot output, not just the PASS/FAIL line.

.EXAMPLE
.\run_tests.ps1
.\run_tests.ps1 -Filter tab_wipe -VerboseOutput
.\run_tests.ps1 -Import
#>
param(
    [string] $Filter = '',
    [switch] $Import,
    [switch] $VerboseOutput
)

$GodotPathFallback = 'C:\Users\azure\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'

function Resolve-GodotBinary {
    $candidates = @()
    if ($env:GODOT) { $candidates += $env:GODOT }
    $candidates += $GodotPathFallback
    foreach ($name in @('godot', 'godot4')) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($cmd -and $cmd.Source) { $candidates += $cmd.Source }
    }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return $candidate
        }
    }
    throw "Godot console binary not found. Set `$env:GODOT to its full path (see README.md)."
}

$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$godot = Resolve-GodotBinary
Push-Location $repoRoot
try {
    if ($Import) {
        Write-Output 'Importing project assets...'
        & $godot --headless --path . --import 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "--import failed with exit code $LASTEXITCODE"
        }
    }

    $allTests = @(Get-ChildItem -Path (Join-Path $repoRoot 'tests') -Filter 'test_*.gd' -File | Sort-Object Name)
    $tests = if ($Filter) {
        @($allTests | Where-Object { $_.Name -like "*$Filter*" })
    } else {
        $allTests
    }
    if ($tests.Count -eq 0) {
        Write-Output "No tests matched -Filter '$Filter'."
        exit 1
    }

    Write-Output ("Godot: " + $godot)
    Write-Output ("Tests: " + $tests.Count)
    $failed = @()
    foreach ($test in $tests) {
        $scriptPath = 'res://tests/' + $test.Name
        # Stringify each record so Windows PowerShell 5.1 does not render native
        # stderr as a multi-line NativeCommandError block.
        $output = & $godot --headless --path . --script $scriptPath 2>&1 | ForEach-Object { [string]$_ } | Out-String
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            $failed += $test.Name
            Write-Output ("FAIL  " + $test.Name + "  (exit " + $code + ")")
            Write-Output $output.TrimEnd()
        } else {
            Write-Output ("PASS  " + $test.Name)
            if ($VerboseOutput) { Write-Output $output.TrimEnd() }
        }
    }
    Write-Output ("TOTAL " + $tests.Count + "  PASSED " + ($tests.Count - $failed.Count) + "  FAILED " + $failed.Count)
    if ($failed.Count -gt 0) { exit 1 }
}
finally {
    Pop-Location
}
