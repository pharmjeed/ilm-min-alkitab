#!/usr/bin/env python3
"""TestFlight crash reports of «علم من الكتاب» from the last N hours (App Store Connect API).

Writes a short Markdown report (one section per report: when, build, device, the comment, the crashed thread's top
frames) to the path given, and exits 1 when there is at least one report — the workflow then opens an issue.
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (the .p8 file). Args: <hours> <report.md>
"""
import datetime as dt
import json
import os
import re
import sys
import time
import urllib.request

import jwt

BUNDLE = "com.pharmjeed.ilmminalkitab"
hours, out = int(sys.argv[1]), sys.argv[2]
token = jwt.encode(
    {"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
    open(os.environ["ASC_KEY_PATH"]).read(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def get(path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": "Bearer " + token})
    return json.load(urllib.request.urlopen(req))


app = next(a for a in get(f"/v1/apps?filter[bundleId]={BUNDLE}")["data"])
since = dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=hours)
rows = []
for x in get(f"/v1/apps/{app['id']}/betaFeedbackCrashSubmissions?limit=50&sort=-createdDate")["data"]:
    at = x["attributes"]
    when = dt.datetime.fromisoformat(at["createdDate"].replace("Z", "+00:00"))
    if when < since:
        continue
    build = "?"
    try:
        inc = get(f"/v1/betaFeedbackCrashSubmissions/{x['id']}?include=build").get("included", [])
        build = next((i["attributes"]["version"] for i in inc if i["type"] == "builds"), "?")
    except Exception:
        pass
    log = ""
    try:
        log = get(f"/v1/betaFeedbackCrashSubmissions/{x['id']}/crashLog")["data"]["attributes"].get("logText") or ""
    except Exception:
        pass
    m = re.search(r"Thread \d+ Crashed:\n((?:.*\n){1,25})", log)
    kind = re.search(r"Exception Type:\s*(.*)", log)
    rows.append((when, build, at.get("deviceModel"), at.get("osVersion"), at.get("comment") or "",
                 kind.group(1) if kind else "?", (m.group(1) if m else "").strip()))

with open(out, "w", encoding="utf-8") as f:
    f.write(f"# تقارير توقّف من تست فلايت ({len(rows)}) — آخر {hours} ساعة\n\n")
    for when, build, dev, os_, comment, kind, frames in rows:
        f.write(f"## {when:%Y-%m-%d %H:%M} UTC — النسخة {build} — {dev} (iOS {os_})\n\n")
        f.write(f"- النوع: `{kind}`\n- تعليق المختبِر: {comment or '—'}\n\n```\n{frames}\n```\n\n")
print(f"{len(rows)} crash report(s) in the last {hours} h")
sys.exit(1 if rows else 0)
