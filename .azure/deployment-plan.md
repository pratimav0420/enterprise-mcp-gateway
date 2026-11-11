# Deployment implementation

Status: Validated

## New public baseline checkpoint

### Public notebook integration - completed 2026-11-11

The user explicitly approved a separate authenticated public-test MCP route and new project
identity/connection. `public-gateway-configuration` deployed `/mcp/learn-public` (API
`learn-mcp-public`) and `governed-learn-public` with ProjectManagedIdentity/gateway audience.
Graph independently confirms new project principal `1eba06c9-cf4b-43fc-be9e-e038d8cd1327`
has Tools.Invoke on the gateway resource SP. No original private API/global policy was changed;
ARM reads and normalized XML comparison confirm the private-route policy is preserved.

All three notebooks explicitly load the isolated public context. They run as the human operator,
not the deployment SP. Live executed copies are under `.local/notebook-runs/`; source notebooks
remain output-free. The editor cell tool was unavailable, so the existing jupyter-client and
ipykernel packages executed actual cells in fresh kernels without installing dependencies.

Verified results:
- Notebook 01: initialize (MCP 2025-06-18, Microsoft Learn MCP Server 1.0.0), initialized
  notification 202, tools/list including microsoft_docs_search; no token/session ID displayed.
- Notebook 02: agent `gateway-demo-7b5b162ee666` version 1 completed a real microsoft_docs_search
  MCP call through APIM and returned Learn citations. Run `f1cadb53-4a53-42bf-aee6-e3105405df14`,
  response `resp_00812bc3ad26fe29006af4864491cc819687c2e9e46d6857ba`,
  2026-11-11 15:13:53-15:14:21 UTC; 13,423 input/714 output tokens.
- Notebook 03: APIM/frontend and Learn/backend 200/202 records in that exact run window;
  gateway trace confirms project principal and Tools.Invoke. Anonymous requests returned 401;
  forbidden microsoft_docs_fetch returned gateway 403/-32003 with matching request ID.
- Final validation: 57 Python tests, Bicep provider validation/build and PowerShell parsing passed;
  edited Python diagnostics show no error diagnostics.

Measured recovery: transport/discovery exhausted the initial public 20 requests/minute; the
public-only limit is now 60. The public model returned token-rate 429 at Standard capacity 10;
quota was 20/5000 before changing ONLY that model to 50. Its Bicep default now matches.
Responses cap output at 1,500 tokens. Windows MSI batch-wrapper token timeouts were reproduced;
Python now invokes the same bundled CLI Python entry point as the existing PowerShell helper,
with bounded timeout and no token output. Non-Windows retains AzureCliCredential.

This proves public HTTPS identity-governed MCP through APIM, not private routing or per-user
SaaS delegation. No VM/jump host/new data dependencies were added. Old resources remain billable.
Wrong-principal/audience and controlled rate/wire-level stripping tests remain separate work.

### Historical public provisioning and model-only probe

User explicitly approved a new public Foundry test, not a jump host or an in-place network change.
`public-foundry-baseline` provisioned `ai-public-pzjdojrh747pm`, project `public-demo`, and the
same gpt-4.1-mini model (Standard capacity 10) in the existing Sweden Central demo RG.
The deployment includes scoped human/project inference permissions and project Foundry User.
It has public network access, defaultAction Allow, Entra-only authentication, no VNet injection,
no private endpoints and no new customer-managed Storage/Cosmos/Search. No existing resource,
identity, APIM policy or old azd environment value was replaced.

Provider validation and 38 Python regressions passed. The first public request reached authorization,
not the old firewall denial. ARM role-definition inspection showed Azure AI Developer lacks the
current agent action; Foundry User contains the required data actions. The correct project-scoped
role was applied and verified in ARM. The initial Developer assignment remains on this new project;
its removal is a separately reviewed least-privilege cleanup, not performed implicitly.

Actual human probe at 2026-11-11 05:41 UTC:
- Agent listing: passed.
- Native model response: `PUBLIC_FOUNDRY_OK`.
- Response ID: `resp_079ea512ba7f32c0006af4002fe9b88197afe8ed4b99f4cd32`.
- Project endpoint: `https://ai-public-pzjdojrh747pm.services.ai.azure.com/api/projects/public-demo`.
- Result persisted under ignored `.local/public-foundry-result.json`.
- No MCP call has run in this public baseline. Agent creation/invocation with tools is not claimed.

