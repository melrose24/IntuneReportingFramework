# =============================================================================
# Modules\Output.ps1
# Output formatters: Console, HTML, Excel, Teams webhook alert
# =============================================================================

# ── Console ───────────────────────────────────────────────────────────────────
function Format-ReportToConsole {
    param([Parameter(ValueFromPipeline)] [hashtable]$ReportData)

    foreach ($Section in $ReportData.Keys) {
        Write-Host "`n━━━ $Section ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Cyan
        $ReportData[$Section] | Format-Table -AutoSize
    }
}

# ── JSON (passthrough, handled in runner) ─────────────────────────────────────

# ── HTML Report ───────────────────────────────────────────────────────────────
function Export-ReportToHTML {
    param(
        [Parameter(ValueFromPipeline)] [hashtable]$ReportData,
        [string]$OutputPath,
        [string]$Timestamp,
        $Config
    )

    $OrgName   = $Config.Organisation.Name
    $RunDate   = Get-Date -Format "dd MMMM yyyy HH:mm"
    $FilePath  = Join-Path $OutputPath "IntuneReport_$Timestamp.html"

    # ── CSS & page shell ──────────────────────────────────────────────────────
    $HTML = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Intune Report — $OrgName</title>
<style>
  *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
  body { font-family: 'Segoe UI', sans-serif; background: #f4f6fb; color: #1e2a3a; font-size: 14px; }
  header { background: #0f6cbd; color: white; padding: 24px 40px; display: flex; justify-content: space-between; align-items: center; }
  header h1 { font-size: 22px; font-weight: 600; }
  header .meta { font-size: 12px; opacity: 0.85; text-align: right; }
  nav { background: #0d5aa7; padding: 0 40px; display: flex; gap: 4px; }
  nav a { color: rgba(255,255,255,0.8); padding: 10px 16px; text-decoration: none; font-size: 13px; border-bottom: 3px solid transparent; }
  nav a:hover { color: white; border-bottom-color: white; }
  .container { max-width: 1400px; margin: 0 auto; padding: 32px 40px; }
  .section { background: white; border-radius: 8px; margin-bottom: 28px; box-shadow: 0 1px 4px rgba(0,0,0,.08); overflow: hidden; }
  .section-header { padding: 18px 24px; border-bottom: 1px solid #e8ecf1; display: flex; justify-content: space-between; align-items: center; }
  .section-header h2 { font-size: 16px; font-weight: 600; }
  .badge { background: #e8f0fb; color: #0f6cbd; border-radius: 20px; padding: 3px 12px; font-size: 12px; font-weight: 600; }
  .badge.warn { background: #fff4ce; color: #a3770a; }
  .badge.danger { background: #fde8e8; color: #c42b1c; }
  .badge.ok { background: #dff6dd; color: #107c10; }
  table { width: 100%; border-collapse: collapse; }
  th { background: #f8f9fb; text-align: left; padding: 10px 16px; font-size: 12px; font-weight: 600; text-transform: uppercase; letter-spacing: .5px; color: #5a6a7a; border-bottom: 1px solid #e8ecf1; }
  td { padding: 10px 16px; border-bottom: 1px solid #f0f2f5; vertical-align: middle; }
  tr:last-child td { border-bottom: none; }
  tr:hover td { background: #f8faff; }
  .pill { display: inline-block; border-radius: 4px; padding: 2px 8px; font-size: 11px; font-weight: 600; }
  .pill-green { background: #dff6dd; color: #107c10; }
  .pill-red { background: #fde8e8; color: #c42b1c; }
  .pill-amber { background: #fff4ce; color: #a3770a; }
  .pill-grey { background: #f0f2f5; color: #5a6a7a; }
  .summary-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: 16px; margin-bottom: 28px; }
  .summary-card { background: white; border-radius: 8px; padding: 20px; box-shadow: 0 1px 4px rgba(0,0,0,.08); text-align: center; }
  .summary-card .number { font-size: 32px; font-weight: 700; color: #0f6cbd; }
  .summary-card .label { font-size: 12px; color: #5a6a7a; margin-top: 4px; }
  footer { text-align: center; color: #8a98a8; font-size: 12px; padding: 24px; }
</style>
</head>
<body>
<header>
  <h1>📊 Intune Report</h1>
  <div class="meta"><strong>$OrgName</strong><br>Generated: $RunDate</div>
</header>
<nav>
"@

    # Nav links
    foreach ($Section in $ReportData.Keys) {
        $HTML += "<a href='#$Section'>$Section</a>`n"
    }
    $HTML += "</nav>`n<div class='container'>`n"

    # Summary cards
    $HTML += "<div class='summary-grid'>`n"
    foreach ($Section in $ReportData.Keys) {
        $Count = $ReportData[$Section].Count
        $HTML += "<div class='summary-card'><div class='number'>$Count</div><div class='label'>$Section Records</div></div>`n"
    }
    $HTML += "</div>`n"

    # Data tables per section
    foreach ($Section in $ReportData.Keys) {
        $Data = $ReportData[$Section]
        if (-not $Data -or $Data.Count -eq 0) { continue }

        $HTML += "<div class='section' id='$Section'>`n"
        $HTML += "<div class='section-header'><h2>$Section</h2><span class='badge'>$($Data.Count) records</span></div>`n"
        $HTML += "<table>`n<thead><tr>`n"

        $Properties = $Data[0].PSObject.Properties.Name
        foreach ($Prop in $Properties) {
            $HTML += "<th>$Prop</th>`n"
        }
        $HTML += "</tr></thead>`n<tbody>`n"

        foreach ($Row in $Data) {
            $HTML += "<tr>`n"
            foreach ($Prop in $Properties) {
                $Value = $Row.$Prop
                # Auto-pill compliance/patch status values
                $Display = switch -Regex ($Value) {
                    "^compliant$"    { "<span class='pill pill-green'>$Value</span>" }
                    "^noncompliant$" { "<span class='pill pill-red'>$Value</span>" }
                    "^unknown$"      { "<span class='pill pill-grey'>$Value</span>" }
                    "^inGracePeriod$"{ "<span class='pill pill-amber'>$Value</span>" }
                    default          { [System.Web.HttpUtility]::HtmlEncode("$Value") }
                }
                $HTML += "<td>$Display</td>`n"
            }
            $HTML += "</tr>`n"
        }

        $HTML += "</tbody></table>`n</div>`n"
    }

    $HTML += "</div>`n<footer>Intune Reporting Framework — $OrgName — $RunDate</footer>`n</body>`n</html>"

    $HTML | Out-File -FilePath $FilePath -Encoding UTF8
    Write-Host "HTML report saved: $FilePath" -ForegroundColor Green
    return $FilePath
}

# ── Excel Report ──────────────────────────────────────────────────────────────
function Export-ReportToExcel {
    param(
        [Parameter(ValueFromPipeline)] [hashtable]$ReportData,
        [string]$OutputPath,
        [string]$Timestamp
    )

    # Requires ImportExcel module: Install-Module ImportExcel
    if (-not (Get-Module -ListAvailable -Name ImportExcel)) {
        Write-Warning "ImportExcel module not found. Install with: Install-Module ImportExcel"
        Write-Warning "Falling back to CSV export."
        foreach ($Section in $ReportData.Keys) {
            $CsvPath = Join-Path $OutputPath "${Section}_$Timestamp.csv"
            $ReportData[$Section] | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
            Write-Host "CSV saved: $CsvPath"
        }
        return
    }

    $FilePath = Join-Path $OutputPath "IntuneReport_$Timestamp.xlsx"

    foreach ($Section in $ReportData.Keys) {
        $Data = $ReportData[$Section]
        if (-not $Data -or $Data.Count -eq 0) { continue }

        $ExcelParams = @{
            Path          = $FilePath
            WorksheetName = $Section
            TableName     = $Section
            TableStyle    = "Medium2"
            AutoSize      = $true
            Append        = $true
        }

        $Data | Export-Excel @ExcelParams
    }

    Write-Host "Excel report saved: $FilePath" -ForegroundColor Green
    return $FilePath
}

# ── Teams Alert ───────────────────────────────────────────────────────────────
function Send-TeamsAlert {
    param(
        [hashtable]$ReportData,
        $Config
    )

    $WebhookUrl = $Config.Alerts.TeamsWebhookUrl
    if (-not $WebhookUrl) { return }

    # Build summary facts
    $Facts = foreach ($Section in $ReportData.Keys) {
        @{
            name  = $Section
            value = "$($ReportData[$Section].Count) records"
        }
    }

    # Check compliance threshold
    $ComplianceSummary = ""
    if ($ReportData.ContainsKey("Compliance")) {
        $Total       = $ReportData["Compliance"].Count
        $Compliant   = ($ReportData["Compliance"] | Where-Object { $_.ComplianceState -eq "compliant" }).Count
        $PctCompliant = if ($Total -gt 0) { [Math]::Round(($Compliant / $Total) * 100, 1) } else { 0 }
        $Threshold   = $Config.Alerts.ComplianceThresholdPct

        $ComplianceSummary = "Compliance: **$PctCompliant%** ($Compliant/$Total devices)"
        if ($PctCompliant -lt $Threshold) {
            $ComplianceSummary += " ⚠️ Below threshold ($Threshold%)"
        }
    }

    $RunDate = Get-Date -Format "dd MMM yyyy HH:mm"

    $Payload = @{
        "@type"      = "MessageCard"
        "@context"   = "https://schema.org/extensions"
        summary      = "Intune Report — $($Config.Organisation.Name)"
        themeColor   = "0F6CBD"
        title        = "📊 Intune Report — $($Config.Organisation.Name)"
        text         = "Report generated at $RunDate.`n$ComplianceSummary"
        sections     = @(
            @{
                title = "Report Summary"
                facts = $Facts
            }
        )
    } | ConvertTo-Json -Depth 10

    try {
        Invoke-RestMethod -Method Post -Uri $WebhookUrl -Body $Payload -ContentType "application/json"
        Write-Host "Teams alert sent." -ForegroundColor Green
    }
    catch {
        Write-Warning "Failed to send Teams alert: $($_.Exception.Message)"
    }
}
