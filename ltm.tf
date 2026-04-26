locals {
  control_plane_services = flatten([
    for cluster_name, cluster in local.clusters : [
      {
        key                 = "${cluster_name}.control-plane.k8s-api"
        cluster_name        = cluster_name
        vip_role            = "control-plane"
        service_name        = "k8s-api"
        vip_address         = cluster.control_plane.vip_address
        listener_port       = cluster.control_plane.api_port
        nodes               = cluster.control_plane.nodes
        monitor             = coalesce(cluster.control_plane.monitor, var.pool_monitor)
        profiles            = coalesce(cluster.control_plane.profiles, var.virtual_server_profiles)
        load_balancing_mode = coalesce(cluster.control_plane.load_balancing_mode, var.load_balancing_mode)
      },
      {
        key                 = "${cluster_name}.control-plane.rke2-supervisor"
        cluster_name        = cluster_name
        vip_role            = "control-plane"
        service_name        = "rke2-supervisor"
        vip_address         = cluster.control_plane.vip_address
        listener_port       = cluster.control_plane.supervisor_port
        nodes               = cluster.control_plane.nodes
        monitor             = coalesce(cluster.control_plane.monitor, var.pool_monitor)
        profiles            = coalesce(cluster.control_plane.profiles, var.virtual_server_profiles)
        load_balancing_mode = coalesce(cluster.control_plane.load_balancing_mode, var.load_balancing_mode)
      }
    ]
  ])

  ingress_services = flatten([
    for cluster_name, cluster in local.clusters : [
      for vip_name, vip in cluster.ingress_vips : {
        key                 = "${cluster_name}.${vip_name}.ingress"
        cluster_name        = cluster_name
        vip_role            = vip_name
        service_name        = "ingress"
        vip_address         = vip.vip_address
        listener_port       = vip.port
        nodes               = vip.nodes
        monitor             = coalesce(vip.monitor, var.pool_monitor)
        profiles            = coalesce(vip.profiles, var.virtual_server_profiles)
        load_balancing_mode = coalesce(vip.load_balancing_mode, var.load_balancing_mode)
      }
    ]
  ])

  service_definitions = {
    for service in concat(local.control_plane_services, local.ingress_services) :
    service.key => service
  }

  node_definitions = {
    for node in concat(
      flatten([
        for cluster_name, cluster in local.clusters : [
          for node in cluster.control_plane.nodes : {
            key          = "${cluster_name}.control-plane.${node.name}"
            cluster_name = cluster_name
            vip_role     = "control-plane"
            node_name    = node.name
            address      = node.address
          }
        ]
      ]),
      flatten([
        for cluster_name, cluster in local.clusters : [
          for vip_name, vip in cluster.ingress_vips : [
            for node in vip.nodes : {
              key          = "${cluster_name}.${vip_name}.${node.name}"
              cluster_name = cluster_name
              vip_role     = vip_name
              node_name    = node.name
              address      = node.address
            }
          ]
        ]
      ])
    ) : node.key => node
  }

  pool_member_definitions = {
    for member in flatten([
      for service_key, service in local.service_definitions : [
        for node in service.nodes : {
          key         = "${service_key}.${node.name}"
          service_key = service_key
          node_key    = "${service.cluster_name}.${service.vip_role}.${node.name}"
          port        = service.listener_port
        }
      ]
    ]) : member.key => member
  }
}

resource "bigip_ltm_node" "nodes" {
  for_each = local.node_definitions

  name    = "/${var.partition}/${each.value.cluster_name}-${each.value.vip_role}-${each.value.node_name}"
  address = each.value.address
}

resource "bigip_ltm_pool" "pools" {
  for_each = local.service_definitions

  name                = "/${var.partition}/${each.value.cluster_name}-${each.value.vip_role}-${each.value.service_name}-pool"
  load_balancing_mode = each.value.load_balancing_mode
  monitors            = each.value.monitor
  allow_nat           = "yes"
  allow_snat          = "yes"
}

resource "bigip_ltm_pool_attachment" "members" {
  for_each = local.pool_member_definitions

  pool = bigip_ltm_pool.pools[each.value.service_key].name
  node = "${bigip_ltm_node.nodes[each.value.node_key].name}:${each.value.port}"
}

resource "bigip_ltm_virtual_server" "virtual_servers" {
  for_each = local.service_definitions

  name                       = "/${var.partition}/${each.value.cluster_name}-${each.value.vip_role}-${each.value.service_name}-vs"
  destination                = each.value.vip_address
  port                       = each.value.listener_port
  pool                       = bigip_ltm_pool.pools[each.key].name
  profiles                   = each.value.profiles
  source_address_translation = var.source_address_translation
  translate_address          = "enabled"
  translate_port             = "enabled"
  depends_on                 = [bigip_ltm_pool_attachment.members]
}
