#!/usr/bin/env python3
"""Convert a BIND zone file into the record map Terraform applies.

Called by Terraform (see main.tf) as an `external` data source:

    zone2json.py <zone-file> <zone-name>

Prints {"records": "<json>"} where the JSON maps "<name> <TYPE>" to
{"ttl": int, "records": [str, ...]}. Any problem in the zone file is a hard
error, so a bad edit fails the plan instead of changing DNS.
"""
import json
import sys

import dns.name
import dns.rdatatype
import dns.zone

# Types whose value ends in a host name. Route 53 stores these without the
# trailing dot, so strip it to keep plans quiet.
TARGET_TYPES = {"CNAME", "MX", "NS", "PTR", "SRV"}
ALLOWED_TYPES = TARGET_TYPES | {"A", "AAAA", "TXT", "CAA"}


def txt_value(rdata):
    # Terraform wants the chunks of a long TXT value joined by "" with no
    # outer quotes.
    return '""'.join(chunk.decode("utf-8") for chunk in rdata.strings)


def main():
    path, zone_name = sys.argv[1], sys.argv[2]
    origin = dns.name.from_text(zone_name)
    # check_origin=False: the file does not need SOA/NS records, which
    # Route 53 manages itself.
    # allow_include=False: a zone file must not pull in other files from the
    # machine running the plan.
    zone = dns.zone.from_file(
        path, origin=origin, relativize=False, check_origin=False, allow_include=False
    )

    records = {}
    for name, rdataset in zone.iterate_rdatasets():
        rtype = dns.rdatatype.to_text(rdataset.rdtype)
        at_apex = name == origin
        if rtype == "SOA" or (rtype == "NS" and at_apex):
            continue
        if rtype not in ALLOWED_TYPES:
            sys.exit(f"{path}: unsupported record type {rtype} at {name}")
        if not name.is_subdomain(origin):
            sys.exit(f"{path}: {name} is outside {zone_name}")

        label = "@" if at_apex else name.relativize(origin).to_text()
        if rtype == "TXT":
            values = [txt_value(rdata) for rdata in rdataset]
        else:
            values = [rdata.to_text() for rdata in rdataset]
            if rtype in TARGET_TYPES:
                values = [value.rstrip(".") for value in values]

        key = f"{label} {rtype}"
        if key in records:
            sys.exit(f"{path}: duplicate record set {key}")
        records[key] = {"ttl": rdataset.ttl, "records": sorted(values)}

    if not records:
        sys.exit(f"{path}: no records found; refusing to empty the zone")

    print(json.dumps({"records": json.dumps(records, sort_keys=True)}))


if __name__ == "__main__":
    main()
