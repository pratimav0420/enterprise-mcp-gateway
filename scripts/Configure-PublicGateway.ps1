[CmdletBinding()]
param([switch]$Apply)
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
$local = Join-Path $script:ProjectRoot '.local'
$contextPath = Join-Path $local 'public-foundry.json'
$public = Get-Content -LiteralPath $contextPath -Raw | ConvertFrom-Json -AsHashtable
foreach ($key in @('AZURE_TENANT_ID', 'AZURE_SUBSCRIPTION_ID', 'AZURE_RESOURCE_GROUP')) {
    if ($public[$key] -ne $e[$key]) { throw "Public context differs from the approved environment: $key" }
}
if ($public.FOUNDRY_ACCOUNT_NAME -eq $e.FOUNDRY_ACCOUNT_NAME) { throw 'Refusing to overwrite the private project connection.' }
$parameters = @{
    apimName = @{ value = Assert-DemoValue $e 'APIM_NAME' }
    accountName = @{ value = $public.FOUNDRY_ACCOUNT_NAME }
    projectName = @{ value = $public.FOUNDRY_PROJECT_NAME }
    projectPrincipalId = @{ value = $public.FOUNDRY_PROJECT_PRINCIPAL_ID }
    operatorObjectId = @{ value = Assert-DemoValue $e 'OPERATOR_OBJECT_ID' }
    gatewayApplicationId = @{ value = Assert-DemoValue $e 'GATEWAY_APPLICATION_ID' }
    gatewayResourceUri = @{ value = Assert-DemoValue $e 'GATEWAY_RESOURCE_URI' }
}
$path = Join-Path $local 'public-gateway.parameters.json'
@{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
    contentVersion = '1.0.0.0'; parameters = $parameters } |
    ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $path
$verb = if ($Apply) { 'create' } else { 'validate' }
$arguments = @('deployment', 'group', $verb, '--name', 'public-gateway-configuration',
    '--subscription', $e.AZURE_SUBSCRIPTION_ID, '--resource-group', $e.AZURE_RESOURCE_GROUP,
    '--template-file', (Join-Path $script:ProjectRoot 'infra\public-gateway.bicep'), '--parameters', "@$path")
if (-not $Apply) {
    $result = Invoke-DemoAzJson $arguments
    Write-Host "Public gateway validation: $($result.properties.provisioningState)"
    return
}
Assert-DemoDeploymentIdentity $e
if ($e.ALLOW_TENANT_IDENTITY_CHANGES -ne 'true') { throw 'Tenant mutation approval is missing.' }
$public['DEMO_READY'] = 'false'
$public | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $contextPath
$app = Invoke-DemoGraph GET "applications/$($e.GATEWAY_APPLICATION_OBJECT_ID)"
if ($app.appId -ne $e.GATEWAY_APPLICATION_ID -or @($app.tags) -notcontains "azd-env:$($e.AZURE_ENV_NAME)") {
    throw 'Gateway application identity/ownership verification failed.'
}
$role = @($app.appRoles | Where-Object { $_.value -eq 'Tools.Invoke' -and $_.isEnabled -and 'Application' -in $_.allowedMemberTypes })
if ($role.Count -ne 1) { throw 'Exactly one enabled Tools.Invoke application role is required.' }
$sps = @(Get-DemoGraphCollection "servicePrincipals?`$filter=appId eq '$($app.appId)'")
if ($sps.Count -ne 1) { throw 'Expected one gateway service principal.' }
$principalId = $public.FOUNDRY_PROJECT_PRINCIPAL_ID
$project = Invoke-DemoAzJson @('rest', '--method', 'GET', '--url', "https://management.azure.com$($public.projectId)?api-version=2025-04-01-preview")
if ($project.identity.principalId -ne $principalId) { throw 'Public project principal changed; refresh the context.' }
$assignments = @(Get-DemoGraphCollection "servicePrincipals/$principalId/appRoleAssignments")
if (-not @($assignments | Where-Object { $_.resourceId -eq $sps[0].id -and $_.appRoleId -eq $role[0].id }).Count) {
    $null = Invoke-DemoGraph POST "servicePrincipals/$principalId/appRoleAssignments" @{
        principalId = $principalId; resourceId = $sps[0].id; appRoleId = $role[0].id
    }
}
$deployment = Invoke-DemoAzJson $arguments
if ($deployment.properties.provisioningState -ne 'Succeeded') { throw 'Public gateway deployment did not succeed.' }
$outputs = @{}
foreach ($name in $deployment.properties.outputs.Keys) { $outputs[$name] = $deployment.properties.outputs[$name] }
foreach ($key in @('mcpServerUrl', 'mcpConnectionId')) {
    if (-not $outputs.ContainsKey($key) -or [string]::IsNullOrWhiteSpace($outputs[$key].value)) { throw "Missing $key output." }
}
$public['MCP_SERVER_URL'] = $outputs.mcpServerUrl.value
$public['MCP_CONNECTION_ID'] = $outputs.mcpConnectionId.value
foreach ($key in @('APIM_NAME', 'APIM_GATEWAY_URL', 'GATEWAY_APPLICATION_ID', 'GATEWAY_RESOURCE_URI',
    'LOG_ANALYTICS_WORKSPACE_ID', 'DEPLOYMENT_AUTH_MODE', 'OPERATOR_OBJECT_ID')) {
    $public[$key] = Assert-DemoValue $e $key
}
$public['AZURE_ENV_NAME'] = "$($e.AZURE_ENV_NAME)-public"
$public['GATEWAY_API_ID'] = 'learn-mcp-public'
$public['NETWORK_MODE'] = 'public'
$public['ALLOWED_TOOLS'] = 'microsoft_docs_search'
$public['MCP_RATE_LIMIT'] = '60'
$public['DEMO_READY'] = 'true'
$public | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $contextPath
Write-Host "Public MCP route configured: $($public.MCP_SERVER_URL). Runtime handshake/agent tests are still required."
