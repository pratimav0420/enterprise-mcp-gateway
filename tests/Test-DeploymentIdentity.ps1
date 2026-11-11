. "$PSScriptRoot\..\scripts\Common.ps1"

$script:tenant = '11111111-1111-1111-1111-111111111111'
$script:client = '22222222-2222-2222-2222-222222222222'
$script:principal = '33333333-3333-3333-3333-333333333333'
$script:graphId = '44444444-4444-4444-4444-444444444444'
$script:operator = '55555555-5555-5555-5555-555555555555'
$script:environment = @{
    AZURE_SUBSCRIPTION_ID = '66666666-6666-6666-6666-666666666666'
    AZURE_TENANT_ID = $script:tenant; DEPLOYER_CLIENT_ID = $script:client
    OPERATOR_OBJECT_ID = $script:operator; DEPLOYMENT_AUTH_MODE = 'servicePrincipal'
}
$script:roles = @(
    @{ id = 'role-assign'; value = 'AppRoleAssignment.ReadWrite.All'; isEnabled = $true; allowedMemberTypes = @('Application') },
    @{ id = 'role-own'; value = 'Application.ReadWrite.OwnedBy'; isEnabled = $true; allowedMemberTypes = @('Application') },
    @{ id = 'role-read'; value = 'Application.Read.All'; isEnabled = $true; allowedMemberTypes = @('Application') },
    @{ id = 'role-all'; value = 'Application.ReadWrite.All'; isEnabled = $true; allowedMemberTypes = @('Application') }
)

function Reset-Fixture {
    $script:environment.DEPLOYMENT_AUTH_MODE = 'servicePrincipal'
    $script:environment.DEPLOYER_CLIENT_ID = $script:client
    $script:account = @{
        id = $script:environment.AZURE_SUBSCRIPTION_ID; state = 'Enabled'
        tenantId = $script:tenant; user = @{ type = 'servicePrincipal'; name = $script:client }
    }
    $script:grants = @('role-assign', 'role-own', 'role-read')
    $script:nextLink = "https://graph.microsoft.com/v1.0/servicePrincipals/$($script:principal)/appRoleAssignments?`$skiptoken=next"
    $script:graphFailure = $false
    $script:returnedClient = $script:client
    $script:userCalls = 0
    $script:operatorId = $script:operator
    $script:grantResource = $script:graphId
}

function Invoke-DemoAzJson {
    param([string[]]$Arguments)
    if ($Arguments[0] -eq 'account') { return $script:account }
    if ($Arguments[0] -eq 'ad') {
        $script:userCalls++
        return @{ id = $script:operatorId }
    }
    throw 'Unexpected Azure CLI call in identity test.'
}

function Invoke-DemoGraph {
    param([string]$Method, [string]$Path, [hashtable]$Body)
    if ($script:graphFailure) { throw 'Graph access denied.' }
    if ($Method -ne 'GET') { throw 'Identity preflight must not mutate Graph.' }
    if ($Path -eq "servicePrincipals(appId='$($script:client)')?`$select=id,appId") {
        return @{ id = $script:principal; appId = $script:returnedClient }
    }
    if ($Path -eq "servicePrincipals(appId='00000003-0000-0000-c000-000000000000')?`$select=id,appRoles") {
        return @{ id = $script:graphId; appRoles = $script:roles }
    }
    $assignments = @($script:grants | ForEach-Object { @{ appRoleId = $_; resourceId = $script:grantResource } })
    if ($Path -eq "servicePrincipals/$($script:principal)/appRoleAssignments") {
        return @{ value = @($assignments | Select-Object -First 1); '@odata.nextLink' = $script:nextLink }
    }
    if ($Path -eq "servicePrincipals/$($script:principal)/appRoleAssignments?`$skiptoken=next") {
        return @{ value = @($assignments | Select-Object -Skip 1) }
    }
    throw "Unexpected Graph query in identity test: $Path"
}

function Assert-Rejected {
    param([scriptblock]$Action, [string]$Expected)
    try { & $Action }
    catch {
        if ($_.Exception.Message -notlike "*$Expected*") { throw }
        return
    }
    throw "Expected rejection containing: $Expected"
}

$script:checks = 0
function Test-Case {
    param([string]$Name, [scriptblock]$Action)
    Reset-Fixture
    & $Action
    $script:checks++
    Write-Host "Passed: $Name"
}

Test-Case 'Owned application profile with paginated grants' {
    Assert-DemoDeploymentIdentity $script:environment
    if ($script:userCalls) { throw 'SP mode called delegated user lookup.' }
}
Test-Case 'Explicitly approved full application-write profile' {
    $script:grants = @('role-all', 'role-assign')
    Assert-DemoDeploymentIdentity $script:environment
}
Test-Case 'Missing application-read grant' {
    $script:grants = @('role-own', 'role-assign')
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'lacks the approved Graph'
}
Test-Case 'Missing app-role assignment grant' {
    $script:grants = @('role-own', 'role-read')
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'lacks the approved Graph'
}
Test-Case 'No fallback from SP mode to a user' {
    $script:account.user.type = 'user'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'No user-session fallback'
}
Test-Case 'Wrong client' {
    $script:account.user.name = 'another-client'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'No user-session fallback'
}
Test-Case 'Wrong tenant' {
    $script:account.tenantId = 'another-tenant'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'different tenant'
}
Test-Case 'Disabled subscription' {
    $script:account.state = 'Disabled'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'enabled subscription'
}
Test-Case 'Wrong active subscription' {
    $script:account.id = 'another-subscription'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'Select the configured AZURE_SUBSCRIPTION_ID'
}
Test-Case 'Graph errors propagate' {
    $script:graphFailure = $true
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'Graph access denied'
}
Test-Case 'Graph principal mismatch' {
    $script:returnedClient = 'another-client'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'did not return the configured'
}
Test-Case 'Delegated or other-resource grants do not count' {
    $script:grantResource = 'another-resource'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'lacks the approved Graph'
}
Test-Case 'Missing client ID fails explicitly' {
    $script:environment.Remove('DEPLOYER_CLIENT_ID')
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'Missing DEPLOYER_CLIENT_ID'
}
Test-Case 'Invalid mode fails explicitly' {
    $script:environment.DEPLOYMENT_AUTH_MODE = 'typo'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'must be user or servicePrincipal'
}
Test-Case 'Graph pagination cannot leave expected origin' {
    $script:nextLink = 'https://external.example/collect'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'outside the expected API origin'
}
Test-Case 'Repeated Graph pagination fails' {
    $script:nextLink = "https://graph.microsoft.com/v1.0/servicePrincipals/$($script:principal)/appRoleAssignments"
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'repeated pagination link'
}
Test-Case 'Legacy user mode remains supported' {
    $script:environment.Remove('DEPLOYMENT_AUTH_MODE')
    $script:account.user.type = 'user'
    Assert-DemoDeploymentIdentity $script:environment
    if ($script:userCalls -ne 1) { throw 'Expected a delegated identity verification in legacy user mode.' }
}
Test-Case 'Wrong legacy operator remains blocked' {
    $script:environment.DEPLOYMENT_AUTH_MODE = 'user'
    $script:account.user.type = 'user'
    $script:operatorId = 'another-user'
    Assert-Rejected { Assert-DemoDeploymentIdentity $script:environment } 'differs from OPERATOR_OBJECT_ID'
}
Write-Host "$($script:checks) deployment-identity checks passed."
