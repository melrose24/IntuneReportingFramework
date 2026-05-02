# =============================================================================
# Modules\Reports\Devices.ps1
# Pulls all managed devices from Intune with key hardware/OS fields
# =============================================================================

function Get-DevicesReport {
    param(
        [Parameter(Mandatory)] [string]$Token,
        $Config
    )

    Write-Verbose "Fetching managed devices..."

    $SelectFields = @(
        "id", "deviceName", "managedDeviceOwnerType", "operatingSystem",
        "osVersion", "complianceState", "lastSyncDateTime",
        "enrolledDateTime", "userDisplayName", "userPrincipalName",
        "model", "manufacturer", "serialNumber", "totalStorageSpaceInBytes",
        "freeStorageSpaceInBytes", "imei", "managementState",
        "deviceEnrollmentType", "azureADDeviceId", "deviceType",
        "joinType", "autopilotEnrolled"
    )

    $Uri = Build-GraphUri -Endpoint "/deviceManagement/managedDevices" `
                          -Select $SelectFields `
                          -ApiVersion "v1.0"

    $RawDevices = Get-GraphPagedResults -Token $Token -Uri $Uri

    # Apply exclusion filter from config
    if ($Config.Filters.ExcludeDeviceNames.Count -gt 0) {
        $RawDevices = $RawDevices | Where-Object { $_.deviceName -notin $Config.Filters.ExcludeDeviceNames }
    }
    if ($Config.Filters.IncludeOnlyOS.Count -gt 0) {
        $RawDevices = $RawDevices | Where-Object { $_.operatingSystem -in $Config.Filters.IncludeOnlyOS }
    }

    # Transform to clean report objects
    $Devices = foreach ($Device in $RawDevices) {
        $TotalGB = if ($Device.totalStorageSpaceInBytes) {
            [Math]::Round($Device.totalStorageSpaceInBytes / 1GB, 1)
        } else { "N/A" }

        $FreeGB = if ($Device.freeStorageSpaceInBytes) {
            [Math]::Round($Device.freeStorageSpaceInBytes / 1GB, 1)
        } else { "N/A" }

        $LastSync = if ($Device.lastSyncDateTime) {
            [datetime]$Device.lastSyncDateTime
        } else { $null }

        $DaysSinceSync = if ($LastSync) {
            [Math]::Round(((Get-Date) - $LastSync).TotalDays, 0)
        } else { "Unknown" }

        [PSCustomObject]@{
            DeviceName       = $Device.deviceName
            User             = $Device.userDisplayName
            UPN              = $Device.userPrincipalName
            OS               = $Device.operatingSystem
            OSVersion        = $Device.osVersion
            ComplianceState  = $Device.complianceState
            Manufacturer     = $Device.manufacturer
            Model            = $Device.model
            SerialNumber     = $Device.serialNumber
            StorageTotalGB   = $TotalGB
            StorageFreeGB    = $FreeGB
            LastSyncDate     = if ($LastSync) { $LastSync.ToString("yyyy-MM-dd HH:mm") } else { "Never" }
            DaysSinceSync    = $DaysSinceSync
            EnrolledDate     = if ($Device.enrolledDateTime) { ([datetime]$Device.enrolledDateTime).ToString("yyyy-MM-dd") } else { "" }
            DeviceType       = $Device.deviceType
            JoinType         = $Device.joinType
            ManagementState  = $Device.managementState
            AutopilotEnrolled = $Device.autopilotEnrolled
            IntuneDeviceId   = $Device.id
            AzureADDeviceId  = $Device.azureADDeviceId
        }
    }

    return $Devices
}
