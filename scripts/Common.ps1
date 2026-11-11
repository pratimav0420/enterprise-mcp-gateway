Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:ProjectRoot = Split-Path $PSScriptRoot -Parent

function Invoke-DemoCommand {
    param([string]$Command, [string[]]$Arguments)
    $executable = $Command
    $msiCli = $false
    $previousInstaller = $env:AZ_INSTALLER
    if ($IsWindows -and $Command -eq 'az') {
        $launcher = (Get-Command az -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        if ([System.IO.Path]::GetExtension($launcher) -eq '.cmd') {
            # The MSI batch launcher's IF block reparses parentheses and shell metacharacters.
            $executable = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $launcher -Parent) '..\python.exe'))
            if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
                throw 'Cannot find the Azure CLI MSI Python executable beside az.cmd. Repair the Azure CLI installation.'
            }
            $Arguments = @('-IBm', 'azure.cli') + $Arguments
            $PSNativeCommandArgumentPassing = 'Standard'
            $msiCli = $true
        }
    }
    try {
        if ($msiCli) { $env:AZ_INSTALLER = 'MSI' }
        $result = & $executable @Arguments
        if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE. See the command error above." }
        return ($result -join "`n")
    } finally {
        if ($msiCli) { $env:AZ_INSTALLER = $previousInstaller }
    }
}

function Get-DemoEnvironment {
    $text = Invoke-DemoCommand azd @('env', 'get-values', '--output', 'json')
    return ($text | ConvertFrom-Json -AsHashtable)
}

function Assert-DemoValue {
    param([hashtable]$Environment, [string]$Name)
    if (-not $Environment.ContainsKey($Name) -or [string]::IsNullOrWhiteSpace([string]$Environment[$Name])) {
        throw "Missing $Name. Configure it with azd env set $Name <value>."
    }
    return [string]$Environment[$Name]
}

function Set-DemoValue {
    param([string]$Name, [string]$Value)
    $null = Invoke-DemoCommand azd @('env', 'set', $Name, $Value)
}

function Invoke-DemoAzJson {
    param([string[]]$Arguments)
    $text = Invoke-DemoCommand az ($Arguments + @('--output', 'json', '--only-show-errors'))
    if ([string]::IsNullOrWhiteSpace($text)) { throw 'Azure CLI did not return the expected JSON response.' }
    return ($text | ConvertFrom-Json -AsHashtable)
}

function Get-DemoDeploymentMode {
    param([hashtable]$Environment)
    $mode = if ($Environment.ContainsKey('DEPLOYMENT_AUTH_MODE')) {
        Assert-DemoValue $Environment 'DEPLOYMENT_AUTH_MODE'
    } else { 'user' }
    if ($mode -notin @('user', 'servicePrincipal')) { throw 'DEPLOYMENT_AUTH_MODE must be user or servicePrincipal.' }
    return $mode
}

function Assert-DemoDeploymentIdentity {
    param([hashtable]$Environment)
    $mode = Get-DemoDeploymentMode $Environment
    $subscription = Assert-DemoValue $Environment 'AZURE_SUBSCRIPTION_ID'
    $account = Invoke-DemoAzJson @('account', 'show')
    if ($account.state -ne 'Enabled') { throw 'An enabled subscription is required.' }
    if ($account.id -ne $subscription) { throw 'Select the configured AZURE_SUBSCRIPTION_ID in the deployment CLI session.' }
    if ($mode -eq 'user') {
        if ($account.user.type -ne 'user') { throw 'User deployment mode requires an interactive Azure CLI user session.' }
        $user = Invoke-DemoAzJson @('ad', 'signed-in-user', 'show')
        if ($user.id -ne (Assert-DemoValue $Environment 'OPERATOR_OBJECT_ID')) {
            throw 'Azure CLI user differs from OPERATOR_OBJECT_ID.'
        }
        return
    }

    $clientId = Assert-DemoValue $Environment 'DEPLOYER_CLIENT_ID'
    $tenantId = Assert-DemoValue $Environment 'AZURE_TENANT_ID'
    $null = [guid]::Parse($clientId)
    $null = [guid]::Parse($tenantId)
    if ($account.tenantId -ne $tenantId) { throw 'Deployment SP is signed into a different tenant.' }
    if ($account.user.type -ne 'servicePrincipal' -or $account.user.name -ne $clientId) {
        throw 'Sign in as the configured DEPLOYER_CLIENT_ID in the dedicated deployment CLI session. No user-session fallback is allowed.'
    }
    $sp = Invoke-DemoGraph GET "servicePrincipals(appId='$clientId')?`$select=id,appId"
    if ($sp.appId -ne $clientId) { throw 'Graph did not return the configured deployment service principal.' }
    $graph = Invoke-DemoGraph GET "servicePrincipals(appId='00000003-0000-0000-c000-000000000000')?`$select=id,appRoles"
    $assignments = @(Get-DemoGraphCollection "servicePrincipals/$($sp.id)/appRoleAssignments")
    $assignedIds = @($assignments | Where-Object { $_.resourceId -eq $graph.id } | ForEach-Object { $_.appRoleId })
    $grants = @($graph.appRoles | Where-Object {
        $_.isEnabled -and $_.id -in $assignedIds -and 'Application' -in $_.allowedMemberTypes
    } | ForEach-Object { $_.value })
    $canManageApps = 'Application.ReadWrite.All' -in $grants -or
        ('Application.ReadWrite.OwnedBy' -in $grants -and 'Application.Read.All' -in $grants)
    if (-not $canManageApps -or 'AppRoleAssignment.ReadWrite.All' -notin $grants) {
        throw 'Deployment SP lacks the approved Graph application grants. Require AppRoleAssignment.ReadWrite.All plus Application.ReadWrite.OwnedBy and Application.Read.All (or explicitly approved Application.ReadWrite.All). Administrator consent is a separate bootstrap step.'
    }
}

