param apimName string

resource apim 'Microsoft.ApiManagement/service@2024-06-01-preview' existing = { name: apimName }
resource logger 'Microsoft.ApiManagement/service/loggers@2024-05-01' existing = {
  parent: apim
  name: 'azuremonitor'
}
resource argumentPolicy 'Microsoft.ApiManagement/service/policyFragments@2024-05-01' = {
  parent: apim
  name: 'validated-search-arguments'
  properties: { format: 'rawxml', value: loadTextContent('policies/tool-arguments.xml') }
}
resource api 'Microsoft.ApiManagement/service/apis@2025-09-01-preview' = {
  parent: apim
  name: 'learn-mcp-validated'
  properties: {
    displayName: 'Microsoft Learn - validated MCP arguments'
    description: 'Isolated notebook 07 argument validation experiment'
    type: 'mcp'
    #disable-next-line BCP037
    backendId: 'learn-native-backend'
    path: 'mcp/learn-validated'
    protocols: ['https']
    subscriptionRequired: false
    mcpProperties: { transportType: 'streamable' }
  }
}
var sharedPolicy = loadTextContent('policies/mcp.xml')
var governedPolicy = replace(replace(replace(replace(replace(sharedPolicy,
  '    <base />', '    <include-fragment fragment-id="public-workload-authentication" />'),
  '{{mcp-rate-limit}}', '60'), '{{allowed-tools}}', 'microsoft_docs_search'),
  'backend-id="learn-backend"', 'backend-id="learn-native-backend"'),
  '    <rewrite-uri template="/api/mcp" copy-unmatched-params="false" />', '')
// Insert after the existing method/tool checks but before credentials are stripped or a backend is selected.
var finalPolicy = replace(governedPolicy, '    <set-header name="Authorization" exists-action="delete" />',
  '    <include-fragment fragment-id="validated-search-arguments" />\n    <set-header name="Authorization" exists-action="delete" />')
resource policy 'Microsoft.ApiManagement/service/apis/policies@2024-05-01' = {
  parent: api
  name: 'policy'
  properties: { format: 'rawxml', value: finalPolicy }
  dependsOn: [argumentPolicy]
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
output mcpServerUrl string = '${apim.properties.gatewayUrl}/mcp/learn-validated'
output apiId string = api.id
