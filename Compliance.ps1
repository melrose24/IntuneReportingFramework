# =============================================================================
# Modules\Reports\Compliance.ps1
# Device compliance status with policy breakdown
# =============================================================================

function Get-ComplianceReport {
    param(
        [Parameter(Mandatory)] [string]$Token,
        $Config
    )

    Write-Verbose "Fetching compliance data..."

    # ── Device-level compliance ───────────────────────────────────────────────
    $DeviceUri = Build-GraphUri `
        -Endpoint "/deviceManagement/managedDevices" `
        -Select @("id","deviceName","userDisplayName","userPrincipalName","operatingSystem","osVersion","complianceState","lastSyncDateTime") `
        -ApiVersion "v1.0"

    $Devices = Get-GraphPagedResults -Token $Token -Uri $DeviceUri

    # ── Policy-level compliance per device ────────────────────────────────────
    # Graph: /deviceManagement/managedDevices/{id}/deviceCompliancePolicyStates
    # We only fetch this for non-compliant devices to avoid hammering the API
    $NonCompliantIds = ($Devices | Where-Object { $_.complianceState -ne "compliant" }).id

    $PolicyStates = @{}
    foreach ($DeviceId in $NonCompliantIds) {
        $PolicyUri = Build-GraphUri -Endpoint "/deviceManagement/managedDevices/$DeviceId/deviceCompliancePolicyStates"
        $States    = Get-GraphPagedResults -Token $Token -Uri $PolicyUri
        if ($States) {
            $PolicyStates[$DeviceId] = $States | Where-Object { $_.state -ne "compliant" } |
                ForEach-Object { $_.displayName } | Join-String -Separator "; "
        }
    }

    # ── Build report rows ─────────────────────────────────────────────────────
    $Report = foreach ($Device in $Devices) {
        $LastSync = if ($Device.lastSyncDateTime) { ([datetime]$Device.lastSyncDateTime).ToString("yyyy-MM-dd HH:mm") } else { "Never" }
        $FailingPolicies = if ($PolicyStates.ContainsKey($Device.id)) { $PolicyStates[$Device.id] } else { "" }

        [PSCustomObject]@{
            DeviceName       = $Device.deviceName
            User             = $Device.userDisplayName
            UPN              = $Device.userPrincipalName
            OS               = $Device.operatingSystem
            OSVersion        = $Device.osVersion
            ComplianceState  = $Device.complianceState
            FailingPolicies  = $FailingPolicies
            LastSync         = $LastSync
        }
    }

    # ── Summary stats to verbose output ──────────────────────────────────────
    $Total        = $Report.Count
    $Compliant    = ($Report | Where-Object ComplianceState -eq "compliant").Count
    $NonCompliant = ($Report | Where-Object ComplianceState -eq "noncompliant").Count
    $Unknown      = ($Report | Where-Object ComplianceState -eq "unknown").Count
    $Grace        = ($Report | Where-Object ComplianceState -eq "inGracePeriod").Count
    $PctCompliant = if ($Total -gt 0) { [Math]::Round(($Compliant / $Total) * 100, 1) } else { 0 }

    Write-Host "  Compliance Summary: $Compliant/$Total compliant ($PctCompliant%) | NonCompliant: $NonCompliant | GracePeriod: $Grace | Unknown: $Unknown" -ForegroundColor $(
        if ($PctCompliant -ge $Config.Alerts.ComplianceThresholdPct) { "Green" } else { "Yellow" }
    )

    return $Report
}
