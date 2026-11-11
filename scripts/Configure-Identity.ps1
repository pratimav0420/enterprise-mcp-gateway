[CmdletBinding()]
param()
. "$PSScriptRoot\Common.ps1"
$e = Get-DemoEnvironment
if ($e['ALLOW_TENANT_IDENTITY_CHANGES'] -ne 'true') { throw 'Tenant identity mutation has not been explicitly approved.' }
Assert-DemoDeploymentIdentity $e
$principalId = Assert-DemoValue $e 'FOUNDRY_PROJECT_PRINCIPAL_ID'
$displayName = "foundry-apim-$($e.AZURE_ENV_NAME)"
$appObjectId = $e['GATEWAY_APPLICATION_OBJECT_ID']
if (-not $appObjectId) {
    $existing = Invoke-DemoGraph GET "applications?`$filter=displayName eq '$displayName'"
    if (@($existing.value).Count) { throw 'An application with this display name exists. Verify ownership and set GATEWAY_APPLICATION_OBJECT_ID explicitly; it will not be adopted automatically.' }
    $app = Invoke-DemoGraph POST 'applications' @{
        displayName = $displayName
        signInAudience = 'AzureADMyOrg'
        tags = @('foundry-apim-mcp-demo', "azd-env:$($e.AZURE_ENV_NAME)")
        api = @{ requestedAccessTokenVersion = 2 }
        appRoles = @(
            @{ id = [guid]::NewGuid().ToString(); allowedMemberTypes = @('Application'); displayName = 'Invoke tools'; description = 'Invoke the governed MCP route'; value = 'Tools.Invoke'; isEnabled = $true }
        )
    }
    $appObjectId = $app.id
    Set-DemoValue 'GATEWAY_APPLICATION_OBJECT_ID' $appObjectId
}
$app = Invoke-DemoGraph GET "applications/$appObjectId"
if (@($app.tags) -notcontains "azd-env:$($e.AZURE_ENV_NAME)") { throw 'Gateway application is not marked as owned by this azd environment.' }
$resourceUri = "api://$($app.appId)"
$scopes = @($app.api.oauth2PermissionScopes)
$scope = $scopes | Where-Object { $_.value -eq 'access_as_user' }
if (-not $scope) {
    $scope = @{
        id = [guid]::NewGuid().ToString(); value = 'access_as_user'; type = 'Admin'; isEnabled = $true
        adminConsentDisplayName = 'Invoke demo gateway as the operator'
        adminConsentDescription = 'Access remains restricted to the configured operator object ID.'
    }
    $scopes += $scope
}
$null = Invoke-DemoGraph PATCH "applications/$appObjectId" @{
    identifierUris = @($resourceUri)
    api = @{
        requestedAccessTokenVersion = 2
        oauth2PermissionScopes = $scopes
    }
}
$sps = Invoke-DemoGraph GET "servicePrincipals?`$filter=appId eq '$($app.appId)'"
if (@($sps.value).Count -gt 1) { throw 'Ambiguous gateway service principal.' }
$sp = if (@($sps.value).Count -eq 1) { $sps.value[0] } else { Invoke-DemoGraph POST 'servicePrincipals' @{ appId = $app.appId } }
# Persist the scope and resource service principal before referencing the permission.
$null = Invoke-DemoGraph PATCH "applications/$appObjectId" @{
    api = @{
        preAuthorizedApplications = @(@{
            appId = '04b07795-8ddb-461a-bbee-02f9e1bf7b46'
            delegatedPermissionIds = @($scope.id)
        })
    }
}
$assignments = @(Get-DemoGraphCollection "servicePrincipals/$principalId/appRoleAssignments")
foreach ($value in @('Tools.Invoke')) {
    $role = @($app.appRoles | Where-Object { $_.value -eq $value -and $_.isEnabled })
    if ($role.Count -ne 1) { throw "Gateway application must define exactly one enabled $value application role." }
    if (-not @($assignments | Where-Object { $_.resourceId -eq $sp.id -and $_.appRoleId -eq $role[0].id }).Count) {
        $null = Invoke-DemoGraph POST "servicePrincipals/$principalId/appRoleAssignments" @{
            principalId = $principalId; resourceId = $sp.id; appRoleId = $role[0].id
        }
    }
}
Set-DemoValue 'GATEWAY_APPLICATION_ID' $app.appId
Set-DemoValue 'GATEWAY_RESOURCE_URI' $resourceUri
Write-Host 'Secretless gateway resource application and project application permissions configured.'
