[CmdletBinding()]
param([switch]$LocalOnly)
. "$PSScriptRoot\Common.ps1"

foreach ($tool in @('az', 'azd', 'python')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Required tool missing: $tool. Install it explicitly and rerun." }
}
$null = Invoke-DemoCommand az @('bicep', 'version')
$e = Get-DemoEnvironment
$required = @('AZURE_SUBSCRIPTION_ID', 'AZURE_LOCATION', 'AZURE_RESOURCE_GROUP', 'OPERATOR_PUBLIC_IP',
    'OPERATOR_OBJECT_ID', 'OPERATOR_ROLE_ID', 'APIM_PUBLISHER_EMAIL', 'MODEL_NAME', 'MODEL_VERSION', 'MODEL_SKU', 'MODEL_CAPACITY')
foreach ($key in $required) { $null = Assert-DemoValue $e $key }
if ($e.AZURE_LOCATION -ne 'swedencentral') { throw 'This approved demo targets swedencentral. Region changes require an explicit design decision.' }
if ($e.AZURE_RESOURCE_GROUP -ne 'rg-foundry-apim-mcp-demo') { throw 'This demo must target its dedicated approved resource group.' }
$ip = $null
if (-not [System.Net.IPAddress]::TryParse($e.OPERATOR_PUBLIC_IP, [ref]$ip) -or
    $ip.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or
    $ip.ToString() -ne $e.OPERATOR_PUBLIC_IP) { throw 'OPERATOR_PUBLIC_IP must be a single canonical IPv4 address, not a CIDR or hostname.' }
$b = $ip.GetAddressBytes()
if ($b[0] -in @(0, 10, 127) -or $b[0] -ge 224 -or
    ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or
    ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 169 -and $b[1] -eq 254) -or
    ($b[0] -eq 100 -and $b[1] -ge 64 -and $b[1] -le 127) -or
    ($b[0] -eq 192 -and $b[1] -eq 0 -and $b[2] -eq 2) -or
    ($b[0] -eq 198 -and $b[1] -eq 51 -and $b[2] -eq 100) -or
    ($b[0] -eq 203 -and $b[1] -eq 0 -and $b[2] -eq 113)) { throw 'Supply the real public internet egress IPv4, not a private/reserved/example address.' }
foreach ($key in @('OPERATOR_OBJECT_ID', 'OPERATOR_ROLE_ID', 'AZURE_SUBSCRIPTION_ID')) {
    $null = [guid]::Parse($e[$key])
}
if ($e.MODEL_SKU -notin @('Standard', 'DataZoneStandard', 'GlobalStandard')) { throw 'Unsupported MODEL_SKU.' }
if ([int]$e.MODEL_CAPACITY -lt 1) { throw 'MODEL_CAPACITY must be positive.' }
$null = [System.Net.Mail.MailAddress]::new($e.APIM_PUBLISHER_EMAIL)
if ((Get-DemoDeploymentMode $e) -eq 'servicePrincipal') {
    foreach ($key in @('DEPLOYER_CLIENT_ID', 'AZURE_TENANT_ID')) {
        $null = [guid]::Parse((Assert-DemoValue $e $key))
    }
}
if ($LocalOnly) { Write-Host 'Local configuration checks passed. Azure readiness has NOT been verified.'; return }

if (($e['COST_APPROVED'] -ne 'true') -or ($e['ALLOW_TENANT_IDENTITY_CHANGES'] -ne 'true')) {
    throw 'Provisioning is blocked. Review cost/permissions, then explicitly set COST_APPROVED=true and ALLOW_TENANT_IDENTITY_CHANGES=true in this azd environment.'
}
if ($e['REGION_SUPPORT_REVIEWED'] -ne 'true') {
    throw 'Investigate the documented capability-host regional risk, then record REGION_SUPPORT_REVIEWED=true. Model quota alone does not establish private Agent Service support.'
}
$subscription = $e.AZURE_SUBSCRIPTION_ID
$exists = Invoke-DemoAzJson @('group', 'exists', '--name', $e.AZURE_RESOURCE_GROUP, '--subscription', $subscription)
if ($exists) {
    $group = Invoke-DemoAzJson @('group', 'show', '--name', $e.AZURE_RESOURCE_GROUP, '--subscription', $subscription)
    if (-not $group.tags -or $group.tags['azd-env-name'] -ne $e.AZURE_ENV_NAME) {
        throw 'The target resource group already exists and is not owned by this azd environment.'
    }
}
Assert-DemoDeploymentIdentity $e
foreach ($provider in @('Microsoft.ApiManagement', 'Microsoft.CognitiveServices', 'Microsoft.Network', 'Microsoft.Storage', 'Microsoft.DocumentDB', 'Microsoft.Search', 'Microsoft.Insights', 'Microsoft.OperationalInsights', 'Microsoft.App')) {
    $p = Invoke-DemoAzJson @('provider', 'show', '--namespace', $provider, '--subscription', $subscription)
    if ($p.registrationState -ne 'Registered') { throw "$provider is not registered. Request explicit provider registration; this preflight will not mutate the subscription." }
}
$models = Invoke-DemoAzJson @('cognitiveservices', 'model', 'list', '--location', $e.AZURE_LOCATION, '--subscription', $subscription)
$quota = Invoke-DemoAzJson @('cognitiveservices', 'usage', 'list', '--location', $e.AZURE_LOCATION, '--subscription', $subscription)
$null = Assert-DemoModelCapacity -Models $models -Usages $quota -Name $e.MODEL_NAME `
    -Version $e.MODEL_VERSION -Sku $e.MODEL_SKU -Capacity ([int]$e.MODEL_CAPACITY)
Write-Host 'Preflight passed. Regional runtime support still requires successful provisioning and live acceptance tests.'
