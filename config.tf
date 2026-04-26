locals {
  cluster_file_paths = fileset(path.module, "${var.cluster_config_path}/*.yaml")

  cluster_file_data = [
    for cluster_file in local.cluster_file_paths :
    yamldecode(file("${path.module}/${cluster_file}"))
  ]

  clusters = {
    for cluster in local.cluster_file_data :
    cluster.name => {
      control_plane = cluster.control_plane
      ingress_vips  = cluster.ingress_vips
      gtm_server    = try(cluster.gtm_server, null)
    }
  }

  gtm_applications = yamldecode(file("${path.module}/${var.gtm_applications_file}"))
}
