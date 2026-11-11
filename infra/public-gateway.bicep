param apimName string
param accountName string
param projectName string
param projectPrincipalId string
param operatorObjectId string
param gatewayApplicationId string
param gatewayResourceUri string

resource apim 'Microsoft.ApiManagement/service@2024-05-01' existing = { name: apimName }
resource account 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' existing = { name: accountName }
resource project 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' existing = {
  parent: account
  name: projectName
}
resource logger 'Microsoft.ApiManagement/service/loggers@2024-05-01' existing = {
  parent: apim
  name: 'azuremonitor'
}

var settings = [
  { name: 'public-tenant-id', value: tenant().tenantId }
  { name: 'public-gateway-audience', value: gatewayApplicationId }
  { name: 'public-operator-principal', value: operatorObjectId }
  { name: 'public-project-principal', value: projectPrincipalId }
  { name: 'public-allowed-tools', value: 'microsoft_docs_search' }
  { name: 'public-mcp-rate-limit', value: '60' }
]
resource namedValues 'Microsoft.ApiManagement/service/namedValues@2024-05-01' = [
  for setting in settings: {
    parent: apim
    name: setting.name
    properties: { displayName: setting.name, value: setting.value, secret: false }
  }
]

var privateAuth = loadTextContent('policies/authentication.xml')
var ipFilter = substring(privateAuth, indexOf(privateAuth, '  <ip-filter'), indexOf(privateAuth, '  <validate-azure-ad-token') - indexOf(privateAuth, '  <ip-filter'))
var publicAuth = replace(replace(replace(replace(replace(privateAuth, ipFilter, ''), '{{tenant-id}}', '{{public-tenant-id}}'), '{{gateway-audience}}', '{{public-gateway-audience}}'), '{{operator-principal}}', '{{public-operator-principal}}'), '{{project-principal}}', '{{public-project-principal}}')
resource authentication 'Microsoft.ApiManagement/service/policyFragments@2024-05-01' = {
  parent: apim
  name: 'public-workload-authentication'
  properties: { format: 'rawxml', value: publicAuth }
  dependsOn: [namedValues]
}

resource api 'Microsoft.ApiManagement/service/apis@2024-05-01' = {
  parent: apim
  name: 'learn-mcp-public'
  properties: {
    displayName: 'Public Foundry - governed Learn MCP test'
    path: 'mcp/learn-public'
    protocols: ['https']
    subscriptionRequired: false
    serviceUrl: 'https://learn.microsoft.com/api/mcp'
  }
}
resource operations 'Microsoft.ApiManagement/service/apis/operations@2024-05-01' = [
  for method in ['POST', 'GET', 'DELETE']: {
    parent: api
    name: toLower(method)
    properties: { displayName: method, method: method, urlTemplate: '/' }
  }
]

// This API explicitly replaces inherited private ingress with full public-route authentication.
var apiPolicy = replace(replace(replace(loadTextContent('policies/mcp.xml'), '    <base />', '    <include-fragment fragment-id="public-workload-authentication" />'), '{{mcp-rate-limit}}', '{{public-mcp-rate-limit}}'), '{{allowed-tools}}', '{{public-allowed-tools}}')
resource policy 'Microsoft.ApiManagement/service/apis/policies@2024-05-01' = {
  parent: api
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: apiPolicy
  }
  dependsOn: [operations, authentication]
}
resource diagnostics 'Microsoft.ApiManagement/service/apis/diagnostics@2024-05-01' = {
  parent: api
  name: 'azuremonitor'
  properties: {
    loggerId: logger.id
    alwaysLog: 'allErrors'
    sampling: { samplingType: 'fixed', percentage: 100 }
    verbosity: 'information'
    frontend: { request: { body: { bytes: 0 }, headers: [] }, response: { body: { bytes: 0 }, headers: [] } }
    backend: { request: { body: { bytes: 0 }, headers: [] }, response: { body: { bytes: 0 }, headers: [] } }
  }
}
resource connection 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: project
  name: 'governed-learn-public'
  properties: {
    #disable-next-line BCP036
    category: 'RemoteTool'
    target: '${apim.properties.gatewayUrl}/mcp/learn-public'
    #disable-next-line BCP036
    authType: 'ProjectManagedIdentity'
    #disable-next-line BCP037
    audience: gatewayResourceUri
    isSharedToAll: false
    metadata: { ApiType: 'Azure' }
  }
  dependsOn: [policy]
}

output mcpServerUrl string = connection.properties.target
output mcpConnectionId string = connection.id
