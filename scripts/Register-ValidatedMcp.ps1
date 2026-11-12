[CmdletBinding()]
param([switch]$Apply)
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
Assert-DemoDeploymentIdentity $e
$local = Join-Path $script:ProjectRoot '.local'
$sourcePath = Join-Path $local 'native-mcp.json'
$source = Get-Content -LiteralPath $sourcePath -Raw | ConvertFrom-Json -AsHashtable
foreach ($key in @('AZURE_SUBSCRIPTION_ID', 'AZURE_TENANT_ID', 'AZURE_RESOURCE_GROUP', 'APIM_NAME')) {
    if ($source[$key] -ne $e[$key]) { throw "Native context differs from deployment context: $key" }
}
if ($source.DEMO_READY -ne 'true' -or $source.NATIVE_API_TYPE -ne 'mcp') { throw 'Register native MCP first.' }
$base = "https://management.azure.com/subscriptions/$($e.AZURE_SUBSCRIPTION_ID)/resourceGroups/$($e.AZURE_RESOURCE_GROUP)/providers/Microsoft.ApiManagement/service/$($source.APIM_NAME)"
function Read-ValidatedArm([string]$Url) {
    Invoke-DemoAzJson @('rest', '--method', 'GET', '--url', $Url, '--headers', 'Accept=application/json')
}
$apis = Read-ValidatedArm "$base/apis?api-version=2024-06-01-preview"
$existing = @($apis.value | Where-Object { $_.name -eq 'learn-mcp-validated' })
if ($existing.Count -gt 0 -and $existing[0].properties.description -ne 'Isolated notebook 07 argument validation experiment') {
    throw 'The validated API name is in use by another configuration.'
}
$arguments = @('deployment', 'group', $(if ($Apply) { 'create' } else { 'validate' }),
    '--name', 'validated-mcp-notebook07', '--subscription', $e.AZURE_SUBSCRIPTION_ID,
    '--resource-group', $e.AZURE_RESOURCE_GROUP, '--template-file',
    (Join-Path $script:ProjectRoot 'infra\validated-mcp.bicep'), '--parameters', "apimName=$($source.APIM_NAME)")
if (-not $Apply) {
    $result = Invoke-DemoAzJson $arguments
    Write-Host "Validated MCP provider validation: $($result.properties.provisioningState)"
    return
}
$contextPath = Join-Path $local 'validated-mcp.json'
if (Test-Path -LiteralPath $contextPath) {
    $old = Get-Content -LiteralPath $contextPath -Raw | ConvertFrom-Json -AsHashtable
    $old['DEMO_READY'] = 'false'
    $old | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $contextPath
}
$protected = @('policies/policy', 'apis/learn-mcp/policies/policy',
    'apis/learn-mcp-public/policies/policy', 'apis/learn-mcp-native/policies/policy',
    'policyFragments/public-workload-authentication')
$before = @{}
foreach ($path in $protected) {
    $object = Read-ValidatedArm "$base/$($path)?api-version=2024-05-01"
    $before[$path] = $object.properties.value
}
$hashes = @{}
foreach ($name in @('public-foundry.json', 'native-mcp.json')) {
    $hashes[$name] = (Get-FileHash -LiteralPath (Join-Path $local $name)).Hash
}
$deployment = Invoke-DemoAzJson $arguments
if ($deployment.properties.provisioningState -ne 'Succeeded') { throw 'Validated MCP deployment failed.' }
foreach ($path in $protected) {
    $object = Read-ValidatedArm "$base/$($path)?api-version=2024-05-01"
    if ($object.properties.value -cne $before[$path]) { throw "Protected policy changed: $path" }
}
foreach ($name in $hashes.Keys) {
    if ((Get-FileHash -LiteralPath (Join-Path $local $name)).Hash -ne $hashes[$name]) {
        throw "Protected local context changed: $name"
    }
}
$api = Read-ValidatedArm "$base/apis/learn-mcp-validated?api-version=2025-09-01-preview"
if ($api.properties['type'] -ne 'mcp' -or $api.properties.backendId -ne 'learn-native-backend') {
    throw 'ARM did not confirm the expected native type/backend.'
}
$config = @{}
foreach ($key in $source.Keys) { $config[$key] = $source[$key] }
$config.Remove('MCP_CONNECTION_ID')
$config['MCP_SERVER_URL'] = "$($source.APIM_GATEWAY_URL)/mcp/learn-validated"
$config['GATEWAY_API_ID'] = 'learn-mcp-validated'
$config['NATIVE_API_ARM_ID'] = $api.id
$config['DEMO_READY'] = 'true'
$config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $contextPath
Write-Host "Argument-validation endpoint: $($config.MCP_SERVER_URL)"
Write-Host 'Original APIs, policies and local contexts verified unchanged. Notebook 07 is a direct operator test, not a new Foundry connection.'
