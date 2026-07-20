###############################################################################
# tf_mod_infoblox_ip_allocation — outputs
#
# Primary output is `id`: the WAPI reference of the host record, which is also
# the "Terraform Internal ID" value (the association keys on it). The allocated
# address outputs surface the result of static OR next-available allocation so
# downstream modules (A/PTR records, monitoring) can wire to a concrete IP.
###############################################################################

output "id" {
 description = <<-EOT
 The WAPI object reference / Terraform Internal ID of the host record
 (e.g. "record:host/ZG5z..."). This is the canonical identifier; use it for
 imports, cross-module wiring, and as the `internal_id` for any external
 association.
 EOT
 value = infoblox_ip_allocation.this.id
}

output "fqdn" {
 description = "The host record FQDN (lowercase) as stored in NIOS."
 value = infoblox_ip_allocation.this.fqdn
}

output "allocated_ipv4_addr" {
 description = <<-EOT
 The IPv4 address allocated to the host record — the static `ipv4_addr` you
 supplied, or the next-available address chosen from `ipv4_cidr` /
 `filter_params`. Empty/unset when no IPv4 was allocated.
 EOT
 value = infoblox_ip_allocation.this.allocated_ipv4_addr
}

output "allocated_ipv6_addr" {
 description = <<-EOT
 The IPv6 address allocated to the host record — the static `ipv6_addr` you
 supplied, or the next-available address chosen from `ipv6_cidr` /
 `filter_params`. Empty/unset when no IPv6 was allocated.
 EOT
 value = infoblox_ip_allocation.this.allocated_ipv6_addr
}

output "network_view" {
 description = "The network view the host record belongs to."
 value = infoblox_ip_allocation.this.network_view
}

output "dns_view" {
 description = <<-EOT
 The DNS view the host record's DNS data belongs to (null/unset when
 enable_dns = false).
 EOT
 value = infoblox_ip_allocation.this.dns_view
}

output "association_id" {
 description = <<-EOT
 The WAPI reference of the `infoblox_ip_association` resource binding MAC/DUID
 and DHCP to the host. null when no association was created (pure host-record
 allocation).
 EOT
 value = try(infoblox_ip_association.this_association["this"].id, null)
}
