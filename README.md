# azure-lakehouse-terraform

[![CI](https://github.com/SiyaMathe/azure-lakehouse-terraform/actions/workflows/ci.yml/badge.svg)](https://github.com/SiyaMathe/azure-lakehouse-terraform/actions/workflows/ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.8-7B42BC)
![azurerm](https://img.shields.io/badge/azurerm-4.x-0078D4)
![Checkov](https://img.shields.io/badge/Checkov-0%20failed-brightgreen)

Terraform for a secure Azure Databricks lakehouse: ADLS Gen2 with customer-managed keys,
Key Vault, a VNet-injected Databricks workspace with no public IPs, a Unity Catalog access
connector, and Unity Catalog objects with least-privilege grants. No storage keys and no
service principal secrets: every hop is an Entra ID identity with an RBAC role.

CI proves it without an Azure subscription: `fmt`, `validate`, plan-only tests against
**mock providers**, tflint with the Azure ruleset, and Checkov security scanning.

## What gets deployed

```
                              Entra ID groups ─────────────┐
                                                           │ RBAC / UC grants
 ┌──────────────────────────── rg-lakehouse-<env>-san ─────┼───────────────────────────────┐
 │                                                         ▼                               │
 │  VNet 10.x.0.0/22                                 ┌─────────────────────────┐           │
 │  ┌─────────────────────┐ ┌──────────────────────┐ │ Databricks workspace    │           │
 │  │ snet-dbx-host  /24  │ │ snet-dbx-container   │◀┤ premium · no public IP  │           │
 │  │ delegated, NSG, NAT │ │ delegated, NSG, NAT  │ │ VNet-injected           │           │
 │  └─────────────────────┘ └──────────────────────┘ └───────────┬─────────────┘           │
 │  ┌──────────────────────────────────────────────┐             │ Unity Catalog           │
 │  │ snet-private-endpoints                       │             ▼                         │
 │  │  pe: storage dfs + blob · key vault ·        │ ┌─────────────────────────┐           │
 │  │      databricks_ui_api (when private)        │ │ Access connector (MI)   │           │
 │  └──────────────────────────────────────────────┘ └───────────┬─────────────┘           │
 │                                                               │ Storage Blob Data       │
 │  ┌─────────────────────┐   wrap/unwrap   ┌────────────────────▼─────────────┐           │
 │  │ Key Vault (premium) │◀────────────────│ ADLS Gen2 (HNS, CMK, no keys)    │           │
 │  │ RBAC · purge prot.  │  user-assigned  │ bronze · silver · gold ·         │           │
 │  │ RSA-HSM CMK, rotates│    identity     │ unity-catalog   firewall: Deny   │           │
 │  └─────────────────────┘                 └──────────────────────────────────┘           │
 │                                                                                         │
 │  Log Analytics ◀── diagnostic settings: Key Vault audit, blob read/write/delete,        │
 │                    Databricks accounts/clusters/jobs/unityCatalog                       │
 └─────────────────────────────────────────────────────────────────────────────────────────┘

 Unity Catalog:  storage credential ─▶ external locations (bronze, silver, gold, unity-catalog)
                 catalog <env>_lakehouse ─▶ schemas bronze · silver · gold
                 data-engineers: build all layers · data-analysts: read gold only
```

## Modules

| Module | Resources |
| --- | --- |
| [`networking`](modules/networking) | VNet, delegated Databricks subnets, private endpoint subnet, NSGs, NAT gateway, private DNS zones |
| [`monitoring`](modules/monitoring) | Log Analytics workspace |
| [`key_vault`](modules/key_vault) | Key Vault (RBAC, purge protection, private endpoint), HSM-backed CMK with rotation policy |
| [`storage`](modules/storage) | ADLS Gen2 account, CMK via user-assigned identity, layer containers, private endpoints, diagnostics |
| [`databricks_workspace`](modules/databricks_workspace) | Premium workspace with VNet injection and no public IPs, front-end Private Link, access connector |
| [`unity_catalog`](modules/unity_catalog) | Storage credential, external locations, catalog, schemas, grants |

## Security posture

| Control | How |
| --- | --- |
| No secrets in code or state | Managed identities and RBAC only; storage `shared_access_key_enabled = false` |
| Encryption | CMK (RSA-HSM 3072, auto-rotation) plus infrastructure (double) encryption |
| Network isolation | Firewalls default to Deny; private endpoints for storage, Key Vault and the workspace; no public IPs on clusters; explicit NAT egress |
| Least privilege | Access connector: Storage Blob Data Contributor on one account. Storage identity: Crypto Service Encryption User. UC grants by layer |
| Data protection | `prevent_destroy` on the lake storage account; blob and container soft delete; Key Vault purge protection; GZRS by default |
| Audit | Diagnostic settings into Log Analytics for Key Vault, blob storage and Databricks |
| Secure by default | Private workspace and geo-redundant storage are the defaults; dev opts out explicitly in `dev.tfvars` |

## Quickstart

### Check everything with no Azure account

Needs Terraform 1.11+ (or OpenTofu 1.10+), tflint and Checkov.

```bash
make check     # fmt, validate, 13 mock-provider tests, tflint, Checkov
```

### Deploy to Azure

```bash
az login
export ARM_SUBSCRIPTION_ID=<your-subscription-id>
# 1. Create a state storage account once, then fill in environments/dev.backend.hcl
# 2. Set subscription_id_for_naming and allowed_ip_ranges (your IP) in environments/dev.tfvars
make plan ENV=dev
make apply ENV=dev
```

The identity running Terraform needs **Owner** (or Contributor plus User Access
Administrator) on the subscription to create role assignments, and must be a Databricks
account admin for the Unity Catalog resources. The account-level groups `data-engineers` and
`data-analysts` must exist (normally synced from Entra ID with SCIM).

> **Cost:** the NAT gateway and private endpoints bill hourly even when idle, and HSM keys bill monthly.
> Run `make destroy ENV=dev` when you're done. The lake storage account has `prevent_destroy`,
> so remove its `lifecycle` block in `modules/storage/main.tf` first, deliberately.

## Design decisions

**Identities instead of keys.** Storage has shared keys disabled, so nothing can hold an
account key. Unity Catalog reaches the lake through the access connector's managed identity,
and storage reaches its encryption key through a user-assigned identity.

**A user-assigned identity for the CMK.** A system-assigned identity only exists after the
account is created, but the account needs key access at creation. A user-assigned identity
breaks that cycle: create identity → grant the role → create the account with the key.

**Versionless key ID.** Storage references the key without a version, so automatic rotation
takes effect with no Terraform change. `expiration_date` is ignored after creation because
the rotation policy owns it.

**Containers through the management plane.** `azurerm_storage_container` uses
`storage_account_id`, so Terraform creates the layer containers through Azure Resource
Manager and never needs data-plane access through the storage firewall.

**Resource-instance rules for the access connector.** The firewall stays at Deny, and only
that specific access connector is allowed through. That's narrower than trusting all Azure
services.

**VNet injection with secure cluster connectivity.** Cluster nodes get no public IPs, and
egress goes through a NAT gateway, because Azure retired default outbound access. Private
workspaces get a `databricks_ui_api` private endpoint so users and Terraform can still reach
them.

**Tests that need no cloud.** `terraform test` runs `plan` against mock providers and asserts
the security-relevant settings: HNS, no shared keys, Deny firewalls, HSM keys, premium SKU,
no public IPs, private endpoints, and analysts limited to Gold. Variable validation is tested
with `expect_failures`.

## Checkov exceptions

Every skip is documented next to the resource it applies to:

| Check | Why it's skipped |
| --- | --- |
| CKV_AZURE_33 (queue logging) | No queues are used, and queue logging needs shared keys, which are disabled |
| CKV2_AZURE_21 (blob logging) | Enabled through `azurerm_monitor_diagnostic_setting.blob`, which Checkov doesn't trace |
| CKV2_AZURE_31 (subnet NSG) | Attached through `for_each` NSG associations, which Checkov doesn't trace |
| CKV_AZURE_189 (Key Vault public access) | Off unless `allowed_ip_ranges` lists explicit CI or admin IPs; the firewall still defaults to Deny |
| CKV2_AZURE_48 (DBFS root CMK) | DBFS root holds no data; all data lives in Unity Catalog locations on the CMK-encrypted lake |

## Tests

| File | What it proves |
| --- | --- |
| `tests/storage.tftest.hcl` | ADLS Gen2, no shared keys, Deny firewall, CMK, private containers and endpoints; name and replication validation |
| `tests/key_vault.tftest.hcl` | RBAC mode, purge protection, private by default, HSM key with rotation policy |
| `tests/networking_databricks.tftest.hcl` | Delegated subnets, NAT egress, DNS zones; premium no-public-IP workspace with front-end Private Link |
| `tests/unity_catalog.tftest.hcl` | External locations, catalog storage root, three layer schemas, analysts read Gold only |
| `tests/root.tftest.hcl` | The whole stack wires together; naming and tagging conventions; environment validation |

## Limitations and next steps

- Front-end Private Link covers the workspace UI/API. A browser-authentication private
  endpoint and a transit VNet would complete a fully private deployment.
- The Unity Catalog metastore is assumed to be auto-assigned (the default for new Azure
  workspaces). Account-level metastore management would need an account-level provider.
- Next: a Databricks Asset Bundle repo that deploys jobs onto this platform.

## License

MIT
