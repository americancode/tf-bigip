output "virtual_servers" {
  description = "Virtual servers created for every cluster."
  value = {
    for key, resource in bigip_ltm_virtual_server.virtual_servers :
    key => resource.name
  }
}

output "cluster_virtual_servers" {
  description = "Virtual servers grouped by cluster."
  value = {
    for cluster_name, cluster in local.clusters : cluster_name => {
      control_plane = {
        k8s_api         = bigip_ltm_virtual_server.virtual_servers["${cluster_name}.control-plane.k8s-api"].name
        rke2_supervisor = bigip_ltm_virtual_server.virtual_servers["${cluster_name}.control-plane.rke2-supervisor"].name
      }
      ingress = {
        for vip_name, vip in cluster.ingress_vips :
        vip_name => bigip_ltm_virtual_server.virtual_servers["${cluster_name}.${vip_name}.ingress"].name
      }
    }
  }
}

output "pools" {
  description = "Pools created for every cluster service."
  value = {
    for key, resource in bigip_ltm_pool.pools :
    key => resource.name
  }
}

output "gtm_wideips" {
  description = "Configured GTM wide IPs by application."
  value = {
    for app_name, app in local.gtm_applications :
    app_name => app.fqdn
  }
}
