# One-time adoption of the records that already existed when this stack was
# created. Safe to delete once the first apply has run. New records do not
# need an entry here.
import {
  for_each = local.records

  to = aws_route53_record.this[each.key]
  id = "${each.value.zone_id}_${each.value.fqdn}_${each.value.type}"
}
