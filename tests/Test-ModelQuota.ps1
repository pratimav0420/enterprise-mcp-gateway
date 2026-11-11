. "$PSScriptRoot\..\scripts\Common.ps1"

function Assert-Rejected {
    param([hashtable]$Parameters, [string]$Expected)
    try { $null = Assert-DemoModelCapacity @Parameters }
    catch {
        if ($_.Exception.Message -notlike "*$Expected*") { throw }
        return
    }
    throw "Expected rejection containing: $Expected"
}

$model = @{
    model = @{
        format = 'OpenAI'; name = 'gpt-4.1-mini'; version = '2025-04-14'
        capabilities = @{ agentsV2 = 'true' }
        skus = @(@{ name = 'Standard'; usageName = 'OpenAI.Standard.gpt4.1-mini' })
    }
}
$usage = @{ name = @{ value = 'OpenAI.Standard.gpt4.1-mini' }; limit = 20; currentValue = 10 }
$parameters = @{
    Models = @($model); Usages = @($usage); Name = 'gpt-4.1-mini'
    Version = '2025-04-14'; Sku = 'Standard'; Capacity = 10
}
$metric = Assert-DemoModelCapacity @parameters
if ($metric -ne 'OpenAI.Standard.gpt4.1-mini') { throw 'The exact catalog quota name was not used.' }
$parameters.Models = @($model, $model)
if ((Assert-DemoModelCapacity @parameters) -ne $metric) { throw 'Duplicate catalog entries changed selection.' }
$parameters.Capacity = 11
Assert-Rejected $parameters 'Insufficient or unrecognized quota'
$parameters.Capacity = 10
$parameters.Sku = 'GlobalStandard'
Assert-Rejected $parameters 'SKU is not listed'
$parameters.Sku = 'Standard'
$parameters.Version = 'unlisted'
Assert-Rejected $parameters 'model/version is not listed'
$parameters.Version = '2025-04-14'
$parameters.Usages = @(@{ name = @{ value = 'OpenAI.Standard.gpt-4.1-mini' }; limit = 100; currentValue = 0 })
Assert-Rejected $parameters 'Insufficient or unrecognized quota'
$parameters.Usages = @($usage, $usage)
Assert-Rejected $parameters 'Insufficient or unrecognized quota'
$parameters.Usages = @($usage)
$model.model.capabilities.agentsV2 = 'false'
Assert-Rejected $parameters 'does not declare Agents v2 support'
$model.model.capabilities.agentsV2 = 'true'
$model.model.skus += @{ name = 'Standard'; usageName = 'OpenAI.Standard.gpt4.1-mini-finetune' }
if ((Assert-DemoModelCapacity @parameters) -ne $metric) { throw 'Fine-tuning quota was selected for base inference.' }
$model.model.skus[0].usageName = ''
Assert-Rejected $parameters 'unambiguous quota usageName'
$parameters.Capacity = 0
Assert-Rejected $parameters 'capacity must be positive'
Write-Host '11 model-catalog/quota checks passed.'
