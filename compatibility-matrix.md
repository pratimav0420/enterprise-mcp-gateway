# Enterprise MCP through APIM: documentation-grounded compatibility matrix

Documentation reviewed: 2026-11-10; private Foundry/APIM path rechecked 2026-11-11.
Status: architecture discovery baseline, not implementation certification.
Runtime validation, updated 2026-11-11: the original private slice remains blocked on operator
firewall access. The separately approved public Foundry/APIM route passed real MCP initialization,
tool discovery, a project-MI agent microsoft_docs_search call, gateway/backend success with the
validated project principal/Tools.Invoke, anonymous 401 and forbidden-tool 403. See the
[executed-notebook results](README.md#current-public-baseline---verified).
The public route has no source-IP filter; the original private API/global policy remains intact.
This does not certify private routing, native APIM MCP catalog behavior, SaaS user delegation
or other clients. There are 57 passing Python regression tests.
Related scope: [Architecture plan](architecture-plan.md).

Current demonstration: [Foundry/APIM demo plan](demo-plan.md). The first slice now prioritizes
Foundry, APIM Developer for MCP (native Foundry model; model gateway deferred), private runtime/backend paths, IP-restricted public
operator ingress for laptop notebooks, and Microsoft Learn MCP. That operator-ingress exception
is now blocked by live testing and requires an explicit design decision; it must not be treated
as an established replacement for private-only operator ingress. The private runtime composition
still needs testing. Salesforce
is the planned later authenticated-SaaS extension; its identity flow is not yet validated.

### Current private-path evidence check

- **C / blocked in this deployment:** the public laptop-to-Foundry agent path returns firewall
  HTTP 403 for creation and listing, although the observed public IPv4 matches the deployed rule.
  The [Agent Service networking matrix](https://learn.microsoft.com/azure/foundry/agents/concepts/networking-options)
  lists private-endpoint inbound access for BYO-VNet setups; selected-IP public inbound is listed
  under public egress. General Foundry public-access capability is not certification of the
  selected agent composition. Validate using an approved VNet-connected operator client before
  claiming this path works. This failure occurs before APIM/MCP and does not disprove that
  downstream private route.
- **D:** Foundry documents private MCP endpoints with private networking and documents project
  managed identity authentication with a configured audience. Its private MCP reference deployment
  uses internal Azure Container Apps and a dedicated MCP subnet; it does not by itself certify our
  APIM Developer/private-endpoint variant. [F1] [F2]
- **D:** [APIM inbound private endpoint guidance](https://learn.microsoft.com/azure/api-management/private-endpoint)
  explicitly includes Developer, supports only the Gateway endpoint, requires appropriate private
  DNS, and prohibits combining a classic Developer private endpoint with VNet injection.
- The implementation uses Developer without APIM injection, a Gateway private endpoint on the
  nondelegated endpoints subnet, and `privatelink.azure-api.net` linked to the agent VNet. The
  Foundry agent subnet is /24 and delegated to `Microsoft.App/environments`, matching the documented
  /27-or-larger requirement. This is a static configuration check, not observed DNS or packet flow.
- **C:** The complete Foundry -> APIM Developer private endpoint -> public Learn MCP route still
  needs an actual agent tool call, correct token/audience/role enforcement, private DNS resolution,
  source-network evidence and successful MCP transport. Admin rights and a successful ARM
  validation do not prove this runtime composition. No additional identity permissions were
  found necessary by this documentation check.

## 1. Scope and how to read this document

Target topology: agent/client -> Azure API Management -> third-party public SaaS MCP server. The customer does not control the vendor's implementation or network configuration.

The matrix distinguishes two questions:

1. Can the client authenticate to and communicate with the APIM-facing MCP endpoint?
2. Can APIM access the vendor with the correct credential and preserve the required authorization semantics?

A documented answer to question 1 does not establish question 2.

### Evidence labels

| Label | Meaning |
| --- | --- |
| **D - Documented** | The cited first-party product documentation explicitly describes the capability. This is not a claim that our proposed deployment has been tested. |
| **C - Conditional** | An architectural composition of documented capabilities, dependent on configuration, vendor behavior, or a specific execution environment. Requires end-to-end validation. |
| **P - Preview** | Explicitly identified as preview in the cited documentation. Other prerequisites still apply. |
| **X - Not supported** | The cited documentation explicitly excludes the capability in the stated scope. |
| **U - Not established** | The reviewed sources do not establish this capability. This does not mean the feature is impossible or absent. |

Unless stated otherwise, "OAuth" below means OAuth to the custom MCP endpoint, not signing in to GitHub Copilot itself. "User identity" means the principal represented by the access credential, not an email address attached to a request.

Current Foundry guidance is used. Do not apply these entries unchanged to classic/legacy Agent Service APIs or SDKs. Copilot Studio's cited MCP onboarding guidance explicitly applies to its **standard harness**. VS Code's current documentation distinguishes **Local** and **Copilot** harnesses; their configuration and credential handling are not interchangeable. [F1] [F2] [S1] [V1]

## 2. APIM gateway baseline

These are gateway capabilities, not assurances about every client or SaaS provider.

| Capability | Status and documented boundary | Design implication |
| --- | --- | --- |
| Govern an existing remote MCP server | **D.** APIM documents exposing an existing remote server. Applicable tiers: Developer, Basic, Basic v2, Standard, Standard v2, Premium, Premium v2. [A1] | This is the relevant feature, rather than converting REST operations into new MCP tools. Consumption is not in this feature's applicability list. |
| Backend protocol and transports | **D.** Existing server must conform to MCP `2025-06-18` or later. Streamable HTTP and legacy SSE are listed. [A1] | Prefer Streamable HTTP for the shared baseline. APIM's minimum does not prove that every client supports every later MCP version or extension. |
| MCP feature coverage | **D** tools and resources; **X** prompts for existing external MCP servers. **X** MCP server capabilities in APIM workspaces. [A1] | Do not promise prompt support or APIM-workspace isolation for this design. Client-side resource support can be narrower. |
| Inbound subscription key | **D.** `Ocp-Apim-Subscription-Key` in a request header. [A2] | A key identifies a credential/subscription, not necessarily an individual user or an Entra principal. Avoid shared keys where principal attribution is required. |
| Inbound Entra bearer token | **D.** Validate tokens with policies such as `validate-azure-ad-token`. [A2] | Configure the intended tenant, resource audience, client and scope/role restrictions. Merely validating a signature is not complete authorization. |
| MCP OAuth discovery and sign-in | **C.** APIM security guidance links PRM/client-authorization samples in addition to token-validation policies. [A2] [M1] | A JWT validation policy alone does not establish a working discovery, registration, consent, redirect and refresh flow. Design and test those surfaces explicitly. |
| Outbound vendor OAuth | **D.** Credential manager can manage connections, acquire/cache/refresh tokens, and inject them with `get-authorization-context` and `set-header`. [A2] [A3] | Provider compatibility and the selection of a shared versus per-user connection still need design. Do not assume automatic per-user vendor mapping. |
| Outbound managed identity | **D.** `authentication-managed-identity` obtains an Entra token for a specified resource. [A4] | This is APIM's workload identity, not the incoming user. It works only if the downstream resource accepts the resulting Entra credential. |
| Private ingress and VNet features | **D.** Networking options vary by tier and distinguish inbound private endpoints, VNet integration and VNet injection. [A5] | Choose a supported combination; neither a private endpoint nor outbound VNet integration establishes both directions by itself. |
| Response logging | **D.** Existing-MCP prerequisites require global Frontend Response payload logging to be set to zero bytes; selective API logging is described separately. [A1] | Preserve streaming behavior and avoid unintended payload disclosure. This is a concrete setup requirement, not just a generic logging recommendation. |

The existing-server article describes standards-compliant authorization/no authorization in its limitations and separately lists API keys among possible credentials in its prerequisites. Do not treat that wording as proof that any proprietary vendor authentication scheme works. Validate the selected provider against both requirements. [A1]

## 3. Client-to-APIM: protocol and authentication matrix

All APIM compositions below remain **C** until tested with the chosen gateway configuration. A **D** in a cell describes the underlying client capability.

| Client surface | Remote protocol/transport evidence | Interactive user authorization | Fixed headers / keys / supplied bearer | Native workload identity to APIM |
| --- | --- | --- | --- | --- |
| **Foundry Agent Service: managed MCP tool** | **D** remote MCP by URL; documented streamable-HTTP integration example. Do not infer universal legacy-SSE support or a protocol-version ceiling. [F1] | **D** custom OAuth and managed OAuth for supported publishers. **P** custom Entra user delegation through `AgentOnBehalfOfUser`; restrictions in section 4. [F2] [F3] | **D** key/token credentials in project connections. These are shared authentication, not automatic per-user delegation. [F2] | **D** agent identity or project managed identity with a configured audience. APIM must authorize the actual principal and resource token. [F2] |
| **Foundry hosted agent: custom application makes MCP calls directly** | **C** depends on the application's MCP client library. Built-in Foundry tool calls and the container's own outbound calls have different paths. [F4] | **U** a universal hosted-app OAuth implementation; application responsibility if bypassing managed MCP tooling. | **C** application/client implementation; not inherited automatically from a managed project connection. | **C** depends on the identity exposed to the application and its token-acquisition code. Do not assume managed-tool configuration automatically applies. |
| **Copilot Studio: standard-harness MCP tool** | **D** Streamable HTTP. **X** legacy SSE after August 2025. [S1] | **D** OAuth 2.0 onboarding: dynamic discovery, dynamic registration, or manual configuration. Connection sign-in is distinct from agent-channel sign-in. [S1] | **D** API key via a configured header or query parameter. Prefer a header for the sample. [S1] | **U** a native managed-identity or generic client-credentials option in the reviewed MCP onboarding guidance. Do not equate a maker-owned connection with a service principal. |
| **GitHub Copilot in VS Code: Local harness / VS Code format** | **D** stdio, HTTP and SSE; docs describe trying HTTP Stream and falling back to SSE. Only remote HTTP is relevant to APIM. [V1] | **D** browser OAuth, configured client ID, and secret-storage handling for confidential-client secrets. [V1] | **D** headers and securely stored input variables in the VS Code format. [V1] | **U** built-in Entra managed-identity acquisition for arbitrary APIM endpoints. An externally supplied bearer token does not establish automatic acquisition/refresh. |
| **GitHub Copilot in VS Code: Copilot harness / portable configuration** | **D** portable configuration; workspace-root format lists stdio/HTTP, while Copilot user configuration additionally lists SSE. [V1] | **D** OAuth described as an authentication alternative when the server supports it. VS Code-specific `oauth` fields are not a universal portable schema. [V1] | **D** HTTP headers/environment references. **X** forwarding servers that require VS Code interactive input variables; no built-in mapping from an existing VS Code SecretStorage value to a header. [V1] | **U** native Entra workload acquisition for arbitrary APIM. Pin the harness/runtime before implementation. |
| **GitHub Copilot cloud/coding agent: repository settings or custom-agent MCP configuration** | **D** remote MCP configuration; tools only, not MCP resources/prompts. [G1] | **X** remote OAuth servers in repository settings/custom-agent profiles, explicitly documented. [G1] | **D** remote headers and Copilot secrets; configuration and credential permissions must be controlled. [G1] | **U** automatic federation/token refresh for an arbitrary remote APIM MCP endpoint. Actions-based Azure authentication examples exist, but are not a universal remote-MCP OAuth capability. [G1] |
| **GitHub Copilot CLI** | **D** HTTP = Streamable HTTP; SSE = legacy deprecated transport, still supported for compatibility; also stdio. [C1] | **D** GitHub-managed connectors provide sign-in to supported services. **U** the complete automatic OAuth contract for an arbitrary APIM server in the reviewed custom-server setup guidance. Do not mark this unsupported. [C1] | **D** custom HTTP headers and environment-based configuration. [C1] | **C** a separately engineered token supplier/client path; **U** turnkey managed identity for arbitrary custom MCP in the reviewed guide. |
| **GitHub Copilot SDK** | **D** local/stdio and remote HTTP/SSE; programmatic per-session configuration and tool selection. [K1] | **U** turnkey generic interactive OAuth and refresh for arbitrary APIM in the reviewed SDK MCP guide. SDK/GitHub authentication is a separate concern. | **D** application-supplied HTTP headers, including bearer credentials. [K1] | **C** host application acquires an APIM-audience token and supplies it. Token renewal and MCP session lifecycle must be implemented/verified; no automatic behavior inferred. |

### Boundaries that must not be erased

- GitHub-managed **connectors** are a distinct supported-services feature, not proof that a repository-configured arbitrary APIM endpoint supports OAuth. GitHub also documents that connectors are not yet supported in Actions-hosted sessions such as issue-assigned sessions. [G1] [C1]
- Foundry's native workload identity can authenticate to an Entra-protected APIM endpoint without making the SaaS vendor accept Entra tokens. [F2] [A4]
- Supplying a short-lived access token in a static header proves neither unattended renewal nor safe long-running-session behavior. This is a validation item, not an enterprise identity architecture.
- An API key/PAT can be personal or shared, but it does not by itself establish the modern delegated OAuth flow or the initiating agent user's identity. Foundry explicitly categorizes its key-based connection method as shared authentication. [F2]

## 4. What identity can reach the SaaS provider?

| Pattern | APIM receives / validates | Vendor receives | User authorization outcome | Compatibility conclusion |
| --- | --- | --- | --- | --- |
| **Workload identity at APIM + vendor application credential** | Agent/application principal and APIM resource token. | A vendor-supported application/service principal credential. | Vendor application permissions, not the initiating user's permissions. | **C.** Native client acquisition is documented for Foundry; other clients differ. Vendor must support application access. [F2] [A2] |
| **Workload/key at APIM + shared vendor account connection** | Workload credential or subscription key. | A credential representing the configured shared vendor account. | Shared account access; gateway attribution does not recreate per-user vendor authorization. | **C.** APIM credential manager documents unattended shared-connection semantics. A refreshed user-account OAuth connection is not the same as application-only access. [A3] |
| **User authorization to the APIM-facing MCP resource** | A valid user-delegated token for the protected resource represented by APIM. | Requires an explicit vendor-compatible downstream credential strategy. | Preserved only if the downstream flow actually represents/authorizes that user. | **C.** OAuth-capable clients can participate, but this is not an automatic Entra-to-vendor exchange. [A2] [A3] [M1] |
| **Per-user vendor OAuth connection managed at the gateway** | Authenticated caller plus an authorized mapping to that caller's connection. | Vendor OAuth token for the consenting vendor user. | Vendor can enforce that vendor user's permissions. The enterprise and vendor user accounts may require explicit mapping. | **C.** Credential manager documents an attended scenario. User enrollment, connection isolation, selection and revocation require design and tests. [A3] |
| **Foundry custom OAuth to an MCP resource** | OAuth token acquired through Foundry's per-user connection flow. | Depends on whether the APIM-facing resource and downstream credential model are correctly designed. | Separate OAuth sign-in, not necessarily reuse of the incoming Entra session. | **D** Foundry capability; **C** APIM/vendor composition. Foundry documents tenant/RBAC requirements and custom-audience restrictions. [F2] |
| **Foundry custom MCP `AgentOnBehalfOfUser`** | Entra delegated token representing agent + user for the configured downstream resource. | A separate vendor-compatible credential is still required if SaaS does not accept that token. | Delegation to APIM can be preserved without automatically extending to the SaaS resource. | **P/C.** Custom MCP is documented, but requires `AgentBlueprint` endpoint authorization, explicit fully qualified scopes for one resource, blueprint permissions and downstream consent. [F3] |
| **Foundry `UserEntraToken` to arbitrary APIM URL** | Not a generic supported-target contract. | Not applicable as a universal pattern. | Cannot claim supported incoming-user propagation to any custom APIM URL. | **X** as a generic custom-MCP mechanism: documentation directs custom MCP to `AgentOnBehalfOfUser`, not `UserEntraToken`. [F3] |
| **Reuse an APIM-audience token at an unrelated SaaS audience** | Token issued for the APIM-facing resource. | Wrong-resource token. | Does not establish legitimate vendor authorization. | **X** as the proposed identity design. Implement the correct resource-bound downstream authorization, not blind token forwarding. [M1] |

### Specific Foundry guardrails

1. `UserEntraToken` is restricted to supported integrations/endpoint patterns; overriding a URL does not create generic delegation support. [F2] [F3]
2. `AgentOnBehalfOfUser` for custom MCP is documented **preview**, not an unsupported feature and not a GA baseline. It is not available through the `AzureRbac` / `Entra` endpoint scheme alone. [F3]
3. OAuth identity passthrough requires the documented user access role and a matching Foundry tenant; the article states cross-tenant token exchange is unsupported. Do not generalize this statement to every possible SaaS account topology. [F2]
4. Managed OAuth restricts sending tokens for known Microsoft audiences to untrusted custom endpoints. Microsoft recommends custom OAuth with an audience you control for a custom server. [F2]
5. Project-connection API keys are shared secrets; the documentation warns that people with project access can access them. They are not a safe place to pretend each end user's personal credential is automatically isolated. [F2]

## 5. Public versus private APIM reachability

"Private APIM" means its gateway is reachable only over an approved private route. It does not mean the downstream public SaaS endpoint becomes private.

| Client execution surface | Authenticated public APIM | Private-only APIM | Required qualification |
| --- | --- | --- | --- |
| **Foundry managed MCP tool, Basic setup** | **D/C** public remote MCP is documented; APIM authentication must match. [F1] | **X** private MCP on Basic in the article's known limitations. [F1] | Do not infer private MCP support from a deployment template's name. |
| **Foundry managed MCP tool, Standard + BYO VNet** | **C** subject to actual egress rules. | **D** private MCP capability; **C** private APIM as the selected target. [F1] [F4] | Article's tested private-server hosting example is Container Apps on a dedicated MCP subnet. Do not advertise private APIM as that specific internally validated example. Verify data-proxy routing, DNS and APIM connectivity. |
| **Foundry hosted app making direct calls** | **C** application egress path. | **C** host subnet connectivity and DNS. [F4] | The container's direct outbound traffic and registered tool-server calls use different documented paths. |
| **Copilot Studio standard-harness MCP tool** | **D/C** remote MCP onboarding is documented. [S1] | **U** complete private MCP-to-APIM path in the reviewed MCP and VNet guidance. [S1] [S2] | Copilot Studio VNet guidance documents HTTP nodes, telemetry and VNet-supported connectors, with Managed Environment prerequisites. Do not promote generic VNet support into verified private MCP support. |
| **VS Code, either harness** | **C** if its execution host has egress. | **C** local/remote host must resolve and route to private APIM, e.g. through approved corporate connectivity. [V1] [V2] | Remote development/container sessions can move configuration and execution away from the laptop. Validate the actual host, not just the VS Code UI machine. |
| **GitHub cloud/coding agent on GitHub Actions** | **C** runtime access and configured credentials. | **C** supported runner placement/networking must provide the route. [G4] [G5] | Organization runner controls are documented specifically for Actions sessions, not cloud sandboxes. Larger runners support Azure private networking. Do not infer equivalent behavior for every agent session. |
| **GitHub cloud/coding agent in a cloud sandbox** | **C** subject to platform behavior and authentication limits. | **U** customer-VNet/private-APIM path in the reviewed sources. [G4] | Do not apply Actions runner setup, federation or networking settings to the sandbox. |
| **Copilot CLI** | **C** host egress and authentication. | **C** run on a host with private routing and DNS. | Local CLI networking is not the GitHub cloud-agent networking model. |
| **Copilot SDK application** | **C** host egress and authentication. | **C** deploy the app/runtime in an environment with the route and DNS. | SDK is not a hosting or private-connectivity service. |

### APIM networking constraints to carry into design

- Inbound private endpoint: documented for Developer, Basic, Standard, Standard v2, Premium and Premium v2; gateway only. Basic v2 is not in that list. [A5]
- Outbound VNet integration: documented for Standard v2 and Premium v2. It does not by itself make ingress private. [A5]
- Classic VNet injection: Developer/Premium; Premium v2 has its own VNet injection model. [A5]
- Select the exact SKU/network combination and its current constraints before estimating cost or promising private-only operation. No SKU or deployment region has been selected.
- Private ingress still needs an allowed outbound route from APIM to public SaaS, vendor OAuth endpoints, and required platform dependencies. Specific egress enforcement depends on the selected topology.

## 6. Enterprise governance and credential ownership

| Surface | Documented controls / credential location | Important limit |
| --- | --- | --- |
| **APIM** | Inbound identity policies, subscriptions, separately configured backend credentials, credential-manager access policies and connection lifecycle. [A2] [A3] | APIM subscription/product access is not a substitute for tool-level and vendor-data authorization. Policy editors are privileged; managed-identity policy guidance explicitly warns about token exfiltration by policy editors. [A4] |
| **Foundry managed MCP tools** | Project connections, agent or project workload identity, OAuth consent per user/tool connection, and MCP call approval configuration. [F1] [F2] | Agent approval and allowed-tool configuration do not prove APIM denies direct forbidden-tool calls. Project-identity sharing broadens the identity boundary. |
| **Copilot Studio standard harness** | MCP connection configuration and Power Platform connector/data policies. Microsoft explicitly states that blocking Power Platform connectors also blocks access to tools in connected MCP servers. [S1] [S3] | Authenticating the chat user is not proof the tool uses that user's connection. Verify the tool connection owner, execution mode and policy applicability. Do not extrapolate these controls to a different harness. |
| **VS Code** | Harness-specific configuration, server trust, tool approvals, and applicable enterprise-managed settings. VS Code format can use secret inputs; portable/Copilot paths have different restrictions. [V1] [V2] [G7] | Trusting a server, authenticating it and approving a tool are different decisions. A personal configuration file is not a secret store. |
| **GitHub cloud/coding agent** | Repository administrator MCP configuration, explicit tools, secret references; enterprise MCP policy and managed allow/deny lists within documented scope. [G1] [G6] [G7] | Tools can run autonomously without per-call approval. Remote OAuth is unsupported for the repository/custom-profile path. Allowlists have a custom-agent-profile exclusion; firewall caveat below. |
| **Copilot CLI** | User/project MCP configuration, selected tools, enterprise registry/allowlist policy and managed settings where supported. [C1] [G6] [G7] | Configuration from a repository is not proof of safe secret storage or per-user authorization. Check property-specific client/minimum-version support. |
| **Copilot SDK** | Application-supplied server configuration, tool selection and permission handling. The MCP guide identifies an evolving feature and aligned SDK/runtime requirements for experimental lifecycle RPCs. [K1] | Do not assume SDK embeds every CLI/IDE enterprise-policy guarantee. Verify enforcement in the exact SDK/runtime combination; application owners remain responsible for credentials and permission decisions. |

### GitHub controls: use the current recommendation, with its exclusions

**Recommended documented control:** enterprise `managed-settings.json` with `allowedMcpServers` / `deniedMcpServers`. GitHub's MCP-management comparison labels this approach **generally available**. It supports matching by server name, URL or stdio command; deny rules override matching allow rules. Client support and minimum versions must be checked per property. Use an APIM URL match for a route-restriction objective, rather than relying on a friendly server name. [G6] [G7] [G8]

**Weaker alternative:** custom-registry-only restriction is **public preview**, not the recommended approach. GitHub states its name/ID matching can be bypassed by editing configuration. A registry is useful for discovery but is not a sufficient mandatory-gateway control. [G8] [G9]

**Exclusion:** GitHub's enterprise-allowlist article states that these allow/deny lists apply to user and repository settings, but not MCP servers defined in repository custom-agent profiles. [G6]

**Documentation tension that must remain visible:** that same allowlist article suggests using the custom firewall for profile-defined servers, while the firewall article explicitly says the firewall does not apply directly to MCP server processes or setup-step processes and is not comprehensive protection. Do not resolve this tension by claiming complete coverage. Validate the actual remote-client/process path, tightly govern profile edits and credentials, and use enforceable network controls where available. Seek product clarification if mandatory-gateway enforcement depends on this case. [G3] [G6]

**License/account boundary:** enterprise governance applies to the documented enterprise-licensed users and supported clients, not every personal subscription or arbitrary third-party application. Managed settings guidance describes this license scope and property-specific coverage. [G7]

## 7. Source evidence anchors for high-impact decisions

These short excerpts capture the scope of the claim; follow the linked section for full prerequisites.

| Decision | First-party evidence |
| --- | --- |
| Do not promise remote OAuth in repository-configured cloud-agent MCP | GitHub: "do not currently support remote servers that use OAuth for authentication and authorization." Scope is repository settings/custom-agent profiles. [G1] |
| Do not assume tool calls require human approval in cloud agent | GitHub warns Copilot "will not ask for your approval before using them." [G1] |
| Do not mark custom Foundry OBO categorically unsupported | Microsoft: "For Microsoft Entra on-behalf-of-user access to a custom MCP server, use `AgentOnBehalfOfUser`, not `UserEntraToken`." Preview requirements still apply. [F3] |
| Do not mark Basic setup private-MCP compatible | Foundry known limitations: "Basic agent setup doesn't support private MCP endpoints." [F1] |
| Use Streamable HTTP as the cross-client baseline | Copilot Studio: "no longer supports SSE for MCP after August 2025." This concerns legacy SSE transport, not SSE responses within Streamable HTTP. [S1] |
| Do not use the cloud-agent firewall as universal MCP egress enforcement | GitHub: "It does not apply directly to Model Context Protocol (MCP) server processes". [G3] |
| Prefer managed allowlists over registry-only restrictions | GitHub's comparison lists managed settings as GA and calls registry matching less secure and bypassable. [G8] |
| Do not claim shared credentials preserve each user's permissions | APIM credential-manager unattended scenario: a preconfigured connection is not related to user context and "the same data is returned to all users." [A3] |

## 8. Provider-side compatibility: deliberately not yet scored

Microsoft Learn at `https://learn.microsoft.com/api/mcp` is selected for the initial public, anonymous MCP demo.
Microsoft documents a Streamable HTTP endpoint with no authentication required and no charge for the MCP server.
See the [official Learn MCP overview](https://learn.microsoft.com/training/support/mcp),
[tool-discovery reference](https://learn.microsoft.com/training/support/mcp-developer-reference) and
the [demo plan](demo-plan.md). The private Foundry/APIM composition has not been tested.
Salesforce is the planned later authenticated-SaaS extension, not a validated integration. Its
OAuth, entitlement and user-mapping requirements remain open; the questions below still apply.

| Vendor property to collect | Why it can change the result |
| --- | --- |
| Server URL, protocol version, Streamable HTTP support and required session behavior | Determines the intersection with APIM and client transports. |
| Supported auth, issuer, resource/audience, scopes and registration model | Determines whether standards-based OAuth and resource-bound tokens work through the chosen endpoint. |
| Customer-owned OAuth app, callback registration, consent and refresh support | Determines whether custom OAuth/gateway-managed connections are feasible. |
| Application permissions versus delegated-only access | Determines whether true autonomous workload access is possible. A shared user's refresh token is not application-only identity. |
| Tool inventory, schema, resources/prompts and operation duration | APIM/client feature coverage can exclude features; Foundry documents a 100-second non-streaming tool timeout. [A1] [F1] |
| Tenant restrictions, IP allowlists, credential issuance and revocation | Determines how much direct-vendor bypass can actually be reduced. |
| Vendor account mapping and audit identity | Determines what can truthfully be claimed about user propagation and investigation. |
| Data location, retention, logging and contractual automation permissions | Determines whether the sample and enterprise use are acceptable. |

## 9. Architecture disposition and validation backlog

### Suitable candidates, not approved designs

1. **Workload-first slice:** Foundry's documented agent/project identity -> Entra-protected APIM -> a vendor-supported application or shared-account credential. Good for demonstrating separate trust boundaries. Shared-account semantics must be explicit. [F2] [A2] [A3]
2. **User-first slice:** an OAuth-capable client -> properly configured APIM-facing MCP resource -> an explicitly designed vendor user connection. Native client OAuth support does not eliminate the downstream identity work. [F2] [S1] [V1] [A3]
3. **Preview comparison:** Foundry `AgentOnBehalfOfUser` -> custom APIM resource. Keep separate from the GA-oriented sample and verify all blueprint/consent requirements. [F3]
4. **Cloud-agent constrained slice:** repository-configured header credential -> public APIM, or a supported Actions private-network deployment. This demonstrates controlled shared/workload access, not native interactive OAuth or automatically propagated human identity. [G1] [G4]

### Open validation items

| ID | Question / required proof | Current disposition |
| --- | --- | --- |
| V-01 | Which named SaaS server and read-only tool will be used? | Microsoft Learn MCP selected for phase 1; start with microsoft_docs_search after discovering live tools/schemas. Salesforce is deferred to phase 2 with separate OAuth validation. |
| V-02 | Which Foundry runtime/API, Copilot Studio harness, VS Code harness/version, CLI version and SDK/runtime versions are in scope? | Not pinned. Do not invent a universal minimum version. |
| V-03 | Can custom CLI and SDK MCP OAuth acquire/refresh the right APIM-resource token with the selected issuer? | Not established by reviewed setup guides; obtain specific official guidance or validate experimentally. |
| V-04 | Does Copilot Studio's chosen MCP connector path support private APIM through the configured Power Platform VNet? | Not established by generic HTTP-node/VNet documentation. Verify support before recommending private-only ingress. |
| V-05 | Does the chosen Foundry Standard-network tool path resolve/reach private APIM with the required protocol/session behavior? | Conditional composition; not the documented Container Apps private-host example. |
| V-06 | Is the cloud-agent session on Actions or in a cloud sandbox, and where does its MCP connection originate? | Must be fixed before private networking, federation or firewall claims. |
| V-07 | Do enterprise-managed MCP restrictions cover every permitted configuration source in the selected client versions? | Explicit custom-profile exclusion and firewall caveats require attention. |
| V-08 | Do all selected clients negotiate a compatible MCP version and complete initialize, discovery and tools/call through APIM? | Not tested. APIM minimum and latest specification are not a negotiation test. |
| V-09 | Are OAuth metadata, resource indicators, challenge handling, redirects, callback registration, refresh and revocation correct for the gateway-facing URL? | Detailed identity-design and end-to-end test required. |
| V-10 | Do user A and user B retain different vendor permissions, and can neither select the other's stored connection? | Required proof for any per-user identity-propagation claim. |
| V-11 | Are forbidden tools denied on direct invocation, not merely hidden, with attributable quota/audit events? | Required enforcement test; not proven by a tool-selection UI. |
| V-12 | Can callers bypass APIM using direct vendor credentials or alternate MCP/client execution paths? | APIM alone cannot make an independent public vendor endpoint inaccessible. Record residual exposure. |
| V-13 | Which production region, SKU, subscription/license and rollout status apply to every selected feature? | Demo region Sweden Central and new resource group confirmed. SKU, model, quota, subscription and cost approval remain preflight items. |

**Next gate:** follow the private demo plan, pin the Foundry runtime/model/SKU, and resolve U/P entries
that affect that slice. Do not treat successful direct connectivity as proof of the private gateway
composition or downstream user delegation.

## 10. Official source register

All sources below were reviewed on 2026-11-10. Review date is not a publication date or a product support guarantee. Product pages take precedence over sample repositories; linked samples are implementation examples, not evidence that every composition is supported.

| ID | Official source | Used for |
| --- | --- | --- |
| A1 | [Expose and govern an existing MCP server][A1] | APIM tiers, version, transports, resources/prompts, workspaces and logging prerequisites. |
| A2 | [Secure access to MCP servers in API Management][A2] | Separate inbound/outbound auth, subscription keys, Entra validation, PRM examples and credential injection. |
| A3 | [Credential manager overview][A3] | Token lifecycle and shared/unattended versus attended/user-delegated connections. |
| A4 | [authentication-managed-identity policy][A4] | Workload token behavior, resource selection and privileged policy-editor risk. |
| A5 | [APIM with an Azure virtual network][A5] | Tier-specific inbound/outbound network options. |
| F1 | [Connect agents to MCP servers][F1] | Managed tool capability, public/private support, approval and known limitations. |
| F2 | [Set up MCP authentication][F2] | Shared keys, workload identities, OAuth sign-in, tenant and audience constraints. |
| F3 | [Configure user delegation for tools][F3] | Supported targets, custom MCP, `UserEntraToken`, preview `AgentOnBehalfOfUser`. |
| F4 | [Foundry Agent Service networking deep dive][F4] | Hosted-app versus registered-tool paths and data proxy. |
| S1 | [Connect a Copilot Studio agent to an existing MCP server][S1] | Standard harness, Streamable HTTP, API key and OAuth onboarding. |
| S2 | [Copilot Studio VNet support][S2] | Documented private HTTP/telemetry/connector scenarios and prerequisites; not standalone proof for MCP. |
| S3 | [Copilot Studio data policies][S3] | Connector policies and explicit effect on connected MCP tools. |
| V1 | [VS Code MCP configuration reference][V1] | Harness/configuration differences, transports, OAuth and secrets. |
| V2 | [Manage MCP servers in VS Code][V2] | Execution context, trust, server controls and remote environments. |
| G1 | [Configure MCP servers for your repository][G1] | Cloud-agent auth limitations, secrets, tools, autonomous execution and Actions-only Azure setup example. |
| G3 | [Customize the Copilot firewall][G3] | Actual process coverage and exclusions. |
| G4 | [Configure cloud-agent runners in your organization][G4] | Runner controls only apply to Actions sessions, not cloud sandboxes. |
| G5 | [Configure runners for Copilot code review][G5] | Larger-runner Azure private networking and shared organization runner controls; do not generalize code-review-only details to cloud agent. |
| G6 | [Configure an enterprise MCP allowlist][G6] | Allow/deny matching, configuration-source exclusion and connector controls. |
| G7 | [Get started with enterprise-managed settings][G7] | Supported clients, enterprise license scope and per-property support caveat. |
| G8 | [MCP server usage in your company][G8] | GA managed settings recommendation versus weaker preview registry restriction. |
| G9 | [Restrict access to a custom registry][G9] | Preview/nonrecommended status and registry-policy setup. |
| C1 | [Add MCP servers for Copilot CLI][C1] | HTTP/SSE, headers, configuration sources and separately managed connectors. |
| K1 | [Use MCP servers with Copilot SDK][K1] | Remote headers, SDK configuration, evolving features and runtime alignment. |
| M1 | [MCP authorization, version 2026-07-28][M1] | Current specification resolved by the latest link on review date; resource-bound authorization/discovery. Does not establish client implementation conformance. |

[A1]: https://learn.microsoft.com/azure/api-management/expose-existing-mcp-server
[A2]: https://learn.microsoft.com/azure/api-management/secure-mcp-servers
[A3]: https://learn.microsoft.com/azure/api-management/credentials-overview
[A4]: https://learn.microsoft.com/azure/api-management/authentication-managed-identity-policy
[A5]: https://learn.microsoft.com/azure/api-management/virtual-network-concepts
[F1]: https://learn.microsoft.com/azure/foundry/agents/how-to/tools/model-context-protocol
[F2]: https://learn.microsoft.com/azure/foundry/agents/how-to/mcp-authentication
[F3]: https://learn.microsoft.com/azure/foundry/agents/how-to/configure-user-delegation
[F4]: https://learn.microsoft.com/azure/foundry/agents/concepts/agents-networking-deep-dive
[S1]: https://learn.microsoft.com/microsoft-copilot-studio/mcp-add-existing-server-to-agent
[S2]: https://learn.microsoft.com/microsoft-copilot-studio/admin-network-isolation-vnet
[S3]: https://learn.microsoft.com/microsoft-copilot-studio/admin-data-loss-prevention
[V1]: https://code.visualstudio.com/docs/agents/reference/mcp-configuration
[V2]: https://code.visualstudio.com/docs/agents/run/manage-mcp-servers
[G1]: https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/configure-mcp-servers
[G3]: https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-the-firewall
[G4]: https://docs.github.com/en/copilot/how-tos/administer-copilot/manage-for-organization/configure-runner-for-coding-agent
[G5]: https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-runners
[G6]: https://docs.github.com/en/copilot/how-tos/administer-copilot/manage-mcp-usage/configure-enterprise-allowlist
[G7]: https://docs.github.com/en/copilot/how-tos/administer-copilot/manage-for-enterprise/use-managed-settings/get-started
[G8]: https://docs.github.com/en/copilot/concepts/enterprise/mcp-management
[G9]: https://docs.github.com/en/copilot/how-tos/administer-copilot/manage-mcp-usage/restrict-based-on-registry
[C1]: https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers
[K1]: https://docs.github.com/en/copilot/how-tos/copilot-sdk/features/mcp
[M1]: https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization
