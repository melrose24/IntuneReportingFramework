# =============================================================================
# Intune Reporting Framework - Main Runner
# =============================================================================
# Usage:
#   .\Run-IntuneReport.ps1 -Report All
#   .\Run-IntuneReport.ps1 -Report Compliance
#   .\Run-IntuneReport.ps1 -Report Devices,Apps,Patches
#   .\Run-IntuneReport.ps1 -Report All -OutputFormat HTML
#   .\Run-IntuneReport.ps1 -Report All -OutputFormat Excel
#   .\Run-IntuneReport.ps1 -Report Compliance -SendTeamsAlert
# =============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateSet("All", "Devices", "Compliance", "Patches", "Apps", "Policies", "Warranty")]
    [string[]]$Report = "All",

    [Parameter(Mandatory = $false)]
    [ValidateSet("Console", "HTML", "Excel", "JSON")]
    [string]$OutputFormat = "Console",

    [Parameter(Mandatory = $false)]
    [string]$OutputPath = ".\Reports",

    [Parameter(Mandatory = $false)]
    [switch]$SendTeamsAlert,

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath = ".\Config\config.json"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ── Load framework modules ────────────────────────────────────────────────────
$ModulePath = Join-Path $PSScriptRoot "Modules"
. "$ModulePath\Auth.ps1"
. "$ModulePath\GraphHelpers.ps1"
. "$ModulePath\Output.ps1"

# ── Load config ───────────────────────────────────────────────────────────────
if (-not (Test-Path $ConfigPath)) {
    Write-Error "Config file not found at: $ConfigPath. Copy Config\config.example.json to Config\config.json and fill in your values."
    exit 1
}
$Config = Get-Content $ConfigPath -Raw | ConvertFrom-Json

# ── Authenticate ──────────────────────────────────────────────────────────────
Write-Host "`n[Intune Reporting Framework]" -ForegroundColor Cyan
Write-Host "Authenticating to Microsoft Graph..." -ForegroundColor Yellow

$Token = Get-GraphToken -TenantId $Config.Auth.TenantId `
                        -ClientId $Config.Auth.ClientId `
                        -ClientSecret $Config.Auth.ClientSecret

Write-Host "Authentication successful." -ForegroundColor Green

# ── Ensure output folder exists ───────────────────────────────────────────────
if ($OutputFormat -ne "Console") {
    if (-not (Test-Path $OutputPath)) {
        New-Item -ItemType Directory -Path $OutputPath | Out-Null
    }
}

# ── Determine which reports to run ────────────────────────────────────────────
$ReportsToRun = if ($Report -contains "All") {
    @("Devices", "Compliance", "Patches", "Apps", "Policies")
} else {
    $Report
}

# ── Run reports ───────────────────────────────────────────────────────────────
$ReportData = @{}

foreach ($r in $ReportsToRun) {
    Write-Host "`nRunning report: $r..." -ForegroundColor Yellow

    $ModuleFile = "$ModulePath\Reports\$r.ps1"
    if (-not (Test-Path $ModuleFile)) {
        Write-Warning "Report module not found: $ModuleFile — skipping."
        continue
    }

    . $ModuleFile
    $FunctionName = "Get-$r`Report"
    if (Get-Command $FunctionName -ErrorAction SilentlyContinue) {
        $ReportData[$r] = & $FunctionName -Token $Token -Config $Config
        Write-Host "  Done. $($ReportData[$r].Count) records returned." -ForegroundColor Green
    }
}

# ── Output ────────────────────────────────────────────────────────────────────
$Timestamp = Get-Date -Format "yyyyMMdd_HHmm"

switch ($OutputFormat) {
    "Console" { $ReportData | Format-ReportToConsole }
    "HTML"    { $ReportData | Export-ReportToHTML    -OutputPath $OutputPath -Timestamp $Timestamp -Config $Config }
    "Excel"   { $ReportData | Export-ReportToExcel   -OutputPath $OutputPath -Timestamp $Timestamp }
    "JSON"    { $ReportData | ConvertTo-Json -Depth 10 | Out-File "$OutputPath\IntuneReport_$Timestamp.json" -Encoding UTF8 }
}

# ── Teams Alert ───────────────────────────────────────────────────────────────
if ($SendTeamsAlert -and $Config.Alerts.TeamsWebhookUrl) {
    Send-TeamsAlert -ReportData $ReportData -Config $Config
}

Write-Host "`nReport complete.`n" -ForegroundColor Cyan
