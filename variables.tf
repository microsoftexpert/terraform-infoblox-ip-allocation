###############################################################################
# tf_mod_infoblox_ip_allocation — variables
#
# Composite module. Allocates an IP address by creating a NIOS *host record*
# (`infoblox_ip_allocation`, the keystone `this`) and, optionally, binds a
# network interface (MAC / DUID) and DHCP data to that host via a secondary
# `infoblox_ip_association` resource.
#
# Allocation modes (per address family, mutually exclusive):
# • static — supply `ipv4_addr` / `ipv6_addr`
# • next-available — supply `ipv4_cidr` / `ipv6_cidr`
# • EA-filtered — supply `filter_params` (+ `ip_address_type`)
#
# Variable order (house style):
# 1. fqdn — the primary identity
# 2. network_view / dns_view — the recurring parent scopes
# 3. allocation inputs — enable_dns, addr/cidr/filter, aliases, disable
# 4. association inputs — enable_dhcp, mac_addr, duid
# 5. universal NIOS tail — comment, ext_attrs, ttl
#
# The `infoblox_ip_allocation` / `infoblox_ip_association` resources expose no
# Terraform operation timeouts, so there is no `timeouts` variable.
###############################################################################

variable "fqdn" {
 description = <<-EOT
 Fully-qualified domain name of the host record to create (the `fqdn` of the
 `infoblox_ip_allocation` object). In a cloud context this is often the VM
 name.

 The shape of this value depends on `enable_dns`:
 • enable_dns = true → FQDN including the zone, e.g. "host1.example.com".
 The authoritative zone must already exist in `dns_view`
 (create it with tf_mod_infoblox_zone_auth first).
 • enable_dns = false → host label only, e.g. "host1" (NIOS makes no
 host-to-DNS-zone assignment when DNS is disabled).

 Must be lowercase. NIOS DNS lookups are case-sensitive; capital letters
 cause silent lookup failures.

 At least one allocation method must also be supplied: a static address
 (`ipv4_addr` / `ipv6_addr`), a next-available CIDR (`ipv4_cidr` /
 `ipv6_cidr`), or `filter_params`.
 EOT
 type = string

 validation {
 condition = length(trimspace(var.fqdn)) > 0
 error_message = "fqdn must be a non-empty string."
 }

 validation {
 condition = var.fqdn == lower(var.fqdn)
 error_message = "fqdn must be lowercase. NIOS DNS lookups are case-sensitive and capital letters cause silent lookup failures."
 }
}

# ---------------------------------------------------------------------------
# Parent scopes — network_view (IPAM) and dns_view (DNS).
# ---------------------------------------------------------------------------

variable "network_view" {
 description = <<-EOT
 The NIOS network view from which the network block is selected and the IP
 address is allocated. Defaults to "default" (the NIOS default network view).

 Wire from tf_mod_infoblox_network_view (`network_view` output) for
 non-default views. When `enable_dns = true` and `dns_view` is non-default,
 this must name the network view that the chosen DNS view belongs to.
 EOT
 type = string
 default = "default"

 validation {
 condition = length(trimspace(var.network_view)) > 0
 error_message = "network_view must be a non-empty string."
 }
}

variable "dns_view" {
 description = <<-EOT
 The NIOS DNS view in which to create the DNS resource records associated
 with the allocated IP. Defaults to "default" (the NIOS default DNS view).
 Wire from tf_mod_infoblox_dns_view (`dns_view` output) for non-default views.

 Only meaningful when `enable_dns = true`. When `enable_dns = false`, the
 module omits `dns_view` from the resource automatically (the provider
 requires it be absent in that case), so this value is simply ignored.

 Update hazard: flipping `enable_dns` from true→false also requires stripping
 the zone from `fqdn`; flipping false→true requires re-adding the zone to
 `fqdn` and setting `dns_view` explicitly. See the README architecture notes.
 EOT
 type = string
 default = "default"
}

# ---------------------------------------------------------------------------
# Allocation inputs (infoblox_ip_allocation — the keystone `this`).
# ---------------------------------------------------------------------------

