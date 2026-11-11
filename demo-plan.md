# Foundry and APIM: IP-restricted demo ingress and private backend paths

Date: 2026-11-10.
Latest approved experiment, 2026-11-11: the public Foundry baseline and separately approved
`/mcp/learn-public` APIM API now pass all three notebooks: real MCP handshake, project-MI agent
tool call with citations, successful gateway/backend records with Tools.Invoke, anonymous 401
and forbidden-tool 403. The agent response completed at 15:14:21 UTC. The public limit is 60
transport requests/minute and public model Standard capacity 50, with a 1,500-token output cap,
after observed transport/model 429s. There are 57 passing Python regressions.
This proves public HTTPS MCP governance, not private networking. The original private route,
resources and azd environment remain unchanged; notebooks now explicitly select the public context.
See [the public baseline instructions](README.md#current-public-baseline---verified).

Original private-slice status: Developer-tier MCP-first revision approved. Corrected infrastructure
deployment and gateway postprovision configuration succeeded; `DEMO_READY=true` means configured,
not live acceptance. There are 37 passing Python regressions. Real human-operator agent creation
and listing return firewall HTTP 403 despite a matching operator IP allowlist; no MCP call has run.
See [the current execution checkpoint](.azure/deployment-plan.md#new-public-baseline-checkpoint).

**Open design correction, not an approved scope change:** the
[Agent Service networking matrix](https://learn.microsoft.com/azure/foundry/agents/concepts/networking-options)
lists private-endpoint inbound access for BYO-VNet setups. The laptop-without-VPN public ingress
exception below was assumed to work but has failed the first live agent tests. An explicit
operator-access decision is required before proceeding. Existing VNet-connected client access
is the documented path to test next; no VPN, runner, bypass or public-network relaxation has
been added. The original decisions below remain recorded, not silently replaced.

## Approved current slice

Deployment now supports an explicitly configured SP, separate from the human notebook operator
and the Foundry project's runtime managed identity. The MngEnv administrator can bootstrap the SP;
the administrator user's ID is not a deployment client ID and its rights do not transfer to the SP.
Use certificate authentication for local provisioning or federation for CI/CD, with isolated CLI
caches. [Bootstrap and permission requirements](README.md#one-time-administrator-bootstrap)
are completed deployment-bootstrap prerequisites, not proof of runtime configuration. The gateway remains secretless and only
the runtime project identity receives `Tools.Invoke`. Notebooks refuse privileged SP credentials.
The [local deferred tracker](deferred-work.md) distinguishes blockers from later extensions.

The customer approved **APIM Developer** for this non-production demo and selected **MCP-first**.
The model uses its native Foundry deployment; model-through-APIM is deferred. This supersedes
the earlier two-route implementation and its model-specific acceptance requirements below.
Developer costs approximately $48.03/month at 730 hours ($0.0658/hour, Sweden Central public USD
retail rate retrieved November 10, 2026), versus $912.50 for Standard v2.
Whole-demo planning allowance: $450-$650/month, including private Foundry dependencies and light
usage, not a quote/cap. Retain provisioned Cosmos for now; serverless is a separate potential saving.

APIM has an inbound private endpoint and **no VNet injection**. Classic Developer cannot combine
those features. The Learn backend is public, so outbound APIM VNet integration is unnecessary.
Entra authentication, workload Tools.Invoke authorization, IP filtering, request limits and
tool-call enforcement remain. No SLA, production capacity or model-token governance is claimed.
The private Foundry-to-APIM MCP composition must still be proven with a live agent.
Connected-model inference originates from the managed inference plane, not necessarily the
agent subnet; the future model-gateway phase needs its own reachability design. [S7]

## Design priority: enterprise architecture, not lab reproduction

The primary deliverable is an enterprise-aligned reference implementation with a demonstrable
security and operational model. The linked notebook is an implementation reference only.
Its defaults, credentials, topology and deployment shortcuts do not determine our design.

Implementation priorities:

1. **Explicit trust boundaries:** distinguish the operator, Foundry workload, APIM identity,
   model backend and public MCP provider. Validate audience and authorization at each protected hop.
2. **Least privilege:** separate deployment, gateway-configuration, agent-runtime and telemetry-reader
   permissions. Do not give the notebook or agent broad ownership merely to simplify a demo.
3. **Identity-first access:** prefer supported managed-identity connections; do not silently substitute
   a shared/master APIM key when an identity configuration is unsupported.
4. **Controlled networking:** retain private service paths and dependencies. Laptop IP-restricted
   public ingress is an explicit demo access exception, not evidence of private-only isolation.
5. **Reproducible configuration:** Bicep and reviewed policy files own durable resources and routes.
   Notebooks call the same implementation; production configuration changes belong in an approved
   deployment pipeline, not an unrestricted interactive notebook.
6. **Measured enforcement and audit:** prove wrong-principal/audience denial, forbidden-tool denial,
   limits and actual MCP gateway routing, with native model inference. Report missing evidence rather than infer success.

Document demo concessions and their production counterparts. The laptop ingress exception can
be replaced by approved enterprise connectivity and private-only operator ingress where required.
Project-scoped identity does not prove per-agent isolation; anonymous Learn access does not prove
per-user SaaS authorization. Availability and disaster recovery are out of scope for this
engagement. Enforced egress is deferred to a later iteration, not a prerequisite for the current
build or demo acceptance. The current implementation must not claim mandatory gateway routing
or destination-restricted egress without evidence.

## 1. Confirmed decisions

| Item | Decision |
| --- | --- |
| First client | Microsoft Foundry Agent Service |
| Gateway roles | One APIM Developer instance governing MCP; model-governance route deferred |
| Network | Laptop access through IP-restricted public Foundry/APIM ingress; retain private runtime/backend paths |
| Demo execution | VS Code/Jupyter on the presenter's laptop; no VPN, Bastion or jump-box |
| Region | Sweden Central, subject to resource availability and model quota |
| Resource group | `rg-foundry-apim-mcp-demo`; all new customer-created Azure demo resources |
| Provisioning | Azure Developer CLI with Bicep; supersedes the earlier no-azd choice |
| MCP backend | Microsoft Learn: `https://learn.microsoft.com/api/mcp` |
| Demo data | Public documentation queries and public Microsoft Learn article URLs only |
| Deferred | Salesforce, other clients, user-delegated vendor OAuth, standalone AI Gateway |
| Explicitly excluded | Availability and disaster recovery, including multi-region HA |

Only the MCP gateway role is in the approved current slice; native model inference does not traverse APIM.

Current Microsoft documentation distinguishes the standalone **AI Gateway (preview)** product from **AI gateway capabilities in APIM service**. This demo uses the latter only; a second gateway product is not required. [S1] [S2]

## 2. What the customer should see

1. A Foundry agent invokes approved public MCP tools through a private, authenticated customer-controlled gateway.
2. The model uses native Foundry inference; no model-through-APIM claim is made in this slice.
3. Network access, identity validation and authorization are separate layers.
4. The external MCP provider receives the tool request, but not the customer's Entra token or APIM credentials.
5. Gateway policies can deny access and throttle requests, with observable evidence.

Successful inference alone is insufficient. We must demonstrate the actual MCP tool request at APIM.

## 3. Customer boundary and network interpretation

An enterprise does not universally require private APIM. The initial private-only operator design
was revised at the customer's request: run notebooks on the laptop, allowlist its public egress IP,
and keep private backend/runtime connectivity. This is not a private-only ingress demonstration.
IP filtering supplements, rather than replaces, Entra authentication.

Distinguish:

- **Ownership/governance boundary:** customer Entra tenant, subscription, resource group, identities, policies and Azure resources.
- **Network boundary:** selected-IP public operator access plus private endpoints, VNet routing and DNS for the internal data-plane paths.
- **Service execution boundary:** Foundry remains Microsoft-managed PaaS. A private endpoint does not mean all Foundry compute runs inside the customer's VNet.
- **External data boundary:** Microsoft Learn MCP is a Microsoft-operated public service outside the customer's tenant/network boundary. The MCP request deliberately leaves the private Azure environment over TLS.

Sweden Central resource placement alone does not establish model processing residency or public MCP service data residency. Model deployment type and external-service handling must be reviewed separately.

Management-plane access, deployment dependencies, telemetry and VM-agent dependencies require their own documented connectivity. Do not describe the environment as having no public egress.

## 4. Target logical architecture

```mermaid
flowchart LR
    subgraph Customer["Customer-managed Azure and identity boundary"]
        Entra["Microsoft Entra ID"]
        Laptop["Presenter laptop<br/>VS Code and Jupyter<br/>Allowlisted public egress IP"]
        subgraph RG["rg-foundry-apim-mcp-demo / Sweden Central"]
            Foundry["Foundry project and prompt agent<br/>Microsoft-managed PaaS"]
            Model["Native Foundry model deployment<br/>Not routed through APIM"]
            subgraph Network["Customer VNet and private connectivity"]
                Egress["Foundry private MCP connectivity<br/>Exact runtime path to validate"]
                MPE["APIM inbound private endpoint and DNS"]
                subgraph APIM["ONE APIM Developer instance - no VNet injection"]
                    Gateway["APIM gateway<br/>Private MCP ingress + IP-restricted public ingress<br/>Validate Entra caller and Tools.Invoke"]
                    ToolRoute["MCP route: /mcp/learn<br/>Tool authorization and request limits"]
                    Gateway --> ToolRoute
                end
            end
            Monitor["Azure Monitor / Application Insights<br/>Redacted diagnostic evidence"]
        end
        Laptop -->|"Public TLS: selected IP + Entra authorization"| Foundry
        Laptop -->|"Public TLS: IP policy + Entra authorization<br/>Direct gateway validation"| Gateway
        Foundry -->|"Native model inference - not APIM"| Model
        Foundry -->|"Configured MCP connection"| Egress
        Egress -->|"Entra-authenticated MCP requests"| MPE
        MPE --> Gateway
        Entra -.->|"Operator sign-in"| Laptop
        Entra -.->|"Token issuance"| Foundry
        Entra -.->|"Token issuance"| Gateway
        Foundry -.->|"Diagnostics"| Monitor
        Gateway -.->|"Diagnostics"| Monitor
    end
    ToolRoute -->|"Public TLS / Streamable HTTP<br/>No customer token forwarded"| Learn["Microsoft Learn public MCP<br/>https://learn.microsoft.com/api/mcp<br/>Outside customer boundary; anonymous"]
```

This is a logical diagram, not a claim that an APIM private endpoint is also its outbound interface. The SKU-specific ingress and outbound components are defined below.

The agent selects the native Foundry model deployment. Gateway-connected model configuration
and model-route loop testing belong to the deferred model-gateway phase, not this deployment.

The laptop must resolve operator endpoints through their public DNS path. Do not copy private DNS
overrides onto a laptop that has no route to the VNet. Private DNS remains linked to the VNet for
service-to-service calls.

## 5. Resource and SKU proposal

| Component | Proposal | Qualification |
| --- | --- | --- |
| APIM | **Developer**, approved: inbound Gateway private endpoint, no VNet injection or outbound VNet integration | Public network access stays enabled for the IP-restricted, Entra-authenticated laptop route. Preserve the private Foundry caller path. Developer is demo-only with no SLA. [S3] [S4] [S15] |
| Foundry | Resource/project using the supported Standard Agent Setup with BYO VNet/private networking | Basic setup is not the documented private-MCP baseline. [S5] [S6] |
| Agent | Prompt agent on an Agents v2 runtime with the native model and project-managed-identity MCP connection | No gateway-connected model or hosted application container is required in this slice. |
| Model | Native Foundry `gpt-4.1-mini`, version `2025-04-14`, Standard capacity 10 | Selected in preflight and created by the first deployment. No APIM model route or mandatory model-gateway bypass barrier is claimed. |
| Foundry dependencies | Only the storage, database, search and other dependencies required by the selected supported Standard setup | Enumerate and price the actual template dependencies before provisioning. No extra search or application services merely for illustration. |
| VNet | Dedicated /24 delegated Foundry agent subnet and separate nondelegated private-endpoint subnet | No APIM integration/injection subnet or test host. Reuse official networking guidance; do not share delegated subnets in unsupported ways. |
| Private DNS | Zones and links required by Foundry, APIM and selected dependency private endpoints | Keep the supported TLS hostnames. Do not replace service URLs with private IP literals. |
| Operator access | Laptop public IPv4 egress address supplied as an explicit deployment parameter | Foundry selected-IP ingress and APIM IP policies; no broad internet range. Changing ISP, VPN, proxy or corporate egress requires updating the allowlist. [S15] [S16] |
| Observability | Log Analytics / Application Insights and gateway diagnostics | Restrict payload logging; cap retention and review ingestion cost. Private telemetry ingestion is not assumed unless explicitly configured and tested. |
| Tenant identity resources | Dedicated APIM resource audience and permissions, if required by the selected identity configuration | Entra app registrations and app-role assignments are tenant objects, not resource-group resources. They need separate permissions, ownership and cleanup tracking. |

No test VM, VPN gateway, Azure Firewall, Bastion, NAT Gateway, Redis, standalone AI Gateway or application frontend is included by default. Add any only for a stated requirement and an approved estimate.

Private backend connectivity does not prove FQDN-restricted egress. If the demo must prove "only the approved public MCP service is reachable," we must add and validate an actual egress-enforcement design rather than claim NSG rules or a hard-coded backend provide that guarantee.

## 6. Identity and request paths

Preferred baseline: workload identities, not API keys or personal credentials.

| Hop | Identity / credential | Validation and authorization | What it does not mean |
| --- | --- | --- | --- |
| Operator -> Foundry | Presenter's Entra identity using explicit Azure CLI authentication from the laptop | Selected public IP and least-privilege Foundry project access | This identifies the operator; it does not automatically propagate to MCP |
| Foundry -> APIM MCP route | Project managed identity with the configured APIM resource audience | APIM validates tenant, audience and allowed client principal; enforce route permissions | No user delegation to Microsoft Learn |
| Foundry -> native model | Native Foundry model selection; scoped project runtime access | Native Foundry authorization and service routing | No APIM model route or APIM token controls in this slice |
| APIM -> Microsoft Learn MCP | Anonymous HTTPS | Fixed approved backend and the permitted tool surface | Learn does not enforce customer-user or project permissions |

The project identity is deliberately shared by this single-project demo. Do not present it as agent-specific isolation across multiple agents or projects.

For the dedicated gateway audience, define Tools.Invoke and assign it only to the project workload. Creating the associated Entra objects is an approved tenant operation. If permissions are unavailable, stop; do not silently weaken audience/client validation.

Delete gateway-only authentication headers before anonymous Microsoft Learn forwarding.
There is no APIM-to-model hop or outbound model token in this slice.

Log selected validated identity attributes and decisions, not bearer tokens or entire JWTs.

## 7. Two APIM governance roles - model role deferred

This table preserves the broader architecture roadmap. Only its MCP column is implemented
in the approved Developer-tier slice.

| Aspect | Model route | MCP route |
| --- | --- | --- |
| Purpose | Govern inference traffic | Govern external tool traffic |
| Candidate route | A model base path matching the supported connection contract, e.g. `/openai/v1` | A dedicated MCP route, e.g. `/mcp/learn` |
| Backend | Direct Azure model inference endpoint | `https://learn.microsoft.com/api/mcp` |
| Identity | Validate Foundry workload, then use APIM identity downstream | Validate Foundry workload; no downstream credential |
| Limits | Token-based limits appropriate to the selected API/model and request limits | Request/tool-call limits; these are not model-token quotas |
| Audit | Model/deployment, caller, latency, request correlation and supported token metrics | Caller, permitted tool, authorization outcome, latency and request correlation |
| Protocol checks | Generated model request URL, tool-calling contract and streaming | MCP initialize, tools/list, tools/call, version and streaming behavior |

The gateway-connected-model procedure is a specific configuration step. A directly selected native Foundry model does not automatically route through APIM. Verify the generated request URL and the runtime/harness support before deployment. The official sample identifies preview aspects; exact runtime support must be recorded. [S7] [S8]

Use the documented model protocol rather than forcing Responses or Chat Completions interchangeably. Do not interpret BYOM legal terminology as proof that any model/backend configuration works.

## 8. Microsoft Learn first; Salesforce later

Microsoft documents the Learn MCP service as publicly available, with no authentication required and no charge to use the MCP server. The endpoint is `https://learn.microsoft.com/api/mcp`, using Streamable HTTP. Azure gateway, agent, model and networking charges still apply. [S10]

The developer reference lists `microsoft_docs_search`, `microsoft_docs_fetch` and `microsoft_code_sample_search`. Discover the current tools and schemas through MCP initialization and tools/list; do not hard-code request schemas from a documentation example. Start with `microsoft_docs_search`. [S13]

Example user task:

> Search Microsoft Learn for API Management private endpoint guidance and summarize the network requirements, citing the returned documentation links.

For the first run, permit `microsoft_docs_search`. Use a direct invocation of an unpermitted discovered tool, such as `microsoft_docs_fetch`, for the tool-authorization denial test. The gateway must enforce the denial, not merely omit the tool from discovery or hide it in the agent UI. Permit fetch later as a separate policy change when demonstrating full-article retrieval.

No customer source code, internal resource identifiers, credentials or sensitive prompts are sent to Learn. Treat external tool content as untrusted input. A browser GET or a 405 response is not an MCP connectivity test; use a protocol-aware client. [S10]

### Extension roadmap

| Phase | Public backend | Downstream identity | Additional proof |
| --- | --- | --- | --- |
| 1: initial build | Microsoft Learn MCP | Anonymous; no vendor account, API key or OAuth registration | Private gateway access, Foundry workload authorization, actual tool enforcement, independent model governance |
| 2: authenticated SaaS | Salesforce Hosted MCP, subject to availability and usage terms | Explicit Salesforce-supported OAuth design, not an Entra token forwarded unchanged | Correct client callback, scopes/consent, token lifecycle, Salesforce account/permission mapping and revocation |

Keep the Learn route as a working baseline. Add a separate Salesforce MCP route and backend connection; do not merely swap the anonymous backend URL and assume identity propagation is solved.

Before phase 2, choose whether the requirement is named-user delegation or an explicitly supported shared/workload access pattern. Validate Salesforce support for the chosen flow and whether the backend sees the intended user. Per-user propagation requires a real user-bound authorization context; a shared account does not demonstrate it. OAuth credentials and provider setup remain out of scope for phase 1.

## 9. Ordered implementation and deployment stages

### Stage 0 - Read-only preflight and approval

- Confirm target subscription/tenant, deployment permissions and tenant identity permissions.
- Check Sweden Central availability for APIM SKU, Foundry private networking and the selected model.
- Investigate the reference lab's Sweden Central capability-host warning. The lab defaults to West US 3 and a cross-region East US 2 model; neither is an approved replacement for Sweden Central. A sample comment is a risk indicator, not authoritative proof of current regional support. [S14]
- Check actual model quota and choose model/version/deployment type.
- Confirm supported private agent-to-APIM MCP capabilities and native Foundry inference. APIM is not the Container Apps private-host example validated in the MCP guide; this composition must be tested. Gateway-connected models remain deferred.
- Confirm Developer without VNet injection, its inbound private endpoint and restricted public operator ingress.
- List all resources, dependencies, expected active duration, hourly/monthly components, model usage and telemetry cost.
- Obtain the laptop's actual public IPv4 egress address and confirm public DNS resolution, selected-IP support and platform egress exceptions.
- Approve the estimate and identify any preview functionality accepted for a demo.

No billable provisioning before approval. Do not silently switch regions, model providers or gateway SKUs when quota is unavailable.

### Stage 1 - Infrastructure and restricted/private reachability

- Generate/review Bicep and azd orchestration with explicit PowerShell hooks.
- Run Bicep validation and deployment what-if using the selected subscription and parameters.
- Deploy the dedicated resource group, networking, DNS, supported Foundry dependencies, Foundry/model resources and APIM in dependency order.
- Keep Foundry public ingress at selected IP addresses, not unrestricted public access. Keep supporting services private.
- Keep APIM public access enabled for the laptop; deny non-allowlisted API traffic with IP policy and enforce Entra authorization. Restrict its private caller path to the required workload as well.
- Verify public laptop access and private runtime/backend paths independently. A private endpoint alone does not close a public path.

### Stage 2 - Identity and independent route tests

- Configure workload identities, gateway audience/permissions, role assignments and private DNS.
- Create the MCP route with no accidental credential forwarding; do not create a model route.
- From the allowlisted laptop, verify the MCP gateway route and native Foundry access separately.
- Verify missing/invalid credentials and an unauthorized principal are rejected.
- Confirm APIM can reach Microsoft Learn MCP over public TLS while the MCP route rejects unapproved callers. Verify native Foundry inference separately.

### Stage 3 - Foundry agent integration

- Create the managed MCP connection targeting APIM, not Microsoft Learn directly.
- Select the native Foundry model deployment for the agent; do not create a gateway-connected model.
- Run one agent task that completes `microsoft_docs_search` through the APIM MCP connection.
- Require private MCP gateway evidence for that run; a successful model response alone is insufficient.
- Report the exact blocker if the private MCP composition fails. Do not silently substitute direct Learn access or claim that native inference traverses APIM.

### Stage 4 - Customer walkthrough and evidence

- Show customer-owned resources and external provider boundary.
- Run successful task, identity-denial, tool-denial and throttling cases.
- Demonstrate successful laptop access, denial from a non-allowlisted network, and private service-to-service paths.
- Show native model usage in the agent ledger and private MCP gateway telemetry for the run window. Do not claim APIM model traffic or full distributed trace propagation.
- Record limitations, costs and cleanup instructions.

## 10. Acceptance tests

| ID | Required outcome |
| --- | --- |
| NET-01 | The allowlisted laptop resolves the public operator endpoints and makes authorized Foundry/APIM calls; service-side private endpoints/DNS are configured and actual runtime connectivity succeeds. Do not infer the runtime path from the laptop's DNS result. |
| NET-02 | Equivalent Foundry/APIM data-plane calls from a non-allowlisted network are denied, even with an otherwise-valid credential. Do not test this by spoofing a forwarded-IP header or using a management API. |
| NET-03 | Foundry selected-IP restrictions and APIM IP policies are deployed; all intended APIs/operations inherit enforcement, and private workload access is not accidentally blocked. |
| MCP-01 | MCP initialize, tools/list and the chosen tools/call work through APIM from Foundry. Record negotiated protocol/version. |
| MCP-02 | Direct invocation of a forbidden tool is rejected by gateway enforcement, not merely hidden in discovery. |
| ID-01 | Missing, expired, wrong-audience and unauthorized-principal requests are rejected as configured. |
| ID-02 | Caller identities in logs are derived from validated credentials, not trusted incoming identity headers. |
| ID-03 | APIM-facing credentials are absent from Learn-bound headers. Verify through controlled gateway instrumentation without logging token values; there is no APIM model-token hop in this slice. |
| MODEL-01 | Deferred. The native model does not traverse APIM; no model-route governance acceptance claim. |
| MCP-03 | Disabling only the MCP route blocks the tool request while a no-tool inference task still works. Restore the policy afterward. |
| LIMIT-01 | A chosen MCP request threshold is measured and produces the expected throttling response. Model-token controls remain deferred. |
| OBS-01 | Agent ledger and gateway telemetry identify successful private MCP traffic without exposing credentials or sensitive payloads. Model traffic is not expected in APIM. |
| DATA-01 | Only approved public documentation queries and URLs leave for Microsoft Learn. No claim is made that anonymous downstream calls preserve a human user's permissions. |
| LIFE-01 | A redeploy preserves configuration; cleanup manifest identifies Azure resource-group resources and separately created Entra objects. |

## 11. Cost, approvals and lifecycle

The retained private Foundry setup costs more than a minimal public smoke test. Developer reduces
APIM cost by about $864/month. Foundry dependencies and private endpoints still incur costs at low
prompt volume. Removing the jump-box/Bastion/VPN avoids those components' costs.

Before provisioning, present:

- The selected SKU/model and all required dependencies.
- Estimated active-demo cost and a monthly equivalent, with region/currency/rate date and usage assumptions.
- Model-token and diagnostic-ingestion assumptions.
- Planned runtime and explicit cleanup/retention decisions.
- Any resource or identity permissions required beyond resource-group Contributor.

Budgets/alerts are visibility controls, not guaranteed spending caps. Closing the notebook does not stop APIM, storage, private endpoint or other recurring costs. An approved teardown must address every provisioned component and separately tracked tenant objects.

## 12. Explicit non-goals and residual exposure

- No Salesforce/vendor OAuth or human-user delegation is proven by an anonymous Microsoft Learn backend.
- No assertion that placing PaaS resources in the same subscription or region makes all their processing private or region-bound.
- No claim that the gateway prevents someone elsewhere from accessing Microsoft Learn MCP directly.
- No private-only ingress claim: the presenter explicitly selected IP-restricted public access for laptop notebooks.
- No claim of mandatory gateway egress enforcement unless the relevant runtime/network controls are explicitly configured and tested.
- No production HA/SLA claim from a disposable demo.
- No deployment of both APIM and standalone AI Gateway.
- No claim of completed model governance until MODEL-01 passes.

## 13. Official evidence and references

Documentation reviewed 2026-11-10; selected combinations remain untested.

- [S1: APIM AI gateway capabilities](https://learn.microsoft.com/azure/api-management/genai-gateway-capabilities).
- [S2: Standalone AI Gateway versus APIM service](https://learn.microsoft.com/azure/ai-gateway/compare-api-management-service).
- [S3: APIM networking models and tier support](https://learn.microsoft.com/azure/api-management/virtual-network-concepts).
- [S4: APIM private endpoints and public network access](https://learn.microsoft.com/azure/api-management/private-endpoint).
- [S5: Foundry MCP public/private connectivity and limitations](https://learn.microsoft.com/azure/foundry/agents/how-to/tools/model-context-protocol).
- [S6: Foundry private-network setup](https://learn.microsoft.com/azure/foundry/agents/how-to/virtual-networks).
- [S7: Foundry gateway-connected model configuration](https://learn.microsoft.com/azure/foundry/agents/how-to/ai-gateway).
- [S8: Official model-gateway integration sample](https://github.com/microsoft-foundry/foundry-samples/blob/main/infrastructure/infrastructure-setup-bicep/01-connections/apim-and-modelgateway-integration-guide.md).
- [S9: Azure VM Run Command](https://learn.microsoft.com/azure/virtual-machines/linux/run-command).
- [S10: Microsoft Learn MCP overview, endpoint, authentication and pricing](https://learn.microsoft.com/training/support/mcp).
- [S11: Foundry MCP authentication](https://learn.microsoft.com/azure/foundry/agents/how-to/mcp-authentication).
- [S12: APIM managed-identity backend policy](https://learn.microsoft.com/azure/api-management/authentication-managed-identity-policy).
- [S13: Microsoft Learn MCP developer reference and tool discovery](https://learn.microsoft.com/training/support/mcp-developer-reference).
- [S14: Reference private Foundry/APIM notebook](https://github.com/Azure-Samples/AI-Gateway/blob/main/labs/foundry-e2e-private/foundry-e2e-private.ipynb).
- [S15: APIM IP filtering semantics](https://learn.microsoft.com/azure/api-management/ip-filter-policy).
- [S16: Foundry inbound isolation, selected IPs and private DNS](https://learn.microsoft.com/azure/foundry/how-to/configure-private-link).

Related documents: [Architecture guidance plan](architecture-plan.md) and [Compatibility matrix](compatibility-matrix.md).

## 14. Next approval gate

Authorize read-only Azure preflight in the intended subscription, then review the SKU/model choices, supported private model-connection path and complete cost estimate. Infrastructure generation/deployment follows the agreed approvals; this document does not approve charges.

## 15. Implementation organization and notebook presentation

### Reference lab: useful foundation, not a drop-in solution

The reviewed notebook has 15 cells and deploys a modular Bicep topology: Standard v2 APIM,
Foundry Standard dependencies, private endpoints/DNS, project capability host, model-gateway
connection, observability and optional cross-region model and Bastion/jump-box.

Important differences from this demo:

- The notebook's shown runtime tests are direct model API calls, not proof of a Foundry agent invoking MCP through APIM.
- Its gateway-connection module defaults to APIM's master subscription key. Its direct model tests use scoped APIM keys; APIM uses managed identity downstream. That is not workload identity propagation across both hops.
- We will not copy its key-bearing desktop scripts or broaden project connection sharing without a requirement.
- We omit cross-region inference and the VM/Bastion operator path.
- We add the Learn MCP route, explicit workload authorization, local IP-restricted ingress and evidence-producing agent calls.
- The lab warns about possible Sweden Central capability-host failures. Investigate before finalizing deployable Foundry modules; do not silently change the approved region.

Treat the sample as an implementation reference, with attribution, not proof that every selected runtime,
region, authentication method and transport composition is supported.

### Source-of-truth boundary

| Layer | Owns | Notebook role |
| --- | --- | --- |
| Bicep foundation | Network, DNS, identities, APIM service, Foundry/dependencies, model deployment, diagnostics and resource RBAC | Load deployment outputs and explain the deployed topology; do not run a long infrastructure deployment during the customer walkthrough |
| Bicep gateway configuration | Existing APIM MCP API/backend, XML policies and Foundry MCP connection | Preview and apply the same reviewed configuration; no parallel ad-hoc REST implementation |
| Tenant identity script | Explicitly approved Entra application/audience and application-permission assignments not covered by the chosen ARM deployment | Display identity relationships without secrets; no implicit tenant-wide mutation |
| Python SDK helpers | Agent lifecycle, MCP-aware validation, invocation and telemetry queries | Small, readable cells call reusable functions and show results |
| KQL | Gateway/agent evidence queries | Display real observations and missing/late telemetry explicitly |

Stable configuration belongs in source control. Agent creation/invocation belongs in SDK code.
Connections should use Bicep where the required schema is supported; if a connection requires
a different management API, document that exception and use one idempotent implementation.

### Implemented file layout

The implementation follows this layout; use the [README](README.md) for executable instructions.
Azure provisioning and live acceptance tests have not run.

```text
azure.yaml                     # Infrastructure-only azd project and hooks
infra\
  main.bicep                    # Foundation entry point
  gateway.bicep                 # Existing-service route/policy/connection entry point
  main.parameters.json          # azd environment parameter bindings
  modules\                     # Cohesive network, Foundry, APIM and monitoring modules
  policies\                    # MCP and authentication XML policies
scripts\
  Test-Preflight.ps1            # Subscription, tools, region/quota and input checks
  Complete-Provisioning.ps1     # Explicit azd postprovision configuration hook
  Configure-Identity.ps1        # Separate, explicitly approved tenant operations
  Configure-Gateway.ps1         # Apply gateway.bicep, also callable from notebook
notebooks\
  01-configure-gateway.ipynb
  02-run-foundry-agent.ipynb
  03-trace-and-controls.ipynb
demo\
  configuration.py             # Validate/load non-secret deployment outputs
  agent.py                     # Foundry SDK create/invoke and lifecycle records
  mcp_checks.py                # Direct authentication/tool/throttling checks
  evidence.py                  # Correlation ledger and telemetry queries
queries\
  gateway-flow.kql
tests\
  test_demo.py                 # Focused helper/configuration/notebook tests
requirements.txt               # Pinned SDK/notebook dependencies
.local\                        # Ignored outputs and run evidence; not notebook secrets
```

Keep helpers small; do not build a generic orchestration framework. Save notebooks with outputs
cleared. Persist no access tokens, APIM keys, user authentication caches or sensitive payloads.

The Learn implementation is a transparent MCP-over-HTTP APIM API, not a native MCP Servers
catalog entry. The runtime connections use the documented project-managed-identity contract;
catalog type gaps are narrowly suppressed in Bicep. These compile checks do not prove live
runtime compatibility. The gateway must still pass the managed-agent and private-path tests.

### Three-notebook customer walkthrough

| Notebook | Presenter action | Evidence on screen |
| --- | --- | --- |
| 01 - Configure gateway | Load outputs; inspect the Learn route, identity and policies; explicitly apply approved configuration | Actual target, policy settings, principal and permitted tools |
| 02 - Run Foundry agent | Create the agent with the native model and APIM MCP endpoint; run a public documentation task | Response with citations, tool-call details and run identifiers |
| 03 - Trace and controls | Query private MCP traffic; test tool denial/throttling; restore baseline | Observed identities, decisions, status and latency; explicit pass/fail results |

Predeploy infrastructure before the meeting. Present the Bicep what-if/deployment result briefly,
then spend demo time on configuration, the live agent task and evidence.

Use a shared run ledger containing the local demo run ID, UTC interval, agent/version, available
response/session/tool IDs and observed gateway request/trace IDs. A local demo ID is not proof
that Foundry automatically forwards it through every hop. Verify W3C trace propagation before
claiming a single distributed trace. If a link is unavailable, show the supported identifier/time
correlation explicitly and label the gap.

Poll telemetry with a bounded timeout. An empty query is "not yet observed" or a failed evidence
test, not a successful trace. Do not fabricate downstream spans for Microsoft Learn.

Policy-change demonstrations must be explicit, target only demo resources and restore the
reviewed baseline even after a failed test. Merely denying discovery does not prove tools/call
authorization. A direct SDK model call does not prove the agent model route.

### Local notebook safety and deployment gates

- Require the explicit target subscription/resource group and operator public IPv4 address. Never default an allowlist to all addresses.
- Use the laptop's internet egress IP, not its LAN address. Account for corporate proxies/NAT; do not discover it by sending credentials or internal data to an IP-echo service.
- Keep APIM IP filtering and Entra checks effective for both public operator access and the intended private workload caller; do not broadly exempt private traffic from authorization.
- Notebook operator credentials and Foundry/APIM workload identities are distinct. Log identity provenance, not tokens.
- Do not install dependencies, enable public access, mutate tenant identities, deploy resources or delete the resource group merely by running an initialization cell.
- Perform regional/supportability and cost preflight before billable deployment. Script generation does not authorize charges.
