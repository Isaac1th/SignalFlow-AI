param(
    [string]$BaseUrl = "http://localhost:5678/webhook/lead-intake",
    [string]$PayloadFile = "sample-data/valid-lead.json",
    [string]$WebhookSecret = "",
    [switch]$Verbose
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

if (-not $WebhookSecret) {
    $envFile = Join-Path $projectRoot ".env"
    if (Test-Path $envFile) {
        Get-Content $envFile | ForEach-Object {
            if ($_ -match '^\s*WEBHOOK_SECRET\s*=\s*(.+)\s*$') {
                $WebhookSecret = $Matches[1].Trim('"')
            }
        }
    }
}

if (-not $WebhookSecret) {
    Write-Error "WEBHOOK_SECRET not set. Pass -WebhookSecret or define it in .env"
}

$payloadPath = Join-Path $projectRoot $PayloadFile
if (-not (Test-Path $payloadPath)) {
    Write-Error "Payload file not found: $payloadPath"
}

$body = Get-Content $payloadPath -Raw

$headers = @{
    "Content-Type"     = "application/json"
    "X-Webhook-Secret" = $WebhookSecret
}

Write-Host "POST $BaseUrl"
Write-Host "Payload: $PayloadFile"

try {
    $response = Invoke-WebRequest -Uri $BaseUrl -Method POST -Headers $headers -Body $body -UseBasicParsing
    Write-Host "Status: $($response.StatusCode)"
    Write-Host $response.Content
}
catch {
    if ($_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        $errorBody = $reader.ReadToEnd()
        Write-Host "Status: $($_.Exception.Response.StatusCode.value__)"
        Write-Host $errorBody
    }
    else {
        throw
    }
}

if ($Verbose) {
    Write-Host "`nTip: inspect execution details in n8n -> Executions"
}
