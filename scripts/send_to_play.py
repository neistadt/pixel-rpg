#!/usr/bin/env python3
"""Sends a build's bundle to Google Play's internal testing, where the testers' phones update from (.github/workflows/play.yml).

scripts/send_to_play.py faethorne-build-1460.aab 1460 new-app.json

PLAY_SERVICE_ACCOUNT holds the JSON key of the Google service account that may do so. The notes are those of every build since the
one that is there now.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

from whats_new import for_players

PACKAGE = "com.indigosquall.faethorne"
TRACK = "internal"
GOOGLE = os.environ.get("PLAY_API", "https://androidpublisher.googleapis.com")
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
MOST_NOTES = 500
MORE = "And more: tap WHAT'S NEW on the title screen."


class Refused(Exception):
    pass


def ask(method, url, body=None, kind="application/json", token=None):
    headers = {"Content-Type": kind} | ({"Authorization": f"Bearer {token}"} if token else {})
    if method != "GET" and body is None:
        body = b""
    try:
        with urllib.request.urlopen(urllib.request.Request(url, body, headers, method=method), timeout=300) as answer:
            return json.loads(answer.read() or b"{}")
    except urllib.error.HTTPError as error:
        raise Refused(f"{error.code} {error.read().decode(errors='replace')[:600]}") from None


def sign_in(account):
    def part(data):
        return base64.urlsafe_b64encode(data).rstrip(b"=")
    now = int(time.time())
    claim = part(b'{"alg":"RS256","typ":"JWT"}') + b"." + part(json.dumps(
        {"iss": account["client_email"], "scope": SCOPE, "aud": account["token_uri"], "iat": now, "exp": now + 1800}).encode())
    with tempfile.NamedTemporaryFile() as key:  # Only readable by this user.
        key.write(account["private_key"].encode())
        key.flush()
        signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key.name], input=claim, capture_output=True, check=True).stdout
    form = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": (claim + b"." + part(signed)).decode()})
    return ask("POST", account["token_uri"], form.encode(), "application/x-www-form-urlencoded")["access_token"]


def notes_since(manifest, there, build):
    """What changed for players after build [there] up to [build], newest first, as far as Google's limit allows."""
    told = [for_players(change) for note in manifest.get("notes", []) if there < note["build"] <= build for change in note["changes"]]
    lines = ["- " + text for text in told if text]
    if len("\n".join(lines)) <= MOST_NOTES:
        return "\n".join(lines)
    while len("\n".join([*lines, MORE])) > MOST_NOTES:
        lines.pop()
    return "\n".join([*lines, MORE])


def remember(build):
    """For play.yml, which publishes it: what the testers have now."""
    with open("on-play.json", "w") as file:
        json.dump({"build": build}, file)


def send(token, bundle, build, manifest, status):
    app = f"{GOOGLE}/androidpublisher/v3/applications/{PACKAGE}/edits"
    edit = f"{app}/{ask('POST', app, b'{}', token=token)['id']}"
    releases = ask("GET", f"{edit}/tracks/{TRACK}", token=token).get("releases", [])
    there = max((int(code) for r in releases if r.get("status") == "completed" for code in r.get("versionCodes", [])), default=0)
    if there >= build:
        remember(there)
        print(f"Nothing sent: build {there} is on Google Play already, and a phone never goes back to {build}.")
        sys.exit()
    have = [b["versionCode"] for b in ask("GET", f"{edit}/bundles", token=token).get("bundles", [])]
    if build not in have:
        upload = edit.replace(GOOGLE, GOOGLE + "/upload") + "/bundles?uploadType=media"
        with open(bundle, "rb") as file:
            sent = ask("POST", upload, file.read(), "application/octet-stream", token)["versionCode"]
        if sent != build:
            sys.exit(f"{bundle} is build {sent}, not {build}.")
    release = {"name": f"Build {build}", "versionCodes": [str(build)], "status": status}
    notes = notes_since(manifest, there, build)
    if notes:
        release["releaseNotes"] = [{"language": "en-US", "text": notes}]
    # A draft stands beside what the testers have, which has to be named to stay.
    beside = [r for r in releases if r.get("status") == "completed"] if status == "draft" else []
    ask("PUT", f"{edit}/tracks/{TRACK}", json.dumps({"track": TRACK, "releases": [release, *beside]}).encode(), token=token)
    ask("POST", f"{edit}:commit", token=token)
    remember(build if status == "completed" else there)
    return notes


def main():
    bundle, build, manifest = sys.argv[1], int(sys.argv[2]), json.load(open(sys.argv[3]))
    token = sign_in(json.loads(os.environ["PLAY_SERVICE_ACCOUNT"]))
    try:
        try:
            notes = send(token, bundle, build, manifest, "completed")
            print(f"Build {build} is on its way to the testers.\n{notes}")
        except Refused as error:
            # Until the app's setup in the Play Console is complete, Google takes only drafts from here.
            if "draft app" not in str(error):
                raise
            notes = send(token, bundle, build, manifest, "draft")
            print(f"Build {build} waits as a draft: publish it in the Play Console under Internal testing, because the app's setup there isn't complete.\n{notes}")
    except Refused as error:
        sys.exit(f"Google said no: {error}")


if __name__ == "__main__":
    main()
