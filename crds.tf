locals {
  crds_urls = [
    "https://cdn.jsdelivr.net/gh/kubernetes-sigs/aws-load-balancer-controller@${var.image_tag}/helm/aws-load-balancer-controller/crds/crds.yaml",
    "https://cdn.jsdelivr.net/gh/kubernetes-sigs/aws-load-balancer-controller@${var.image_tag}/helm/aws-load-balancer-controller/crds/gateway-crds.yaml",
  ]
}

data "http" "crds" {
  for_each = toset(local.crds_urls)
  url      = each.value

  lifecycle {
    postcondition {
      condition     = contains([200, 201, 204], self.status_code)
      error_message = "Failed to fetch CRD manifest from ${each.value}: HTTP status ${self.status_code}."
    }
  }
}

resource "kubectl_manifest" "crd" {
  for_each = toset(local.crds_urls)

  yaml_body = data.http.crds[each.value].response_body

  force_new         = false
  server_side_apply = false
  force_conflicts   = false
  apply_only        = false
}

# Retain moved/removed blocks until all consumer workspaces have applied this release
# so brownfield upgrades from v2.0.x never destroy live ALB Controller CRDs.
moved {
  from = module.crds.kubectl_manifest.crd
  to   = kubectl_manifest.crd
}

removed {
  from = module.crds.null_resource.status_check

  lifecycle {
    destroy = false
  }
}
