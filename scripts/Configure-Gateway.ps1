[CmdletBinding()]
param(
    [switch]$Apply,
    [ValidateSet('microsoft_docs_search', 'microsoft_docs_search,microsoft_docs_fetch')]
    [string]$AllowedTools = 'microsoft_docs_search',
    [ValidateRange(1,60)][int]$McpRateLimit = 20
)
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
$mapping = @{
    apimName = 'APIM_NAME'; accountName = 'FOUNDRY_ACCOUNT_NAME'; projectName = 'FOUNDRY_PROJECT_NAME'
    projectPrincipalId = 'FOUNDRY_PROJECT_PRINCIPAL_ID'; operatorObjectId = 'OPERATOR_OBJECT_ID'
    operatorPublicIp = 'OPERATOR_PUBLIC_IP'; gatewayApplicationId = 'GATEWAY_APPLICATION_ID'
    gatewayResourceUri = 'GATEWAY_RESOURCE_URI'
}
$parameters = @{}
foreach ($key in $mapping.Keys) { $parameters[$key] = @{ value = Assert-DemoValue $e $mapping[$key] } }
$parameters.allowedTools = @{ value = $AllowedTools }
$parameters.mcpRateLimit = @{ value = $McpRateLimit }
$local = Join-Path $script:ProjectRoot '.local'
$null = New-Item -ItemType Directory -Force $local
$path = Join-Path $local 'gateway.parameters.json'
@{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'; contentVersion = '1.0.0.0'; parameters = $parameters } |
    ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $path
$verb = if ($Apply) { 'create' } else { 'what-if' }
$arguments = @('deployment', 'group', $verb, '--name', 'gateway-configuration',
    '--subscription', $e.AZURE_SUBSCRIPTION_ID, '--resource-group', $e.AZURE_RESOURCE_GROUP,
    '--template-file', (Join-Path $script:ProjectRoot 'infra\gateway.bicep'), '--parameters', "@$path")
if (-not $Apply) { Write-Host (Invoke-DemoCommand az $arguments); return }
if ($e['COST_APPROVED'] -ne 'true') { throw 'Deployment/configuration approval is not recorded.' }
Assert-DemoDeploymentIdentity $e
$deployment = Invoke-DemoAzJson $arguments
# Azure CLI can camel-case ARM output names; preserve case-insensitive lookup locally.
$outputs = @{}
foreach ($name in $deployment.properties.outputs.Keys) {
    if ($outputs.ContainsKey($name)) { throw "Ambiguous deployment output name: $name" }
    $outputs[$name] = $deployment.properties.outputs[$name]
}
foreach ($key in @('MCP_SERVER_URL', 'MCP_CONNECTION_ID')) {
    if (-not $outputs.ContainsKey($key) -or
        -not $outputs[$key].ContainsKey('value') -or
        [string]::IsNullOrWhiteSpace([string]$outputs[$key]['value'])) {
        throw "Missing or empty deployment output: $key"
    }
    Set-DemoValue $key ([string]$outputs[$key]['value'])
}
Set-DemoValue 'ALLOWED_TOOLS' $AllowedTools
Set-DemoValue 'MCP_RATE_LIMIT' ([string]$McpRateLimit)
Write-Host 'Gateway configuration applied. Runtime behavior must be verified by the notebooks.'
