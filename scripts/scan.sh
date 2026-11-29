#!/bin/sh
# Scan the API image with Trivy the same way CI does (fixable HIGH/CRITICAL fail the build).
# Usage: sh scripts/scan.sh [image]   (add WHERE=1 to print the file path of each finding)
IMAGE=${1:-helpdesk-api:local}
TRIVY="docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.57.1"
if [ -n "$WHERE" ]; then
  $TRIVY image -q --severity HIGH,CRITICAL --ignore-unfixed -f json "$IMAGE" | python3 -c '
import json, sys
for r in json.load(sys.stdin).get("Results", []):
    for v in r.get("Vulnerabilities") or []:
        print(v["PkgName"], v["InstalledVersion"], v.get("PkgPath") or r.get("Target"))'
  exit 0
fi
$TRIVY image -q --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 "$IMAGE"
code=$?
echo "trivy exit code: $code"
exit $code
