param location string
param tags object
param operatorPublicIp string
param operatorObjectId string
param operatorRoleId string
param publisherEmail string
param modelName string
param modelVersion string
param modelSku string
param modelCapacity int

var suffix = uniqueString(resourceGroup().id)
var projectName = 'enterprise-demo'
var blobRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe')
var searchRoles = [
  '7ca78c08-252a-4471-8644-bb5ff32d4ba0'
  '8ebe5a00-799e-43f5-93ac-243d3dce84a7'
]

module network 'network.bicep' = {
  name: 'network'
  params: { location: location, tags: tags, suffix: suffix }
}

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${suffix}'
  location: location
  tags: tags
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
  }
}

resource insights 'Microsoft.Insights/components@2020-02-02' = {
  name: 'appi-${suffix}'
  location: location
  kind: 'web'
  tags: tags
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: workspace.id
  }
}

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: 'st${suffix}'
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  properties: {
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
    allowSharedKeyAccess: false
    publicNetworkAccess: 'Disabled'
    networkAcls: { defaultAction: 'Deny', bypass: 'None' }
  }
}

resource cosmos 'Microsoft.DocumentDB/databaseAccounts@2024-11-15' = {
  name: 'cosmos-${suffix}'
  location: location
  tags: tags
  kind: 'GlobalDocumentDB'
  properties: {
    databaseAccountOfferType: 'Standard'
    consistencyPolicy: { defaultConsistencyLevel: 'Session' }
    locations: [{ locationName: location, failoverPriority: 0, isZoneRedundant: false }]
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: true
  }
}

resource search 'Microsoft.Search/searchServices@2025-05-01' = {
  name: 'srch-${suffix}'
  location: location
  tags: tags
  sku: { name: 'basic' }
  identity: { type: 'SystemAssigned' }
  properties: {
    replicaCount: 1
    partitionCount: 1
    publicNetworkAccess: 'disabled'
    disableLocalAuth: true
    semanticSearch: 'disabled'
  }
}

resource account 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' = {
  name: 'ai-${suffix}'
  location: location
  tags: tags
  kind: 'AIServices'
  sku: { name: 'S0' }
  identity: { type: 'SystemAssigned' }
  properties: {
    customSubDomainName: 'ai-${suffix}'
    allowProjectManagement: true
    disableLocalAuth: true
    publicNetworkAccess: 'Enabled'
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'None'
      ipRules: [{ value: operatorPublicIp }]
      virtualNetworkRules: []
    }
    networkInjections: [
      {
        scenario: 'agent'
        subnetArmId: resourceId('Microsoft.Network/virtualNetworks/subnets', 'vnet-demo-${suffix}', 'agents')
        useMicrosoftManagedNetwork: false
      }
    ]
  }
  dependsOn: [network]
}

resource model 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = {
  parent: account
  name: modelName
  sku: { name: modelSku, capacity: modelCapacity }
  properties: {
    model: { format: 'OpenAI', name: modelName, version: modelVersion }
    versionUpgradeOption: 'NoAutoUpgrade'
  }
}

resource project 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' = {
  parent: account
  name: projectName
  location: location
  tags: tags
  identity: { type: 'SystemAssigned' }
  properties: { displayName: 'Enterprise gateway demo', description: 'Public documentation only' }
  // Serialize account child writes: model -> monitoring connection -> project.
  dependsOn: [monitoringConnection]
}

resource apim 'Microsoft.ApiManagement/service@2024-05-01' = {
  name: 'apim-${suffix}'
  location: location
  tags: tags
  sku: { name: 'Developer', capacity: 1 }
  identity: { type: 'SystemAssigned' }
  properties: {
    publisherName: 'Enterprise reference demo'
    publisherEmail: publisherEmail
    publicNetworkAccess: 'Enabled'
    virtualNetworkType: 'None'
  }
}

// No usable API exists before the identity-protected gateway deployment.
resource defaultPolicy 'Microsoft.ApiManagement/service/policies@2024-05-01' = {
  parent: apim
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: '<policies><inbound><return-response><set-status code="403" reason="Gateway configuration pending" /></return-response></inbound><backend><forward-request /></backend><outbound /><on-error /></policies>'
  }
}

resource operatorAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(project.id, operatorObjectId, operatorRoleId)
  scope: project
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', operatorRoleId)
    principalId: operatorObjectId
    principalType: 'User'
  }
}
resource operatorLogs 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(workspace.id, operatorObjectId, 'logs-reader')
  scope: workspace
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '73c42c96-874c-492b-b04d-ab87d138a893'
    )
    principalId: operatorObjectId
    principalType: 'User'
  }
}

resource projectModelAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(account.id, project.id, 'model-inference')
  scope: account
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'
    )
    principalId: project.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

