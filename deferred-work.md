# Deferred work and remaining proof

Updated: 2026-11-11. Local-only tracker, intentionally ignored by Git.
Scope: Foundry Agent Service -> APIM Developer -> public Microsoft Learn MCP.
Model inference stays native to Foundry. Public MCP notebook integration now passes live tests.

## Latest public-baseline result

2026-11-11 notebook integration: all three notebooks now explicitly load public context and pass.
Executed copies are saved under `.local/notebook-runs/`:
- 01: real initialize/initialized/tools-list handshake via separate `/mcp/learn-public` API.
- 02: real Foundry project-MI `microsoft_docs_search` call; completed response with Learn citations.
  Run `f1cadb53-4a53-42bf-aee6-e3105405df14`, response
  `resp_00812bc3ad26fe29006af4864491cc819687c2e9e46d6857ba`, completed 15:14:21 UTC.
- 03: successful APIM/backend records with validated project principal/Tools.Invoke in run window;
  anonymous 401 and forbidden fetch-tool 403/-32003 with matching ID.

The user explicitly approved the separate public API without an IP filter, with full Entra
audience/principal/permission validation, tool enforcement and throttling. The original API/global
policy was preserved. New project Tools.Invoke and connection verified independently.
Transport/discovery exhausted 20 requests/minute, so the public limit is 60. Model token-rate
429 at capacity 10 was corrected to Standard capacity 50 after verifying quota; responses cap
output at 1,500 tokens. The successful run used 13,423 input and 714 output tokens.
Windows MSI credential-wrapper timeouts were corrected using the installed CLI's own Python
entry point without copying credentials. Final regression count: 57 passed.

No private-path, controlled throttle, wrong-principal/audience, mandatory egress, end-to-end
trace propagation or wire-level credential-stripping pass is implied. Old resources remain billable.

### Historical public creation/model-only result

The user approved new public Foundry instead of a workstation. No VM, Bastion or NAT resource
was created. New account `ai-public-pzjdojrh747pm`, project `public-demo`, and gpt-4.1-mini
(Standard capacity 10) are in the same existing demo RG, without VNet injection or BYO private
dependencies. The original private resources and APIM were not changed or deleted.

At 2026-11-11 05:41 UTC the human operator successfully listed agents and received the exact
native model response `PUBLIC_FOUNDRY_OK`. Actual response:
`resp_079ea512ba7f32c0006af4002fe9b88197afe8ed4b99f4cd32`.
Result/context are generated under `.local/public-foundry-result.json` and
`.local/public-foundry.json`. The original azd/notebook context remains private; public testing
uses `scripts/Test-PublicFoundry.py`. There are 38 passing Python regressions.

Foundry User (53ca6127-db72-4b80-b1b0-d745d6d5456d) was verified and assigned at the new project;
the earlier Azure AI Developer role lacked the current agent data action. The service recognized
the new assignment after bounded propagation retries. The first Developer assignment remains
on this new project for explicitly reviewed cleanup; no existing assignments were removed.

Still unproven: actual agent creation/invocation with tools, public Foundry -> APIM -> Learn,
new project Tools.Invoke/connection configuration and revised public APIM network filtering.
No APIM IP restriction was removed and no private-path success is claimed. Both setups remain
billable; deleting the demo RG would delete the new public test as well.

## Historical private checkpoint - reconciled with Azure

Updated through the 2026-11-11 05:11 UTC runtime check. Approved scope remains Foundry
prompt agent -> APIM Developer/private endpoint -> public Learn MCP, with native Foundry
inference and laptop-IP-restricted public operator access. No region, SKU, identity pattern,
network-control relaxation or additional service has been introduced.

| Layer | Actual status |
| --- | --- |
| ARM run | Corrected subscription deployment `foundry-apim-demo-1794371626` Succeeded; no provisioning process remains running |
| Base services | APIM, Foundry account/project/model, capability host, Storage, Cosmos, Search, network and monitoring provisioned |
| Private connectivity resources | Five private endpoints Succeeded/Approved; APIM private DNS VNet link Succeeded/Completed; runtime resolution/reachability not tested |
| APIM architecture | Actual SKU Developer, virtualNetworkType None, publicNetworkAccess Enabled as planned; governed Learn route/policies deployed |
| Foundry project | Provisioned after account child-write serialization; live agent operations blocked separately |
| Gateway/MCP setup | `gateway-configuration` deployment and complete postprovision hook succeeded; identity, role assignment and MCP connection configured |
| Agent/notebooks | `DEMO_READY=true`; fresh human configuration loads; actual agent creation/listing return firewall 403; no successful agent or MCP call |
| Code correction | Account ordering, identity prerequisite ordering, Azure Monitor fields, output casing and Windows Python CLI launcher corrected; 37 Python regressions pass |
| Corrected preflight | Validation workflow completed; provider validation and preview passed before successful retry |
| Execution position | Paused for explicit operator-connectivity decision; no broader ingress, role escalation or foundation redeploy |

