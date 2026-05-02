# =============================================================================
# Modules\Auth.ps1
# Handles Microsoft Graph API authentication (Client Credentials flow)
# =============================================================================

function Get-GraphToken {
    <#
    .SYNOPSIS
        Acquires a Bearer token from Azure AD using client credentials.
    .OUTPUTS
        String - the raw access token
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$TenantId,
        [Parameter(Mandatory)] [string]$ClientId,
        [Parameter(Mandatory)] [string]$ClientSecret
    )

    $TokenUrl = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token"

    $Body = @{
        grant_type    = "client_credentials"
        client_id     = $ClientId
        client_secret = $ClientSecret
        scope         = "https://graph.microsoft.com/.default"
    }

    try {
        $Response = Invoke-RestMethod -Method Post -Uri $TokenUrl -Body $Body -ContentType "application/x-www-form-urlencoded"
        return $Response.access_token
    }
    catch {
        Write-Error "Failed to acquire Graph token. Check your TenantId, ClientId, and ClientSecret.`n$($_.Exception.Message)"
    }
}

function Test-TokenExpiry {
    <#
    .SYNOPSIS
        Decodes the JWT token and checks if it expires within the next 5 minutes.
    .OUTPUTS
        Boolean
    #>
    param([string]$Token)

    try {
        $Parts   = $Token.Split(".")
        $Payload = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($Parts[1].PadRight(($Parts[1].Length + 3) -band -bnot 3, "="))))
        $Claims  = $Payload | ConvertFrom-Json
        $Expiry  = [DateTimeOffset]::FromUnixTimeSeconds($Claims.exp).LocalDateTime
        return ($Expiry -lt (Get-Date).AddMinutes(5))
    }
    catch {
        return $true  # Assume expired if we can't parse
    }
}