var runtimePrincipals = [account.identity.principalId, project.identity.principalId]
resource storageAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for i in range(0, 2): {
    name: guid(storage.id, string(i), blobRole)
    scope: storage
    properties: {
      roleDefinitionId: blobRole
      principalId: runtimePrincipals[i]
      principalType: 'ServicePrincipal'
    }
  }
]
resource searchAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for i in range(0, 4): {
    name: guid(search.id, string(i), 'agent-runtime')
    scope: search
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchRoles[i % 2])
      principalId: runtimePrincipals[i / 2]
      principalType: 'ServicePrincipal'
    }
  }
]
resource cosmosOperator 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(cosmos.id, project.id, 'operator')
  scope: cosmos
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '230815da-be43-4aae-9cb4-875f7bd000aa'
    )
    principalId: project.identity.principalId
    principalType: 'ServicePrincipal'
  }
}
resource cosmosData 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-11-15' = {
  parent: cosmos
  name: guid(cosmos.id, project.id, 'data')
  properties: {
    principalId: project.identity.principalId
    roleDefinitionId: '${cosmos.id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002'
    scope: cosmos.id
  }
}

var targets = [
  {
    name: 'foundry'
    id: account.id
    group: 'account'
    zones: [
      'privatelink.cognitiveservices.azure.com'
      'privatelink.openai.azure.com'
      'privatelink.services.ai.azure.com'
    ]
  }
  { name: 'storage', id: storage.id, group: 'blob', zones: ['privatelink.blob.${environment().suffixes.storage}'] }
  { name: 'cosmos', id: cosmos.id, group: 'Sql', zones: ['privatelink.documents.azure.com'] }
  { name: 'search', id: search.id, group: 'searchService', zones: ['privatelink.search.windows.net'] }
  { name: 'apim', id: apim.id, group: 'Gateway', zones: ['privatelink.azure-api.net'] }
]
module endpoints 'private-endpoint.bicep' = [
  for target in targets: {
    name: 'pe-${target.name}'
    params: {
      name: 'pe-${target.name}-${suffix}'
      location: location
      tags: tags
      targetId: target.id
      groupId: target.group
      zones: target.zones
      subnetId: network.outputs.endpointSubnetId
      vnetId: network.outputs.vnetId
    }
  }
]

resource storageConnection 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: project
  name: 'agent-storage'
  properties: {
    category: 'AzureStorageAccount'
    authType: 'AAD'
    target: storage.properties.primaryEndpoints.blob
    metadata: { ApiType: 'Azure', ResourceId: storage.id }
  }
}
resource cosmosConnection 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: project
  name: 'agent-cosmos'
  properties: {
    category: 'CosmosDB'
    authType: 'AAD'
    target: cosmos.properties.documentEndpoint
    metadata: { ApiType: 'Azure', ResourceId: cosmos.id }
  }
}
resource searchConnection 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: project
  name: 'agent-search'
  properties: {
    category: 'CognitiveSearch'
    authType: 'AAD'
    target: 'https://${search.name}.search.windows.net'
    metadata: { ApiType: 'Azure', ResourceId: search.id }
  }
}
resource host 'Microsoft.CognitiveServices/accounts/projects/capabilityHosts@2025-04-01-preview' = {
  parent: project
  name: 'agents'
  properties: {
    // The documented capability-host property is missing from this API's Bicep type catalog.
    #disable-next-line BCP037
    capabilityHostKind: 'Agents'
    storageConnections: [storageConnection.name]
    threadStorageConnections: [cosmosConnection.name]
    vectorStoreConnections: [searchConnection.name]
  }
  dependsOn: [endpoints, storageAccess, searchAccess, cosmosOperator, cosmosData]
}

resource projectDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'project-audit'
  scope: account
  properties: {
    workspaceId: workspace.id
    logs: [{ categoryGroup: 'allLogs', enabled: true }]
    metrics: [{ category: 'AllMetrics', enabled: true }]
  }
}
resource gatewayDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'gateway-audit'
  scope: apim
  properties: {
    workspaceId: workspace.id
    logAnalyticsDestinationType: 'Dedicated'
    logs: [{ category: 'GatewayLogs', enabled: true }]
    metrics: [{ category: 'AllMetrics', enabled: true }]
  }
}

resource monitoringConnection 'Microsoft.CognitiveServices/accounts/connections@2025-04-01-preview' = {
  parent: account
  name: 'application-insights'
  properties: {
    category: 'AppInsights'
    authType: 'ApiKey'
    target: insights.id
    isSharedToAll: true
    credentials: { key: insights.properties.ConnectionString }
    metadata: { ApiType: 'Azure', ResourceId: insights.id }
  }
  dependsOn: [model]
}

output accountName string = account.name
output projectName string = project.name
output projectEndpoint string = 'https://${account.name}.services.ai.azure.com/api/projects/${project.name}'
output projectPrincipalId string = project.identity.principalId
output apimName string = apim.name
output gatewayUrl string = apim.properties.gatewayUrl
output workspaceId string = workspace.properties.customerId
