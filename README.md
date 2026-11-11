# Foundry agents through an enterprise APIM gateway

Azure Developer CLI provisions Bicep infrastructure and configures the gateway. Three local
VS Code notebooks inspect configuration, invoke the Foundry agent and show observed flow evidence.
Microsoft Learn MCP is the first backend; Salesforce is a later OAuth extension.

## Current public baseline - verified

The separately created `ai-public-pzjdojrh747pm` / `public-demo` project uses public networking,
Entra authentication, no VNet injection and no customer-managed private dependencies.
All three public notebooks now pass live checks (2026-11-11):

| Notebook | Observed result | Executed copy with outputs |
| --- | --- | --- |
| [01 - Configuration/handshake](notebooks/01-configure-gateway.ipynb) | `initialize` negotiated MCP 2025-06-18 with Microsoft Learn MCP Server; initialized notification returned 202; tools/list succeeded; anonymous request returned 401 | [.local output](.local/notebook-runs/01-configure-gateway.ipynb) |
| [02 - Foundry agent](notebooks/02-run-foundry-agent.ipynb) | Completed `microsoft_docs_search` MCP call through APIM and returned Learn citations | [.local output](.local/notebook-runs/02-run-foundry-agent.ipynb) |
| [03 - Evidence/controls](notebooks/03-trace-and-controls.ipynb) | Successful APIM/backend records in the run window with the new project principal and Tools.Invoke; missing credential 401; forbidden fetch tool 403 with matching JSON-RPC ID | [.local output](.local/notebook-runs/03-trace-and-controls.ipynb) |

Agent run: `f1cadb53-4a53-42bf-aee6-e3105405df14`, completed at 15:14:21 UTC.
Response: `resp_00812bc3ad26fe29006af4864491cc819687c2e9e46d6857ba`.
Agent: `gateway-demo-7b5b162ee666` version 1. This verifies **public HTTPS MCP governance**,
not the original private route. Both Foundry setups remain in `rg-foundry-apim-mcp-demo`.

### Run the notebooks

Select the project's `.venv` kernel, restart any old kernel, then Run All in source notebooks
01, 02, 03 in order. All explicitly call `Configuration.load_public()`; none mutate Azure policy.
The notebook 02 creation cell reuses the tracked agent for this exact public project, but every
invocation is a new billable response. The MCP handshake is the `handshake` cell in notebook 01.

Alternatively, execute the exact notebook cells in fresh local Jupyter kernels:

```powershell
.\.venv\Scripts\python.exe .\scripts\Run-PublicNotebooks.py
```

The runner leaves source notebooks output-free and saves executed copies under ignored
`.local/notebook-runs/`. It was used for the live run because the editor execution tool was
unavailable; it executes real Jupyter kernels with the selected terminal Python, not mocked cells.
No new dependency installation was required. The credential-free public context is under
`.local/public-foundry.json`; the old private azd environment is not overwritten.
Handshake summaries exclude tokens/session IDs and are saved under `.local/handshakes/`.
Run ledgers under `.local/runs/` contain metadata/usage, not bearer tokens or retrieved payloads.

The public setup is defined by [public-foundry.bicep](infra/public-foundry.bicep) and
[New-PublicFoundry.ps1](scripts/New-PublicFoundry.ps1); the separate route/connection use
[public-gateway.bicep](infra/public-gateway.bicep) and
[Configure-PublicGateway.ps1](scripts/Configure-PublicGateway.ps1).
Use the existing isolated SP profile for provisioning/configuration; use the normal human
profile for notebooks. Do not copy deployment certificates, SP caches or tokens into notebooks.
The operator requires **Foundry User**
(`53ca6127-db72-4b80-b1b0-d745d6d5456d`) at the new project; the earlier Azure AI Developer role
did not include the current agent read action. The verified role propagated after a bounded wait.

### Public-test controls and limits

- The separately approved `/mcp/learn-public` API has no source-IP filter. It explicitly validates
  the gateway tenant/audience and only the configured project MI (`Tools.Invoke`) or operator
  (delegated `access_as_user`). This is not anonymous access.
