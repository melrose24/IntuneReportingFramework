# =============================================================================
# Modules\Reports\Apps.ps1
# Installed app inventory and detected app usage per device
# =============================================================================

function Get-AppsReport {
    param(
        [Parameter(Mandatory)] [string]$Token,
        $Config
    )

    Write-Verbose "Fetching application data..."

    # ── All detected apps across all managed devices ───────────────────────────
    # This gives you a unique list of apps Intune has discovered
    $DetectedUri = Build-GraphUri `
        -Endpoint "/deviceManagement/detectedApps" `
        -Select @("id","displayName","version","sizeInByte","deviceCount","platform") `
        -ApiVersion "v1.0"

    $DetectedApps = Get-GraphPagedResults -Token $Token -Uri $DetectedUri

    # ── Managed apps deployed via Intune ─────────────────────────────────────
    $ManagedAppsUri = Build-GraphUri `
        -Endpoint "/deviceAppManagement/mobileApps" `
        -Select @("id","displayName","publisher","appAvailability","publishingState","lastModifiedDateTime") `
        -ApiVersion "v1.0"

    $ManagedApps = Get-GraphPagedResults -Token $Token -Uri $ManagedAppsUri

    # ── Combine into report ───────────────────────────────────────────────────
    $DetectedReport = foreach ($App in $DetectedApps) {
        $SizeMB = if ($App.sizeInByte) { [Math]::Round($App.sizeInByte / 1MB, 1) } else { "N/A" }

        [PSCustomObject]@{
            Source       = "Detected"
            AppName      = $App.displayName
            Version      = $App.version
            Platform     = $App.platform
            DeviceCount  = $App.deviceCount
            SizeMB       = $SizeMB
            Publisher    = ""
            DeployState  = ""
        }
    }

    $ManagedReport = foreach ($App in $ManagedApps) {
        [PSCustomObject]@{
            Source       = "Managed"
            AppName      = $App.displayName
            Version      = ""
            Platform     = ""
            DeviceCount  = ""
            SizeMB       = ""
            Publisher    = $App.publisher
            DeployState  = $App.publishingState
        }
    }

    $Report = @($DetectedReport) + @($ManagedReport)

    # ── License waste candidates ───────────────────────────────────────────────
    # Apps with 0 detected installations but still deployed
    $ZeroUsage = $DetectedReport | Where-Object { [int]$_.DeviceCount -eq 0 }
    if ($ZeroUsage.Count -gt 0) {
        Write-Host "  ⚠️  $($ZeroUsage.Count) apps detected with 0 device installations (license waste candidates)" -ForegroundColor Yellow
    }

    return $Report
}
