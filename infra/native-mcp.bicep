param apimName string
param accountName string
param projectName string
param gatewayResourceUri string

// Follow the external streamable MCP sample, not the REST-to-MCP conversion pattern.
resource apim 'Microsoft.ApiManagement/service@2024-06-01-preview' existing = { name: apimName }
resource account 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' existing = { name: accountName }
resource project 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' existing = {
  parent: account
  name: projectName
}
resource logger 'Microsoft.ApiManagement/service/loggers@2024-05-01' existing = {
  parent: apim
  name: 'azuremonitor'
}

resource backend 'Microsoft.ApiManagement/service/backends@2024-06-01-preview' = {
  parent: apim
  name: 'learn-native-backend'
  properties: {
    protocol: 'http'
    url: 'https://learn.microsoft.com/api/mcp'
    tls: { validateCertificateChain: true, validateCertificateName: true }
  }
}
resource api 'Microsoft.ApiManagement/service/apis@2025-09-01-preview' = {
  parent: apim
  name: 'learn-mcp-native'
  properties: {
    displayName: 'Microsoft Learn - native MCP registration'
    description: 'Isolated notebook 04 native MCP experiment'
    type: 'mcp'
    #disable-next-line BCP037
    backendId: backend.name
    path: 'mcp/learn-native'
    protocols: ['https']
    subscriptionRequired: false
    mcpProperties: { transportType: 'streamable' }
  }
}
var sharedPolicy = loadTextContent('policies/mcp.xml')
var nativePolicy = replace(replace(replace(replace(replace(sharedPolicy,
  '    <base />', '    <include-fragment fragment-id="public-workload-authentication" />'),
  '{{mcp-rate-limit}}', '60'), '{{allowed-tools}}', 'microsoft_docs_search'),
  'backend-id="learn-backend"', 'backend-id="learn-native-backend"'),
  '    <rewrite-uri template="/api/mcp" copy-unmatched-params="false" />', '')
resource policy 'Microsoft.ApiManagement/service/apis/policies@2024-05-01' = {
  parent: api
  name: 'policy'
  properties: { format: 'rawxml', value: nativePolicy }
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
  name: 'governed-learn-native'
  properties: {
    #disable-next-line BCP036
    category: 'RemoteTool'
    target: '${apim.properties.gatewayUrl}/mcp/learn-native'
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
output nativeApiId string = api.id
