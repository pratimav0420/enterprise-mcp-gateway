param location string
param tags object
param suffix string

resource nsgs 'Microsoft.Network/networkSecurityGroups@2024-05-01' = [
  for name in ['agents']: {
    name: 'nsg-${name}-${suffix}'
    location: location
    tags: tags
  }
]

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-demo-${suffix}'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: ['10.72.0.0/16']
    }
    subnets: [
      {
        name: 'agents'
        properties: {
          addressPrefix: '10.72.0.0/24'
          networkSecurityGroup: { id: nsgs[0].id }
          delegations: [
            {
              name: 'foundry'
              properties: { serviceName: 'Microsoft.App/environments' }
            }
          ]
        }
      }
      {
        name: 'endpoints'
        properties: {
          addressPrefix: '10.72.2.0/24'
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

output vnetId string = vnet.id
output agentSubnetId string = '${vnet.id}/subnets/agents'
output endpointSubnetId string = '${vnet.id}/subnets/endpoints'
