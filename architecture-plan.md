# Enterprise access to third-party MCP servers through Azure API Management

Status: proposed plan for review; not an approved implementation design.
Initial documentation review: 2026-11-10.

Discovery baseline: [Documentation-grounded compatibility matrix](compatibility-matrix.md).
This separates documented client capabilities from conditional APIM/vendor compositions,
preview features, explicit exclusions, and unresolved validation items. No live integration
has been certified.

Current implementation focus: [Foundry/APIM demo plan](demo-plan.md).
The selected first demo uses Microsoft Learn MCP and one non-production APIM Developer instance for MCP governance;
the model stays native to Foundry and model-through-APIM is deferred. It retains
private runtime/backend paths, IP-restricted public ingress for laptop notebooks, Sweden Central,
azd with Bicep and a dedicated new resource group. Private-only operator ingress was explicitly
replaced by the laptop IP-allowlist choice; no Bastion, jump-box or VPN is planned.
The broader multi-client and delegated SaaS guidance remains future work. The Developer-tier
cost/scope revision is approved; Azure validation and live proof are pending.

Deployment automation uses a separately bootstrapped SP with administrator-approved Graph
application permissions and Azure RBAC; local certificate authentication is the recommended setup.
It is not the MngEnv human operator, the secretless gateway API audience, or the runtime project
MI. Deployment authority is not propagated to tool calls. See the [deployment identity contract
and bootstrap procedure](README.md#three-separate-identities). This revision is locally tested,
not live provisioned; user-session Graph CAE remediation remains a separate unresolved issue.

## 1. Confirmed scope

- Clients: Microsoft Foundry Agent Service, Microsoft Copilot Studio, GitHub Copilot agent mode in VS Code, GitHub Copilot cloud/coding agent, and GitHub Copilot CLI or SDK.
- Backends: third-party publicly hosted SaaS MCP servers. The customer cannot change their implementation or network configuration.
- Identity: both user-delegated access and autonomous workload/agent access.
- Networking: compare authenticated public APIM ingress with private-only APIM ingress.
- Delivery: iterative planning, technically detailed enterprise guidance, then an executable sample. No provisioning or application implementation in this phase.

## 2. Architectural principles

1. Treat client-to-APIM and APIM-to-vendor authentication as separate trust boundaries.
2. Do not equate the person initiating an agent run with the identity used for tool execution.
3. Distinguish user authentication, workload authentication, tool authorization, and downstream data authorization.
4. An Entra access token for APIM is not automatically usable at a third-party SaaS endpoint.
5. Managed identity represents a workload, not the initiating user. A shared vendor credential does not preserve downstream per-user permissions.
6. User context in an unsigned header is not a trusted identity or authorization mechanism. Correlation is not delegation.
7. APIM governs traffic routed through it. It cannot itself prevent direct access to an independently reachable vendor endpoint.
8. Private APIM ingress does not make the public vendor connection private.
9. Client configuration and tool approval settings complement gateway enforcement; they do not replace it.
10. Document unsupported combinations rather than inventing a universal authentication or private-network solution.

## 3. Candidate reference architecture

```text
Users and autonomous jobs
          |
          v
Client-specific agent runtime
          |
          | Client credential or user-delegated authorization
          | Public TLS or a validated private network path
          v
APIM MCP gateway
  - Validate caller identity and intended audience
  - Authorize the permitted server and tool
  - Apply quotas and emit redacted audit events
          |
          | Explicit vendor-compatible credential model
          | Optional authorization component if required and justified
          v
Third-party public SaaS MCP endpoint
          |
          v
Vendor-enforced resource and data permissions
```

This is a logical architecture, not evidence that every selected client can use every path. Whether an additional authorization component is necessary is an outcome of vendor and client capability analysis.

## 4. Iteration 1: discovery and supportability

Produce a sourced compatibility matrix with a separate row for each client surface. Split CLI and SDK if their capabilities differ. Split Foundry agent/runtime types where relevant.

For each row, record:

- Supported remote MCP transport and protocol version.
- Interactive OAuth, static headers, workload authentication, and token refresh support.
- Actual caller principal and credential storage location.
- Organization, repository, environment, and local-device policy controls.
- Private DNS and routing requirements; where MCP calls actually originate.
- Licensing, region, SKU, preview/GA status, documentation date, and test status.

Inventory each candidate SaaS provider:

- MCP URL, tools, protocol version, and transport.
- OAuth issuer, metadata, resource/audience, scopes, registration, consent, refresh, and revocation.
- User-delegated versus application/service-account permissions.
- Whether a customer-owned OAuth application is supported.
- IP restrictions, tenant restrictions, credential issuance controls, and audit export.
- Data residency, retention, tool side effects, and acceptable test data.

Exit gate: select one named SaaS provider and a read-only tool for the first real integration. Record unknowns and unsupported combinations explicitly.

## 5. Iteration 2: identity and authorization design

Produce sequence diagrams and a token ledger for:

1. User-authorized vendor access through APIM, where supported.
2. Workload-authenticated APIM access using a separate least-privilege vendor application or service account.
3. User-delegation/token-exchange patterns only where the client, issuer, gateway design, and vendor explicitly support the required contract.
4. A constrained key-based client path, if a selected client cannot use the preferred OAuth design.

At each hop, identify the token issuer, subject, tenant, client/actor, audience/resource, scopes or roles, token recipient, validator, credential custodian, expiration, refresh, consent, and revocation behavior. Identify where user identity is preserved, independently re-established, replaced, or unavailable.

Separate OAuth resource discovery and client registration from API request authorization. Design challenges, metadata URLs, redirects, callback registration, and audience handling for the APIM-facing endpoint. Do not forward arbitrary bearer tokens to a different resource.

Define who may invoke each server and tool, with read/write separation and vendor data permissions. Distinguish tool discovery filtering from enforcement on direct tool invocation.

Exit gate: every permitted path has a valid credential and authorization story at both boundaries. Reject any path that relies on unsupported token reuse or trusted caller-supplied identity headers.

## 6. Iteration 3: networking, governance, and operations

Compare:

- Public authenticated APIM: compatible-client reachability, TLS, identity enforcement, throttling, supported ingress protections, and controlled egress.
- Private APIM: client runtime placement, connectivity, private DNS, routing, and the relevant APIM SKU/network features.
- Hybrid deployment: shared policy standards with different ingress paths only if client requirements justify the complexity.

Validate streaming, timeouts, MCP session headers, cancellation, and any intermediary behavior. Do not add a generic HTTP reverse proxy or WAF without testing protocol compatibility.

For GitHub clients, distinguish IDE organization controls, cloud/coding-agent repository settings and secrets, and CLI/SDK application controls. Verify registry/allowlist enforcement scope and network policy coverage for each surface. Do not assume GitHub Actions OIDC is available to every Copilot runtime.

Cover credential rotation, tenant isolation, quota attribution, tool schema changes, prompt-injection risks, data exfiltration, write approvals, vendor outages, and emergency access revocation. Avoid retries that can duplicate side effects.

Define logs that correlate agent run, authenticated caller, gateway request, vendor request, tool, authorization result, and latency without logging tokens, secrets, or sensitive tool payloads. Treat unavailable vendor identity attribution as a limitation, not a successful identity-propagation result.

Exit gate: validated connectivity per client, documented bypass exposure, and an operational ownership model.

## 7. Iteration 4: incremental sample

Agree implementation language and IaC tool before scaffolding.

Build in small increments:

1. One client, one APIM endpoint, one read-only third-party MCP tool, and one supported authentication pattern.
2. Add a second identity pattern and demonstrate the difference between user and shared-workload permissions.
3. Add the remaining client surfaces with separate configuration and evidence.
4. Add private ingress only for clients with a supported and verified private route.

A controlled diagnostic MCP server may be used separately to inspect identity behavior, but it does not substitute for the third-party SaaS integration or prove what that vendor receives.

Deliver reproducible setup, policies, client configurations, safe credential setup, verification scripts, teardown instructions, expected costs, and clearly labeled limitations. Deployment requires separate approval.

## 8. Acceptance tests

- Authorized identity can discover and invoke only permitted tools.
- Missing, expired, wrong-issuer, wrong-audience, wrong-tenant, and insufficient-permission credentials fail as designed.
- An authenticated caller cannot invoke a forbidden tool by bypassing discovery.
- Two users with different vendor permissions receive appropriately different results in the delegated scenario.
- The workload scenario explicitly demonstrates shared application/service-account identity rather than claiming user propagation.
- Untrusted identity headers cannot change authorization.
- Refresh, revocation, session isolation, and secret rotation behave as documented, including propagation delays.
- Public and private connectivity tests run from the actual client execution location.
- Streaming works; configured limits are measured; mutation retries do not duplicate actions.
- Logs correlate the request without exposing credentials or sensitive payloads.
- Direct vendor access is tested or documented as a remaining bypass path; gateway enforcement is not overstated.

## 9. Documentation and evidence standards

Final guidance will include reference architectures, per-client capability tables, sequence diagrams, token ledgers, policy examples, deployment choices, operations guidance, and tested failure cases.

Label assertions as documented, experimentally verified, proposed, unsupported, or unknown. Cite first-party Microsoft, GitHub, vendor, and MCP specification sources. Recheck time-sensitive claims before implementation.

Initial evidence:

- [APIM: expose and govern an existing MCP server](https://learn.microsoft.com/azure/api-management/expose-existing-mcp-server). Documents remote MCP prerequisites and current limitations; these must inform compatibility selection.
- [Foundry: MCP authentication](https://learn.microsoft.com/azure/foundry/agents/how-to/mcp-authentication). Distinguishes shared identity, supported client-user delegation, and separate OAuth user sign-in. Do not generalize its endpoint-specific delegation support to arbitrary APIM URLs.
- [Copilot Studio: add an existing MCP server](https://learn.microsoft.com/microsoft-copilot-studio/mcp-add-existing-server-to-agent). Documents API-key and OAuth configuration, including multiple OAuth onboarding modes.
- [GitHub: MCP concepts and client surfaces](https://docs.github.com/en/copilot/concepts/customizations/mcp). Distinguishes IDE, personal cloud, and repository-level configuration. Do not assume one authentication/configuration model across all surfaces.
- [MCP authorization specification](https://modelcontextprotocol.io/specification/2025-06-18/basic/authorization). Starting point for standards analysis; verify the negotiated version and applicable current specification during detailed design.

## 10. Next review checkpoint

Approve or revise this scope and iteration order. Then complete the client/provider compatibility matrix and select the first vendor/client combination before writing detailed implementation guidance.

The initial client matrix is now documented. Microsoft Learn is selected for the first anonymous public
MCP demo; Salesforce is the planned later extension, with its identity flow still to be designed.
The next checkpoint is the demo preflight, exact runtime/model/SKU choices and cost approval.
Infrastructure and durable gateway configuration will be Bicep; notebooks will present configuration,
agent invocation and observed flow evidence. Keep Foundry's preview custom-MCP
`AgentOnBehalfOfUser` path distinct from `UserEntraToken`, and do not assume GitHub registry
restrictions or its agent firewall provide complete MCP bypass prevention.