Operator IP `108.18.229.159` matches the deployed Foundry allowlist. Operator DNS resolves the
public endpoint, not the VNet private endpoint. The current Agent Service networking matrix lists
private inbound for BYO-VNet setups. The approved no-VPN public laptop assumption therefore
remains unproven and has failed live testing; existing VNet-connected client access is the
documented path to test next. This is a blocker in the current slice, not a deferred feature.
No new connectivity resources or control relaxations were applied. A diagnostic log query
succeeded with no Foundry rows; private MCP flow and enforcement remain unproven.

Documentation reconciliation found leftover Standard v2/model-through-APIM requirements in
the demo plan below its approved MCP-first heading. Those stale SKU, resource, stage and acceptance
instructions have been corrected to the already-approved slice; this is not a new design change.
Existing resources remain billable. No deletion, recreation, new identity bootstrap or CLI upgrade
is part of the next step.

## Historical setup status before successful retry

Resume update: the validation workflow is complete. azd's Azure CLI credential bridge failed
twice before applying changes despite valid direct CLI SP authentication. The isolated azd
configuration now uses native login with the same existing SP certificate; login/check-status
passed. CLI hooks still use the isolated SP CLI session. AZURE_PRINCIPAL_ID records the
Graph-verified deployment SP object ID, not the human operator. No privileges or resources were
added by these authentication/configuration steps. The native-auth provisioning attempt is running;
its completion and live acceptance are not yet established.

| Item | Status | Required next action/proof |
| --- | --- | --- |
| Dedicated deployment SP | Created per operator CLI output; IDs recorded locally | Client ID 3175d7ce-a17e-40f8-968f-5f261478b8fe; SP object ID b3aca8c9-0102-482b-9003-980c034b9469 |
| SP authentication | Verified by actual isolated CLI, azd and Graph/ARM calls | Keep private PEM outside the workspace and human notebook sessions separate |
| Graph admin consent | Actual approved application-grant profile passes read-only SP preflight | Runtime app creation/role assignment still require the approved deployment hook |
| Azure deployment RBAC | ARM reads confirm subscription Contributor and demo-RG RBAC Administrator; provider validation succeeds | Verify intended runtime role assignments after provisioning |
| Isolated Bicep prerequisite | Resolved: v0.49.2 installed in isolated directory | Both Bicep entry points build |
| Windows az.cmd argument handling | Resolved in shared helper; 8 real-process regression checks pass | Same installed Azure CLI entry point is used without cmd.exe reinterpreting Graph URLs |
| Interactive Graph CAE rejection | Historical human-session issue remains separate; isolated SP Graph/ARM checks now pass | Do not assume the user-session CAE root cause is fixed by app-only authentication |
| Revalidation/provisioning | Initial ARM run Failed; ordering correction passes compile/tests/provider validation/preview | Finish validation workflow close-out, then retry existing environment; live acceptance remains unproven |

The user confirmed the actual subscription, Sweden Central and existing empty demo RG before
provisioning. Subscription deployment `foundry-apim-demo-1794367742` used the isolated SP and is now terminal Failed.
Network, Log Analytics, Application Insights, Storage and Cosmos creation have succeeded.
Foundry, Search and APIM creation were still running at the first operation-state check.
No failed resource operation was observed at that first check. Subsequently the Foundry account
and model succeeded, but project creation failed with `RequestConflict` on concurrent account
operations. The azd process exited with an AzureCLICredential error while ARM still reported
Running. ARM subsequently settled Failed at 04:04 UTC, with APIM/Search and private endpoint
creation successful. The template now orders model -> monitoring connection -> project;
corrected provider validation and preview pass, but workflow close-out and retry remain pending.
This is not a successful completed deployment or an access-denied finding.
The separate human notebook session also acquired a Foundry token successfully without SP fallback;
that establishes authentication only, not project authorization or runtime functionality.
The deployment SP was created by the operator. Certificate login, actual Graph grants,
resource-group ownership, provider/model/quota preflight and ARM provider validation now pass.
Missing isolated Bicep and Windows batch URL parsing were separate, resolved tooling blockers.
The gateway resource app and runtime
role assignment will be created only by the approved postprovision hook after foundation provisioning.
See [bootstrap instructions](README.md#one-time-administrator-bootstrap).

Historical assistant bootstrap check: 2026-11-11 02:40:20 UTC. The active Azure CLI profile was the approved
human administrator in the approved tenant/subscription, but the read-only Graph `/me` check
still returns HTTP 401 `InvalidAuthenticationToken`,
`InteractionRequired / TokenCreatedWithOutdatedPolicies`.
Graph request ID: `d0292056-ebe8-414c-856a-adf4e4e15411`.
No app creation, credential generation, permission consent or Azure role grant was attempted.
The operator subsequently created the SP and ran admin-consent successfully from their terminal.
At that historical point, assistant-side user Graph verification still failed with the same CAE
error. This has since been superseded for deployment by the successful independent app-only grant
inventory and SP preflight above; it is not an outstanding SP permission blocker. Do not copy
tokens or bypass policies. The sign-in-log API's premium-license error is separate from SP creation.

## Current-slice acceptance still to prove live

Documentation/read-only check completed before billable provisioning: APIM Developer inbound
Gateway private endpoint support, no classic APIM injection, private DNS VNet link, delegated
Foundry subnet and project-managed-identity authentication align with the cited capabilities.
The official Foundry private MCP sample uses internal Container Apps; the exact APIM variant
remains conditional, not live-certified. Additional documented ContainerService,
MachineLearningServices and KeyVault providers were confirmed Registered. No further permission
changes were identified or made. See [the matrix evidence check](compatibility-matrix.md#current-private-path-evidence-check).

- [ ] Agent completes a real Learn MCP call through the APIM private endpoint; operator traffic
  alone is insufficient. Verify private DNS, endpoint approval and source-network evidence.
- [ ] Gateway policies compile in the deployed service; MCP initialization, headers/session
  behavior, streaming and supported protocol version work end to end.
- [ ] Correct audience, principal, `Tools.Invoke` role/operator scope and tool allowlist are enforced;
  wrong audience/principal and missing credentials fail for the intended reason.
- [ ] Non-allowlisted ingress fails using a real alternate network; IP filtering is not identity.
- [ ] Learn receives no gateway Authorization/subscription/API key credentials; use safe
  instrumentation, never log or persist bearer tokens.
- [ ] MCP throttling works and baseline policy is restored. In SP mode policy mutation/restoration
  runs in the isolated deployment terminal; notebook credential helpers must remain human-only.
- [ ] Effective runtime and operator RBAC, native model inference, logs and errors work.
- [ ] Repeat provisioning reuses only owned environment objects; failed hooks remain closed.
- [ ] Cleanup removes demo ARM resources and separately reviewed gateway tenant objects;
  revoke deployment SP grants/credentials separately when no longer needed.

## Deferred extensions

| Work item | Why deferred / next design proof |
| --- | --- |
| Model-through-APIM | Managed inference plane is not automatically the agent subnet; design/verify reachability before model policies or token-governance claims |
| Salesforce hosted MCP | Tenant/account prerequisites, commercial/free availability, OAuth callback/scopes/consent, user mapping, revocation and usage costs remain unvalidated |
| Copilot Studio | Independently document supported authentication, connector/runtime reachability and user/workload identity behavior |
| GitHub Copilot VS Code, cloud/coding agent, CLI and SDK | Treat each client separately; validate MCP auth/remote access and admin controls; do not infer one client's support from another |
| Enforced egress and bypass prevention | APIM controls only routed traffic; direct public Learn remains reachable; design destination control separately |
| Production APIM SKU/capacity/SLA/hardening | Developer is demo-only; reassess private networking, isolation, throughput and production governance |
| Native APIM MCP catalog | Current implementation is an ordinary HTTP proxy; native catalog discovery/tool capabilities are not demonstrated |
| Per-agent identities/isolation | Current authorization is project-scoped MI, not per-agent or initiating-user authorization |
| Full distributed tracing | Current bounded time-window route correlation is not proof of end-to-end trace propagation |
| Cosmos serverless cost optimization | Not selected; first verify Foundry setup support and real deployed container/throughput requirements |
| Short-lived deployment privileges | Current Graph app-role assignment grant is powerful; evaluate one-time admin configuration/revocation or approved governed pipeline instead of persistent laptop privilege |

## Explicitly excluded, not scheduled

Availability, disaster recovery and multi-region HA were excluded by the user. Reopen only through
an explicit scope decision; they are not prerequisites for this demo.

## Historical local validation of the SP revision

- Notebook 01 contains actual, safe setup-status output executed with the project `.venv`;
  it shows SP client ID unconfigured and `DEMO_READY=false`, not live success.
- 31 Python checks pass, including runtime credential isolation, safe pre-provision status output
  and notebook artifact syntax/output rules.
- PowerShell deployment identity checks cover paginated Graph grant inventory,
  user/SP separation, wrong tenant/client/subscription, missing grants, Graph failures and legacy user mode.
- 18 deployment-identity, 11 model-catalog/quota and 8 real-process launcher checks pass (68 total with Python).
- Actual read-only SP preflight, azd preview and provider-level ARM validation pass.
- These mock/contract checks do not prove live app-only permissions, policy deployment or private routing.
