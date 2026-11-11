[CmdletBinding()]
param(
    [switch]$Apply,
    [string]$AccountName = 'ai-public-pzjdojrh747pm'
)
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
Assert-DemoDeploymentIdentity $e
$groupName = Assert-DemoValue $e 'AZURE_RESOURCE_GROUP'
$group = Invoke-DemoAzJson @('group', 'show', '--name', $groupName)
if ($group.properties.provisioningState -ne 'Succeeded') {
    throw 'The target resource group is not ready. Do not recreate a group being deleted.'
}
$accounts = @(Invoke-DemoAzJson @('cognitiveservices', 'account', 'list', '--resource-group', $groupName))
$existing = @($accounts | Where-Object { $_.name -eq $AccountName })
if ($existing.Count -gt 0 -and $existing[0].tags['purpose'] -ne 'public-baseline') {
    throw 'The public account name already exists without the public-baseline ownership marker.'
}
$parameters = @{
    accountName = @{ value = $AccountName }
    location = @{ value = Assert-DemoValue $e 'AZURE_LOCATION' }
    operatorObjectId = @{ value = Assert-DemoValue $e 'OPERATOR_OBJECT_ID' }
    operatorRoleId = @{ value = '53ca6127-db72-4b80-b1b0-d745d6d5456d' }
    modelName = @{ value = Assert-DemoValue $e 'MODEL_NAME' }
    modelVersion = @{ value = Assert-DemoValue $e 'MODEL_VERSION' }
}
$local = Join-Path $script:ProjectRoot '.local'
$null = New-Item -ItemType Directory -Force $local
$path = Join-Path $local 'public-foundry.parameters.json'
@{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
    contentVersion = '1.0.0.0'; parameters = $parameters } |
    ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $path
$verb = if ($Apply) { 'create' } else { 'validate' }
$arguments = @('deployment', 'group', $verb, '--name', 'public-foundry-baseline',
    '--subscription', $e.AZURE_SUBSCRIPTION_ID, '--resource-group', $groupName,
    '--template-file', (Join-Path $script:ProjectRoot 'infra\public-foundry.bicep'),
    '--parameters', "@$path")
$deployment = Invoke-DemoAzJson $arguments
if (-not $Apply) {
    Write-Host "Public baseline validation: $($deployment.properties.provisioningState)"
    return
}
if ($deployment.properties.provisioningState -ne 'Succeeded') {
    throw 'Public Foundry provisioning did not succeed.'
}
$outputs = $deployment.properties.outputs
$contextPath = Join-Path $local 'public-foundry.json'
$config = if (Test-Path -LiteralPath $contextPath) {
    Get-Content -LiteralPath $contextPath -Raw | ConvertFrom-Json -AsHashtable
} else { @{} }
if ($config.ContainsKey('FOUNDRY_ACCOUNT_NAME') -and $config.FOUNDRY_ACCOUNT_NAME -ne $AccountName) {
    throw 'Existing public context belongs to another account; refusing to overwrite it.'
}
$foundationValues = @{
    AZURE_TENANT_ID = $e.AZURE_TENANT_ID
    AZURE_SUBSCRIPTION_ID = $e.AZURE_SUBSCRIPTION_ID
    AZURE_RESOURCE_GROUP = $groupName
    FOUNDRY_ACCOUNT_NAME = $AccountName
    FOUNDRY_PROJECT_NAME = 'public-demo'
    AZURE_AI_PROJECT_ENDPOINT = $outputs.projectEndpoint.value
    FOUNDRY_PROJECT_PRINCIPAL_ID = $outputs.projectPrincipalId.value
    MODEL_DEPLOYMENT_NAME = $e.MODEL_NAME
    accountId = $outputs.accountId.value
    projectId = $outputs.projectId.value
}
foreach ($key in $foundationValues.Keys) { $config[$key] = $foundationValues[$key] }
$config | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $contextPath
Write-Host "Public Foundry configured: $($config.AZURE_AI_PROJECT_ENDPOINT)"
Write-Host 'The existing private environment and APIM are unchanged. Run the human-operator probe next.'
