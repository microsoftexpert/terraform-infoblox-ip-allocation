###############################################################################
# tf_mod_infoblox_ip_allocation — main
#
# Composite module:
# • infoblox_ip_allocation.this — keystone host record (IP reserve)
# • infoblox_ip_association.this_association — optional MAC/DUID + DHCP binding
#
# Thin, total renderer. The association is conditional: it is created only when
# the caller is binding a network interface (enable_dhcp, or a mac_addr/duid is
# supplied). Per this module suite's convention, the conditional secondary resource uses `for_each`
# over a 0-or-1 element set rather than `count`.
###############################################################################

locals {
 # Create the association when the caller wants to bind an interface or turn on
 # DHCP. Otherwise this module behaves as a pure host-record allocator.
 create_association = var.enable_dhcp || var.mac_addr != null || var.duid != null
}

resource "infoblox_ip_allocation" "this" {
 # Primary identity. IMMUTABLE in practice: changing the host portion of the
 # FQDN, or flipping enable_dns, reshapes the record (see variables.tf).
 fqdn = var.fqdn
 network_view = var.network_view

 # dns_view is only valid when enable_dns = true; the provider requires it be
 # absent when DNS is disabled. Render null to keep the two states consistent.
 dns_view = var.enable_dns ? var.dns_view: null
 enable_dns = var.enable_dns

 # Allocation method — static (addr) vs next-available (cidr), per family.
 # null = argument omitted. Mutual exclusivity is enforced in variables.tf.
 ipv4_addr = var.ipv4_addr
 ipv6_addr = var.ipv6_addr
 ipv4_cidr = var.ipv4_cidr
 ipv6_cidr = var.ipv6_cidr

 # EA-filtered next-available allocation. Caller passes a map(string); encode
 # only when non-empty so an unused filter never produces "{}" drift.
 filter_params = length(var.filter_params) > 0 ? jsonencode(var.filter_params): null
 ip_address_type = var.ip_address_type

 # Optional host-record extras. Empty alias list is omitted to avoid drift.
 aliases = length(var.aliases) > 0 ? var.aliases: null
 disable = var.disable

 # ttl is honored only when enable_dns = true; null inherits from the zone.
 ttl = var.ttl

 # null is rendered as "unset"; the comment may be added/changed/removed later.
 comment = var.comment

 # Caller passes a map(string); encode only when non-empty so an unused EA map
 # never produces "{}" drift on subsequent plans.
 ext_attrs = length(var.ext_attrs) > 0 ? jsonencode(var.ext_attrs): null
}

resource "infoblox_ip_association" "this_association" {
 # Conditional single resource — 0 or 1 (no `count` per house style).
 for_each = local.create_association ? toset(["this"]): toset([])

 # The host record to bind. `id` and `internal_id` of the allocation carry the
 # same "Terraform Internal ID" value the association keys on.
 internal_id = infoblox_ip_allocation.this.id

 enable_dhcp = var.enable_dhcp

 # mac_addr applies to the IPv4 address, duid to the IPv6 address.
 # null = omitted (provider treats as unset / DHCP effectively off for that family).
 mac_addr = var.mac_addr
 duid = var.duid
}
