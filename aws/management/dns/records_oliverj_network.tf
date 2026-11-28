# Records in the oliverj.network zone.
#
# To add, change or remove a record: edit this map, open a pull request, and
# merge it once the plan check is green. Merging applies the change.
#
# Key format is "<name> <TYPE>". Use "@" for the zone itself and "*" for a
# wildcard, e.g. "@ MX", "chat A", "*.pds A". Names are relative to oliverj.network.
#
# For TXT records longer than 255 characters, split the value into chunks
# joined by \"\".
#
# Not managed here: the zone's own NS and SOA records, and the website's
# records (@ and www A/AAAA plus the certificate validation CNAMEs), which
# belong to the oliverj-site CloudFormation stack.

locals {
  oliverj_network = {
    "_gh-oliverj-io-o TXT"       = { ttl = 300, records = ["9f1643897f"] }
    "github A"                   = { ttl = 300, records = ["99.103.208.5"] }
    "*.github A"                 = { ttl = 300, records = ["99.103.208.5"] }
    "_acme-challenge.github TXT" = { ttl = 300, records = ["7IGWnfNczB_F_OdLKMpyuEi6w7bRRyl_DThGArX8Aew"] }
    "admin.netplay CNAME"        = { ttl = 300, records = ["netplay.exe.xyz"] }
    "relay.netplay CNAME"        = { ttl = 300, records = ["netplay.exe.xyz"] }
    "poke CNAME"                 = { ttl = 300, records = ["poke-proxy.exe.xyz."] }
    "verify.safeload A"          = { ttl = 300, records = ["99.103.208.5"] }
  }
}