- The new project uses `ProjectManagedIdentity` on `governed-learn-public`, with the gateway
  resource audience. APIM strips gateway credentials before the anonymous Learn backend hop.
- Only `microsoft_docs_search` can be called. Discovery still shows other vendor tools;
  discovering a tool is not authorization to call it.
- The public-test limit is **60 transport requests/minute per caller**, not 60 model or tool
  invocations. The initial limit of 20 was exhausted by MCP discovery/transport and yielded 429s.
- The public Standard model capacity is **50**, changed from 10 after a model token-rate 429.
  The successful tool-backed response used 13,423 input tokens and 714 output tokens. Output
  is explicitly capped at 1,500 tokens. Existing quota headroom was verified before the change.
- Windows MSI CLI token requests use its own bundled Python entry point, matching the existing
  PowerShell helper. This avoids observed SDK batch-wrapper timeouts, including for telemetry.
  Other platforms retain AzureCliCredential; all paths validate a human session and tenant.
- Payload logging remains zero bytes. Evidence uses the exact project/route run window,
  successful frontend/backend statuses and the gateway's validated caller/permission trace.
  This is not end-to-end distributed tracing, compulsory egress or private routing.

The original `/mcp/learn` API and global private authentication policy were preserved, including
their IP restrictions. No VM, Bastion, NAT, private endpoint or customer-managed data dependency
was created for this public test. No resources were deleted. All existing services remain billable.
57 Python regression tests pass. Wrong-audience/principal, controlled throttling and wire-level
credential-stripping tests are still separate acceptance work.

### Original private slice - still blocked

