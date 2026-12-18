locals {
  crds_urls = [
    "https://cdn.jsdelivr.net/gh/kubernetes-sigs/aws-load-balancer-controller@${var.image_tag}/helm/aws-load-balancer-controller/crds/crds.yaml",
    "https://cdn.jsdelivr.net/gh/kubernetes-sigs/aws-load-balancer-controller@${var.image_tag}/helm/aws-load-balancer-controller/crds/gateway-crds.yaml",
  ]

  crd_manifests = merge([for _, doc in data.kubectl_file_documents.crds : doc.manifests]...)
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

data "kubectl_file_documents" "crds" {
  for_each = toset(local.crds_urls)
  content  = data.http.crds[each.value].response_body
}

resource "kubectl_manifest" "crds" {
  for_each = local.crd_manifests

  yaml_body = each.value

  force_new         = false
  server_side_apply = true
  force_conflicts   = true
  apply_only        = true
}

# Retain removed blocks until all consumer workspaces have applied this release
# so brownfield upgrades from v2.0.x and 2.1.0-rc.1 detach legacy URL-keyed state
# without destroying live ALB Controller CRDs.
removed {
  from = module.crds.kubectl_manifest.crd

  lifecycle {
    destroy = false
  }
}

removed {
  from = module.crds.null_resource.status_check

  lifecycle {
    destroy = false
  }
}

removed {
  from = kubectl_manifest.crd

  lifecycle {
    destroy = false
  }
}
