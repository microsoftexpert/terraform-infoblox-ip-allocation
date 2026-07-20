# SCOPE — `terraform-infoblox-ip-allocation`

**Type:** composite
**Provider:** `infobloxopen/infoblox` `>= 2.5.0, < 3.0` (GA v2.13.0 / WAPI v2.12.3)
**Primary resource:** `infoblox_ip_allocation` (the keystone, named `this`)

> Allocates an IP address by creating a NIOS **host record**, then optionally
> associates that host with a network interface (MAC / DUID) via
> `infoblox_ip_association`. Supports **static** allocation (`ipv4_addr` /
> `ipv6_addr`), **next-available** allocation (`ipv4_cidr` / `ipv6_cidr`), and
> **EA-filtered** next-available allocation (`filter_params` + `ip_address_type`).

---

## In-scope resources

| Resource | Role | Terraform name |
|---|---|---|
| `infoblox_ip_allocation` | Keystone — creates the host record and reserves the IP | `this` |
| `infoblox_ip_association` | Optional — binds MAC/DUID + DHCP to the allocated host | `this_association` |

The association resource is rendered conditionally via `for_each` over a
0-or-1 element set (no `count`, per house style), keyed on
`create_association = enable_dhcp || mac_addr != null || duid != null`. When
none of those is supplied, the module behaves as a pure host-record allocator
and emits `association_id = null`.

## Out-of-scope resources (consumed by reference / ID only)

| Resource | Why out of scope | How referenced |
|---|---|---|
| `infoblox_ipv4_network` / `infoblox_ipv6_network` | The parent network must already exist; this module allocates *from* it | `cidr` string passed in, or `network_view` |
| `infoblox_network_view` | Parent scope | `network_view` name (default `"default"`) |
| `infoblox_dns_view` | DNS scope for the host record | `dns_view` name (default `"default"`) |
| `infoblox_zone_auth` | The zone in the FQDN must exist when `enable_dns = true` | implied by `fqdn` |
| deprecated `infoblox_ipv4_allocation` / `infoblox_ipv6_allocation` / `*_association` | Superseded by the combined resources | — (never used) |

## Consumes

| Input | Type | Source module |
|---|---|---|
| `network_view` | `string` | `terraform-infoblox-network-view` (`network_view` output) |
| `dns_view` | `string` | `terraform-infoblox-dns-view` (`dns_view` output) |
| parent network `cidr` | `string` | `terraform-infoblox-ipv4-network` / `terraform-infoblox-ipv6-network` (`cidr` output) — used for next-available allocation |
| zone existence | (implicit) | `terraform-infoblox-zone-auth` — the zone in `fqdn` must exist when `enable_dns = true` |

---

## Required NIOS permissions

| Role / License | Required for | Notes |
|---|---|---|
| **Cloud Network Automation license** *(or manually-created EAs)* | Host-record creation + the four required EAs | Without it, the EAs must be created manually (see below) |
| **Superuser** | Auto-creation of the `Terraform Internal ID` EA on first apply | ⚠️ Strongly recommended for this module specifically — see callout |
| **DNS Admin role** | `enable_dns = true` (creates the A/PTR/host DNS data) | Omit `dns_view` when `enable_dns = false` |
| **DHCP Admin role** | `enable_dhcp = true` and the `infoblox_ip_association` resource | MAC/DUID binding writes DHCP data |

> ⚠️ **Superuser requirement.** Host records created by `infoblox_ip_allocation`
> rely on the `Terraform Internal ID` extensible attribute for drift detection.
> Only a NIOS superuser can create that EA. Either (a) configure the provider
> with superuser credentials so it auto-creates the EA on first apply, or
> (b) pre-create it with the cURL command below. If neither is done,
> `terraform apply` fails with a connection/EA error — **`terraform validate`
> still passes offline**, so this surfaces only at apply time.

---

## NIOS Prerequisites

These four **extensible attributes (EAs)** must exist in the NIOS grid before
`terraform apply`. They are added automatically by the **Cloud Network
Automation license**, or created manually. See the Infoblox WAPI
documentation for the full reference.

| EA | Type | Purpose |
|---|---|---|
| `Tenant ID` | String | Cloud tenant attribution |
| `CMP Type` | String | Cloud management platform type |
| `Cloud API Owned` | List (`True`, `False`) | Marks objects as cloud-API owned |
| `Terraform Internal ID` | String, read-only (flags `CR`) | **Drift detection** — required by this module |