function Get-DemoGraphCollection {
    param([string]$Path)
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    while ($Path) {
        if (-not $seen.Add($Path)) { throw 'Graph returned a repeated pagination link.' }
        $page = Invoke-DemoGraph GET $Path
        if (-not $page.ContainsKey('value')) { throw 'Expected a Graph collection response.' }
        foreach ($item in $page.value) { $item }
        $next = $page['@odata.nextLink']
        if (-not $next) { break }
        $prefix = 'https://graph.microsoft.com/v1.0/'
        if (-not $next.StartsWith($prefix, [System.StringComparison]::Ordinal)) {
            throw 'Refusing a Graph pagination link outside the expected API origin.'
        }
        $Path = $next.Substring($prefix.Length)
    }
}

function Assert-DemoModelCapacity {
    param(
        [object[]]$Models, [object[]]$Usages,
        [string]$Name, [string]$Version, [string]$Sku, [int]$Capacity
    )
    if ($Capacity -lt 1) { throw 'Model capacity must be positive.' }
    $selected = @($Models | Where-Object {
        $_.model.format -eq 'OpenAI' -and $_.model.name -eq $Name -and $_.model.version -eq $Version
    })
    if (-not $selected.Count) { throw 'Selected OpenAI model/version is not listed for the target region.' }
    $compatible = @($selected | Where-Object { $_.model.capabilities.agentsV2 -eq 'true' })
    if (-not $compatible.Count) { throw 'The model catalog does not declare Agents v2 support for this model/version.' }
    # The catalog includes fine-tuned variants under the same SKU; this template deploys a base model.
    $skus = @($compatible | ForEach-Object { $_.model.skus } | Where-Object {
        $_.name -eq $Sku -and $_.usageName -notlike '*-finetune'
    })
    if (-not $skus.Count) { throw 'Selected deployment SKU is not listed for this model/version.' }
    $metrics = @($skus | ForEach-Object { $_.usageName } | Select-Object -Unique)
    if ($metrics.Count -ne 1 -or [string]::IsNullOrWhiteSpace($metrics[0])) {
        throw 'Model catalog did not provide one unambiguous quota usageName for the selected SKU.'
    }
    $usage = @($Usages | Where-Object { $_.name.value -eq $metrics[0] })
    if ($usage.Count -ne 1 -or ([double]$usage[0].limit - [double]$usage[0].currentValue) -lt $Capacity) {
        throw "Insufficient or unrecognized quota for $($metrics[0]). Do not substitute a different deployment automatically."
    }
    return [string]$metrics[0]
}

function Invoke-DemoGraph {
    param([string]$Method, [string]$Path, [hashtable]$Body)
    $arguments = @('rest', '--method', $Method, '--url', "https://graph.microsoft.com/v1.0/$Path")
    $temporary = $null
    try {
        if ($Body) {
            $temporary = [System.IO.Path]::GetTempFileName()
            $Body | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $temporary -Encoding utf8
            $arguments += @('--body', "@$temporary", '--headers', 'Content-Type=application/json')
        }
        $text = Invoke-DemoCommand az ($arguments + @('--output', 'json', '--only-show-errors'))
        if (-not [string]::IsNullOrWhiteSpace($text)) { return ($text | ConvertFrom-Json -AsHashtable) }
    } finally {
        if ($temporary) { Remove-Item -LiteralPath $temporary }
    }
}
