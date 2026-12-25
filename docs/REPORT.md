# A Secure Azure Databricks Lakehouse as Code: Identities, Private Networking and Unity Catalog

**Provision a lakehouse platform in which no key or secret exists to leak, nothing is reachable from the internet by default, and every layer of data has its own least-privilege grants, and prove it without an Azure subscription.**

Terraform for an Azure Databricks lakehouse: ADLS Gen2 with customer-managed keys, Key Vault, a VNet-injected Databricks workspace with no public IPs, a Unity Catalog access connector, and Unity Catalog objects with layer-based grants. Every hop is an Entra ID identity with an RBAC role. CI proves the security posture with formatting, validation, plan-only tests against mock providers, tflint and Checkov.

| | |
|---|---|
| **Platform** | Resource group per environment: VNet with delegated Databricks subnets, NAT egress, private endpoints and DNS; Key Vault (premium); ADLS Gen2 (bronze, silver, gold, unity-catalog); Databricks premium workspace; access connector; Log Analytics |
| **Approach** | Six Terraform modules; managed identities instead of keys; CMK through a user-assigned identity; firewalls default to Deny; Unity Catalog external locations and grants per layer |
| **Result** | Checkov: **78 passed, 0 failed**, 9 skipped (5 rules, each documented next to its resource) across 49 distinct rules |
| **Tests** | 13 `terraform test` runs against mock providers: security settings asserted, invalid inputs rejected with `expect_failures` |
| **Stack** | Terraform ≥ 1.8 (tests need 1.11+ or OpenTofu 1.10+), azurerm 4.x, Databricks provider, tflint (Azure ruleset), Checkov 3.4, GitHub Actions |

Evidence is in [`docs/evidence/`](evidence/): the Checkov scan was run on 25 December 2026, with raw output in `docs/evidence/logs/`. `scripts/capture_evidence.sh` adds screenshots of `fmt`, `validate`, `terraform test` and tflint when run on a machine with Terraform installed.

**How to read this report.** Each section explains the idea in plain terms first (what it is), then why it was the right choice for this problem, then how the code does it. Section 1 ends with a table of every key concept. Section 12.4 lists everything review found, with its status (**fixed**, **open** or **accepted**) and the fix.

---

## Contents