The installed azd extension setup failed on its missing azure.ai.agents dependency; no CLI upgrade
was attempted. This control-plane test uses the already-installed CLI/Bicep and existing Python SDK.
The original private azd context remains unchanged. The later approved public route and notebook
results are recorded above; the older model-only probe was not itself MCP proof.

## Original private execution checkpoint

Runtime acceptance: Blocked on operator connectivity.

Updated with actual runtime checks at 2026-11-11 05:11 UTC.
The approved scope is unchanged: Sweden Central, existing demo RG, APIM Developer with an
inbound private endpoint and no injection, native Foundry model, project-MI MCP authentication,
public Learn backend and human laptop notebooks. Model gateway, other clients, Salesforce,
enforced egress and HA/DR are not being added.

The original deployment `foundry-apim-demo-1794367742` failed on concurrent Foundry account
writes. After serialization and native azd certificate authentication, the retry
`foundry-apim-demo-1794371626` Succeeded. The Foundry project/capability host, dependencies,
APIM Developer and private endpoints are provisioned. The `gateway-configuration` deployment
and complete postprovision hook subsequently succeeded: gateway identity, runtime role assignment,
policies, Learn proxy and project MCP connection are configured. `DEMO_READY=true` is a
configuration-completion flag, not proof of live acceptance. No provisioning command is running.

Fresh-process human notebook configuration now loads after resolving the Windows CLI launcher;
37 Python regressions pass. Real agent creation and read-only listing both return HTTP 403
`Access denied due to Virtual Network/Firewall rules`. No successful agent creation or MCP call
has occurred. The current process IPv4 and deployed allowlist both equal `108.18.229.159`.
The Foundry account is Succeeded, public access Enabled, default action Deny, bypass None.
Operator DNS resolves the public address `51.12.73.214`. Agent-list request ID:
`679a84d6-fc59-461d-b63d-1c8e204fe904`, 2026-11-11 05:11 UTC.
The bounded AzureDiagnostics query succeeded but returned no Foundry rows; it proves no flow.
Resource Health lookup was inconclusive (409/AuthError); no provider registration was changed.