```bash
# Terraform Internal ID (read-only EA for drift detection) — superuser only
curl -k -u <USER>:<PASSWORD> \
  -H "Content-Type: application/json" \
  -X POST https://<GRID_IP>/wapi/v2.12.3/extensibleattributedef \
  -d '{"name":"Terraform Internal ID","flags":"CR","type":"STRING","comment":"Internal ID for Terraform Resource"}'
```

**WAPI version:** v2.12.3 (provider plugin v2.9.0+).

---

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | **Primary** — WAPI reference of the host record (e.g. `record:host/ZG5z...`) | `terraform import`, cross-module wiring |
| `fqdn` | The host record FQDN (lowercase) | DNS-record / DTC modules, monitoring |
| `allocated_ipv4_addr` | The IPv4 address allocated (static or next-available result) | downstream `a_record` / association wiring, outputs |
| `allocated_ipv6_addr` | The IPv6 address allocated, if any | downstream wiring |
| `network_view` | Network view the host belongs to | sibling IPAM modules |
| `dns_view` | DNS view the host record belongs to | DNS-record modules |
| `association_id` | WAPI reference of the `infoblox_ip_association` (null when not created) | — |

---

## Provider gotchas

- **`Terraform Internal ID` EA** — required for drift detection; must not be
  modified once set, or the resource is no longer managed by Terraform. Do not
  place it in the resource's `ext_attrs` map — the provider manages it
  internally.
- **Never set both `cidr` and `ip_addr` on the same allocation** — supplying a
  static `ipv4_addr`/`ipv6_addr` together with `ipv4_cidr`/`ipv6_cidr` causes
  the CIDR (next-available) path to be ignored. Treat the two modes as mutually
  exclusive per address family and validate this in `variables.tf`.
- **`fqdn` must be lowercase** — NIOS DNS lookups are case-sensitive; capital
  letters cause silent lookup failures. Enforce with a `validation {}` block.
- **`enable_dns` / `enable_dhcp` interplay** — when flipping `enable_dns` from
  `true` to `false`, the zone part must be stripped from the FQDN and `dns_view`
  removed; flipping `false` to `true` requires re-adding the zone to the FQDN.
  Document this as a known update hazard.
- **`ext_attrs` encoding** — caller passes `map(string)`; the module encodes via
  `length(var.ext_attrs) > 0 ? jsonencode(var.ext_attrs) : null`. Passing
  `jsonencode({})` causes spurious drift, hence the length guard.
- **Association lifecycle after import** — per provider docs, do not
  `terraform destroy` an `infoblox_ip_association` immediately after import; the
  dependency on the allocation is not established until a subsequent `apply`.
- **Eventual consistency** — the NIOS WAPI is not strongly consistent; a record
  may not be immediately queryable after creation.
- **Universal fields apply to the host record only** — `infoblox_ip_association`
  exposes neither `comment` nor `ext_attrs` (only `internal_id` / `enable_dhcp`
  / `mac_addr` / `duid`), so `comment`, `ext_attrs`, and `ttl` are set on
  `infoblox_ip_allocation.this` exclusively.
- **At least one allocation method is required** — a cross-variable
  `validation {}` block (anchored on `ipv4_cidr`) requires at least one of
  `ipv4_addr` / `ipv6_addr` / `ipv4_cidr` / `ipv6_cidr` / `filter_params`.
- **IPv6 + DHCP requires a DUID** — NIOS errors if an IPv6 host has DHCP enabled
  without a `duid`; IPv4 DHCP associations require a `mac_addr`.

---

## Design decisions

1. **Combined `infoblox_ip_allocation`, not the deprecated split resources.**
   The provider explicitly recommends the combined IPv4/IPv6 resource over the
   deprecated `infoblox_ipv4_allocation` / `infoblox_ipv6_allocation`. Those are
   excluded from the catalog entirely.
2. **Association is optional and conditional**, keeping the module usable as a
   pure host-record allocator when no MAC/DUID DHCP binding is needed.
3. **`this` = `infoblox_ip_allocation`** per the composite keystone rule; the
   association is a named secondary resource, not a child `for_each` collection,
   because there is exactly one association per allocation.
4. **Both static and next-available modes** are supported via mutually-exclusive
   typed inputs, validated at plan time.