1. [What infrastructure as code is](#1-what-infrastructure-as-code-is)
2. [The problem and the question](#2-the-problem-and-the-question)
3. [The platform requirements](#3-the-platform-requirements)
4. [Tools, and why each one was chosen](#4-tools-and-why-each-one-was-chosen)
5. [Why identities instead of keys](#5-why-identities-instead-of-keys)
6. [Architecture and modules](#6-architecture-and-modules)
7. [Network isolation](#7-network-isolation)
8. [Governance: Unity Catalog and least privilege](#8-governance-unity-catalog-and-least-privilege)
9. [Correctness: proving security without a cloud](#9-correctness-proving-security-without-a-cloud)
10. [Encryption and data protection](#10-encryption-and-data-protection)
11. [Results](#11-results)
12. [Interpreting the results](#12-interpreting-the-results)
13. [Alternative designs](#13-alternative-designs)
14. [What to improve next](#14-what-to-improve-next)
15. [Running the code](#15-running-the-code)
16. [Engineering log: design problems solved](#16-engineering-log-design-problems-solved)
17. [References](#17-references)

---

## 1. What infrastructure as code is

Infrastructure as code (IaC) describes cloud resources in version-controlled files, and a tool makes the cloud match them. Terraform compares the desired configuration with its **state** (what it created before) and the real resources, produces a **plan** (the exact changes), and **applies** it (Morris, 2020).

For a data platform, IaC turns security from a checklist into code: a reviewer can read that storage keys are disabled, a test can assert it, and a scanner can flag the day someone turns them back on.

### Key concepts at a glance

Every idea this report relies on, in plain terms: what it is, why this project needs it, and where it lives in the code.

| Concept | What it is | Why it's used here | How the code does it |
|---|---|---|---|
| Infrastructure as code | Cloud resources declared in files, applied by a tool | Reproducible, reviewable, testable environments | Terraform modules |
| Plan before apply | Terraform compares the code with what exists and shows the diff | Every change is reviewed before it touches the cloud | CI runs `fmt`, `validate`, tflint, Checkov and `terraform test` on every push |
| Managed identity | An Azure-issued identity for a resource, with no secret to store | Removes keys and connection strings that can leak | User-assigned identity for storage and Databricks |
| Customer-managed keys (CMK) | Encryption keys you own in Key Vault | Control over rotation and revocation | Versionless key reference; rotation without code changes |
| Private endpoints + VNet injection | Private IPs for PaaS services; Databricks inside your network | Data never crosses the public internet | Private endpoints for storage and Key Vault; injected workspace |
| Explicit egress (NAT gateway) | A defined outbound path for private subnets | Azure retired default outbound access | NAT gateway on both Databricks subnets |
| Unity Catalog + least privilege | Central governance; each group gets only what it needs | Auditable access, no broad grants | Catalog, schemas and grants per group |
| Policy as code | Automated security rules run against the code | Catches misconfigurations before deploy | Checkov in CI; inline skips with reasons |
| Tests with mocks | `terraform test` with mocked providers | Proves wiring and rules without a cloud bill | `*.tftest.hcl` |
| Lifecycle guard | `prevent_destroy` on critical resources | A mistaken destroy can't delete the lake | On the lake storage account |

---

## 2. The problem and the question

Data platforms are breached through configuration, not cleverness:

| Weakness | How it happens | Cost |
|---|---|---|
| **Leaked keys** | a storage key or service-principal secret in a notebook, a pipeline variable or state | full access to the lake for whoever finds it |
| **Public endpoints** | storage, Key Vault or clusters reachable from the internet | an attack surface nobody needed |
| **Broad grants** | everyone gets contributor on everything | analysts can change or delete raw data |
| **Unrecoverable deletes** | a mistaken `terraform destroy` or a purged key | permanent data loss |
| **Drift** | manual portal changes nobody reviews | the documented posture stops being true |

**The question this project answers:**

> *Can a complete Azure Databricks lakehouse be defined so that it holds no keys or secrets, is private by default and grants least privilege per data layer, and can that posture be proven automatically on every change, without an Azure subscription?*

It breaks into five parts:

1. **Identity:** can every hop (Databricks to storage, storage to its key) use a managed identity?
2. **Network:** can clusters, storage and Key Vault be private while still deployable?
3. **Governance:** can analysts read Gold and nothing else?
4. **Protection:** are deletes, key purges and rotations safe?
5. **Proof:** which checks run in CI, and what can't they prove?

---

## 3. The platform requirements

The platform serves a medallion lakehouse (bronze, silver and gold layers, as in the `nyc-tlc-lakehouse-platform` and `voice-of-customer-pipeline` projects), with two personas:

| Persona | Needs | Granted |
|---|---|---|
| `data-engineers` | build every layer | read and write on bronze, silver and gold |
| `data-analysts` | query curated data | read on gold only |

Both groups are account-level Databricks groups, normally synced from Entra ID with SCIM. Each environment (dev, prod) gets its own resource group, catalog (`<env>_lakehouse`) and variables; dev opts out of the secure defaults explicitly in `dev.tfvars` rather than prod opting in.

---

## 4. Tools, and why each one was chosen

| Tool | Used for | Why this one |
|---|---|---|
| **Terraform (azurerm 4.x, Databricks provider)** | every resource, including Unity Catalog objects | one language and one plan for cloud resources and workspace governance |
| **`terraform test` with mock providers** | plan-only tests in CI | asserts security settings with no cloud account and no cost |
| **tflint (Azure ruleset)** | provider-aware linting | catches invalid SKUs, locations and deprecated arguments before plan |
| **Checkov** | policy-as-code security scan | hundreds of published Azure rules; skips must be justified inline |
| **GitHub Actions** | runs fmt, validate, tests, tflint and Checkov on every push | the posture is re-proved on every change |
| **Make** | `make check`, `make plan`, `make apply` | the same commands locally and in CI |

---

## 5. Why identities instead of keys

**Shared keys are disabled** (`shared_access_key_enabled = false`), so no account key exists to leak. Every access path is an Entra ID identity with a specific RBAC role:

| Hop | Identity | Role |
|---|---|---|
| Unity Catalog → ADLS Gen2 | Databricks access connector (managed identity) | Storage Blob Data Contributor, on one account |
| ADLS Gen2 → its encryption key | user-assigned managed identity | Key Vault Crypto Service Encryption User |
| Terraform → Azure | the deploying identity | Owner (or Contributor + User Access Administrator) |

**Why a user-assigned identity for the CMK.** A system-assigned identity exists only after the storage account is created, but the account needs key access *at* creation. A user-assigned identity breaks the cycle: create the identity, grant the role, then create the account with the key.

**Containers through the management plane.** `azurerm_storage_container` uses `storage_account_id`, so Terraform creates the layer containers through Azure Resource Manager and never needs data-plane access through the storage firewall.

---

## 6. Architecture and modules

### 6.1 What gets deployed

```mermaid
flowchart TB
  ENTRA["Entra ID groups<br/>data-engineers · data-analysts"] -.RBAC / UC grants.-> DBX
  subgraph RG["rg-lakehouse-&lt;env&gt;-san"]
    subgraph VNET["VNet 10.x.0.0/22"]
      HOST["snet-dbx-host /24<br/>delegated · NSG · NAT"]
      CONT["snet-dbx-container /24<br/>delegated · NSG · NAT"]
      PE["snet-private-endpoints<br/>storage dfs + blob · Key Vault · databricks_ui_api"]
    end
    DBX["Databricks workspace<br/>premium · no public IP · VNet-injected"] --> HOST & CONT
    AC["Access connector<br/>managed identity"]
    KV["Key Vault (premium)<br/>RBAC · purge protection<br/>RSA-HSM CMK, auto-rotation"]
    ST["ADLS Gen2<br/>HNS · CMK · no keys · firewall Deny<br/>bronze · silver · gold · unity-catalog"]
    LA["Log Analytics"]
    DBX -->|"Unity Catalog"| AC -->|"Storage Blob Data Contributor"| ST
    ST -->|"wrap/unwrap via user-assigned identity"| KV
    KV & ST & DBX -.diagnostic settings.-> LA
  end
  UC["Unity Catalog<br/>storage credential → external locations<br/>catalog &lt;env&gt;_lakehouse → schemas bronze · silver · gold"] --> AC
```

### 6.2 The modules

| Module | Resources |
|---|---|
| `networking` | VNet, delegated Databricks subnets, private endpoint subnet, NSGs, NAT gateway, private DNS zones |
| `monitoring` | Log Analytics workspace |
| `key_vault` | Key Vault (RBAC, purge protection, private endpoint), HSM-backed CMK with a rotation policy |
| `storage` | ADLS Gen2 account, CMK via a user-assigned identity, layer containers, private endpoints, diagnostics |
| `databricks_workspace` | premium workspace with VNet injection and no public IPs, front-end Private Link, access connector |
| `unity_catalog` | storage credential, external locations, catalog, schemas, grants |

---

## 7. Network isolation

- **Firewalls default to Deny** on storage and Key Vault. Only explicitly listed CI or admin IPs (`allowed_ip_ranges`) are added.
- **Resource-instance rules.** The storage firewall lets only *this* access connector through, which is narrower than trusting all Azure services.
- **Private endpoints** for storage (dfs and blob), Key Vault and, for private workspaces, the Databricks UI/API, each with its private DNS zone.
- **No public IPs on clusters** (secure cluster connectivity). Egress goes through a NAT gateway, because Azure retired default outbound access.
- **Subnet sizing.** The host and container subnets are /24 each in a /22 VNet. Every cluster node takes one IP in each, and a test rejects Databricks subnets smaller than /26.

---

## 8. Governance: Unity Catalog and least privilege

```text
storage credential (access connector MI)
  └─ external locations: bronze · silver · gold · unity-catalog
catalog <env>_lakehouse  (storage root on the unity-catalog container)
  └─ schemas: bronze · silver · gold
grants:
  data-engineers → build all layers
  data-analysts  → read gold only
```

The metastore is assumed to be auto-assigned, which is the default for new Azure workspaces. A test asserts that analysts' grants are limited to Gold.

---

## 9. Correctness: proving security without a cloud

| Layer of proof | What it catches | What it can't catch |
|---|---|---|
| `terraform fmt` / `validate` | syntax, types, references, module wiring | anything that depends on the real cloud |
| `terraform test` (13 runs, mock providers) | the security settings in the plan; invalid inputs rejected | provider-side defaults and API errors |
| tflint (Azure ruleset) | invalid SKUs, locations, deprecated arguments | policy |
| Checkov | known misconfigurations, against published rules | design intent behind justified exceptions |
| A real `make apply` | RBAC propagation delays, private DNS resolution, quotas, account-level permissions | n/a |

The first four run in CI on every push. The last needs a subscription, and the README states the permissions it needs.

---

## 10. Encryption and data protection

| Control | Setting |
|---|---|
| Customer-managed key | RSA-HSM 3072 in Key Vault premium, with an automatic rotation policy |
| Double encryption | infrastructure encryption on the storage account |
| Versionless key reference | storage references the key without a version, so rotation needs no Terraform change; `expiration_date` is ignored after creation because the rotation policy owns it |
| Key protection | Key Vault purge protection; the provider never purges soft-deleted vaults on destroy |
| Data protection | blob and container soft delete; GZRS replication by default |
| Accidental destroy | `lifecycle { prevent_destroy = true }` on the lake storage account |
| Audit | diagnostic settings into Log Analytics for Key Vault, blob read/write/delete and Databricks (accounts, clusters, jobs, Unity Catalog) |

---

## 11. Results

### 11.1 Security scan

![Checkov summary](evidence/01_checkov_summary.png)

*Screenshot 1. Checkov 3.4.17 over every module: 78 passed checks, 0 failed, 9 skipped. The 9 skips come from 5 rules, each with a reason written next to the resource.*

| Skipped rule | Resources | Why it's skipped |
|---|---|---|
| CKV_AZURE_33 (queue logging) | storage account | no queues are used, and queue logging needs shared keys, which are disabled |
| CKV2_AZURE_21 (blob logging) | 4 layer containers | enabled through `azurerm_monitor_diagnostic_setting.blob`, which Checkov doesn't trace |
| CKV2_AZURE_31 (subnet NSG) | 2 Databricks subnets | attached through `for_each` NSG associations, which Checkov doesn't trace |
| CKV_AZURE_189 (Key Vault public access) | Key Vault | off unless `allowed_ip_ranges` lists explicit IPs; the firewall still defaults to Deny |
| CKV2_AZURE_48 (DBFS root CMK) | workspace | DBFS root holds no data; all data lives in Unity Catalog locations on the CMK-encrypted lake |

![Checkov passed rules](evidence/02_checkov_passed_rules.png)

*Screenshot 2. The 78 passed checks grouped by rule (49 distinct rules), including CMK on storage (CKV2_AZURE_1), no Shared Key authorisation (CKV2_AZURE_40), private endpoints for storage and Key Vault (CKV2_AZURE_33, CKV2_AZURE_32), soft delete (CKV2_AZURE_38) and data-plane Private Link for Databricks (CKV_AZURE_158).*

### 11.2 Tests

![Test inventory](evidence/03_test_inventory.png)

*Screenshot 3. The 13 `terraform test` runs. Run `scripts/capture_evidence.sh` with Terraform installed to add their execution output.*

| File | What it proves |
|---|---|
| `storage.tftest.hcl` | ADLS Gen2, no shared keys, Deny firewall, CMK, private containers and endpoints; allowing an IP opens only that firewall rule; invalid names and replication types rejected |
| `key_vault.tftest.hcl` | RBAC mode, purge protection, private by default, HSM key with rotation policy; invalid vault names rejected |
| `networking_databricks.tftest.hcl` | delegated subnets, NAT egress, DNS zones; premium no-public-IP workspace with front-end Private Link; Databricks subnets smaller than /26 rejected |
| `unity_catalog.tftest.hcl` | external locations, catalog storage root, three layer schemas, analysts read Gold only; a missing layer container rejected |
| `root.tftest.hcl` | the whole stack wires together with consistent names and tags; unknown environments rejected |

---

## 12. Interpreting the results

### 12.1 Zero failures is the floor, and the skips are the interesting part

0 failed checks means no published misconfiguration rule is broken. The more telling signal is that every skip is narrow and explained: four of the five are cases where the control *is* in place but Checkov can't trace it (diagnostic settings, `for_each` NSG associations), or where the control is irrelevant (no queues, no data in DBFS root). None is a control that was turned off for convenience.

### 12.2 Tests prove intent; scanners prove hygiene

Checkov knows general rules ("storage should use a CMK"). The `terraform test` runs encode *this* design's intent ("analysts read Gold only", "subnets are at least /26"), which no generic scanner can know. Both are needed.

### 12.3 What remains unproven

CI never touches Azure, so RBAC propagation, private DNS resolution, quotas and Databricks account-level permissions are proven only by a real apply. The honest description of the CI result is "validated and plan-tested", not "deployed".

### 12.4 Review findings and how each is addressed

Everything review found, in one place. A finding that was fixed during the build stays listed, because how it was found and fixed is part of the evidence.

**Status key.** **Fixed**: the fix is in the repo (and tested where a test is named). **Open**: not fixed yet; the fix is given. **Accepted**: a deliberate trade-off, documented here. **Corrected here**: the repo's own output says something wrong, and this report gives the right figure.

| # | Finding | Why it matters | Status / how addressed |
|---|---|---|---|
| T1 | Storage needed its key before its system identity existed | Dependency cycle | **Fixed.** User-assigned identity: create, grant, then create the account |
| T2 | Containers couldn't be created through a Deny firewall | Creation went through the data plane | **Fixed.** Management-plane creation (`storage_account_id`) |
| T3 | Key rotation would need code changes | A versioned key ID was pinned | **Fixed.** Versionless key; `expiration_date` ignored after creation |
| T4 | No outbound internet for clusters | Default outbound access retired | **Fixed.** NAT gateway |
| T5 | Checkov flagged controls that exist | It can't trace diagnostic settings or `for_each` associations | **Fixed.** 9 inline skips (5 rules), each with its reason next to the resource; 78 passed, 0 failed |
| T6 | A destroy could delete the lake | No lifecycle guard | **Fixed.** `prevent_destroy` |
| T7 | Browser authentication still public | No browser-auth private endpoint or transit VNet | **Open.** Add both for a fully private deployment |
| T8 | Metastore relies on auto-assignment | No account-level provider | **Open.** Manage the metastore with an account-level provider |
| T9 | Never applied to a real subscription in CI | Mocks can't prove quota, API and permission behaviour | **Open.** Apply-and-destroy job against a disposable dev subscription |
| T10 | No drift detection | Manual portal changes go unnoticed | **Open.** Scheduled `terraform plan -detailed-exitcode` with an alert |

---

## 13. Alternative designs

| Alternative | Better when | Why it wasn't used here |
|---|---|---|
| Service principal with a client secret | legacy tools that can't use managed identity | a secret has to be stored, rotated and can leak |
| Trusted Azure services bypass on the storage firewall | quick setups | trusts every Azure service; resource-instance rules trust one connector |
| System-assigned identity for the CMK | resources that can be granted access after creation | the account needs the key at creation (a dependency cycle) |
| Microsoft-managed keys | lower cost and fewer moving parts | no customer control over rotation or revocation |
| Bicep | Azure-only teams | Terraform also manages Unity Catalog objects through the Databricks provider |
| Pulumi or CDK for Terraform | teams that prefer general-purpose languages | HCL keeps the security review readable to non-developers |

---

## 14. What to improve next

1. **Complete private access:** a browser-authentication private endpoint and a transit VNet for a fully private deployment.
2. **Account-level metastore management** with an account-level provider, instead of relying on auto-assignment.
3. **Run a real apply in CI** against a disposable dev subscription, then destroy, to prove the parts mocks can't.
4. **Drift detection:** a scheduled `terraform plan` that alerts on unexpected changes.
5. **A Databricks Asset Bundle repo** that deploys jobs onto this platform.

---

## 15. Running the code

```bash
# No Azure account needed
make check          # fmt, validate, 13 mock-provider tests, tflint, Checkov
scripts/capture_evidence.sh

# Deploy (needs Owner, or Contributor + User Access Administrator, and Databricks account admin)
az login
export ARM_SUBSCRIPTION_ID=<your-subscription-id>
make plan ENV=dev
make apply ENV=dev
make destroy ENV=dev   # remove the lifecycle block on the lake account first, deliberately
```

**Cost note.** The NAT gateway and private endpoints bill hourly even when idle, and HSM keys bill monthly.

---

## 16. Engineering log: design problems solved

| Problem | Diagnosis | Decision |
|---|---|---|
| The storage account needed its key at creation, but its system identity didn't exist yet | a dependency cycle | user-assigned identity: create, grant, then create the account |
| Terraform couldn't create containers through a Deny firewall | container creation used the data plane | create containers through the management plane (`storage_account_id`) |
| Key rotation would have needed Terraform changes | a versioned key ID was pinned | versionless key reference; `expiration_date` ignored after creation |
| Clusters had no outbound internet after Azure retired default outbound access | no explicit egress path | NAT gateway on both Databricks subnets |
| Checkov reported controls that were in place | it can't trace diagnostic settings or `for_each` associations | inline skips with the reason, next to the resource |
| A mistaken destroy could delete the lake | no lifecycle guard | `prevent_destroy` on the lake storage account |

---

## 17. References

Bridgecrew (n.d.) *Checkov: Policy-as-code for infrastructure as code*. Available at: https://www.checkov.io (Accessed: 25 December 2026).

HashiCorp (n.d.) *Terraform documentation: Tests and mock providers*. Available at: https://developer.hashicorp.com/terraform/language/tests (Accessed: 25 December 2026).

Microsoft (n.d.) *Deploy Azure Databricks in your Azure virtual network (VNet injection)*. Available at: https://learn.microsoft.com/azure/databricks/security/network/classic/vnet-inject (Accessed: 25 December 2026).

Microsoft (n.d.) *Customer-managed keys for Azure Storage encryption*. Available at: https://learn.microsoft.com/azure/storage/common/customer-managed-keys-overview (Accessed: 25 December 2026).

Morris, K. (2020) *Infrastructure as Code: Dynamic Systems for the Cloud Age*. 2nd edn. Sebastopol: O'Reilly Media.
