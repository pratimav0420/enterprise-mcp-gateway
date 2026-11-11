targetScope = 'subscription'

@minLength(1)
@maxLength(30)
param environmentName string
param location string
param resourceGroupName string
@description('Single public IPv4 address, validated by the preprovision hook.')
param operatorPublicIp string
param operatorObjectId string
param operatorRoleId string
param publisherEmail string
param modelName string
param modelVersion string
@allowed(['Standard', 'DataZoneStandard', 'GlobalStandard'])
param modelSku string
@description('azd environment values are strings; convert to the deployment capacity explicitly.')
param modelCapacity string

var tags = {
  'azd-env-name': environmentName
  workload: 'foundry-apim-mcp'
  purpose: 'enterprise-reference-demo'
}

resource group 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resourceGroupName
  location: location
  tags: tags
}

module foundation 'modules/foundation.bicep' = {
  name: 'foundation'
  scope: group
  params: {
    location: location
    tags: tags
    operatorPublicIp: operatorPublicIp
    operatorObjectId: operatorObjectId
    operatorRoleId: operatorRoleId
    publisherEmail: publisherEmail
    modelName: modelName
    modelVersion: modelVersion
    modelSku: modelSku
    modelCapacity: int(modelCapacity)
  }
}

output AZURE_RESOURCE_GROUP string = group.name
output AZURE_TENANT_ID string = tenant().tenantId
output FOUNDRY_ACCOUNT_NAME string = foundation.outputs.accountName
output FOUNDRY_PROJECT_NAME string = foundation.outputs.projectName
output AZURE_AI_PROJECT_ENDPOINT string = foundation.outputs.projectEndpoint
output FOUNDRY_PROJECT_PRINCIPAL_ID string = foundation.outputs.projectPrincipalId
output APIM_NAME string = foundation.outputs.apimName
output APIM_GATEWAY_URL string = foundation.outputs.gatewayUrl
output MODEL_DEPLOYMENT_NAME string = modelName
output LOG_ANALYTICS_WORKSPACE_ID string = foundation.outputs.workspaceId
output AGENT_SUBNET_START string = '10.72.0.0'
output AGENT_SUBNET_END string = '10.72.0.255'
