# =============================================================================
# Modules\Reports\Policies.ps1
# Pulls all device configuration policies and exports for backup/review
# =============================================================================

function Get-PoliciesReport {
    param(
        [Parameter(Mandatory)] [string]$Token,
        $Config
    )

    Write-Verbose "Fetching configuration policies..."

    # ── Device Configuration Profiles ─────────────────────────────────────────
    $ConfigUri = Build-GraphUri `
        -Endpoint "/deviceManagement/deviceConfigurations" `
        -Select @("id","displayName","description","lastModifiedDateTime","createdDateTime","version") `
        -ApiVersion "v1.0"

    $ConfigProfiles = Get-GraphPagedResults -Token $Token -Uri $ConfigUri

    # ── Compliance Policies ────────────────────────────────────────────────────
    $ComplianceUri = Build-GraphUri `
        -Endpoint "/deviceManagement/deviceCompliancePolicies" `
        -Select @("id","displayName","description","lastModifiedDateTime","createdDateTime","version") `
        -ApiVersion "v1.0"

    $CompliancePolicies = Get-GraphPagedResults -Token $Token -Uri $ComplianceUri

    # ── Settings Catalog Policies (newer format) ───────────────────────────────
    $CatalogUri = Build-GraphUri `
        -Endpoint "/deviceManagement/configurationPolicies" `
        -Select @("id","name","description","lastModifiedDateTime","createdDateTime","settingCount","platforms","technologies") `
        -ApiVersion "v1.0"

    $CatalogPolicies = Get-GraphPagedResults -Token $Token -Uri $CatalogUri

    # ── Combine into report ────────────────────────────────────────────────────
    $Report = @()

    $Report += foreach ($Policy in $ConfigProfiles) {
        [PSCustomObject]@{
            PolicyType    = "DeviceConfiguration"
            PolicyName    = $Policy.displayName
            Description   = $Policy.description
            LastModified  = if ($Policy.lastModifiedDateTime) { ([datetime]$Policy.lastModifiedDateTime).ToString("yyyy-MM-dd HH:mm") } else { "" }
            CreatedDate   = if ($Policy.createdDateTime) { ([datetime]$Policy.createdDateTime).ToString("yyyy-MM-dd") } else { "" }
            Version       = $Policy.version
            PolicyId      = $Policy.id
        }
    }

    $Report += foreach ($Policy in $CompliancePolicies) {
        [PSCustomObject]@{
            PolicyType    = "Compliance"
            PolicyName    = $Policy.displayName
            Description   = $Policy.description
            LastModified  = if ($Policy.lastModifiedDateTime) { ([datetime]$Policy.lastModifiedDateTime).ToString("yyyy-MM-dd HH:mm") } else { "" }
            CreatedDate   = if ($Policy.createdDateTime) { ([datetime]$Policy.createdDateTime).ToString("yyyy-MM-dd") } else { "" }
            Version       = $Policy.version
            PolicyId      = $Policy.id
        }
    }

    $Report += foreach ($Policy in $CatalogPolicies) {
        [PSCustomObject]@{
            PolicyType    = "SettingsCatalog"
            PolicyName    = $Policy.name
            Description   = $Policy.description
            LastModified  = if ($Policy.lastModifiedDateTime) { ([datetime]$Policy.lastModifiedDateTime).ToString("yyyy-MM-dd HH:mm") } else { "" }
            CreatedDate   = if ($Policy.createdDateTime) { ([datetime]$Policy.createdDateTime).ToString("yyyy-MM-dd") } else { "" }
            Version       = "$($Policy.settingCount) settings"
            PolicyId      = $Policy.id
        }
    }

    # ── Optional: Backup all policies as JSON ─────────────────────────────────
    $BackupPath = ".\PolicyBackups\$(Get-Date -Format 'yyyyMMdd')"
    if (-not (Test-Path $BackupPath)) {
        New-Item -ItemType Directory -Path $BackupPath | Out-Null
    }

    # Backup config profiles
    foreach ($Policy in $ConfigProfiles) {
        $FullUri  = Build-GraphUri -Endpoint "/deviceManagement/deviceConfigurations/$($Policy.id)"
        $FullData = Invoke-GraphRequest -Token $Token -Uri $FullUri
        $SafeName = $Policy.displayName -replace '[\\/:*?"<>|]', '_'
        $FullData | ConvertTo-Json -Depth 20 | Out-File "$BackupPath\Config_$SafeName.json" -Encoding UTF8
    }

    Write-Host "  Policy backups saved to: $BackupPath" -ForegroundColor Green
    Write-Host "  Policies found: Config=$($ConfigProfiles.Count) | Compliance=$($CompliancePolicies.Count) | Catalog=$($CatalogPolicies.Count)"

    return $Report
}
