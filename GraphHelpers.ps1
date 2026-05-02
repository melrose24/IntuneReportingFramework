# =============================================================================
# Modules\GraphHelpers.ps1
# Reusable Graph API helper functions with pagination and retry support
# =============================================================================

function Invoke-GraphRequest {
    <#
    .SYNOPSIS
        Makes a GET request to Microsoft Graph, handling throttling and errors.
    .OUTPUTS
        PSObject — the parsed JSON response body
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Token,
        [Parameter(Mandatory)] [string]$Uri,
        [int]$MaxRetries = 5
    )

    $Headers = @{
        Authorization  = "Bearer $Token"
        "Content-Type" = "application/json"
    }

    $Attempt = 0
    while ($Attempt -le $MaxRetries) {
        try {
            $Response = Invoke-RestMethod -Method Get -Uri $Uri -Headers $Headers
            return $Response
        }
        catch {
            $StatusCode = $_.Exception.Response.StatusCode.value__

            if ($StatusCode -eq 429) {
                # Throttled — respect Retry-After header
                $RetryAfter = $_.Exception.Response.Headers["Retry-After"]
                $WaitSeconds = if ($RetryAfter) { [int]$RetryAfter } else { [Math]::Pow(2, $Attempt) }
                Write-Warning "Graph API throttled. Retrying in $WaitSeconds seconds... (attempt $($Attempt+1)/$MaxRetries)"
                Start-Sleep -Seconds $WaitSeconds
            }
            elseif ($StatusCode -in @(500, 502, 503, 504)) {
                $WaitSeconds = [Math]::Pow(2, $Attempt)
                Write-Warning "Graph API server error ($StatusCode). Retrying in $WaitSeconds seconds..."
                Start-Sleep -Seconds $WaitSeconds
            }
            else {
                Write-Error "Graph API request failed: $Uri`nStatus: $StatusCode`n$($_.Exception.Message)"
                return $null
            }
        }
        $Attempt++
    }

    Write-Error "Graph API request failed after $MaxRetries retries: $Uri"
    return $null
}

function Get-GraphPagedResults {
    <#
    .SYNOPSIS
        Retrieves all pages of a paginated Graph API response.
        Handles @odata.nextLink automatically.
    .OUTPUTS
        Array of all result items across all pages
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$Token,
        [Parameter(Mandatory)] [string]$Uri
    )

    $AllResults = [System.Collections.Generic.List[PSObject]]::new()
    $NextUri = $Uri

    do {
        $Response = Invoke-GraphRequest -Token $Token -Uri $NextUri

        if ($null -eq $Response) { break }

        if ($Response.value) {
            $AllResults.AddRange($Response.value)
        }

        $NextUri = $Response.'@odata.nextLink'

        if ($NextUri) {
            Write-Verbose "Fetching next page... ($($AllResults.Count) records so far)"
        }

    } while ($NextUri)

    return $AllResults.ToArray()
}

function Build-GraphUri {
    <#
    .SYNOPSIS
        Helper to construct Graph API URIs cleanly with optional filter/select/expand.
    #>
    param(
        [Parameter(Mandatory)] [string]$Endpoint,
        [string]$Filter,
        [string[]]$Select,
        [string]$Expand,
        [int]$Top,
        [string]$ApiVersion = "v1.0"
    )

    $Base = "https://graph.microsoft.com/$ApiVersion$Endpoint"
    $Params = @()

    if ($Filter)  { $Params += "`$filter=$([Uri]::EscapeDataString($Filter))" }
    if ($Select)  { $Params += "`$select=$($Select -join ',')" }
    if ($Expand)  { $Params += "`$expand=$Expand" }
    if ($Top)     { $Params += "`$top=$Top" }

    if ($Params.Count -gt 0) {
        return "$Base`?$($Params -join '&')"
    }
    return $Base
}
