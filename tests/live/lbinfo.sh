#!/bin/bash
# Read-only: prints project, branch and endpoint settings of the test project as JSON.
for r in "get-project projects/lbp-skill-test" "get-branch projects/lbp-skill-test/branches/production" "get-endpoint projects/lbp-skill-test/branches/production/endpoints/primary"; do
  echo "### databricks postgres $r"; databricks postgres $r -p "$DBX_PROFILE" -o json | python3 -I -c "
import sys,json
d=json.load(sys.stdin); d.pop('spec',None)
s=d.get('status',{}); s.pop('hosts',None); print(json.dumps(d,indent=1))"; done
echo "### read replicas / other endpoints"; databricks postgres list-endpoints projects/lbp-skill-test/branches/production -p "$DBX_PROFILE" -o json | python3 -I -c "import sys,json; print([ (e['name'].split('/')[-1], e['status'].get('endpoint_type')) for e in json.load(sys.stdin)])"
