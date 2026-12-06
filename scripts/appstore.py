#!/usr/bin/env python3
"""Checks the App Store listing in App Store Connect and, with --submit, sends a build for App Review.

Uses the same App Store Connect API key as the TestFlight upload. It never writes listing
content (description, screenshots, privacy answers, encryption): it only reports what is missing.
Submit attaches the build to the version and creates the review submission.
"""
import argparse, json, os, sys, time, urllib.error, urllib.parse, urllib.request
import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com"
OUT = []


def say(line=""):
    print(line)
    OUT.append(line)


def token():
    key = os.environ["ASC_KEY_P8"].replace("\r", "")
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


TOKEN = None


def call(method, path, body=None, ok404=False):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode(errors="replace")
        if ok404 and e.code == 404:
            return None
        say(f"API error {e.code} on {method} {path}:")
        try:
            for err in json.loads(text).get("errors", []):
                say(f"  - {err.get('title')}: {err.get('detail')}")
        except Exception:
            say("  " + text[:2000])
        raise SystemExit(1)


def get(path, **params):
    q = ("?" + urllib.parse.urlencode(params)) if params else ""
    return call("GET", path + q)


def main():
    global TOKEN
    ap = argparse.ArgumentParser()
    ap.add_argument("--bundle", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--build", required=True)
    ap.add_argument("--submit", action="store_true")
    a = ap.parse_args()
    TOKEN = token()
    missing = []

    apps = get("/v1/apps", **{"filter[bundleId]": a.bundle})["data"]
    if not apps:
        say(f"No app with bundle id {a.bundle} in App Store Connect."); return 1
    app = apps[0]; app_id = app["id"]
    say(f"## {app['attributes']['name']} ({a.bundle}), app id {app_id}")

    # Build
    builds = get("/v1/builds", **{"filter[app]": app_id, "filter[version]": a.build, "filter[preReleaseVersion.version]": a.version})["data"]
    if not builds:
        say(f"Build {a.version} ({a.build}) not found."); return 1
    build = builds[0]; ba = build["attributes"]
    say(f"Build {a.version} ({a.build}): processing {ba.get('processingState')}, expired {ba.get('expired')}, "
        f"uses non-exempt encryption: {ba.get('usesNonExemptEncryption')}")
    if ba.get("processingState") != "VALID":
        missing.append("Build is not done processing.")
    if ba.get("usesNonExemptEncryption") is None:
        missing.append("Export compliance (encryption question) is not answered for this build.")

    # Versions
    versions = get(f"/v1/apps/{app_id}/appStoreVersions", **{"filter[platform]": "IOS", "limit": 50})["data"]
    for v in versions:
        say(f"Version {v['attributes']['versionString']}: {v['attributes']['appStoreState']}")
    editable_states = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    version = next((v for v in versions if v["attributes"]["appStoreState"] in editable_states), None)
    if version and version["attributes"]["versionString"] != a.version:
        if a.submit:
            version = call("PATCH", f"/v1/appStoreVersions/{version['id']}",
                           {"data": {"type": "appStoreVersions", "id": version["id"], "attributes": {"versionString": a.version}}})["data"]
            say(f"Renamed the open version to {a.version}.")
        else:
            say(f"The open version is {version['attributes']['versionString']}; submit would rename it to {a.version}.")
    if not version:
        if a.submit:
            version = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
                "attributes": {"platform": "IOS", "versionString": a.version},
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
            say(f"Created version {a.version}.")
        else:
            say(f"No open version; submit would create {a.version}.")
    first_release = not any(v["attributes"]["appStoreState"] in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION") for v in versions)

    if version:
        vid = version["id"]; va = version["attributes"]
        if not va.get("copyright"):
            missing.append("Copyright (version page).")
        locs = get(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]
        if not locs:
            missing.append("No version localization (description, keywords, support URL, screenshots).")
        for loc in locs:
            la = loc["attributes"]; lang = la["locale"]
            for field, label in [("description", "Description"), ("keywords", "Keywords"), ("supportUrl", "Support URL")]:
                if not la.get(field):
                    missing.append(f"{label} ({lang}).")
            if not first_release and not la.get("whatsNew"):
                missing.append(f"What's New text ({lang}).")
            sets = get(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
            counts = {}
            for s in sets:
                shots = get(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"]
                counts[s["attributes"]["screenshotDisplayType"]] = len(shots)
            say(f"Screenshots ({lang}): {counts or 'none'}")
            if not any(n > 0 and t.startswith("APP_IPHONE") for t, n in counts.items()):
                missing.append(f"iPhone screenshots ({lang}): 6.9-inch or 6.5-inch, at least one.")
        detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", ok404=True)
        d = (detail or {}).get("data") or {}
        da = d.get("attributes") or {}
        if not all(da.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")):
            missing.append("App Review contact (first and last name, phone, email) on the version page.")

    # App info: name, privacy policy URL, category, age rating
    infos = get(f"/v1/apps/{app_id}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0] if infos else None)
    if info:
        ilocs = get(f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]
        for il in ilocs:
            ia = il["attributes"]
            say(f"App info ({ia['locale']}): name '{ia.get('name')}', subtitle '{ia.get('subtitle')}', privacy policy {ia.get('privacyPolicyUrl')}")
            if not ia.get("privacyPolicyUrl"):
                missing.append(f"Privacy Policy URL ({ia['locale']}), App Information page.")
        cat = call("GET", f"/v1/appInfos/{info['id']}/primaryCategory", ok404=True)
        if not (cat or {}).get("data"):
            missing.append("Primary category, App Information page.")
        age = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration", ok404=True)
        aa = ((age or {}).get("data") or {}).get("attributes") or {}
        if not aa or any(v is None for k, v in aa.items() if k in ("violenceCartoonOrFantasy", "gamblingSimulated", "unrestrictedWebAccess")):
            missing.append("Age rating questionnaire, App Information page.")

    # Price
    sched = call("GET", f"/v1/apps/{app_id}/appPriceSchedule/manualPrices", ok404=True)
    if not (sched or {}).get("data"):
        missing.append("Price (Pricing and Availability page; Free is fine).")
    say("App Privacy (data collection answers) can't be read through the API; App Store Connect refuses the submission if they are missing.")

    say("")
    if missing:
        say("### Still needed in App Store Connect")
        for m in missing:
            say(f"- {m}")
    else:
        say("Everything the API can check is filled in.")

    if a.submit:
        if missing:
            say("Not submitted: fill in the items above first."); return 2
        call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": build["id"]}})
        say(f"Attached build {a.build} to version {a.version}.")
        subs = get("/v1/reviewSubmissions", **{"filter[app]": app_id, "filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW"})["data"]
        sub = subs[0] if subs else call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
            "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
        items = get(f"/v1/reviewSubmissions/{sub['id']}/items")["data"]
        if not items:
            call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        say(f"Submitted {a.version} ({a.build}) for App Review.")
    return 0


if __name__ == "__main__":
    code = 1
    try:
        code = main()
    finally:
        summary = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary:
            with open(summary, "a") as f:
                f.write("\n".join(OUT) + "\n")
    sys.exit(code)
