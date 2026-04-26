locals {
  gtm_clusters = {
    for cluster_name, cluster in local.clusters : cluster_name => {
      cluster_name       = cluster_name
      datacenter         = try(cluster.gtm_server.datacenter, null)
      server_name        = try(cluster.gtm_server.server_name, null)
      server_device_name = try(cluster.gtm_server.server_device_name, null)
      server_address     = try(cluster.gtm_server.server_address, null)
      ingress_vips       = cluster.ingress_vips
    }
    if try(cluster.gtm_server.enabled, false)
  }

  gtm_server_virtuals = {
    for cluster_name, cluster in local.gtm_clusters : cluster_name => join(" ", [
      for vip_name, vip in cluster.ingress_vips :
      "${bigip_ltm_virtual_server.virtual_servers["${cluster_name}.${vip_name}.ingress"].name} { destination ${vip.vip_address}:${vip.port} }"
    ])
  }

  gtm_datacenters = {
    for datacenter in distinct([
      for cluster in values(local.gtm_clusters) : cluster.datacenter
    ]) : datacenter => datacenter
  }

  gtm_apps = {
    for app_name, app in local.gtm_applications : app_name => {
      fqdn           = app.fqdn
      pool_name      = coalesce(try(app.pool_name, null), "${app_name}-pool")
      pool_lb_method = app.pool_lb_method
      members = [
        for member in app.members : {
          cluster_name = member.cluster_name
          vip_name     = member.vip_name
          port         = member.port
          server_name  = local.gtm_clusters[member.cluster_name].server_name
          vs_name      = bigip_ltm_virtual_server.virtual_servers["${member.cluster_name}.${member.vip_name}.ingress"].name
        }
      ]
    }
  }

  gtm_app_member_strings = {
    for app_name, app in local.gtm_apps : app_name => join(" ", [
      for member in app.members :
      "member ${member.server_name}:${member.vs_name}"
    ])
  }
}

resource "bigip_command" "gtm_datacenter" {
  for_each = local.gtm_datacenters

  commands = [
    "bash -c \"tmsh list gtm datacenter ${each.value} >/dev/null 2>&1 || tmsh create gtm datacenter ${each.value}\""
  ]
}

resource "bigip_command" "gtm_server" {
  for_each = local.gtm_clusters

  commands = [
    "bash -c \"tmsh list gtm server ${each.value.server_name} >/dev/null 2>&1 || tmsh create gtm server ${each.value.server_name} datacenter ${each.value.datacenter} devices add { ${each.value.server_device_name} { addresses add { ${each.value.server_address} } } }\"",
    "modify gtm server ${each.value.server_name} virtual-servers replace-all-with { ${local.gtm_server_virtuals[each.key]} }"
  ]

  depends_on = [
    bigip_command.gtm_datacenter,
    bigip_ltm_virtual_server.virtual_servers,
  ]
}

resource "bigip_command" "gtm_pool" {
  for_each = local.gtm_apps

  commands = [
    "bash -c \"tmsh list gtm pool a ${each.value.pool_name} >/dev/null 2>&1 || tmsh create gtm pool a ${each.value.pool_name}\"",
    "modify gtm pool a ${each.value.pool_name} load-balancing-mode ${each.value.pool_lb_method} members replace-all-with { ${local.gtm_app_member_strings[each.key]} }"
  ]

  depends_on = [bigip_command.gtm_server]
}

resource "bigip_command" "gtm_wideip" {
  for_each = local.gtm_apps

  commands = [
    "bash -c \"tmsh list gtm wideip a ${each.value.fqdn} >/dev/null 2>&1 || tmsh create gtm wideip a ${each.value.fqdn}\"",
    "modify gtm wideip a ${each.value.fqdn} pools replace-all-with { ${each.value.pool_name} { order 0 } }"
  ]

  depends_on = [bigip_command.gtm_pool]
}