variable "enable_dns" {
 description = <<-EOT
 Whether the DNS records associated with this host record are created on the
 DNS server side. Default true.

 • true → `fqdn` must include the zone and `dns_view` is honored.
 • false → the host is visible only on the IPAM tab; `fqdn` must be the host
 label only and `dns_view` is omitted by the module.
 EOT
 type = bool
 default = true
}

variable "ipv4_addr" {
 description = <<-EOT
 Static IPv4 address to allocate (e.g. "10.0.0.10"). The address is marked
 'Used' in the parent network. Mutually exclusive with `ipv4_cidr` per the
 provider — set one or the other, never both.

 null / omitted = no static IPv4 allocation.
 EOT
 type = string
 default = null
}

variable "ipv6_addr" {
 description = <<-EOT
 Static IPv6 address to allocate (e.g. "2002:1f93::1234"). The address is
 marked 'Used' in the parent network. Mutually exclusive with `ipv6_cidr`.

 null / omitted = no static IPv6 allocation.
 EOT
 type = string
 default = null
}

variable "ipv4_cidr" {
 description = <<-EOT
 IPv4 network block (CIDR) from which to allocate the next-available IPv4
 address (e.g. "10.0.0.0/24"). The parent network must already exist as a
 NIOS object. Wire from tf_mod_infoblox_ipv4_network (`cidr` output).
 Mutually exclusive with `ipv4_addr`.

 null / omitted = no next-available IPv4 allocation.
 EOT
 type = string
 default = null

 validation {
 condition = !(var.ipv4_cidr != null && var.ipv4_addr != null)
 error_message = "ipv4_addr (static) and ipv4_cidr (next-available) are mutually exclusive. Set only one for the IPv4 family."
 }

 # Cross-variable guard: every allocation needs at least one method. Anchored
 # on ipv4_cidr (which references its own variable) to keep the validation
 # dependency graph acyclic — ipv4_addr carries no validation that points back.
 validation {
 condition = anytrue([
 var.ipv4_addr != null,
 var.ipv6_addr != null,
 var.ipv4_cidr != null,
 var.ipv6_cidr != null,
 length(var.filter_params) > 0,
 ])
 error_message = "At least one allocation method is required: set ipv4_addr/ipv6_addr (static), ipv4_cidr/ipv6_cidr (next-available), or filter_params (EA-filtered)."
 }
}

variable "ipv6_cidr" {
 description = <<-EOT
 IPv6 network block (CIDR) from which to allocate the next-available IPv6
 address (e.g. "2000:1148::/32"). The parent network must already exist as a
 NIOS object. Wire from tf_mod_infoblox_ipv6_network (`cidr` output).
 Mutually exclusive with `ipv6_addr`.

 null / omitted = no next-available IPv6 allocation.
 EOT
 type = string
 default = null

 validation {
 condition = !(var.ipv6_cidr != null && var.ipv6_addr != null)
 error_message = "ipv6_addr (static) and ipv6_cidr (next-available) are mutually exclusive. Set only one for the IPv6 family."
 }
}

variable "filter_params" {
 description = <<-EOT
 Extensible attributes of the parent network, used as filters to retrieve
 the next-available IP address (EA-filtered allocation). Caller passes a
 plain `map(string)`; the module JSON-encodes it for the provider's
 `filter_params` argument. An empty map ({}) omits the argument.

 Relevant only when no explicit address/CIDR is supplied. When set, see
 `ip_address_type` to choose the address family.

 Example:
 { "*Site" = "Turkey" }
 EOT
 type = map(string)
 default = {}
}

variable "ip_address_type" {
 description = <<-EOT
 Type of IP address to allocate when `filter_params` is used. One of
 "IPV4", "IPV6", or "Both". null / omitted lets the provider apply its
 default ("IPv4"). Ignored when `filter_params` is not set.
 EOT
 type = string
 default = null

 validation {
 condition = var.ip_address_type == null || contains(["IPV4", "IPV6", "Both"], coalesce(var.ip_address_type, "IPV4"))
 error_message = "ip_address_type must be one of \"IPV4\", \"IPV6\", or \"Both\" (or null to use the provider default)."
 }
}

