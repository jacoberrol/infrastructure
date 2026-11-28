# Registrar transfer lock and auto-renew on the domains registered in this
# account. This resource adopts an existing registration: "creating" it only
# updates the fields below, and destroying it only drops it from state.

resource "aws_route53domains_registered_domain" "this" {
  provider = aws.adopted
  for_each = toset(["oliverj.io", "oliverj.network"])

  domain_name   = each.key
  transfer_lock = true
  auto_renew    = true
}
