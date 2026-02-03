<#
.SYNOPSIS
    Ralph Wiggum - Long-running AI agent loop
.DESCRIPTION
    Runs an AI tool (amp or claude) in a loop until a completion signal is received.
.EXAMPLE
    .\ralph.ps1 -Tool claude -MaxIterations 10
.EXAMPLE
    .\ralph.ps1 claude 25
#>
[CmdletBinding()]
param (
    [Parameter(Position = 0)]
    [ValidateSet("amp", "claude")]
    [string]$Tool = "amp",

    [Parameter(Position = 1)]
    [int]$MaxIterations = 10
)

# Stop on general script errors, but we will relax this for external tools later
$ErrorActionPreference = "Stop"

$ScriptDir = $PSScriptRoot
$PrdFile = Join-Path $ScriptDir "prd.json"
$ProgressFile = Join-Path $ScriptDir "progress.txt"
$ArchiveDir = Join-Path $ScriptDir "archive"
$LastBranchFile = Join-Path $ScriptDir ".last-branch"

# --- Archiving Logic ---
if ((Test-Path $PrdFile) -and (Test-Path $LastBranchFile)) {
    try {
        $JsonContent = Get-Content $PrdFile -Raw | ConvertFrom-Json
        $CurrentBranch = $JsonContent.branchName
    } catch { $CurrentBranch = $null }

    $LastBranch = Get-Content $LastBranchFile -ErrorAction SilentlyContinue

    if (-not [string]::IsNullOrWhiteSpace($CurrentBranch) -and
        -not [string]::IsNullOrWhiteSpace($LastBranch) -and
        ($CurrentBranch -ne $LastBranch)) {

        $DateStr = Get-Date -Format "yyyy-MM-dd"
        $FolderName = $LastBranch -replace '^ralph/', ''
        $ArchiveFolder = Join-Path $ArchiveDir "$DateStr-$FolderName"

        Write-Host "Archiving previous run: $LastBranch"
        if (-not (Test-Path $ArchiveFolder)) { New-Item -ItemType Directory -Path $ArchiveFolder | Out-Null }
        if (Test-Path $PrdFile) { Copy-Item $PrdFile -Destination $ArchiveFolder }
        if (Test-Path $ProgressFile) { Copy-Item $ProgressFile -Destination $ArchiveFolder }

        # Reset progress file
        "# Ralph Progress Log" | Set-Content $ProgressFile
        "Started: $(Get-Date)" | Add-Content $ProgressFile
        "---" | Add-Content $ProgressFile
    }
}

# --- Track Branch ---
if (Test-Path $PrdFile) {
    try {
        $JsonContent = Get-Content $PrdFile -Raw | ConvertFrom-Json
        if (-not [string]::IsNullOrWhiteSpace($JsonContent.branchName)) {
            $JsonContent.branchName | Set-Content $LastBranchFile
        }
    } catch {}
}

# --- Init Progress ---
if (-not (Test-Path $ProgressFile)) {
    "# Ralph Progress Log" | Set-Content $ProgressFile
    "Started: $(Get-Date)" | Add-Content $ProgressFile
    "---" | Add-Content $ProgressFile
}

Write-Host "Starting Ralph - Tool: $Tool - Max iterations: $MaxIterations" -ForegroundColor Cyan

# --- Main Loop ---
for ($i = 1; $i -le $MaxIterations; $i++) {
    Write-Host "`n===============================================================" -ForegroundColor Green
    Write-Host "  Ralph Iteration $i of $MaxIterations ($Tool)" -ForegroundColor Green
    Write-Host "===============================================================" -ForegroundColor Green

    # Clear previous output variable
    $CurrentRunOutput = $null

    # Temporarily allow stderr output without crashing script (CLI tools often write logs to stderr)
    $OldErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"

    try {
        if ($Tool -eq "amp") {
            $InputFile = Join-Path $ScriptDir "prompt.md"
            # Tee-Object -Variable captures output to $CurrentRunOutput AND passes it to the console
            Get-Content $InputFile -Raw |
                amp --dangerously-allow-all 2>&1 |
                Tee-Object -Variable CurrentRunOutput
        }
        else {
            $InputFile = Join-Path $ScriptDir "CLAUDE.md"
            Get-Content $InputFile -Raw |
                claude --dangerously-skip-permissions --print 2>&1 |
                Tee-Object -Variable CurrentRunOutput
        }
    }
    catch {
        Write-Warning "Execution error: $_"
    }
    finally {
        # Restore original error preference
        $ErrorActionPreference = $OldErrorAction
    }

    # Process Output
    $FullOutput = $CurrentRunOutput -join "`n"

    if ($FullOutput -match "<promise>COMPLETE</promise>") {
        Write-Host "`nRalph completed all tasks!" -ForegroundColor Cyan
        Write-Host "Completed at iteration $i of $MaxIterations"
        exit 0
    }

    Write-Host "Iteration $i complete. Continuing..."
    Start-Sleep -Seconds 2
}

Write-Host "`nRalph reached max iterations ($MaxIterations)." -ForegroundColor Yellow
exit 1