**Status, 2026-11-11:** Infrastructure and gateway configuration succeeded. Subscription deployment
`foundry-apim-demo-1794371626`, resource-group deployment `gateway-configuration`, and the
postprovision hook completed successfully. `DEMO_READY=true` records configuration completion,
not runtime acceptance. The first real agent-creation request and a read-only agent-list request
both returned HTTP 403, `Access denied due to Virtual Network/Firewall rules`, from the human
operator session. No agent was created successfully in that private setup and no private-path
MCP call has run. The configured and observed operator IPv4 matched. These are historical
private-slice results, not the current public notebook results above. Resources remain billable.
See [the current execution checkpoint](.azure/deployment-plan.md#new-public-baseline-checkpoint).
See [the demo plan](demo-plan.md) for architecture, scope and acceptance criteria.

## What is deployed

- One APIM Developer instance with managed identity and an inbound private endpoint (no VNet injection).
- Foundry account/project, model deployment and Standard Agent Setup private networking.
- Private Storage, Cosmos DB and AI Search dependencies, private endpoints and DNS.
- Configured laptop-IP-restricted public ingress; Foundry agent API access is currently blocked.
- Azure Monitor, Application Insights and resource-scoped operator/runtime permissions.
- A secretless Entra gateway resource application and project application-role assignments,
  created by the explicitly approved postprovision hook.
- MCP route, Entra token/permission checks, throttling and MCP tool enforcement.

The model uses its native Foundry deployment. Model-through-APIM governance is deferred.
Developer is non-production and has no SLA. Its private endpoint cannot be combined with
classic VNet injection; the public Learn backend requires no APIM outbound VNet integration.

### Operator connectivity blocker

The approved laptop-without-VPN design assumed that an IP-allowlisted public Foundry endpoint
would support agent operations alongside BYO-VNet injection. That assumption is not validated:
both creation and listing fail before MCP execution, even though the IP allowlist matches.
The [Agent Service networking matrix](https://learn.microsoft.com/azure/foundry/agents/concepts/networking-options)
lists private-endpoint inbound access for BYO virtual networking; selected-IP public inbound
is listed under public egress. General Foundry public-access guidance alone does not establish
this exact agent composition.

The documented path to validate next is an operator client connected to the existing VNet,
with private DNS resolution. This requires an explicit access-path decision because VPN,
Bastion and a jump host were excluded from the approved demo. No new runner, network exception,
trusted-service bypass or public-access relaxation has been applied. Do not redeploy the
foundation or grant more roles as a substitute for resolving this connectivity decision.

### Monthly planning cost

At 730 hours, current Sweden Central public USD rates give approximately $48.03 for APIM
Developer ($0.0658/hour), $73.73 for Search Basic ($0.101/hour), and $175.20-$292.00 for
3,000-5,000 provisioned Cosmos RU/s ($0.008 per 100 RU/s-hour). Actual container throughput
must be checked after provisioning; current Foundry guidance distinguishes classic/new containers.
Budget approximately **$450-$650/month** including an allowance for private endpoints, DNS,
storage, telemetry and light model usage. This is not a quote or a spending cap; variable meters
have not all been priced individually. Tax, discounts and heavy use are excluded.
APIM bills while idle. Stopping a notebook does not stop these resources.
Prices were retrieved on November 10, 2026 from the Azure Retail Prices API.

There is no VM, Bastion, VPN, application web server or cross-region deployment. Availability and
DR are excluded; enforced egress is deferred. Public Learn MCP remains independently accessible.

### Deliberate implementation choices

The MCP route is a **transparent HTTP proxy**, preserving MCP transport/session headers and
non-buffered responses while enforcing `tools/call` permissions. It appears under APIM APIs,
not the native APIM **MCP Servers** catalog. This does not demonstrate native catalog discovery,
native MCP tool configuration, resources or prompts. The live agent must still negotiate MCP
and complete its tool call; a local build is not that proof.

Gateway-facing tokens use a dedicated Entra audience and the project's Tools.Invoke permission;
there are no APIM subscription keys. APIM does not call the model in this phase. The
Application Insights connection string stored in the Foundry monitoring connection is a telemetry
destination configuration, not the gateway authentication credential, and is not exported to notebooks.

## Prerequisites and approvals

- PowerShell 7.3+, Azure CLI with Bicep, Azure Developer CLI, Python 3.12+ and VS Code Jupyter.
- Azure CLI signed into the intended tenant/subscription in a dedicated deployment context;
  azd authenticated as the same intended deployer. The current SP setup uses native azd
  certificate authentication, not the Azure CLI credential bridge.
- Deployment rights for the dedicated resource group and role assignments.
- An administrator-bootstrapped deployment SP with approved Graph application permissions
  for app creation/configuration, delegated-scope preauthorization and app-role assignments.
  The gateway resource application remains secretless; a deployment certificate is a separate credential.
- A real, stable public IPv4 egress address for the laptop, including corporate proxy/NAT effects.
- A reviewed cost estimate and verified Sweden Central model/runtime availability.

The reference lab warns about possible Sweden Central capability-host issues. Model quota and
provider registration alone do not prove Agent Service private-network availability. Do not select
another region automatically. The deployment remains blocked until regional support and cost are
explicitly reviewed.

## 1. Bootstrap the deployment identity and configure azd

### Three separate identities

| Identity | Purpose | Must not be confused with |
| --- | --- | --- |
| Deployment SP | ARM/Bicep provisioning and approved Graph configuration | The human operator or an agent runtime |
| Human MngEnv operator | Notebook invocation, scoped direct gateway tests and telemetry | The deployment SP; its permissions are not inherited |
| Foundry project managed identity | Agent runtime; receives gateway `Tools.Invoke` | The human starting the run; no human delegation is implied |

The gateway resource app is a separate secretless API audience, not the deployment client.
Do not grant Graph administration permissions to that resource app or the Foundry project identity.

### One-time administrator bootstrap

Your MngEnv administrator can perform this bootstrap if its current sign-in is accepted.
Its user/object ID is **not** a deployment application's client ID. Because Graph currently
rejects that user's CLI session, use an authorized administrator's working session or the
Entra admin center; the SP cannot bootstrap or consent permissions to itself.

1. Register a dedicated single-tenant app, for example `foundry-apim-demo-deployer`, with no
   redirect URI. Record the **Application (client) ID** and its Enterprise Application's
   **service-principal object ID**, not the app-registration object ID.
2. For this laptop deployment, use a certificate from an approved certificate-management
   process. Upload only its public certificate under **Certificates & secrets > Certificates**.
   Keep the private key in an access-controlled location outside this workspace; Azure CLI
   requires a PEM containing the private key and certificate. Define owner, expiry and rotation.
   Do not paste a private key, PEM or client secret into chat, azd values or a notebook.
   For CI/CD, use an approved federated identity instead; no shared client secret is needed.
3. Add the following Microsoft Graph **Application** permissions and obtain administrator consent:

   | Permission | Used for |
   | --- | --- |
   | `Application.ReadWrite.OwnedBy` | Create/manage the gateway app and service principal owned by the deployer |
   | `Application.Read.All` | Read the project MI, gateway objects and preflight's granted-permission inventory |
   | `AppRoleAssignment.ReadWrite.All` | Assign the gateway's `Tools.Invoke` role to the Foundry project MI |

   These are not delegated `User.Read` scopes or Azure RBAC roles. The app-role assignment
   permission is **tenant-wide and highly privileged**; consent requires an appropriately
   authorized administrator (for Microsoft Graph application permissions, typically Privileged
   Role Administrator or Global Administrator). OwnedBy narrows application writes, not the
   tenant-wide role-assignment privilege. This is a practical automation permission profile,
   not a claim that the complete deployment is resource-scoped least privilege.
   `Application.ReadWrite.All` can replace the OwnedBy/read pair only with explicit approval;
   the scripts do not request, consent or upgrade permissions automatically.
   Existing gateway objects must be owned by this SP when using OwnedBy; an environment marker
   is not a substitute for Entra ownership. An administrator must review ownership on migration.
4. Separately assign Azure RBAC for provisioning and role assignments. The current main Bicep
   template is subscription-scoped and creates the dedicated RG: RG-only Contributor is not
   sufficient for its complete subscription deployment. In a dedicated demo subscription,
   subscription Contributor plus Role Based Access Control Administrator scoped to the demo RG
   is a practical, broad combination. An administrator can precreate/tag the RG
   (`azd-env-name=foundry-apim-demo`) before granting the RG role. Prefer reviewed custom roles
   in an enterprise; do not grant directory Global Administrator or subscription Owner to the SP.
   Contributor alone cannot create the Bicep role assignments.
5. After consent, authenticate afresh and run preflight. It reads actual Graph grants, checks the
   active client/tenant and does not use `/me` in SP mode. A grant inventory is not proof every
   write will succeed: ownership, workload-identity policies and effective ARM RBAC still need
   live validation. User CAE remediation is not demonstrated by an app-only success.

No certificate, deployment SP or permissions have been created by these documentation changes.

### Isolated deployment terminal

Use a **separate PowerShell terminal**, not the terminal that launches VS Code/Jupyter. These
process-scoped directories isolate SP tokens from the normal human Azure CLI session; do not
copy token files between them. The cache paths below are under ignored `.local`.

```powershell
$tenantId = 'YOUR_TENANT_ID'
$subscriptionId = 'YOUR_SUBSCRIPTION_ID'
$deployerClientId = 'YOUR_DEPLOYMENT_APP_CLIENT_ID'
$env:AZURE_CONFIG_DIR = Join-Path (Get-Location) '.local\sp-azure'
$env:AZD_CONFIG_DIR = Join-Path (Get-Location) '.local\azd-config'
az login --service-principal --username $deployerClientId `
    --certificate 'C:\secure\deployer.pem' --tenant $tenantId --output none
az account set --subscription $subscriptionId
az bicep install --version v0.49.2
azd config set auth.useAzCliAuth false
azd auth login --client-id $deployerClientId --tenant-id $tenantId `
    --client-certificate 'C:\secure\deployer.pem' --no-prompt
azd auth login --check-status
```

`C:\secure\deployer.pem` is a placeholder for your approved, protected credential outside the
repository. Do not run these commands until it exists and the real IDs are available.
`AZURE_CONFIG_DIR` and `AZD_CONFIG_DIR` must remain set in this terminal for subsequent
preflight, azd provisioning and retries. Do not run `azd auth login` as a human in this deployment
context; azd and the hooks must use the same SP. azd authenticates directly with the certificate;
the PowerShell hooks use the independently authenticated isolated Azure CLI session.

The isolated `AZURE_CONFIG_DIR` also has its own Bicep executable under `bin`. An installation
in the default human CLI directory is not automatically visible here. Install the tested Bicep
version once in this deployment context; this is a local prerequisite, not Azure provisioning.
If the first SP login reports no subscriptions immediately after granting RBAC, allow for
propagation and retry login. Do not recreate the app, certificate or assignments as a shortcut.

On Windows MSI installations, the shared deployment helper invokes the Azure CLI's bundled
Python entry point rather than `az.cmd`. The batch wrapper can misparse Graph URLs containing
parentheses, `$select`, or shell metacharacters. This uses the same Azure CLI installation and
isolated authentication context, not the notebook `.venv` or a different identity. Caller settings
are restored after invocation. Regression checks run against the real installed CLI without
requiring cloud mutations.

### Environment values

Run from the project root in PowerShell. These commands initialize local configuration; they do
not provision resources. Continue in the dedicated deployment terminal and supply actual values.
If `foundry-apim-demo` already exists, use `azd env select foundry-apim-demo` instead of `env new`.

```powershell
azd env new foundry-apim-demo
azd env set AZURE_SUBSCRIPTION_ID $subscriptionId
azd env set AZURE_TENANT_ID $tenantId
azd env set DEPLOYMENT_AUTH_MODE servicePrincipal
azd env set DEPLOYER_CLIENT_ID $deployerClientId
azd env set AZURE_LOCATION swedencentral
azd env set AZURE_RESOURCE_GROUP rg-foundry-apim-mcp-demo
azd env set OPERATOR_PUBLIC_IP YOUR_PUBLIC_IPV4
azd env set OPERATOR_OBJECT_ID YOUR_HUMAN_OPERATOR_OBJECT_ID
azd env set OPERATOR_ROLE_ID 64702f94-c441-49e6-a78b-ef80e0188fee
azd env set APIM_PUBLISHER_EMAIL YOUR_EMAIL

# Select an available, tool-capable model/version and deployment type.
az cognitiveservices model list --location swedencentral -o table
az cognitiveservices usage list --location swedencentral -o table
azd env set MODEL_NAME YOUR_MODEL_NAME
azd env set MODEL_VERSION YOUR_MODEL_VERSION
azd env set MODEL_SKU Standard
azd env set MODEL_CAPACITY 10

pwsh -File .\scripts\Test-Preflight.ps1 -LocalOnly
```

`OPERATOR_ROLE_ID` above is the Azure AI Developer role, scoped by Bicep to this project.
Obtain the human operator object ID from Entra Users, not `/me` in an SP session. It remains
the human identity even when a different principal provisions the environment.
The operator additionally receives Log Analytics Reader on this workspace. The deployer must
already have the permissions needed to create those assignments; the template does not grant
subscription Owner or directory administrator access.

Older environments without `DEPLOYMENT_AUTH_MODE` keep the existing `user` deployment mode.
It still verifies the signed-in user against `OPERATOR_OBJECT_ID` using Graph and remains
subject to the unresolved user CAE challenge. SP mode never falls back to it.

`Standard`, `DataZoneStandard` and `GlobalStandard` deployment types have different availability,
quota and processing-location implications. Choose intentionally; resource placement in Sweden
alone is not a processing-residency guarantee.

Do not use the laptop's private LAN IP. No internet IP-echo endpoint is called automatically.
IP filtering is not authentication, and a public IP change requires configuration redeployment.

## 2. Review and provision

Only after reviewing cost, runtime/region support and tenant permissions:

```powershell
azd env set REGION_SUPPORT_REVIEWED true
azd env set COST_APPROVED true
azd env set ALLOW_TENANT_IDENTITY_CHANGES true
pwsh -File .\scripts\Test-Preflight.ps1

# Preview the infrastructure before provisioning.
azd provision --preview

# Explicit billable deployment:
azd provision
```

This is an infrastructure-only azd project: `azd provision` is the canonical command. There is
no web application to publish with `azd deploy`; do not add a dummy hosted service.

The preprovision hook validates inputs, provider registrations, current CLI identity, resource-group
ownership, model availability and quota. It never silently registers a provider, relaxes an IP
restriction or substitutes a model/region. The approval flags are operator workflow gates, not
spending caps or a security boundary.

The postprovision hook:

1. Marks notebook configuration incomplete.
2. Creates/reuses the environment-owned gateway application and assigns the project's `Tools.Invoke` role.
3. Applies [gateway Bicep](infra/gateway.bicep), including the Foundry MCP managed-identity connection.
4. Stores non-secret outputs in the selected azd environment and marks configuration complete.

The initial APIM global policy denies traffic until configuration completes. Failures are surfaced.
If a postprovision step fails, fix the reported permission/configuration issue and explicitly rerun:

```powershell
pwsh -File .\scripts\Complete-Provisioning.ps1
```

Repeated hooks reuse the recorded application object ID and role assignments. They refuse to
adopt an unrelated application or resource group automatically. Tenant objects are not ARM
resource-group resources and must be tracked separately for cleanup.

Do not change the default gateway audience, app roles or caller allowlist merely to bypass an error.
Managed-identity propagation and role-assignment changes can take time; investigate/retry explicitly.

The installed azd 1.22.5 repeatedly failed its Azure CLI credential bridge during principal lookup
and ARM validation even while direct CLI Graph/ARM checks succeeded. Use the direct certificate
azd login above in the same isolated configuration; do not re-enable `auth.useAzCliAuth` for this
workspace as an authentication repair. This changes neither the SP nor its permissions.
If setting the documented `AZURE_PRINCIPAL_ID` environment metadata, use the Graph-verified
deployment SP **object ID**, never its client ID or the human operator ID. This metadata does not
replace authentication or grant runtime access. Keep `OPERATOR_OBJECT_ID` as the human operator.

## 3. Run the notebooks

Use the **normal human-operator terminal/VS Code process**, not the isolated deployment terminal.
If VS Code was launched from that terminal, restart it outside the SP environment before selecting
the kernel. The SP environment variables must not be inherited by the notebook kernel.
Sign the normal Azure CLI session into the configured operator tenant/subscription.
The notebook helpers reject service-principal CLI sessions and wrong-tenant sessions before
acquiring credentials; they do not automatically switch identities.

```powershell
az login --tenant YOUR_TENANT_ID
az account set --subscription YOUR_SUBSCRIPTION_ID
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

The existing `.venv` already has the required dependencies; the installation commands above are
for a fresh checkout only. In VS Code, select that interpreter and restart any old notebook kernel.
The notebooks explicitly load the generated public context, not `azd env get-values` or a copied
secret `.env`. Missing, incomplete or mismatched public endpoints/connection IDs fail closed.

1. [Configure/inspect the gateway](notebooks/01-configure-gateway.ipynb).
2. [Create and invoke the agent](notebooks/02-run-foundry-agent.ipynb).
3. [Trace requests and test controls](notebooks/03-trace-and-controls.ipynb).

Notebook 01 now requires completed public gateway configuration and shows safe public-project
endpoints/identity identifiers before performing the live handshake. The old preprovisioning
status snapshot was removed because it described the private environment and was stale.
All three notebooks were executed in real Jupyter kernels; saved outputs are in the executed
copies linked at the top. Source notebooks remain output-free. Do not copy tokens or certificates.

For direct operator-to-gateway tests, the CLI may require sign-in for the dedicated delegated scope:

```powershell
az login --tenant YOUR_TENANT_ID --scope api://YOUR_GATEWAY_APPLICATION_ID/access_as_user
```

Use the tenant and gateway application ID shown by notebook 01. Tokens are obtained
in memory and never printed. This operator identity is distinct from the project identity used
by the agent. The configured application preauthorizes Azure CLI for the dedicated operator scope;
APIM still checks the exact operator object ID.

Notebook 02 creates a uniquely named agent and configures its SDK endpoint explicitly only if
no tracked agent exists for this exact public project. Re-running the creation cell reuses that
tracked identifier; rerunning the invocation makes a new billable response. Agent identifiers and
context-bound run ledgers are saved under ignored `.local` for lifecycle tracking.

## Evidence and limits

- The agent helper requires a completed response with a successful Learn MCP tool call.
- Public gateway evidence requires successful frontend/backend records for `learn-mcp-public`
  in the exact run window and an APIM trace with the new project principal/Tools.Invoke.
  Laptop-only gateway tests cannot satisfy that check. No private-subnet source address is claimed.
- Empty, failed or partial telemetry queries do not pass. Missing trace propagation is not replaced
  with fabricated spans. Concurrent traffic can require finer manual correlation.
- Notebook 03 checks missing credentials and direct invocation of a forbidden tool.
- Public notebooks do not change policy or run a controlled throttling test. Transport-rate 429s
  were observed during initial execution, but that is not a measured threshold acceptance test.
  Any temporary policy test belongs in the isolated deployment terminal with explicit restoration.
- Wrong-principal, wrong-audience and credential-removal tests still require real live contexts
  and instrumentation. Non-allowlisted-network denial belongs to the original private route;
  the approved public-test route deliberately has no source-IP filter.
- Account/project logs and App Insights trace records depend on the enabled service diagnostics;
  APIM route observations are not a guarantee of a complete Foundry-to-vendor distributed trace.

No sensitive prompts, internal identifiers or source code should be sent to Learn. Clear notebook
outputs before sharing. Neither managed identity nor APIM changes Learn's anonymous authorization model.

## Local checks

```powershell
New-Item -ItemType Directory -Force .local | Out-Null
az bicep build --file .\infra\main.bicep --outfile .\.local\main.json
az bicep build --file .\infra\gateway.bicep --outfile .\.local\gateway.json
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
pwsh -File .\tests\Test-ModelQuota.ps1
pwsh -File .\tests\Test-DeploymentIdentity.ps1
pwsh -File .\tests\Test-CommandInvocation.ps1
```

These are local compile/contract/unit checks, not Azure deployment or end-to-end validation.
Some documented Foundry runtime properties lag the Bicep catalog; narrowly scoped suppressions
identify those fields rather than replacing typed resources with untyped objects.

## Cleanup

Stopping the notebook does not stop Azure charges. Review the selected subscription and all
resources before explicitly choosing `azd down`; it is destructive and must not run as an automatic
notebook initialization/cleanup action. Confirm that only this demo's resources will be removed.
Remove the separately tracked Entra application/service principal and its assignments only after
checking ownership and dependencies. `azd down` does not perform that directory cleanup.
The deployment SP is separately bootstrapped: review/revoke its Graph consent, Azure RBAC
and certificate/federation access when no longer needed. Removing an RG does not revoke them.

## Local deferred-work tracker

[Deferred work](deferred-work.md) separates current blockers, unproven acceptance criteria,
future extensions and explicitly excluded HA/DR. It is intentionally ignored by Git as requested;
it will not accompany a clone unless you distribute it separately. The workspace is not currently
a Git repository, so the ignore rule takes effect when the project is placed under Git.

## References

- [Architecture and accepted scope](demo-plan.md)
- [Client compatibility and unresolved validation gates](compatibility-matrix.md)
- [Official private-network reference lab](https://github.com/Azure-Samples/AI-Gateway/tree/main/labs/foundry-e2e-private)
- [Foundry gateway-connected models](https://learn.microsoft.com/azure/foundry/agents/how-to/ai-gateway)
- [Foundry MCP authentication](https://learn.microsoft.com/azure/foundry/agents/how-to/mcp-authentication)
- [APIM IP policy](https://learn.microsoft.com/azure/api-management/ip-filter-policy)
- [Create a Graph application](https://learn.microsoft.com/graph/api/application-post-applications?view=graph-rest-1.0)
- [Create a service principal](https://learn.microsoft.com/graph/api/serviceprincipal-post-serviceprincipals?view=graph-rest-1.0)
- [Grant an application role](https://learn.microsoft.com/graph/api/serviceprincipal-post-approleassignments?view=graph-rest-1.0)
- [Azure CLI SP/certificate sign-in](https://learn.microsoft.com/cli/azure/authenticate-azure-cli-service-principal)

The implementation is authored for this scenario; the Microsoft samples are references rather
than templates copied wholesale. No native-MCP-catalog or production-readiness certification is claimed.
