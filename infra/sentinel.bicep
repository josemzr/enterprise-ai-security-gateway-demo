@description('Existing Log Analytics workspace to onboard to Microsoft Sentinel.')
param workspaceName string

@description('Stable resource name for the APIM Content Safety analytics rule.')
param alertRuleName string = guid(resourceGroup().id, workspaceName, 'apim-content-safety-violation')

@description('Enable the scheduled analytics rule after deployment.')
param alertRuleEnabled bool = true

@description('Provision the analytics rule. Set to false for the initial Sentinel onboarding deployment.')
param deployAlertRule bool = true

@minValue(1)
@description('Minimum Content Safety blocks from the same API and client IP required in ten minutes.')
param alertMinimumRequests int = 3

resource workspace 'Microsoft.OperationalInsights/workspaces@2025-07-01' existing = {
  name: workspaceName
}

// Onboards the existing Log Analytics workspace without customer-managed-key configuration.
resource sentinelOnboarding 'Microsoft.SecurityInsights/onboardingStates@2025-09-01' = {
  scope: workspace
  name: 'default'
  properties: {
    customerManagedKey: false
  }
}

// Promotes repeated APIM llm-content-safety policy decisions into SOC alerts and incidents.
resource apimContentSafetyRule 'Microsoft.SecurityInsights/alertRules@2025-09-01' = if (deployAlertRule) {
  scope: workspace
  name: alertRuleName
  kind: 'Scheduled'
  properties: {
    displayName: 'Repeated APIM AI gateway content safety violations'
    description: 'Detects repeated requests blocked by the APIM llm-content-safety policy from the same client and API.'
    enabled: alertRuleEnabled
    query: format('''
ApiManagementGatewayLogs
| where TimeGenerated > ago(10m)
| where ApiId in ("hf-chat", "foundry-chat")
| where ResponseCode == 403
| where LastErrorReason == "ContentSafetyPolicyViolated"
  | summarize Attempts = count(), FirstSeen = min(TimeGenerated), LastSeen = max(TimeGenerated), CorrelationIds = strcat_array(make_set(CorrelationId, 20), ","), LastErrorSources = strcat_array(make_set(LastErrorSource, 5), ","), LastErrorMessage = any(LastErrorMessage), Url = any(Url), AzureResourceId = any(_ResourceId) by ApiId, OperationId, CallerIpAddress
  | where Attempts >= {0}
  | extend TimeGenerated = LastSeen, ResponseCode = 403, LastErrorReason = "ContentSafetyPolicyViolated", CorrelationId = tostring(split(CorrelationIds, ",")[0])
  | project TimeGenerated, FirstSeen, LastSeen, Attempts, ApiId, OperationId, ResponseCode, CallerIpAddress, Url, CorrelationId, CorrelationIds, LastErrorSources, LastErrorReason, LastErrorMessage, AzureResourceId
  ''', alertMinimumRequests)
    queryFrequency: 'PT10M'
    queryPeriod: 'PT10M'
    severity: 'Medium'
    triggerOperator: 'GreaterThan'
    triggerThreshold: 0
    suppressionDuration: 'PT1H'
    suppressionEnabled: false
    tactics: [
      'PrivilegeEscalation'
      'DefenseEvasion'
    ]
    techniques: []
    eventGroupingSettings: {
      aggregationKind: 'AlertPerResult'
    }
    incidentConfiguration: {
      createIncident: true
      groupingConfiguration: {
        enabled: true
        reopenClosedIncident: false
        lookbackDuration: 'PT1H'
        matchingMethod: 'Selected'
        groupByEntities: []
        groupByAlertDetails: [
          'DisplayName'
        ]
        groupByCustomDetails: [
          'ApiId'
          'CallerIpAddress'
        ]
      }
    }
    entityMappings: [
      {
        entityType: 'IP'
        fieldMappings: [
          {
            identifier: 'Address'
            columnName: 'CallerIpAddress'
          }
        ]
      }
      {
        entityType: 'AzureResource'
        fieldMappings: [
          {
            identifier: 'ResourceId'
            columnName: 'AzureResourceId'
          }
        ]
      }
    ]
    customDetails: {
      ApiId: 'ApiId'
      OperationId: 'OperationId'
      CorrelationId: 'CorrelationId'
      CorrelationIds: 'CorrelationIds'
      Attempts: 'Attempts'
      FirstSeen: 'FirstSeen'
      LastSeen: 'LastSeen'
      CallerIpAddress: 'CallerIpAddress'
      PolicyReason: 'LastErrorReason'
    }
  }
  dependsOn: [
    sentinelOnboarding
  ]
}

output sentinelWorkspaceResourceId string = workspace.id
output alertRuleResourceId string = deployAlertRule ? extensionResourceId(workspace.id, 'Microsoft.SecurityInsights/alertRules', alertRuleName) : ''
output alertRuleDisplayName string = deployAlertRule ? 'Repeated APIM AI gateway content safety violations' : ''