# Runs every FitAssist check in one go:
#   1) every SQL check file in supabase/tests (on the cloud database; pretend users are deleted after)
#   2) a scan of the project's files for secret keys
#   3) Supabase's own security advisor
# Usage (from the project folder):  powershell -ExecutionPolicy Bypass -File tools\run_checks.ps1
# Ends with "ALL CHECKS PASSED" or lists what failed.

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$failed = @()

Write-Host ''
Write-Host '== 1) Database checks ==' -ForegroundColor Cyan
foreach ($file in Get-ChildItem 'supabase\tests\*.sql' | Sort-Object Name) {
    $out = (& supabase db query --remote --yes -o table -f $file.FullName 2>&1) | Out-String
    $pass = ([regex]::Matches($out, [regex]::Escape([char]0x2502) + ' PASS ')).Count
    $fail = ([regex]::Matches($out, [regex]::Escape([char]0x2502) + ' FAIL ')).Count
    if ($pass -eq 0 -and $fail -eq 0) {
        Write-Host ("  {0,-34} DID NOT RUN" -f $file.Name) -ForegroundColor Red
        Write-Host $out
        $failed += $file.Name
    } elseif ($fail -gt 0) {
        Write-Host ("  {0,-34} {1} passed, {2} FAILED" -f $file.Name, $pass, $fail) -ForegroundColor Red
        ($out -split "`n") | Where-Object { $_ -match ' FAIL ' } | ForEach-Object { Write-Host "    $_" }
        $failed += $file.Name
    } else {
        Write-Host ("  {0,-34} {1} of {1} passed" -f $file.Name, $pass) -ForegroundColor Green
    }
}

Write-Host ''
Write-Host '== 2) Secret keys in project files ==' -ForegroundColor Cyan
$keyPattern = 'eyJhbGciOi|AIza[0-9A-Za-z_-]{30,}|sb_secret_[0-9A-Za-z]|sk-[A-Za-z0-9]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY'
# (this script is skipped: it contains the search patterns themselves)
$found = & git grep -nIE $keyPattern -- . ':!tools/run_checks.ps1' 2>$null
$riskyNames = & git ls-files | Where-Object { $_ -match '(^|/)\.env($|\.)|\.keystore$|\.jks$|key\.properties$|^env/(?!example\.json$)' }
if ($found -or $riskyNames) {
    Write-Host '  FOUND something that looks like a secret:' -ForegroundColor Red
    $found | ForEach-Object { Write-Host "    $_" }
    $riskyNames | ForEach-Object { Write-Host "    tracked file: $_" }
    $failed += 'secret scan'
} else {
    Write-Host '  none found' -ForegroundColor Green
}

Write-Host ''
Write-Host '== 3) Supabase security advisor ==' -ForegroundColor Cyan
# Known and intended (see docs/PROGRESS.md): signed-in users may call is_admin() and ensure_daily_target();
# both only act for the person calling them. Step 2.4: anyone may call email_is_taken() (yes/no only)
# and search_foods_public() (public FNRI food names only), Allen's decisions 2026-12-18.
# Step 2.9: signed-in users may call coach_count_question() (only adds 1 to the caller's own
# question count for today; users cannot write the count themselves).
# Step 3.5: my_program() and start_workout() only read or start the caller's own workout.
# Step 3.2: signed-in users may call admin_list_users(), which refuses everyone who is not an admin.
$intended = @('is_admin', 'ensure_daily_target', 'email_is_taken', 'search_foods_public', 'coach_count_question', 'admin_list_users', 'my_program', 'start_workout')
$json = (& supabase db advisors --remote --type security 2>$null) | Out-String
$start = $json.IndexOf('{')
if ($start -lt 0) {
    Write-Host '  could not run the advisor' -ForegroundColor Red
    $failed += 'advisor'
} else {
    $report = $json.Substring($start) | ConvertFrom-Json
    $unexpected = @($report.results | Where-Object { $intended -notcontains $_.metadata.name })
    foreach ($r in $report.results) {
        $tag = if ($intended -contains $r.metadata.name) { 'intended' } else { 'NEW' }
        Write-Host ("  [{0}] {1}: {2}" -f $tag, $r.level, $r.detail)
    }
    if ($unexpected.Count -gt 0) { $failed += 'advisor' } else { Write-Host '  no unexpected warnings' -ForegroundColor Green }
}

Write-Host ''
if ($failed.Count -eq 0) {
    Write-Host 'ALL CHECKS PASSED' -ForegroundColor Green
    exit 0
} else {
    Write-Host ('FAILED: ' + ($failed -join ', ')) -ForegroundColor Red
    exit 1
}
