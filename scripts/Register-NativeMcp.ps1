[CmdletBinding()]
param([switch]$Apply)
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
Assert-DemoDeploymentIdentity $e
$local = Join-Path $script:ProjectRoot '.local'
$publicPath = Join-Path $local 'public-foundry.json'
$public = Get-Content -LiteralPath $publicPath -Raw | ConvertFrom-Json -AsHashtable
foreach ($key in @('AZURE_SUBSCRIPTION_ID', 'AZURE_TENANT_ID', 'AZURE_RESOURCE_GROUP', 'APIM_NAME')) {
    if ($public[$key] -ne $e[$key]) { throw "Public context differs from deployment context: $key" }
}
if ($public.DEMO_READY -ne 'true') { throw 'The working public demo must be configured first.' }
$base = "https://management.azure.com/subscriptions/$($e.AZURE_SUBSCRIPTION_ID)/resourceGroups/$($e.AZURE_RESOURCE_GROUP)/providers/Microsoft.ApiManagement/service/$($public.APIM_NAME)"
function Read-NativeArm([string]$Url) {
    Invoke-DemoAzJson @('rest', '--method', 'GET', '--url', $Url, '--headers', 'Accept=application/json')
}
$apis = Read-NativeArm "$base/apis?api-version=2024-06-01-preview"
$existing = @($apis.value | Where-Object { $_.name -eq 'learn-mcp-native' })
if ($existing.Count -gt 0 -and $existing[0].properties.description -ne 'Isolated notebook 04 native MCP experiment') {
    throw 'The native API name is already in use by another configuration.'
}
$parameters = @{
    apimName = @{ value = $public.APIM_NAME }
    accountName = @{ value = $public.FOUNDRY_ACCOUNT_NAME }
    projectName = @{ value = $public.FOUNDRY_PROJECT_NAME }
    gatewayResourceUri = @{ value = $public.GATEWAY_RESOURCE_URI }
}
$parameterPath = Join-Path $local 'native-mcp.parameters.json'
@{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
    contentVersion = '1.0.0.0'; parameters = $parameters } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $parameterPath
$verb = if ($Apply) { 'create' } else { 'validate' }
$arguments = @('deployment', 'group', $verb, '--name', 'native-mcp-notebook04',
    '--subscription', $e.AZURE_SUBSCRIPTION_ID, '--resource-group', $e.AZURE_RESOURCE_GROUP,
    '--template-file', (Join-Path $script:ProjectRoot 'infra\native-mcp.bicep'),
    '--parameters', "@$parameterPath")
if (-not $Apply) {
    $result = Invoke-DemoAzJson $arguments
    Write-Host "Native MCP provider validation: $($result.properties.provisioningState)"
    return
}
$contextPath = Join-Path $local 'native-mcp.json'
if (Test-Path -LiteralPath $contextPath) {
    $old = Get-Content -LiteralPath $contextPath -Raw | ConvertFrom-Json -AsHashtable
    $old['DEMO_READY'] = 'false'
    $old | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $contextPath
}
$publicHash = (Get-FileHash -LiteralPath $publicPath).Hash
$protected = @('policies/policy', 'apis/learn-mcp/policies/policy',
    'apis/learn-mcp-public/policies/policy', 'policyFragments/public-workload-authentication')
$before = @{}
foreach ($path in $protected) {
    $object = Read-NativeArm "$base/$($path)?api-version=2024-05-01"
    $before[$path] = $object.properties.value
}
$deployment = Invoke-DemoAzJson $arguments
if ($deployment.properties.provisioningState -ne 'Succeeded') { throw 'Native MCP deployment failed.' }
foreach ($path in $protected) {
    $object = Read-NativeArm "$base/$($path)?api-version=2024-05-01"
    if ($object.properties.value -cne $before[$path]) { throw "Protected existing policy changed: $path" }
}
if ((Get-FileHash -LiteralPath $publicPath).Hash -ne $publicHash) { throw 'Existing public context changed.' }
$api = Read-NativeArm "$base/apis/learn-mcp-native?api-version=2025-09-01-preview"
$properties = $api.properties
if ($properties['type'] -ne 'mcp' -and $properties['apiType'] -ne 'mcp') {
    throw 'ARM did not confirm a native MCP API type. Do not claim native registration.'
}
if ($properties.backendId -ne 'learn-native-backend') { throw 'Unexpected native MCP backend.' }
$transportReturned = $properties.mcpProperties.ContainsKey('transportType')
if ($transportReturned -and $properties.mcpProperties.transportType -ne 'streamable') {
    throw 'Unexpected native MCP transport.'
}
if (-not $transportReturned) {
    Write-Warning 'ARM confirms native type/backend but omits transportType. Streamable HTTP must be verified by the notebook handshake, not this metadata read.'
}
$outputs = @{}
foreach ($name in $deployment.properties.outputs.Keys) { $outputs[$name] = $deployment.properties.outputs[$name] }
$native = @{}
foreach ($key in $public.Keys) { $native[$key] = $public[$key] }
$native['MCP_SERVER_URL'] = $outputs.mcpServerUrl.value
$native['MCP_CONNECTION_ID'] = $outputs.mcpConnectionId.value
$native['GATEWAY_API_ID'] = 'learn-mcp-native'
$native['NATIVE_API_ARM_ID'] = $api.id
$native['NATIVE_API_TYPE'] = 'mcp'
$native['NATIVE_TRANSPORT'] = 'streamable'
$native['NATIVE_TRANSPORT_ARM_VERIFIED'] = if ($transportReturned) { 'true' } else { 'false' }
$native['DEMO_READY'] = 'true'
$native | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $contextPath
Write-Host "Registered native MCP API: $($api.name), configured transport=streamable, transport returned by ARM=$transportReturned"
Write-Host "Endpoint: $($native.MCP_SERVER_URL)"
Write-Host 'Original route policies and public notebook context verified unchanged. Notebook 04 must test the new endpoint.'
