# Records in the oliverj.io zone.
#
# To add, change or remove a record: edit this map, open a pull request, and
# merge it once the plan check is green. Merging applies the change.
#
# Key format is "<name> <TYPE>". Use "@" for the zone itself and "*" for a
# wildcard, e.g. "@ MX", "chat A", "*.pds A". Names are relative to oliverj.io.
#
# For TXT records longer than 255 characters, split the value into chunks
# joined by \"\".
#
# Not managed here: the zone's own NS and SOA records, and the website's
# records (@ and www A/AAAA plus the certificate validation CNAMEs), which
# belong to the oliverj-site CloudFormation stack.

locals {
  oliverj_io = {
    "@ MX" = {
      ttl = 300
      records = [
        "10 mx01.mail.business.icloud.com",
        "20 mx02.mail.business.icloud.com",
      ]
    }
    "@ TXT" = {
      ttl = 60
      records = [
        "v=spf1 include:businessmail.apple ~all",
        "1909945f-b6a5-4e39-b780-a3960966fa42",
        "MS=ms40135094",
        "atlassian-domain-verification=a0Ijx5mHx/NHhda8wYbpKG3WW3HPSLHo5a7UrItOav1SZfbLEoDOlIDPlUmGaqXc",
        "4fa9da4a873ac7a7c70c23c74672e898f60da380abad777af3d39cbc90674078",
        "apple-domain-verification=YjdnWdLrpIqXqfvN",
        "google-site-verification=VmIXhxgzgFeFrGTy_VF-7tyklQKiMD9WywZTSM5Y8uY",
        "zoho-verification=zb08901256.zmverify.zoho.com",
        "stripe-verification=3A49EA7EBA07E6868174F0508D243675799645B2F329CFF2E86C8CEAAF5FB2DF",
      ]
    }
    "_acme-challenge TXT" = { ttl = 300, records = ["YoU2PyMGUn-38yrctYXaQBimX2ALW-5rgBdMxkYtpuM"] }
    "_discord TXT" = {
      ttl = 300
      records = [
        "dh=028c850241b354e98f924f2a637a6c6b9bd15ea2",
        "dh=45e4bc94a8a09e528201fd98a80ff6c7f3efa272",
      ]
    }
    "sig1._domainkey CNAME"                        = { ttl = 300, records = ["sig1.dkim.oliverj.io.at.icloudmailadmin.com"] }
    "_github-challenge-oliverj-io-org TXT"         = { ttl = 300, records = ["8a3d0e88ad"] }
    "auth TXT"                                     = { ttl = 3600, records = ["MS=ms70791309"] }
    "_4221d56c3f36d022ac2ab43c64aae29d.auth CNAME" = { ttl = 300, records = ["_3c23bb4c3d6895bc86b68b494e4478b5.yzdtlljtvc.acm-validations.aws."] }
    "chat A"                                       = { ttl = 300, records = ["99.103.208.5"] }
    "chat AAAA"                                    = { ttl = 300, records = ["2600:1702:67e0:5ea0:215:5dff:feb0:4519"] }
    "_c85b5e3f8d9f99fb06a18661a07ae1b9.chat CNAME" = {
      ttl = 3600
      records = [
        "BF47B2202B1DC37B6E7B025D19E1B8C6.17B1C4AC063B7E8650B7FC443951A050.26664849df98f0d.comodoca.com",
      ]
    }
    "datacircuit A"                                 = { ttl = 300, records = ["99.103.208.5"] }
    "datacircuit AAAA"                              = { ttl = 300, records = ["2600:1702:67e0:5ea0:4f5e:a4db:5c21:2a96"] }
    "node.datacircuit AAAA"                         = { ttl = 300, records = ["2600:1702:67e0:5ea0:4f5e:a4db:5c21:2a96"] }
    "artifacts.dev AAAA"                            = { ttl = 300, records = ["2600:1702:67e0:5ea0:215:5dff:feb0:4518"] }
    "tc.dev AAAA"                                   = { ttl = 300, records = ["2600:1702:67e0:5ea0:215:5dff:feb0:4518"] }
    "_github-pages-challenge-oliverj-io.docs TXT"   = { ttl = 300, records = ["13b5fca29691dfc78744a487ece822"] }
    "_github-pages-challenge-olliejohnson.docs TXT" = { ttl = 300, records = ["930b55d42e8529b859fab0d9f76b72"] }
    "_acme-challenge.home CNAME"                    = { ttl = 300, records = ["_acme-challenge.nqowdh1tygnfvhphf06jxkomzlaiplan.ui.nabu.casa"] }
    "idms CNAME"                                    = { ttl = 300, records = ["us.kinde.com"] }
    "_acme-challenge.idms CNAME"                    = { ttl = 300, records = ["_acme-challenge.1af50f724c960d70aeae982000ddbddd.oliverj.kinde.com"] }
    "key AAAA"                                      = { ttl = 300, records = ["2600:1702:67e0:5ea0:215:5dff:feb0:4513"] }
    "_4f2b844024ca124b764d716671b39292.matrix CNAME" = {
      ttl = 300
      records = [
        "294530BCB9E7A682139A7A2D2F25B271.BEAD5DC15A7F8FFDB0F1411DFB831551.b2a35a4e68accd3.comodoca.com",
      ]
    }
    "media A"                            = { ttl = 300, records = ["99.103.208.5"] }
    "_atproto.olliejohnson TXT"          = { ttl = 300, records = ["did=did:plc:kzmbc5a7f5jt6sgixkzq3fcg"] }
    "clk._domainkey.pay CNAME"           = { ttl = 300, records = ["dkim1.au6sl70gixp4.clerk.services"] }
    "clk2._domainkey.pay CNAME"          = { ttl = 300, records = ["dkim2.au6sl70gixp4.clerk.services"] }
    "accounts.pay CNAME"                 = { ttl = 300, records = ["accounts.clerk.services"] }
    "clerk.pay CNAME"                    = { ttl = 300, records = ["frontend-api.clerk.services"] }
    "clkmail.pay CNAME"                  = { ttl = 300, records = ["mail.au6sl70gixp4.clerk.services"] }
    "clkmail2.pay CNAME"                 = { ttl = 300, records = ["mail2.au6sl70gixp4.clerk.services"] }
    "pdk1._domainkey.clkmail2.pay CNAME" = { ttl = 300, records = ["dkim3.au6sl70gixp4.clerk.services"] }
    "pdk2._domainkey.clkmail2.pay CNAME" = { ttl = 300, records = ["dkim4.au6sl70gixp4.clerk.services"] }
    "pds A"                              = { ttl = 300, records = ["99.103.208.5"] }
    "pds TXT"                            = { ttl = 300, records = ["v=spf1 include:mta1.oliverj.io -all"] }
    "*.pds A"                            = { ttl = 300, records = ["99.103.208.5"] }
    "resend._domainkey.pds TXT" = {
      ttl = 300
      records = [
        "p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC4I7mqt8k5QzvNceYC7dfbprqN5VoVFe5TdNmjEtx0QX06FWWSgN7EAlvgWaOBebqffNQw9OrJbwrRU29iUlQl2+jJIf47df/bU3OL7JUjVtwPdMd9Ir5OhBW6H9kUaxfs2Gx/MdIRLwTDOQj/G6UigQPVIedJaOFpJhUECLCphwIDAQAB",
      ]
    }
    "send.pds MX"  = { ttl = 300, records = ["10 amazonses.com"] }
    "send.pds TXT" = { ttl = 300, records = ["v=spf1 include:amazonses.com ~all"] }
  }
}
