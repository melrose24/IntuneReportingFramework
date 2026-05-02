# =============================================================================
# Modules\Reports\Patches.ps1
# OS patch status and Windows Update ring reporting
# =============================================================================

function Get-PatchesReport {
    param(
        [Parameter(Mandatory)] [string]$Token,
        $Config
    )

    Write-Verbose "Fetching patch/OS update data..."

    # ── Pull device OS versions (basis for patch assessment) ─────────────────
    $DeviceUri = Build-GraphUri `
        -Endpoint "/deviceManagement/managedDevices" `
        -Select @("id","deviceName","userDisplayName","operatingSystem","osVersion","lastSyncDateTime","complianceState") `
        -ApiVersion "v1.0"

    $Devices = Get-GraphPagedResults -Token $Token -Uri $DeviceUri

    # ── Pull Windows Update for Business rings ────────────────────────────────
    $UpdateRingUri  = Build-GraphUri -Endpoint "/deviceManagement/deviceConfigurations" -ApiVersion "v1.0"
    $AllPolicies    = Get-GraphPagedResults -Token $Token -Uri $UpdateRingUri
    $UpdateRings    = $AllPolicies | Where-Object { $_.'@odata.type' -like "*windowsUpdateForBusiness*" }

    # ── Pull Windows Quality Update policies ──────────────────────────────────
    $QualityUri    = Build-GraphUri -Endpoint "/deviceManagement/windowsQualityUpdateProfiles" -ApiVersion "beta"
    $QualityProfiles = Get-GraphPagedResults -Token $Token -Uri $QualityUri

    # ── Known latest Windows 11 & 10 versions (update periodically) ──────────
    # These are reference points — you can pull from Windows Update API or maintain manually
    $LatestOS = @{
        "Windows" = @{
            "11" = "10.0.22631"   # Win 11 23H2 — update as new versions release
            "10" = "10.0.19045"   # Win 10 22H2
        }
    }

    # ── Build report rows ─────────────────────────────────────────────────────
    $Report = foreach ($Device in $Devices) {
        $OSVersion  = $Device.osVersion
        $OS         = $Device.operatingSystem
        $LastSync   = if ($Device.lastSyncDateTime) { [datetime]$Device.lastSyncDateTime } else { $null }
        $DaysSince  = if ($LastSync) { [Math]::Round(((Get-Date) - $LastSync).TotalDays, 0) } else { 999 }

        # Basic Windows version parsing
        $WinMajor = ""
        $PatchStatus = "Unknown"
        if ($OS -eq "Windows" -and $OSVersion) {
            if ($OSVersion -like "10.0.226*") { $WinMajor = "11" }
            elseif ($OSVersion -like "10.0.190*") { $WinMajor = "10" }

            if ($WinMajor -and $LatestOS.Windows.ContainsKey($WinMajor)) {
                $LatestBuild = [Version]$LatestOS.Windows[$WinMajor]
                $CurrentBuild = try { [Version]$OSVersion } catch { $null }

                if ($CurrentBuild) {
                    if ($CurrentBuild -ge $LatestBuild) {
                        $PatchStatus = "UpToDate"
                    } elseif ($CurrentBuild.Build -ge ($LatestBuild.Build - 1000)) {
                        $PatchStatus = "BehindMinor"
                    } else {
                        $PatchStatus = "OutOfDate"
                    }
                }
            }
        } elseif ($OS -eq "macOS") {
            $PatchStatus = "CheckManually"  # macOS patch logic requires separate endpoint
        }

        $StaleSync = $DaysSince -gt $Config.Alerts.PatchThresholdDays

        [PSCustomObject]@{
            DeviceName    = $Device.deviceName
            User          = $Device.userDisplayName
            OS            = $OS
            OSVersion     = $OSVersion
            WindowsVersion = $WinMajor
            PatchStatus   = $PatchStatus
            LastSyncDate  = if ($LastSync) { $LastSync.ToString("yyyy-MM-dd") } else { "Never" }
            DaysSinceSync = $DaysSince
            SyncStale     = $StaleSync
        }
    }

    # ── Patch ring summary ─────────────────────────────────────────────────────
    Write-Verbose "Found $($UpdateRings.Count) Windows Update rings."

    $PatchSummary = $Report | Group-Object PatchStatus | ForEach-Object {
        "$($_.Name): $($_.Count)"
    }
    Write-Host "  Patch Status: $($PatchSummary -join ' | ')" -ForegroundColor Yellow

    return $Report
}