variable "aliases" {
 description = <<-EOT
 Optional list of DNS aliases for the host record (e.g.
 ["www.test.com", "app.test.com"]). An empty list omits the argument.
 All aliases must be lowercase for the same case-sensitivity reasons as
 `fqdn`.
 EOT
 type = list(string)
 default = []

 validation {
 condition = alltrue([for a in var.aliases: a == lower(a)])
 error_message = "All aliases must be lowercase. NIOS DNS lookups are case-sensitive."
 }
}

variable "disable" {
 description = <<-EOT
 Whether the host record is created in a disabled state. Default false
 (record enabled).
 EOT
 type = bool
 default = false
}

# ---------------------------------------------------------------------------
# Association inputs (infoblox_ip_association — secondary resource).
#
# The association is created only when a network interface is being bound:
# i.e. when `enable_dhcp = true`, OR a `mac_addr` / `duid` is supplied. When
# none of these is set, this module is a pure host-record allocator and no
# association resource is created.
# ---------------------------------------------------------------------------

variable "enable_dhcp" {
 description = <<-EOT
 Whether the host record is created on the DHCP server side via the
 `infoblox_ip_association` resource. Default false (DHCP opt-in — the safer
 default).

 Setting this true (or supplying `mac_addr` / `duid`) causes the module to
 create the association resource. For an IPv4 host you must supply
 `mac_addr`; for an IPv6 host you must supply `duid`.
 EOT
 type = bool
 default = false
}

variable "mac_addr" {
 description = <<-EOT
 MAC address to associate with the allocated IPv4 address, in
 "XX:XX:XX:XX:XX:XX" form (e.g. "02:42:97:87:70:f9"). Required when
 associating an IPv4 host. null / omitted leaves it unset (the provider
 treats this as 00:00:00:00:00:00 and DHCP stays effectively off for IPv4).

 Supplying this value triggers creation of the association resource.
 EOT
 type = string
 default = null

 validation {
 condition = var.mac_addr == null || can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", coalesce(var.mac_addr, "00:00:00:00:00:00")))
 error_message = "mac_addr must be a colon-separated 48-bit MAC address, e.g. \"02:42:97:87:70:f9\"."
 }
}

variable "duid" {
 description = <<-EOT
 DHCPv6 Unique Identifier (DUID) to associate with the allocated IPv6
 address (e.g. "34:df:37:1a:d9:7f"). Required when associating an IPv6 host
 — NIOS errors if the host has an IPv6 address and DHCP is enabled without a
 DUID. null / omitted leaves it unset.

 Supplying this value triggers creation of the association resource.
 EOT
 type = string
 default = null
}

# ---------------------------------------------------------------------------
# Universal NIOS fields — present on the keystone host record.
#
# NOTE: `infoblox_ip_association` exposes neither `comment` nor `ext_attrs`
# (the combined resource only takes internal_id / enable_dhcp / mac_addr /
# duid), so these universal fields apply to the `infoblox_ip_allocation` host
# record only.
# ---------------------------------------------------------------------------

variable "comment" {
 description = <<-EOT
 Human-readable description of the host record in NIOS. Optional.
 null / omitted = no comment is set. May be modified or removed on a later
 apply without recreating the record.
 EOT
 type = string
 default = null
}

variable "ext_attrs" {
 description = <<-EOT
 NIOS Extensible Attributes (EAs) as a map of string key/value pairs.

 The module JSON-encodes this map before passing it to the provider's
 `ext_attrs` argument; callers always pass a plain `map(string)`, never a
 pre-encoded string. An empty map ({}) is encoded as `null` (the argument is
 omitted) so unused EAs never appear as drift on subsequent plans.

 Do NOT place "Terraform Internal ID" here — the provider manages that EA
 internally for drift detection. The EA keys used must already be defined in
 the NIOS grid (see the four required EAs in SCOPE.md / the README).

 Example:
 {
 "Tenant ID" = "prod"
 "CMP Type" = "Terraform"
 "Cloud API Owned" = "True"
 }
 EOT
 type = map(string)
 default = {}
}

variable "ttl" {
 description = <<-EOT
 Time-to-live (seconds) for the DNS records of this host. Relevant only when
 `enable_dns = true`.

 • null / omitted = inherit TTL from the parent zone (default; appears as a
 negative value in state)
 • 0 = disable caching for this record
 • positive integer = explicit TTL in seconds
 EOT
 type = number
 default = null
}
