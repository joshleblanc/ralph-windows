#!/usr/bin/env pwsh
# Ralph Wiggum - Long-running AI agent loop
# Usage: .\ralph.ps1 [--tool amp|claude] [max_iterations]

$Tool = "amp"
$MaxIterations = 10

# Parse arguments
$i = 0
while ($i -lt $args.Count) {
    $arg = $args[$i]
    if ($arg -eq "--tool" -and $i + 1 -lt $args.Count) {
        $Tool = $args[$i + 1]
        $i++
    } elseif ($arg -match "^--tool=(.+)") {
        $Tool = $matches[1]
    } elseif ($arg -match "^\d+$") {
        $MaxIterations = [int]$arg
    }
    $i++
}

$SCRIPT_DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
$PRD_FILE = Join-Path $SCRIPT_DIR "prd.json"
$PROGRESS_FILE = Join-Path $SCRIPT_DIR "progress.txt"
$ARCHIVE_DIR = Join-Path $SCRIPT_DIR "archive"
$LAST_BRANCH_FILE = Join-Path $SCRIPT_DIR ".last-branch"

# Validate tool choice
if ($Tool -ne "amp" -and $Tool -ne "claude") {
    Write-Error "Invalid tool '$Tool'. Must be 'amp' or 'claude'."
    exit 1
}

# Archive previous run if branch changed
if ((Test-Path $PRD_FILE -PathType Leaf) -and (Test-Path $LAST_BRANCH_FILE -PathType Leaf)) {
    $CURRENT_BRANCH = (jq -r '.branchName // empty' $PRD_FILE 2>$null) -as [string]
    $LAST_BRANCH = Get-Content $LAST_BRANCH_FILE -Raw -ErrorAction SilentlyContinue

    if ($CURRENT_BRANCH -and $LAST_BRANCH -and $CURRENT_BRANCH -ne $LAST_BRANCH) {
        $DATE = Get-Date -Format "yyyy-MM-dd"
        $FOLDER_NAME = $LAST_BRANCH -replace '^ralph/', ''
        $ARCHIVE_FOLDER = Join-Path $ARCHIVE_DIR "${DATE}-${FOLDER_NAME}"

        Write-Host "Archiving previous run: $LAST_BRANCH"
        New-Item -ItemType Directory -Force -Path $ARCHIVE_FOLDER | Out-Null
        if (Test-Path $PRD_FILE -PathType Leaf) {
            Copy-Item $PRD_FILE $ARCHIVE_FOLDER/
        }
        if (Test-Path $PROGRESS_FILE -PathType Leaf) {
            Copy-Item $PROGRESS_FILE $ARCHIVE_FOLDER/
        }
        Write-Host "   Archived to: $ARCHIVE_FOLDER"

        # Reset progress file for new run
        "# Ralph Progress Log" | Out-File -FilePath $PROGRESS_FILE -Encoding utf8
        "Started: $(Get-Date)" | Out-File -FilePath $PROGRESS_FILE -Append -Encoding utf8
        "---" | Out-File -FilePath $PROGRESS_FILE -Append -Encoding utf8
    }
}

# Track current branch
if (Test-Path $PRD_FILE -PathType Leaf) {
    $CURRENT_BRANCH = (jq -r '.branchName // empty' $PRD_FILE 2>$null) -as [string]
    if ($CURRENT_BRANCH) {
        Set-Content -Path $LAST_BRANCH_FILE -Value $CURRENT_BRANCH -Encoding utf8
    }
}

# Initialize progress file if it doesn't exist
if (-not (Test-Path $PROGRESS_FILE -PathType Leaf)) {
    "# Ralph Progress Log" | Out-File -FilePath $PROGRESS_FILE -Encoding utf8
    "Started: $(Get-Date)" | Out-File -FilePath $PROGRESS_FILE -Append -Encoding utf8
    "---" | Out-File -FilePath $PROGRESS_FILE -Append -Encoding utf8
}

Write-Host "Starting Ralph - Tool: $Tool - Max iterations: $MaxIterations"

for ($i = 1; $i -le $MaxIterations; $i++) {
    Write-Host ""
    Write-Host "==============================================================="
    Write-Host "  Ralph Iteration $i of $MaxIterations ($Tool)"
    Write-Host "==============================================================="

    # Run the selected tool with the ralph prompt
    if ($Tool -eq "amp") {
        $OUTPUT = (Get-Content (Join-Path $SCRIPT_DIR "prompt.md") | amp --dangerously-allow-all 2>&1 | Tee-Object -Variable result) 2>&1
    } else {
        # Claude Code: use --dangerously-skip-permissions for autonomous operation, --print for output
        $INPUT = Get-Content (Join-Path $SCRIPT_DIR "CLAUDE.md") -Raw
        $OUTPUT = (claude --dangerously-skip-permissions --print $INPUT 2>&1 | Tee-Object -Variable result) 2>&1
    }

    # Check for completion signal
    if ($OUTPUT -match "<promise>COMPLETE</promise>") {
        Write-Host ""
        Write-Host "Ralph completed all tasks!"
        Write-Host "Completed at iteration $i of $MaxIterations"
        exit 0
    }

    Write-Host "Iteration $i complete. Continuing..."
    Start-Sleep -Seconds 2
}

Write-Host ""
Write-Host "Ralph reached max iterations ($MaxIterations) without completing all tasks."
Write-Host "Check $PROGRESS_FILE for status."
exit 1
