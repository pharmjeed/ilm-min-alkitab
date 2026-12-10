#!/usr/bin/env bash
# Prints the UDID of the simulator to test on.
#   ci/sim.sh iphone      newest iOS, a regular iPhone
#   ci/sim.sh ipad        an iPad Pro 11 on iOS 18 (else the newest iOS)
#   ci/sim.sh ipad17      an iPad on iOS 17 (the owner's iPad runs 17) — the runtime is downloaded when missing
set -euo pipefail
kind=${1:-iphone}
pick () {
  xcrun simctl list devices available -j | KIND=$kind python3 -c '
import json,os,sys
d=json.load(sys.stdin)["devices"]
k=os.environ["KIND"]
def ok(x):
    n=x["name"]
    if k=="ipad": return n.startswith("iPad Pro 11") 
    return n.startswith("iPhone") and "Pro Max" not in n and "Plus" not in n
c=[x for r,v in sorted(d.items()) if "iOS" in r for x in v if ok(x)]
# the iPad of iOS 26 on the runner refuses to open any app: the second iPad runs iOS 18 when present
if k=="ipad": c=[x for r,v in sorted(d.items()) if "iOS-18" in r for x in v if ok(x)] or c
if not c and k=="ipad": c=[x for r,v in sorted(d.items()) if "iOS" in r for x in v if x["name"].startswith("iPad")]
print(c[-1]["udid"] if c else "")'
}
if [ "$kind" != "ipad17" ]; then pick; exit 0; fi

runtime17 () {
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
r=[x for x in json.load(sys.stdin)["runtimes"] if x.get("platform","iOS")=="iOS" and x["version"].startswith("17.") and x.get("isAvailable")]
r.sort(key=lambda x:[int(p) for p in x["version"].split(".")])
print(r[-1]["identifier"] if r else "")'
}
rt=$(runtime17)
if [ -z "$rt" ]; then
  echo "iOS 17 runtime missing: downloading" >&2
  for v in 17.5 17.4 17.2; do
    xcodebuild -downloadPlatform iOS -buildVersion "$v" >&2 && break || true
    xcodes runtimes install "iOS $v" >&2 && break || true
  done
  rt=$(runtime17)
fi
[ -n "$rt" ] || { echo "no iOS 17 runtime could be installed" >&2; exit 1; }
for t in "iPad (9th generation)" "iPad (10th generation)" "iPad Air (5th generation)" "iPad Pro (11-inch) (4th generation)"; do
  dt=$(xcrun simctl list devicetypes -j | T="$t" python3 -c 'import json,os,sys; print(next((x["identifier"] for x in json.load(sys.stdin)["devicetypes"] if x["name"]==os.environ["T"]),""))')
  [ -z "$dt" ] && continue
  if udid=$(xcrun simctl create "iPad iOS 17" "$dt" "$rt" 2>/dev/null); then echo "$udid"; exit 0; fi
done
echo "no iPad device type runs on $rt" >&2
exit 1
