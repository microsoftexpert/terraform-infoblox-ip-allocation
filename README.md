# 🟦 Infoblox NIOS **IP Allocation** Terraform Module

> **Allocates an IP address by creating a NIOS host record (`infoblox_ip_allocation`) and, optionally, binds a network interface (MAC / DUID) and DHCP to it via `infoblox_ip_association`.** Built for infoblox **v2.x** / WAPI **v2.12.3**.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)](#-provider--versions)
[![infoblox](https://img.shields.io/badge/infoblox-2.x-00B4D8)](#-provider--versions)
[![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![type](https://img.shields.io/badge/type-composite-8957E5)](#)
[![resources](https://img.shields.io/badge/resources-2-2E7D32)](#)

---

## 🧩 Overview

- 🟦 **Composite** module wrapping two NIOS resources: the keystone `infoblox_ip_allocation.this` (the host record that reserves the IP) and the **optional** `infoblox_ip_association.this_association` (MAC / DUID + DHCP binding).
- 🎯 **Three allocation modes**, mutually exclusive per address family:
 - **static** — supply `ipv4_addr` / `ipv6_addr`
 - **next-available** — supply `ipv4_cidr` / `ipv6_cidr` (NIOS picks the next free address in the block)
 - **EA-filtered** — supply `filter_params` (+ optional `ip_address_type`) to let NIOS pick from any network matching the extensible-attribute filter
- 🔀 **DNS and DHCP are independent toggles.** `enable_dns` (default `true`) controls whether DNS records are created; `enable_dhcp` (default `false`) — together with `mac_addr` / `duid` — controls whether the association resource is built.
- 🪪 **Association is conditional.** It is created only when you are binding an interface (`enable_dhcp`, or a `mac_addr` / `duid` is supplied). Otherwise the module is a pure host-record allocator and emits `association_id = null`.
- 🏷️ Exposes the universal NIOS fields on the host record — `comment`, `ext_attrs` (a plain `map(string)`, `jsonencode`d internally), and `ttl` — plus `aliases` and `disable`.
- 🔗 Emits the canonical `id` (the WAPI `_ref`, which is also the **Terraform Internal ID**), the resolved `fqdn`, and `allocated_ipv4_addr` / `allocated_ipv6_addr` so downstream DNS-record modules can wire to a concrete address.

> 💡 **Why it matters:** this is where IPAM stops being "blocks of addresses" and starts being "this host has this IP." It is the join point between the network modules (where addresses come from) and the DNS-record modules (which name them).

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

```mermaid
flowchart TD
 NV["terraform-infoblox-network-view<br/>(network_view)"]
 DV["terraform-infoblox-dns-view<br/>(dns_view)"]
 ZA["terraform-infoblox-zone-auth<br/>(zone_auth)"]
 C4["terraform-infoblox-ipv4-network-container"]
 N4["terraform-infoblox-ipv4-network"]
 N6["terraform-infoblox-ipv6-network"]
 IPA["terraform-infoblox-ip-allocation<br/>host record + association"]
 REC["terraform-infoblox-dns-records<br/>(A / PTR / CNAME...)"]

 NV -->|network_view| C4
 NV -->|network_view| N4
 NV -->|network_view| N6
 NV -->|network_view| IPA
 DV -->|dns_view| IPA
 ZA -.zone must exist.-> IPA
 C4 --> N4
 N4 -->|cidr| IPA
 N6 -->|cidr| IPA
 IPA -->|fqdn / allocated ip| REC

 classDef this fill:#00B4D8,color:#fff,stroke:#0077A3,stroke-width:2px;
 class IPA this;
```

This module **consumes** `network_view`, `dns_view`, and a parent network `cidr` from upstream, and **emits** an FQDN + allocated address for downstream DNS-record modules.

---

## 🧬 What this module builds

```mermaid
flowchart TD
 subgraph CALL["module call (variables)"]
 F["fqdn + allocation method<br/>(addr / cidr / filter_params)"]
 DHCP["enable_dhcp / mac_addr / duid"]
 end

 ALLOC["infoblox_ip_allocation.this<br/>(keystone host record)"]
 ASSOC["infoblox_ip_association.this_association<br/>(0 or 1 — for_each)"]

 F --> ALLOC
 DHCP -->|create_association = true| ASSOC
 ALLOC -->|internal_id| ASSOC

 ALLOC --> OUT_ID["id (WAPI ref / Terraform Internal ID)"]
 ALLOC --> OUT_IP["allocated_ipv4_addr / allocated_ipv6_addr"]
 ASSOC --> OUT_AS["association_id (null when not created)"]

 classDef this fill:#00B4D8,color:#fff,stroke:#0077A3,stroke-width:2px;
 class ALLOC this;
 classDef opt fill:#E3F6FC,color:#055,stroke:#00B4D8,stroke-dasharray:4 3;
 class ASSOC opt;
```

The association is rendered with `for_each` over a 0-or-1 element set (no `count`, per house style); its `internal_id` is wired from `infoblox_ip_allocation.this.id`, which creates the implicit dependency that orders the two resources.

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `infobloxopen/infoblox` | `>= 2.5.0, < 3.0` (GA v2.13.0) |
| NIOS WAPI | `v2.12.3` (provider plugin v2.9.0+) |

This module declares only a `required_providers` block — **no `provider {}` block**. Grid connection details are configured at the root / pipeline level.

---

## 🔑 Required NIOS Permissions

| Role / License | Required for | Notes |
|---|---|---|
| **Cloud Network Automation** license *(or* **superuser** *)* | Host-record creation + the four required Extensible Attributes | The license auto-provisions the EAs; without it they must be created manually. |
| **superuser** | Auto-creation of the `Terraform Internal ID` EA on first apply; the combined `infoblox_ip_allocation` / `infoblox_ip_association` resources | ⚠️ Strongly recommended for this module specifically — see callout. |
| **DNS Admin** role | `enable_dns = true` (creates the host's A / PTR DNS data) | Omit / ignored when `enable_dns = false`. |
| **DHCP Admin** role | `enable_dhcp = true` and the `infoblox_ip_association` resource | MAC / DUID binding writes DHCP data. |

> ⚠️ **Superuser callout.** Host records created by `infoblox_ip_allocation` rely on the `Terraform Internal ID` extensible attribute for drift detection, and only a NIOS **superuser** can create that EA. Either (a) configure the provider with superuser credentials so it auto-creates the EA on first apply, or (b) pre-create it with the cURL command below. If neither is done, `terraform apply` fails with a connection / WAPI error — **`terraform validate` still passes offline**, so this surfaces only at apply time.

---

## 📋 NIOS Prerequisites

These four Extensible Attributes must exist in the NIOS grid before `terraform apply`. They are added automatically by the **Cloud Network Automation** license, or created manually / via cURL:

| # | Extensible Attribute | Type | Notes |
|---|---|---|---|
| 1 | `Tenant ID` | String | Cloud tenancy identifier |
| 2 | `CMP Type` | String | Cloud Management Platform type (e.g. `Terraform`) |
| 3 | `Cloud API Owned` | List (`True`, `False`) | Marks objects managed via the Cloud API |
| 4 | `Terraform Internal ID` | String, read-only (CR flag) | Drift detection when a NIOS `_ref` changes outside Terraform |

Create the `Terraform Internal ID` EA via WAPI (adjust grid host / WAPI version as needed):

```bash
curl -k -u "$INFOBLOX_USERNAME:$INFOBLOX_PASSWORD" \
 -H "Content-Type: application/json" \
 -X POST "https://${INFOBLOX_SERVER}/wapi/v2.12.3/extensibleattributedef" \
 -d '{
 "name": "Terraform Internal ID",
 "type": "STRING",
 "flags": "CR",
 "comment": "Internal ID for Terraform drift detection"
 }'
```

- **WAPI version:** `v2.12.3` (provider default; align with `WAPI_VERSION`).
- The `CR` flags mark the EA as **C**loud-API created and **R**ead-only so operators do not edit it by hand.
- Do **not** place `Terraform Internal ID` in your `ext_attrs` map — the provider manages it internally.

---

## 📁 Module Structure

```text
terraform-infoblox-ip-allocation/
├── providers.tf # required_providers only — NO provider {} block
├── variables.tf # fqdn, network_view, dns_view, allocation + association inputs, comment, ext_attrs, ttl
├── main.tf # infoblox_ip_allocation.this + infoblox_ip_association.this_association (for_each 0/1)
├── outputs.tf # id, fqdn, allocated_ipv4_addr, allocated_ipv6_addr, network_view, dns_view, association_id
├── README.md # this file
└── SCOPE.md # in/out-of-scope resources, permissions, prerequisites, gotchas, design decisions
```

---

## ⚙️ Quick Start

Smallest working call — static IPv4, DNS on, no DHCP (a pure host-record allocation):

```hcl
module "host_app01" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "app01.example.com" # lowercase; zone must already exist
  ipv4_addr = "10.0.0.10"         # static allocation
}
```

Wire `network_view` / `dns_view` and a parent `cidr` from upstream modules for next-available allocation:

```hcl
module "host_app02" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn         = "app02.example.com"
  network_view = module.network_view_prod.network_view # ← from terraform-infoblox-network-view
  dns_view     = module.dns_view_prod.dns_view         # ← from terraform-infoblox-dns-view
  ipv4_cidr    = module.network_app.cidr               # ← from terraform-infoblox-ipv4-network (next-available)
}
```

> Grid credentials (`INFOBLOX_SERVER` / `INFOBLOX_USERNAME` / `INFOBLOX_PASSWORD`, plus `SSLMODE` / `WAPI_VERSION`) are configured at the **root / pipeline level** — never inside this module.

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `network_view` | `string` | `terraform-infoblox-network-view` (`network_view` output) |
| `dns_view` | `string` | `terraform-infoblox-dns-view` (`dns_view` output) |
| parent network `cidr` | `string` | `terraform-infoblox-ipv4-network` / `terraform-infoblox-ipv6-network` (`cidr` output) — for next-available allocation |
| zone existence | (implicit) | `terraform-infoblox-zone-auth` — the zone in `fqdn` must exist when `enable_dns = true` |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | **Primary** — WAPI reference of the host record (e.g. `record:host/ZG5z...`); also the Terraform Internal ID | `terraform import`, cross-module wiring, external `internal_id` |
| `fqdn` | The host record FQDN (lowercase) as stored in NIOS | `terraform-infoblox-dns-records`, DTC, monitoring |
| `allocated_ipv4_addr` | The IPv4 address allocated (static or next-available result) | downstream A / PTR records, association wiring |
| `allocated_ipv6_addr` | The IPv6 address allocated, if any | downstream AAAA records |
| `network_view` | Network view the host belongs to | sibling IPAM modules |
| `dns_view` | DNS view the host record belongs to (`null` when `enable_dns = false`) | DNS-record modules |
| `association_id` | WAPI reference of the `infoblox_ip_association` (`null` when not created) | — |

---

## 📚 Example Library

<details>
<summary><strong>1 · Minimal — static IPv4, DNS on (pure host record)</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "app01.example.com"
  ipv4_addr = "10.0.0.10"
}
```
No `mac_addr` / `duid` / `enable_dhcp`, so **no association** is created. `association_id` is `null`.
</details>

<details>
<summary><strong>2 · Next-available IPv4 from a network (wired cidr)</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "app02.example.com"
  ipv4_cidr = "10.0.0.0/24" # NIOS picks the next free address in the block
}
```
Read the result from `module.host.allocated_ipv4_addr`.
</details>

<details>
<summary><strong>3 · network_view / dns_view wired from upstream modules</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn         = "app03.prod.example.com"
  network_view = module.network_view_prod.network_view # terraform-infoblox-network-view
  dns_view     = module.dns_view_prod.dns_view         # terraform-infoblox-dns-view
  ipv4_cidr    = module.network_app.cidr               # terraform-infoblox-ipv4-network
}
```
When `dns_view` is non-default it must belong to the named `network_view`.
</details>

<details>
<summary><strong>4 · Extensible attributes (jsonencode pattern)</strong></summary>

The caller passes a plain `map(string)`; the module `jsonencode`s it internally.

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "app04.example.com"
  ipv4_addr = "10.0.0.14"

  ext_attrs = {
    "Tenant ID"       = "prod"
    "CMP Type"        = "Terraform"
    "Cloud API Owned" = "True"
  }
}
```
Never put `Terraform Internal ID` here — the provider manages it.
</details>

<details>
<summary><strong>5 · Empty ext_attrs is a no-op (no drift)</strong></summary>

```hcl
module "host" {
  source    = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"
  fqdn      = "lab01.example.com"
  ipv4_addr = "10.50.0.5"
  ext_attrs = {} # encoded as null → argument omitted, no "{}" drift
}
```
</details>

<details>
<summary><strong>6 · IPv4 host with DHCP + MAC (creates the association)</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn        = "dhcp01.example.com"
  ipv4_addr   = "10.0.0.20"
  enable_dhcp = true
  mac_addr    = "02:42:97:87:70:f9" # required for an IPv4 DHCP association
}
```
Supplying `mac_addr` (or `enable_dhcp = true`) builds `infoblox_ip_association.this_association`; `association_id` is then non-null.
</details>

<details>
<summary><strong>7 · IPv6 host with DHCP + DUID</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn        = "v6host.example.com"
  ipv6_addr   = "2002:1f93::1234"
  enable_dhcp = true
  duid        = "34:df:37:1a:d9:7f" # required for an IPv6 DHCP association
}
```
</details>

<details>
<summary><strong>8 · Dual-stack — next-available IPv4 + IPv6 in one host</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "dual01.example.com"
  ipv4_cidr = "10.0.0.0/24"
  ipv6_cidr = "2000:1148::/32"
}
```
</details>

<details>
<summary><strong>9 · EA-filtered next-available (filter_params)</strong></summary>

Let NIOS pick the next free address from any network whose extensible attributes match the filter.

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn            = "site01.example.com"
  filter_params   = { "*Site" = "Turkey" } # plain map(string); module jsonencodes it
  ip_address_type = "IPV4"                 # IPV4 | IPV6 | Both
}
```
</details>

<details>
<summary><strong>10 · IPAM-only host (enable_dns = false)</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn       = "ipam-only-host" # host LABEL only — no zone — when DNS is disabled
  enable_dns = false
  ipv4_addr  = "10.0.0.30"
}
```
With `enable_dns = false` the module omits `dns_view` automatically and the host appears only on the IPAM tab.
</details>

<details>
<summary><strong>11 · Aliases + explicit TTL + comment</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "web01.example.com"
  ipv4_addr = "10.0.0.40"
  aliases   = ["www.example.com", "app.example.com"] # all lowercase
  ttl       = 3600                                   # 0 = no caching; omit = inherit from zone
  comment   = "Front-end web host — managed by Terraform"
}
```
</details>

<details>
<summary><strong>12 · Disabled host record</strong></summary>

```hcl
module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn      = "staged01.example.com"
  ipv4_addr = "10.0.0.50"
  disable   = true # record created but inactive
}
```
</details>

<details>
<summary><strong>13 · Allocate many hosts with for_each</strong></summary>

```hcl
locals {
  hosts = {
    app01 = "10.0.0.61"
    app02 = "10.0.0.62"
    app03 = "10.0.0.63"
  }
}

module "host" {
  source   = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"
  for_each = local.hosts

  fqdn      = "${each.key}.example.com"
  ipv4_addr = each.value
}
```
</details>

<details>
<summary><strong>14 · Consume the id / allocated address for an import or downstream record</strong></summary>

```hcl
output "host_ref" {
  value = module.host.id # e.g. record:host/ZG5z...:app01.example.com/default
}

output "host_ip" {
  value = module.host.allocated_ipv4_addr
}
```

```bash
# Import an existing host record into module state using its WAPI _ref:
terraform import 'module.host.infoblox_ip_allocation.this' \
 'record:host/ZG5zLm5ldHdvcmt...:app01.example.com/default'
```
</details>

<details>
<summary><strong>15 · End-to-end composition (view → network → allocation → DNS record)</strong></summary>

```hcl
module "nv" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-network-view?ref=v1.0.0"
  name   = "prod"
}

module "dns_view" {
  source       = "git::https://github.com/microsoftexpert/terraform-infoblox-dns-view?ref=v1.0.0"
  name         = "prod-internal"
  network_view = module.nv.network_view
}

module "zone" {
  source   = "git::https://github.com/microsoftexpert/terraform-infoblox-zone-auth?ref=v1.0.0"
  fqdn     = "example.com"
  dns_view = module.dns_view.dns_view
}

module "network" {
  source       = "git::https://github.com/microsoftexpert/terraform-infoblox-ipv4-network?ref=v1.0.0"
  network_view = module.nv.network_view
  cidr         = "10.10.10.0/24"
}

module "host" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-ip-allocation?ref=v1.0.0"

  fqdn         = "app01.example.com"
  network_view = module.nv.network_view
  dns_view     = module.dns_view.dns_view
  ipv4_cidr    = module.network.cidr # next-available from the network above
  enable_dhcp  = true
  mac_addr     = "02:42:97:87:70:f9"

  ext_attrs = {
    "CMP Type"        = "Terraform"
    "Cloud API Owned" = "True"
  }

  depends_on = [module.zone] # ensure the authoritative zone exists first
}

# Name a second record at the allocated address.
module "alias_record" {
  source = "git::https://github.com/microsoftexpert/terraform-infoblox-dns-records?ref=v1.0.0"

  dns_view = module.dns_view.dns_view
  a_records = {
    web = {
      fqdn    = "web.example.com"
      ip_addr = module.host.allocated_ipv4_addr # ← wired from this module
    }
  }
}
```
</details>

---

## 📥 Inputs

| Name | Type | Default | Required | Description |
|---|---|---|:---:|---|
| `fqdn` | `string` | — | ✅ | Host record FQDN (lowercase). With `enable_dns = true` include the zone (`host.example.com`); with `enable_dns = false` use the label only (`host`). |
| `network_view` | `string` | `"default"` | — | NIOS network view the address is allocated from. Wire from `terraform-infoblox-network-view`. |
| `dns_view` | `string` | `"default"` | — | DNS view for the host's DNS data. Honored only when `enable_dns = true`. Wire from `terraform-infoblox-dns-view`. |
| `enable_dns` | `bool` | `true` | — | Create DNS records for the host. `false` → IPAM-only; `dns_view` omitted automatically. |
| `ipv4_addr` | `string` | `null` | — | Static IPv4 address. Mutually exclusive with `ipv4_cidr`. |
| `ipv6_addr` | `string` | `null` | — | Static IPv6 address. Mutually exclusive with `ipv6_cidr`. |
| `ipv4_cidr` | `string` | `null` | — | IPv4 network block for next-available allocation. Wire from `terraform-infoblox-ipv4-network` (`cidr`). |
| `ipv6_cidr` | `string` | `null` | — | IPv6 network block for next-available allocation. Wire from `terraform-infoblox-ipv6-network` (`cidr`). |
| `filter_params` | `map(string)` | `{}` | — | Parent-network EAs used as a filter for EA-filtered next-available allocation. `jsonencode`d internally. |
| `ip_address_type` | `string` | `null` | — | `IPV4` \| `IPV6` \| `Both` — family for `filter_params` allocation. |
| `aliases` | `list(string)` | `[]` | — | DNS aliases for the host record (all lowercase). |
| `disable` | `bool` | `false` | — | Create the host record in a disabled state. |
| `enable_dhcp` | `bool` | `false` | — | Build the `infoblox_ip_association` and enable DHCP. Triggers the association resource. |
| `mac_addr` | `string` | `null` | — | MAC (`XX:XX:XX:XX:XX:XX`) for an IPv4 DHCP association. Supplying it triggers the association. |
| `duid` | `string` | `null` | — | DUID for an IPv6 DHCP association. Supplying it triggers the association. |
| `comment` | `string` | `null` | — | Human-readable description on the host record. Mutable. |
| `ext_attrs` | `map(string)` | `{}` | — | Extensible attributes. `jsonencode`d internally; empty map → omitted (no drift). |
| `ttl` | `number` | `null` | — | DNS TTL (seconds). `null` = inherit from zone; `0` = no caching; positive = explicit. Honored only with `enable_dns = true`. |

> At least one allocation method (`ipv4_addr` / `ipv6_addr` / `ipv4_cidr` / `ipv6_cidr` / `filter_params`) must be supplied — enforced by a cross-variable `validation {}` block.

---

## 🧾 Outputs

| Output | Description | Typically consumed by |
|---|---|---|
| `id` | **Primary.** WAPI object reference of the host record (e.g. `record:host/ZG5z...`); also the Terraform Internal ID. | `terraform import`, ID-based wiring, external `internal_id` |
| `fqdn` | Host record FQDN (lowercase) as stored in NIOS. | `terraform-infoblox-dns-records`, DTC, monitoring |
| `allocated_ipv4_addr` | IPv4 address allocated (static or next-available result). | downstream A / PTR records |
| `allocated_ipv6_addr` | IPv6 address allocated, if any. | downstream AAAA records |
| `network_view` | Network view the host belongs to. | sibling IPAM modules |
| `dns_view` | DNS view the host belongs to (`null` when `enable_dns = false`). | DNS-record modules |
| `association_id` | WAPI reference of the association (`null` when not created). | reporting |

---

## 🧠 Architecture Notes

**WAPI reference string (`id`).** The primary output `id` is the NIOS object reference, e.g. `record:host/ZG5zLm5ldHdvcmsk:app01.example.com/default`. It is opaque, grid-specific, and is the canonical identifier for `terraform import` and reference-by-ID wiring. The `_ref` is `<wapi_type>/<base64-id>:<fqdn>/<dns_view>`. This same value is what the association resource keys on as its `internal_id`.

**NIOS object hierarchy.** A host record (`infoblox_ip_allocation`) lives *inside* a network, which lives inside a network container, which lives inside a network view. The DNS side of the host lives inside a DNS view, and its name must fall within an authoritative zone (`infoblox_zone_auth`). All of those parents must exist before this module applies — this module allocates *from* them, it does not create them.

**Immutable / force-new fields.** The host portion of `fqdn`, and flipping `enable_dns`, reshape the record. Changing the parent network family or the `network_view` likewise forces replacement. Treat `fqdn` + allocation method as the identity of the record; plan a destroy/recreate if they must change.

**`enable_dns` ⇄ `fqdn` ⇄ `dns_view` update hazard.** Flipping `enable_dns` from `true` → `false` also requires **stripping the zone from `fqdn`** (use the label only) — the module then omits `dns_view` automatically. Flipping `false` → `true` requires **re-adding the zone to `fqdn`** and setting `dns_view`. Change both together in the same apply, or NIOS rejects the request.

**`ext_attrs` JSON-encode pattern.** Callers always pass a plain `map(string)`. `main.tf` encodes it:

```hcl
ext_attrs = length(var.ext_attrs) > 0 ? jsonencode(var.ext_attrs) : null
```

The `length(...) > 0` guard is required because the provider expects a JSON **string**, not a map. Encoding an empty map would render `"{}"`, which the provider then reports as perpetual drift on every plan. Encoding to `null` when empty omits the argument. The same pattern applies to `filter_params`. Note `infoblox_ip_association` exposes neither `comment` nor `ext_attrs`, so those universal fields apply to the host record only.

**TTL behavior.** `ttl` is honored only when `enable_dns = true`. `null` / omitted → inherit from the parent zone (stored as a negative value in state); `0` → disable caching for the record; a positive integer → explicit TTL in seconds.

**Case sensitivity — FQDNs are lowercase-only.** NIOS DNS lookups are case-sensitive and capital letters cause **silent** lookup failures. This module validates that `fqdn` and every entry in `aliases` are lowercase. (Network view names, by contrast, are *not* case-folded — but that is a different module.)

**`Terraform Internal ID` EA (drift detection).** The provider stamps this read-only EA onto the host record so it can re-locate the object if the NIOS `_ref` changes due to out-of-band manual edits — preventing spurious destroy/recreate churn. It is auto-created only under a superuser identity; pre-create it (cURL above) otherwise. Never place it in your `ext_attrs` map.

**Association lifecycle after import.** Per the provider docs, do **not** `terraform destroy` an `infoblox_ip_association` immediately after importing it — the dependency on the allocation is not established until a subsequent `apply`. Run one `apply` first.

**Eventual consistency.** The NIOS WAPI is not strongly consistent; a freshly created record may not be immediately queryable. Allow brief propagation before dependent reads in tightly chained pipelines.

---

## 🧱 Design Principles

- **Keystone `this` = `infoblox_ip_allocation`** — the composite keystone rule; the association is a named secondary resource (`this_association`), not a child `for_each` collection, because there is exactly one association per allocation.
- **Conditional secondary via `for_each` over a 0/1 set** — no `count`, per house style; the association exists only when an interface is being bound.
- **Combined resource, not the deprecated split resources** — `infoblox_ipv4_allocation` / `infoblox_ipv6_allocation` (and their associations) are excluded entirely.
- **Three allocation modes, validated at plan time** — static / next-available / EA-filtered, mutually exclusive per family, with a cross-variable guard requiring at least one.
- **No `provider {}` block** — credentials live at root / pipeline level only.
- **No `tags`, no `resource_group_name`, no `object_id`** — `ext_attrs` is the NIOS equivalent of tags.
- **`id` is the contract** — the WAPI `_ref` is the cross-module identifier and the Terraform Internal ID.

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

> `terraform plan` / `apply` require a **live NIOS grid endpoint** and the auth env vars (`INFOBLOX_SERVER` / `INFOBLOX_USERNAME` / `INFOBLOX_PASSWORD`). `init -backend=false` + `validate` + `fmt -check` run fully offline.

---

## 🧪 Testing

- **Offline:** `terraform init -backend=false && terraform validate && terraform fmt -check` — verifies syntax, variable validation graph, and formatting without touching a grid.
- **Validation coverage to exercise:** mutually-exclusive `addr` vs `cidr` per family; the "at least one allocation method" cross-variable guard; lowercase `fqdn` / `aliases`; `mac_addr` regex; `ip_address_type` enum.
- **Live (against a lab grid):** apply each allocation mode (static, next-available, EA-filtered); confirm `association_id` is `null` without `mac_addr`/`duid`/`enable_dhcp` and non-null with them; confirm `enable_dns = false` omits `dns_view`.

---

## 💬 Example Output

```text
module.host.infoblox_ip_allocation.this: Creating...
module.host.infoblox_ip_allocation.this: Creation complete after 2s [id=record:host/ZG5zLm5ldHdvcmsk:app01.example.com/default]
module.host.infoblox_ip_association.this_association["this"]: Creating...
module.host.infoblox_ip_association.this_association["this"]: Creation complete after 1s

Outputs:

id = "record:host/ZG5zLm5ldHdvcmsk:app01.example.com/default"
fqdn = "app01.example.com"
allocated_ipv4_addr = "10.10.10.11"
allocated_ipv6_addr = ""
association_id = "record:host/ZG5zLm5ldHdvcmsk:app01.example.com/default"
```

---

## 🔍 Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Apply fails immediately with a connection / WAPI error | One of the four required EAs (esp. `Terraform Internal ID`) is missing | Pre-create the EAs (cURL above) or run as superuser / with the Cloud Network Automation license. |
| `Unknown extensible attribute "..."` on apply | An EA key in `ext_attrs` / `filter_params` is not defined in the grid | Define the EA in NIOS first (Prerequisites), or remove the key. |
| `401 Unauthorized` / auth failure | `INFOBLOX_USERNAME` / `INFOBLOX_PASSWORD` / `INFOBLOX_SERVER` not set at root | Export the env vars (or set them in the pipeline) before plan/apply. |
| Next-available CIDR seems ignored; static address used instead | Both `ipv*_addr` and `ipv*_cidr` were set | They are mutually exclusive per family — the module's `validation {}` blocks reject this; set only one. |
| Silent DNS lookup failure / record not found by name | FQDN or alias contains uppercase | Use lowercase only; the module validates this. |
| NIOS error: host has an IPv6 address with DHCP but no DUID | `enable_dhcp = true` on an IPv6 host without `duid` | Supply `duid` (or `mac_addr` for IPv4). |
| Plan wants to destroy/recreate the host | `fqdn` host portion changed, or `enable_dns` flipped without adjusting `fqdn` | Change `fqdn` + `enable_dns` + `dns_view` together; accept recreate if intentional. |
| Every plan shows `ext_attrs` drift | An empty `"{}"` was pushed (not using the `length > 0` guard) | This module already guards it; confirm you're on `v1.0.0+`. |
| Destroy of association right after import fails | Association dependency not yet established | Run one `apply` after import before destroying. |
| Record not queryable immediately after create | NIOS eventual consistency | Allow brief propagation; add `depends_on` / retry in tightly chained pipelines. |

---

## 🔗 Related Docs

- Provider: [`infobloxopen/infoblox`](https://registry.terraform.io/providers/infobloxopen/infoblox/latest) — `infoblox_ip_allocation` & `infoblox_ip_association` resources
- [Infoblox NIOS documentation](https://docs.infoblox.com/space/NIOS)
- `SCOPE.md` (this module) — in/out-of-scope resources, permissions, prerequisites, gotchas, design decisions
- Upstream: `terraform-infoblox-network-view`, `terraform-infoblox-dns-view`, `terraform-infoblox-zone-auth`, `terraform-infoblox-ipv4-network`, `terraform-infoblox-ipv6-network`
- Downstream: `terraform-infoblox-dns-records`, `terraform-infoblox-dtc`

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