The [current Agent Service networking matrix](https://learn.microsoft.com/azure/foundry/agents/concepts/networking-options)
lists private-endpoint inbound access for BYO-VNet agent setups. The approved public laptop
exception was an unverified composition assumption, not established agent connectivity.
Next: obtain an explicit operator-access decision, preferably existing VNet connectivity,
then verify private DNS and retry the existing agent/MCP test. VPN/new runners were excluded
from the approved slice and must not be added implicitly. Do not broaden public access,
change identities/roles, or redeploy foundation to mask this blocker. Resources remain billable.
Validated refers to predeployment checks; runtime acceptance remains blocked.

The following launcher and identity narratives contain historical detail; this checkpoint is
the authoritative execution position.

### Historical resume after reconciliation

The corrected revision's azure-validate workflow completed through UpdateStatus. The user
authorized continuation in the same environment. Two azd CLI-bridge attempts failed before
applying resources: first during current-principal metadata resolution, then during subscription
validation. Direct CLI Graph/ARM authentication and deployment-SP identity checks still passed.
The documented AZURE_PRINCIPAL_ID was populated from the Graph-verified deployment SP object ID.

The isolated azd profile now uses native certificate authentication (`auth.useAzCliAuth=false`)
with the same approved client/tenant/certificate. Native azd login and check-status both report
the intended deployment SP. CLI hooks retain their separate isolated SP CLI context. No role,
certificate, deployment scope, public access rule or identity principal was changed. The current
provisioning attempt used that native azd profile and subsequently succeeded, as recorded above.
Runtime acceptance is blocked separately on operator connectivity.

## Resolved launcher correction - history

The operator installed Bicep v0.49.2 in the isolated SP context. Preflight now fails with
`?$select was unexpected at this time` at the native-command wrapper, before Graph can evaluate
the request. Investigate Windows az.cmd argument handling, reproduce the failing Graph URL,
and correct the shared invocation path with regression coverage. Keep the approved SP,
certificate, tenant, subscription, region and network design unchanged. No new privileges,
auth-policy relaxation or application provisioning is authorized by this correction.
Verify real read-only SP preflight before asking the operator to retry again.

The exact failing Graph URL was reproduced locally. The installed MSI az.cmd expands arguments
inside a batch IF block, reparsing parentheses and shell metacharacters. The shared helper now
invokes that installation's own Python with the same -IBm azure.cli entry point and preserves
its installer marker, authentication directory and caller settings. It does not use project Python
or change credentials. Non-Windows/non-batch CLI and non-Azure commands retain their existing path.

Verified after the correction:
- 8 real-process command argument tests pass, including the exact Graph URL, ampersands,
  dollar signs, quotes, spaces, empty strings, legacy PowerShell argument mode and nonzero exits.
- 18 deployment-identity and 11 model/quota regressions pass; 31 Python tests pass (68 total).
- Actual read-only Test-Preflight.ps1 PASSES using the configured SP certificate login/cache.
  Graph application grants, account identity, RG ownership, provider registrations, catalog and
  quota checks succeeded. No setup bypass, role escalation or resource provisioning was used.
- ARM role-assignment reads confirm subscription Contributor and an RG-scoped role assignment;
  resolve/check the latter's role definition as part of the validation handoff.
- Full azd preview now succeeds under the SP. Provider-level ARM validation also returns
  provisioningState Succeeded and error null. No application resources were created.
- Official azure.yaml schema validation passes; both Bicep entry points build. azd's auth
  check reports the intended SP. Current subscription policy assignments were retrieved;
  no policy denial occurred in provider validation. Live runtime proof is still pending.

The older blockers and proof below are historical where superseded by this verified state.

## Section 7: Validation Proof

### Ordering correction revalidation - 2026-11-11, after 04:04 UTC

| Check | Command / evidence | Result |
| --- | --- | --- |
| Corrected Bicep | `az bicep build --file infra/main.bicep --outfile .local/main.json` | Passed |
| Regression suite | `.venv/Scripts/python.exe -m unittest discover -s tests -v` | 32 passed, including child-write serialization |
| Compiled ARM graph | Inspect nested foundation template dependencies | model -> monitoring connection -> project confirmed |
| Corrected provider validation | `az deployment sub validate --name foundry-apim-ordering-preflight --validation-level Provider` | Succeeded; error null |
| Corrected preview | `azd provision --preview --no-prompt` | Succeeded; existing environment reused, project Create, other resources Skip/Modify; no deletes |
| Static role review | Existing resource-scoped operator/runtime assignments in foundation.bicep | Unchanged; ordering fix adds no privilege |
| Workflow position | azure-validate workflow through proof/error resolution and UpdateStatus | Corrected revision Validated; live retry/acceptance still required |

The first validation attempt was blocked by DeploymentActive while the original foundation
deployment was still running. After it settled Failed, validation and preview succeeded.

### Initial predeployment proof

Commands used the approved subscription/tenant, `.local\sp-azure` CLI configuration and
`.local\azd-config` azd configuration; no credential values were printed.

| Check | Command / evidence | Result |
| --- | --- | --- |
| Real SP preflight | `pwsh -File .\scripts\Test-Preflight.ps1` | Passed |
| Manifest schema | Azure MCP `validate_azure_yaml` on azure.yaml | Valid against official stable schema |
| azd version/auth | `azd version`; `azd auth login --check-status` | 1.22.5; intended SP logged in |
| Full resource preview | `azd provision --preview --no-prompt` | Succeeded; expected creates and demo RG update only |
| Provider validation | `az deployment sub validate --validation-level Provider` using compiled main.json and generated non-secret SP parameters | Succeeded; error null |
| Bicep compilation | `az bicep build` on both entry points | Passed |
| Python tests | `.venv\Scripts\python.exe -m unittest discover -s tests -v` | 31 passed |
| Launcher regressions | `pwsh -File .\tests\Test-CommandInvocation.ps1` | 8 passed against real CLI processes |
| Identity/quota regressions | `Test-DeploymentIdentity.ps1`; `Test-ModelQuota.ps1` | 18 and 11 passed |
| PowerShell syntax | Parser checks on lifecycle/regression scripts | Passed |
| Bootstrap RBAC | ARM assignment reads and exact role-definition lookup | Subscription Contributor; demo-RG RBAC Administrator |
| Policy checks | Applicable subscription assignments plus provider validation | Three Defender initiatives; no validation denial |
| Static runtime RBAC review | foundation.bicep role relationships and Configure-Identity.ps1 | Correct current-slice scopes/data-plane roles; project Tools.Invoke only |

These are predeployment proofs. Runtime app writes, private endpoint transport, effective
provisioned roles, live agent/MCP acceptance and cleanup remain unproven until deployment.

### Requested compatibility check before billable provisioning

Rechecked official Foundry MCP endpoint/authentication/private-network guidance and APIM
inbound private endpoint guidance against the Bicep on 2026-11-11. Developer supports the
chosen Gateway private endpoint, and the template does not combine it with forbidden classic
VNet injection. APIM private DNS is linked to the injected Foundry VNet; agent and endpoint
subnets use the appropriate delegation/separation. ProjectManagedIdentity plus the custom
gateway audience is a documented authentication capability.

The Foundry private MCP reference specifically demonstrates internal Container Apps, so this
check does not promote our exact APIM composition from conditional to live-certified.
The additional provider prerequisites named by the Foundry network guide were read back:
Microsoft.ContainerService, Microsoft.MachineLearningServices and Microsoft.KeyVault are
all Registered. No registration, new role grants, new dependencies or application provisioning
was performed during this documentation/read-only compatibility check.

## Current identity revision

### Authorized provisioning in progress

The user confirmed subscription `ME-MngEnvMCAP070665-prvalava-1`
(`ab13a150-25a0-40d8-a73b-c4e3ecdda27b`), Sweden Central and the existing empty
`rg-foundry-apim-mcp-demo` through the deployment confirmation form.
`azd provision --no-prompt` is running with the isolated SP CLI/azd configuration.
Subscription deployment: `foundry-apim-demo-1794367742`.
Preprovision preflight passed again. Network, Log Analytics, Application Insights, Storage and
Cosmos creation succeeded; Foundry, Search and APIM creation were still running with no failed
foundation operation at the first operation-state read. Postprovision identity/gateway configuration,
effective runtime roles and private MCP acceptance remain pending.
The separate human operator session successfully acquired a Foundry token without exposing
the token or using deployment credentials; this is not a runtime acceptance result.

### First provisioning failure and ordering correction

The azd process exited with `AzureCLICredential: exit status 1`, but the subscription ARM
deployment was independently read back as Running. Foundry account and model creation succeeded.
The actual failed project operation reports `RequestConflict`: another operation was in progress
on the Foundry account. Model deployment, monitoring connection and project operations started
concurrently. This is not an access-denied result and does not justify more deployer privileges.
The foundation now orders account child writes as model -> monitoring connection -> project.
A regression covers both dependency edges. Compile/test/provider revalidation of this revision
and a retry after the original server-side deployment settles are required before claiming a fix.

The user approved using a dedicated deployment SP and identified their existing MngEnv administrator
as the bootstrap administrator. A user account is not an SP and its permissions are not inherited
by a newly created SP. The operator has now created the deployment app/SP and run Graph
administrator consent without an error. Supplied non-secret identifiers are recorded locally:
client ID 3175d7ce-a17e-40f8-968f-5f261478b8fe and
SP object ID b3aca8c9-0102-482b-9003-980c034b9469.
The operator has created a 90-day certificate with its private PEM outside the workspace.
No private key was inspected or copied. Azure RBAC and actual app-only grants remain unverified.
Update: the operator's second isolated SP login and subscription selection succeeded.
The first attempt's no-subscriptions error may reflect RBAC propagation; it was not reproduced
on retry. Preflight now stops at missing Bicep in the isolated Azure CLI directory.
Read-only local inspection confirms the default human CLI has Bicep but `.local\sp-azure\bin`
does not. Install the tested v0.49.2 in that context, then resume live identity/RBAC checks.

Add an explicit servicePrincipal deployment mode that validates the signed-in automation identity
and its granted Graph application permissions, without using the delegated /me endpoint.
Preserve the legacy user deployment mode; keep human notebook credentials and the Foundry project
runtime managed identity separate. Recommend a certificate for local deployment and document
administrator provisioning/consent plus Azure RBAC. Do not generate keys, grant broad permissions
or create tenant objects automatically. Create deferred-work.md and ignore it as requested.
Implementation and documentation are complete. SP mode is selected in the local azd environment,
with the approved tenant and operator-supplied SP identifiers. The operator generated the credential
separately; no private key or credential material is stored in this plan or azd configuration.
The earlier missing-client-ID gate is now satisfied. Re-run live preflight only after certificate
authentication and Azure RBAC setup; full SP validation remains gated on that bootstrap completion.

The user also requested visible notebook output. Notebook 01's first status cell was actually
executed in a Jupyter kernel using the project .venv and its credential-free stdout saved.
The user selected the working .venv kernel, and the status cell subsequently executed directly
in the notebook editor. Refresh it after the identifier update; DEMO_READY remains false.
No live results were invented and no new environment/packages were created.

The approved architecture and scope are in [demo-plan](../demo-plan.md).
The user's latest direction supersedes the earlier no-azd choice: use Azure Developer CLI
with Bicep, then run the three notebooks locally from the selected azd environment.

- Subscription: the selected enabled/default signed-in subscription.
- Region: Sweden Central; do not silently substitute another region.
- Resource group: rg-foundry-apim-mcp-demo.
- Networking: selected-IP laptop ingress; APIM Developer inbound private endpoint, no APIM VNet
  injection/outbound integration. Public Learn backend; private Foundry dependencies.
- Identity: Entra workload authentication with Tools.Invoke; no credentials forwarded to Learn.
- Backend: Microsoft Learn MCP; Salesforce later.
- Availability/DR: excluded. Enforced egress: deferred.
- Delivery: azd/Bicep, explicit provisioning hooks, SDK helpers, three notebooks, focused tests.
- User approved APIM Developer for this non-production demo, provided the scenario works; no SLA.
- Current scope is MCP-first: native Foundry model; model-through-APIM is deferred.
- Preserve private MCP gateway access and IP-restricted laptop ingress. Developer networking
  requires reviewed subnet/NSG/private-endpoint changes, not a SKU-only substitution.
- Tenant application changes approved; operator IP detected with permission and contact email confirmed.
- No billable resources have been provisioned. Validate the revised topology before deployment.

Validation must distinguish local build checks from live private-path and managed-agent proof.

Local checks completed:

- Both revised Bicep entry points compile without warnings/errors.
- All PowerShell scripts parse; native-command wrapper smoke test passes.
- azd loads the project; provision preview is supported by the installed version.
- 19 focused Python tests and 11 PowerShell quota checks pass, including SDK serialization, notebook Python/XML structure,
  failure behavior, credential destination checks and evidence criteria.
- Isolated notebook dependencies restore successfully; pip reports no broken requirements.

The azd environment foundry-apim-demo is initialized with the approved subscription, Sweden Central,
detected operator IP, confirmed contact email, operator object ID and explicit cost/tenant approvals.
Candidate model: gpt-4.1-mini version 2025-04-14, Standard capacity 10. Catalog declares agentsV2;
quota uses catalog usageName OpenAI.Standard.gpt4.1-mini, not the hyphenated model name.
Official Agent Service regional guidance lists Sweden Central. The private APIM MCP composition
and selected deployment still require provider validation and live proof.
No resources were provisioned.
The MCP proxy is an HTTP API, not a native MCP catalog registration. Live transport/policy/provider
validation and agent-to-private-gateway proof have not run.

## All validation checks pass

- [x] Complete recipe checks for the current deployment-SP/Windows-launcher revision.
  - [x] 1. AZD Installation: installed CLI runs environment commands.
  - [x] 2. Schema Validation: Azure MCP validates azure.yaml against the official stable schema.
  - [x] 3. Environment Setup: intended environment, SP mode, tenant/client IDs, isolated Bicep and certificate login verified.
  - [x] 4. Authentication Check: azd reports the configured SP; actual Graph/ARM preflight passes.
  - [x] 5. Subscription/Location Check: previously approved subscription/Sweden Central retained.
  - [x] 6. Aspire Pre-Provisioning Checks: not applicable.
  - [x] 7. Provision Preview: azd preview succeeds as SP; ARM provider validation Succeeded/error null.
  - [x] 8. Build Verification: 31 Python, 18 deployment-identity, 11 model/quota and 8 real-process
        command checks pass. Both Bicep builds and all PowerShell script syntax checks pass.
  - [x] 9. Docker Build Context Validation: not applicable.
  - [x] 10. Package Validation: not applicable; infrastructure-only project.
  - [x] 11. Azure Policy Validation: three applicable Defender initiatives retrieved; no provider-validation denial.
  - [x] 12. Aspire Post-Provisioning Checks: not applicable.

Current recipe checks pass using actual app-only authentication, not the historical human identity.
No failed check was bypassed. Recipe checks, builds, static role review, command/result proof
and error resolution have been recorded through the prescribed azure-validate workflow.
Notebook 01's local setup status is not a live runtime pass.
The earlier missing-client-ID and Bicep errors are resolved; no application deployment has run.

### Current local proof

| Check | Result |
| --- | --- |
| Python tests, including notebook sources and safe saved output | 31 passed |
| PowerShell deployment identity regressions | 18 passed |
| Model/quota regressions | 11 passed |
| PowerShell lifecycle/regression syntax | Passed |
| Real-process CLI argument roundtrips/error handling | 8 passed |
| Actual read-only SP preflight | Passed |
| Actual azd preview as SP | Succeeded; expected creates and demo RG update only |
| ARM provider validation as SP | Succeeded; error null |
| Current official azure.yaml schema | Passed |
| Notebook setup-status execution | Succeeded in project .venv; real stdout persisted, 2026-11-11T02:36:39Z |
| SP authentication and actual Graph grant inventory | Passed |
| Runtime Graph writes, ARM provisioning, agent/MCP acceptance | Not run; still require deployment/live proof |

## Historical pre-SP validation checks

- [x] Complete predeployment azd validation (live deployment/acceptance still pending).
  - [x] 1. AZD Installation: installed version loads the project and supports provision preview.
  - [x] 2. Schema Validation: Azure MCP validates azure.yaml against the official stable schema.
  - [x] 3. Environment Setup: foundry-apim-demo initialized; required operator/model inputs configured.
  - [x] 4. Authentication Check: status check was insufficient; native azd token expired on ARM
        access. Azure CLI ARM token refresh succeeds. Preview is using the supported CLI-auth
        option in isolated .local/azd-config, leaving global configuration unchanged. azd preview succeeds.
  - [x] 5. Subscription/Location Check: approved subscription and Sweden Central bound;
        official region guidance reviewed. Runtime composition still requires live acceptance.
  - [x] 6. Aspire Pre-Provisioning Checks: not applicable (not an Aspire project).
  - [x] 7. Provision Preview: azd reports the expected creates. Additional ARM subscription
        provider validation succeeds after fixing the network-injection subnet ID:
        foundry-apim-preflight, provisioningState Succeeded, error null.
  - [x] 8. Build Verification: both Bicep entry points compile; 19 Python and 11 quota checks pass.
  - [x] 9. Docker Build Context Validation: not applicable (no container services).
  - [x] 10. Package Validation: not applicable (infrastructure-only azd project; notebooks run locally).
  - [x] 11. Azure Policy Validation: applicable subscription assignments retrieved (three Defender
        initiatives); provider-level validation reports no policy denial. This is not a full
        compliance certification; deployment/runtime effects remain subject to live verification.
  - [x] 12. Aspire Post-Provisioning Checks: not applicable (not an Aspire project).

## Role Assignment Verification

- Status: statically verified for the unchanged MCP-first resource/identity relationships.
- Project identity: model inference on the dedicated Foundry account; Blob Data Contributor,
  Search Service Contributor/Index Data Contributor and Cosmos management/data roles on dependencies.
- Account runtime: blob/search data operations scoped to dedicated dependencies.
- Operator: Azure AI Developer on the project; Log Analytics Reader on the dedicated workspace.
- Gateway application: only Tools.Invoke assigned to the project identity; operator delegated scope
  still requires the exact operator object ID. APIM/Search identities have no standalone permissions
  because this phase has no authenticated downstream Learn or model call from APIM.
- The previous human deployer's subscription Owner and directory Global Administrator memberships
  were observed; these are not the new SP's grants. The newly created SP does not inherit those rights.
- Actual effective roles and end-to-end authorization must be checked after deployment.
- Deployment bootstrap, verified separately using ARM reads: Contributor on the approved
  subscription, Role Based Access Control Administrator on only the dedicated demo RG.
  These bootstrap grants are not runtime data-plane permissions. No new grants were created
  during the launcher correction or validation.

## Section 7: Historical pre-SP Validation Proof

| Check | Command | Result |
| --- | --- | --- |
| Model/provider/identity preflight | pwsh -File scripts/Test-Preflight.ps1 | Passed |
| azd preview | azd provision --preview --no-prompt (isolated CLI auth config) | Succeeded; expected creates only |
| Provider validation | az deployment sub validate --name foundry-apim-preflight with selected environment parameters | Succeeded; error null |
| Foundation build | az bicep build --file infra/main.bicep | Passed |
| Gateway build | az bicep build --file infra/gateway.bicep | Passed |
| Python tests | .venv/Scripts/python.exe -m unittest discover -s tests -q | 19 passed |
| Model/quota regression | pwsh -File tests/Test-ModelQuota.ps1 | 11 passed |
| Policy review | az policy assignment list at approved subscription, including inherited scopes | Three Defender initiatives; no provider-validation denial |
| Roles | Static review of foundation and tenant scripts | Recorded above |

November 10, 2026: live script preflight passes; azd preview succeeds; ARM subscription provider
validation succeeds; local builds/tests pass. The preview by itself missed an unresolved
module-output subnet reference that provider validation rejected; the template now uses a
deterministic subnet resource ID with an explicit network dependency.
Fresh-deployment private MCP reachability, Foundry capability-host provisioning, APIM policy
compilation and notebook execution remain unproven until deployment and live acceptance tests.

## Deployment attempt

The approved azd provision command was attempted twice after successful validation. Both attempts
stopped in the preprovision hook, before resource creation: the operator identity lookup
`az ad signed-in-user show` is rejected by Microsoft Graph with the Entra CAE challenge
`InteractionRequired / TokenCreatedWithOutdatedPolicies`. ARM reads still work. A subsequent
`az group exists` returns false for rg-foundry-apim-mcp-demo, confirming no demo group was created.

Do not skip the identity check, use a stale ID as proof, relax access policies or bypass the tenant
gate. Fresh interactive Microsoft Graph authentication is required, for example:

```powershell
az login --tenant ed244546-f48e-4572-a767-d6d2a521a7c5 --scope https://graph.microsoft.com/.default
az account set --subscription ab13a150-25a0-40d8-a73b-c4e3ecdda27b
az ad signed-in-user show --query id -o tsv
```

Only when the Graph lookup succeeds for the configured operator should preflight/validation and
deployment resume. No tenant objects were created and DEMO_READY remains false.

### Follow-up authentication investigation

The user authorized continuing. Two actual interactive sign-in commands were launched and
completed with exit code 0: a Graph-scoped login and then a login with the exact base64 claims
challenge returned by Graph's WWW-Authenticate header (`az login --claims-challenge`).
Neither resolved the resource rejection. No authentication policy was disabled and no preflight
identity check was bypassed.

Latest diagnostic evidence: Microsoft Graph GET /v1.0/me returns HTTP 401,
InvalidAuthenticationToken / InteractionRequired / TokenCreatedWithOutdatedPolicies.
Graph request ID: c07d5953-6d23-4cca-8a32-d2d2c04b6551.
Response date: 2026-11-11 02:10:21 UTC.
The demo resource group still does not exist. Repeated ordinary sign-ins are not a proven fix.
Tenant sign-in/Conditional Access diagnostics are required before another deployment attempt.
