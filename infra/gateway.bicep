param apimName string
param accountName string
param projectName string
param projectPrincipalId string
param operatorObjectId string
param operatorPublicIp string
param gatewayApplicationId string
param gatewayResourceUri string
@allowed(['microsoft_docs_search', 'microsoft_docs_search,microsoft_docs_fetch'])
param allowedTools string = 'microsoft_docs_search'
@minValue(1)
@maxValue(60)
param mcpRateLimit int = 20

resource apim 'Microsoft.ApiManagement/service@2024-05-01' existing = { name: apimName }
resource account 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' existing = { name: accountName }
resource project 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' existing = {
  parent: account
  name: projectName
}

var settings = [
  { name: 'operator-ip', value: operatorPublicIp }
  { name: 'agent-subnet-start', value: '10.72.0.0' }
  { name: 'agent-subnet-end', value: '10.72.0.255' }
  { name: 'tenant-id', value: tenant().tenantId }
  { name: 'gateway-audience', value: gatewayApplicationId }
  { name: 'operator-principal', value: operatorObjectId }
  { name: 'project-principal', value: projectPrincipalId }
  { name: 'allowed-tools', value: allowedTools }
  { name: 'mcp-rate-limit', value: string(mcpRateLimit) }
]
resource namedValues 'Microsoft.ApiManagement/service/namedValues@2024-05-01' = [
  for setting in settings: {
    parent: apim
    name: setting.name
    properties: { displayName: setting.name, value: setting.value, secret: false }
  }
]
resource authentication 'Microsoft.ApiManagement/service/policyFragments@2024-05-01' = {
  parent: apim
  name: 'workload-authentication'
  properties: { format: 'rawxml', value: loadTextContent('policies/authentication.xml') }
  dependsOn: [namedValues]
}
resource globalPolicy 'Microsoft.ApiManagement/service/policies@2024-05-01' = {
  parent: apim
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: '<policies><inbound><include-fragment fragment-id="workload-authentication" /></inbound><backend><forward-request /></backend><outbound /><on-error /></policies>'
  }
  dependsOn: [authentication]
}
resource learnBackend 'Microsoft.ApiManagement/service/backends@2024-05-01' = {
  parent: apim
  name: 'learn-backend'
  properties: {
    protocol: 'http'
    url: 'https://learn.microsoft.com'
    tls: { validateCertificateChain: true, validateCertificateName: true }
  }
}
resource mcpApi 'Microsoft.ApiManagement/service/apis@2024-05-01' = {
  parent: apim
  name: 'learn-mcp'
  properties: {
    displayName: 'Governed Microsoft Learn MCP (transparent HTTP proxy)'
    path: 'mcp/learn'
    protocols: ['https']
    subscriptionRequired: false
    serviceUrl: 'https://learn.microsoft.com/api/mcp'
  }
}
resource mcpOperations 'Microsoft.ApiManagement/service/apis/operations@2024-05-01' = [
  for method in ['POST', 'GET', 'DELETE']: {
    parent: mcpApi
    name: toLower(method)
    properties: { displayName: method, method: method, urlTemplate: '/' }
  }
]
resource mcpPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-05-01' = {
  parent: mcpApi
  name: 'policy'
  properties: { format: 'rawxml', value: loadTextContent('policies/mcp.xml') }
  dependsOn: [globalPolicy, mcpOperations, learnBackend]
}
resource monitorLogger 'Microsoft.ApiManagement/service/loggers@2024-05-01' = {
  parent: apim
  name: 'azuremonitor'
  properties: { loggerType: 'azureMonitor', isBuffered: false }
}
resource diagnostics 'Microsoft.ApiManagement/service/apis/diagnostics@2024-05-01' = [
  for api in ['learn-mcp']: {
    name: '${apim.name}/${api}/azuremonitor'
    properties: {
      loggerId: monitorLogger.id
      alwaysLog: 'allErrors'
      sampling: { samplingType: 'fixed', percentage: 100 }
      verbosity: 'information'
      frontend: { request: { body: { bytes: 0 }, headers: [] }, response: { body: { bytes: 0 }, headers: [] } }
      backend: { request: { body: { bytes: 0 }, headers: [] }, response: { body: { bytes: 0 }, headers: [] } }
    }
    dependsOn: [mcpApi]
  }
]
resource mcpConnection 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: project
  name: 'governed-learn'
  properties: {
    #disable-next-line BCP036
    category: 'RemoteTool'
    target: '${apim.properties.gatewayUrl}/mcp/learn'
    #disable-next-line BCP036
    authType: 'ProjectManagedIdentity'
    #disable-next-line BCP037
    audience: gatewayResourceUri
    isSharedToAll: false
    metadata: { ApiType: 'Azure' }
  }
  dependsOn: [mcpPolicy]
}

output MCP_SERVER_URL string = mcpConnection.properties.target
output MCP_CONNECTION_ID string = mcpConnection.id
