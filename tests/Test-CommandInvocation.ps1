. "$PSScriptRoot\..\scripts\Common.ps1"

$checks = 0
$previousInstaller = $env:AZ_INSTALLER
$previousArgumentMode = $PSNativeCommandArgumentPassing
$previousDirectory = (Get-Location).Path
$previousAzureConfig = $env:AZURE_CONFIG_DIR
try {
    $env:AZ_INSTALLER = 'caller-value'
    $PSNativeCommandArgumentPassing = 'Legacy'
    $length = Invoke-DemoCommand az @('version', '--query', 'length(@)', '--output', 'json', '--only-show-errors')
    if ([int]$length -lt 1) { throw 'JMESPath function query did not execute.' }
    $checks++

    $values = @(
        "https://graph.microsoft.com/v1.0/servicePrincipals(appId='11111111-1111-1111-1111-111111111111')?`$select=id,appId",
        "https://graph.microsoft.com/v1.0/applications?`$filter=displayName eq 'a b'&`$select=id,appId",
        'Quotes: "value with spaces"; literal %PATH% !VARIABLE! ^ | < > & ( )',
        ''
    )
    foreach ($value in $values) {
        $query = '`' + (ConvertTo-Json -InputObject $value -Compress) + '`'
        $json = Invoke-DemoCommand az @('version', '--query', $query, '--output', 'json', '--only-show-errors')
        $actual = ConvertFrom-Json -InputObject $json
        if ($actual -cne $value) { throw 'Azure CLI did not receive an argument unchanged.' }
        $checks++
    }

    $rejected = $false
    try { $null = Invoke-DemoCommand az @('version', '--not-a-real-option') }
    catch {
        if ($_.Exception.Message -notlike '*az failed with exit code*') { throw }
        $rejected = $true
    }
    if (-not $rejected) { throw 'A nonzero Azure CLI exit did not fail.' }
    $checks++
    if ($env:AZ_INSTALLER -ne 'caller-value' -or $PSNativeCommandArgumentPassing -ne 'Legacy') {
        throw 'Azure CLI invocation leaked installer/argument settings into its caller.'
    }
    if ($env:AZURE_CONFIG_DIR -ne $previousAzureConfig -or (Get-Location).Path -ne $previousDirectory) {
        throw 'Azure CLI invocation changed its caller authentication directory or working directory.'
    }
    $checks++

    $native = Invoke-DemoCommand pwsh @('-NoProfile', '-Command', 'Write-Output native-command-preserved')
    if ($native -ne 'native-command-preserved') { throw 'Non-Azure commands changed behavior.' }
    $checks++
} finally {
    $env:AZ_INSTALLER = $previousInstaller
    $PSNativeCommandArgumentPassing = $previousArgumentMode
}
Write-Host "$checks real-process command invocation checks passed."
