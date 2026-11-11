[CmdletBinding()]
param()
. "$PSScriptRoot\Common.ps1"
Set-DemoValue 'DEMO_READY' 'false'
& "$PSScriptRoot\Configure-Identity.ps1"
& "$PSScriptRoot\Configure-Gateway.ps1" -Apply
Set-DemoValue 'DEMO_READY' 'true'
Write-Host 'Provisioning/configuration complete. Run the notebooks for live acceptance tests; these have not been performed by the deployment hook.'
