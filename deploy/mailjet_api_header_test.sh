#!/bin/sh
# Sends two test emails through Mailjet's Send API v3.1 (not the SMTP relay) to see whether Mailjet
# adds its own List-Unsubscribe header there too: A carries none, B carries the site's own.
# Compare the List-Unsubscribe lines of the two received emails ("Show original" in Gmail).
# From a dev machine:
#   ssh -i "$SSH_KEY" "$HOST" "sh -s -- you@example.com" < deploy/mailjet_api_header_test.sh
set -eu
TO="${1:?Give the address to send the two test emails to}"
cd /opt/reliefdb 2>/dev/null || cd "$(dirname "$0")/.."
set -a; . ./.env.production; set +a
TO="$TO" python3 - <<'PY'
import base64, datetime, json, os, urllib.request

stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%H:%M UTC")

def message(subject, text, headers=None):
    m = {"From": {"Email": os.environ.get("MAIL_FROM") or "noreply@reliefdb.org", "Name": "Disaster Relief Database"},
         "To": [{"Email": os.environ["TO"]}], "Subject": subject, "TextPart": text, "CustomID": "reliefdb-apitest"}
    if headers:
        m["Headers"] = headers
    return m

body = {"Messages": [
    message(f"reliefdb.org API test A (no unsubscribe header) {stamp}",
            "Test A through the Send API v3.1 with no List-Unsubscribe header. Does Mailjet add its own?"),
    message(f"reliefdb.org API test B (our unsubscribe header) {stamp}",
            "Test B through the Send API v3.1 with the site's own List-Unsubscribe header. Does Mailjet keep it?",
            {"List-Unsubscribe": "<https://reliefdb.org/email/unsubscribe/api-header-test?kind=announcements>",
             "List-Unsubscribe-Post": "List-Unsubscribe=One-Click"}),
]}
auth = base64.b64encode(f"{os.environ['SMTP_USERNAME']}:{os.environ['SMTP_PASSWORD']}".encode()).decode()
request = urllib.request.Request("https://api.mailjet.com/v3.1/send", data=json.dumps(body).encode(), method="POST",
                                 headers={"Content-Type": "application/json", "Authorization": f"Basic {auth}"})
try:
    with urllib.request.urlopen(request, timeout=30) as response:
        print("HTTP", response.status)
        for m in json.load(response).get("Messages", []):
            print(m.get("Status"), m.get("Errors") or "")
except urllib.error.HTTPError as error:
    print("HTTP", error.code, error.read().decode()[:500])
PY
