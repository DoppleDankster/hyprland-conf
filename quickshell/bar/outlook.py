#!/usr/bin/env python3
"""Outlook (on-prem Exchange, EWS + NTLM) counters for the bar. Prints one JSON line.

  outlook.py mail       -> {"mail": <unread in Inbox>, "items": [{from, subject, when}, …]}
  outlook.py calendar   -> {"events": <events this week not over yet>, "items": [{title, when}, …]}
  outlook.py open mail|calendar   open Evolution (CLIENT=evolution in outlook.conf) or Outlook on the web in Brave

On any failure prints {"error": "..."} instead, so the bar can keep its last value.

Settings: outlook.conf next to this script (see outlook.conf.example, git-ignored).
Credentials: GNOME keyring, the entry the waddup daemon also uses:
  secret-tool store --label="Outlook EWS" service outlook-ews username 'DOMAIN\\user'

Safety: after a rejected login (HTTP 401) nothing else is sent with the same credentials until they change,
so a wrong password is never retried every minute (that would lock an Active Directory account).
"""
import datetime as dt
import hashlib
import os
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
NS = {"s": "http://schemas.xmlsoap.org/soap/envelope/",
      "t": "http://schemas.microsoft.com/exchange/services/2006/types",
      "m": "http://schemas.microsoft.com/exchange/services/2006/messages"}
ENVELOPE = """<?xml version="1.0" encoding="utf-8"?>
<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
               xmlns:t="http://schemas.microsoft.com/exchange/services/2006/types"
               xmlns:m="http://schemas.microsoft.com/exchange/services/2006/messages">
  <soap:Header><t:RequestServerVersion Version="Exchange2013"/></soap:Header>
  <soap:Body>{}</soap:Body>
</soap:Envelope>"""


def config():
    cfg = {"EWS_URL": "", "WEB_URL": "", "KEYRING_SERVICE": "outlook-ews", "CA_FILE": "", "CLIENT": "web"}
    path = HERE / "outlook.conf"
    if path.exists():
        for line in path.read_text().splitlines():
            k, sep, v = line.partition("=")
            if sep and not line.lstrip().startswith("#"):
                cfg[k.strip()] = v.strip().strip("\"'")
    if not cfg["EWS_URL"]:
        raise RuntimeError("EWS_URL missing in quickshell/bar/outlook.conf")
    return cfg


def credentials(service):
    out = subprocess.run(["secret-tool", "search", "--all", "service", service],
                         capture_output=True, text=True, timeout=10)
    user = next((l.split("=", 1)[1].strip() for l in (out.stdout + out.stderr).splitlines()
                 if l.strip().startswith("attribute.username")), "")
    pw = subprocess.run(["secret-tool", "lookup", "service", service],
                        capture_output=True, text=True, timeout=10).stdout.rstrip("\r\n")
    if not user or not pw:
        raise RuntimeError(f"credentials not in keyring (service '{service}')")
    return user, pw


def blocked_file():
    return Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "outlook-bar-login-blocked"


def call(cfg, body):
    import requests
    from requests_ntlm import HttpNtlmAuth

    user, pw = credentials(cfg["KEYRING_SERVICE"])
    fp = hashlib.sha256(f"{user}\0{pw}".encode()).hexdigest()
    flag = blocked_file()
    if flag.exists() and flag.read_text().strip() == fp:
        raise RuntimeError("login rejected earlier; fix the password in the keyring (it is retried once changed)")
    r = requests.post(cfg["EWS_URL"], data=ENVELOPE.format(body).encode(),
                      headers={"Content-Type": "text/xml; charset=utf-8"},
                      auth=HttpNtlmAuth(user, pw), timeout=30,
                      verify=os.path.expanduser(cfg["CA_FILE"]) or True)
    if r.status_code == 401:
        flag.write_text(fp)
        flag.chmod(0o600)
        raise RuntimeError("login rejected (HTTP 401); not retrying until the keyring password changes")
    if flag.exists():
        flag.unlink()
    if r.status_code != 200:
        raise RuntimeError(f"EWS HTTP {r.status_code}")
    root = ET.fromstring(r.content)
    msg = root.find(".//*[@ResponseClass]")
    if msg is not None and msg.get("ResponseClass") == "Error":
        raise RuntimeError(msg.findtext("m:MessageText", "EWS error", NS))
    return root


def parse_time(value):
    return dt.datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone()


def unread_mail(cfg, limit=10):
    root = call(cfg, """<m:GetFolder>
      <m:FolderShape><t:BaseShape>Default</t:BaseShape></m:FolderShape>
      <m:FolderIds><t:DistinguishedFolderId Id="inbox"/></m:FolderIds>
    </m:GetFolder>""")
    count = int(root.findtext(".//t:UnreadCount", "0", NS))
    items = []
    if count:
        root = call(cfg, f"""<m:FindItem Traversal="Shallow">
      <m:ItemShape>
        <t:BaseShape>IdOnly</t:BaseShape>
        <t:AdditionalProperties>
          <t:FieldURI FieldURI="item:Subject"/>
          <t:FieldURI FieldURI="message:From"/>
          <t:FieldURI FieldURI="item:DateTimeReceived"/>
        </t:AdditionalProperties>
      </m:ItemShape>
      <m:IndexedPageItemView MaxEntriesReturned="{limit}" Offset="0" BasePoint="Beginning"/>
      <m:Restriction>
        <t:IsEqualTo>
          <t:FieldURI FieldURI="message:IsRead"/>
          <t:FieldURIOrConstant><t:Constant Value="false"/></t:FieldURIOrConstant>
        </t:IsEqualTo>
      </m:Restriction>
      <m:SortOrder><t:FieldOrder Order="Descending"><t:FieldURI FieldURI="item:DateTimeReceived"/></t:FieldOrder></m:SortOrder>
      <m:ParentFolderIds><t:DistinguishedFolderId Id="inbox"/></m:ParentFolderIds>
    </m:FindItem>""")
        for it in root.iterfind(".//t:Message", NS):
            sender = it.find("t:From/t:Mailbox", NS)
            name = (sender.findtext("t:Name", "", NS) or sender.findtext("t:EmailAddress", "", NS)) if sender is not None else "?"
            received = it.findtext("t:DateTimeReceived", "", NS)
            items.append({
                "from": name,
                "subject": (it.findtext("t:Subject", "", NS) or "").strip() or "(no subject)",
                "when": parse_time(received).strftime("%a %d %b %H:%M") if received else "",
            })
    return count, items


def events_this_week(cfg, limit=10):
    """Events this week (Mon–Sun) that haven't finished yet, + the first `limit`."""
    today = dt.date.today()
    start = dt.datetime.combine(today - dt.timedelta(days=today.weekday()), dt.time.min).astimezone()
    end = start + dt.timedelta(days=7)
    now = dt.datetime.now().astimezone()
    iso = lambda d: d.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    root = call(cfg, f"""<m:FindItem Traversal="Shallow">
      <m:ItemShape>
        <t:BaseShape>IdOnly</t:BaseShape>
        <t:AdditionalProperties>
          <t:FieldURI FieldURI="item:Subject"/>
          <t:FieldURI FieldURI="calendar:Start"/>
          <t:FieldURI FieldURI="calendar:End"/>
          <t:FieldURI FieldURI="calendar:IsAllDayEvent"/>
          <t:FieldURI FieldURI="calendar:IsCancelled"/>
        </t:AdditionalProperties>
      </m:ItemShape>
      <m:CalendarView StartDate="{iso(start)}" EndDate="{iso(end)}"/>
      <m:ParentFolderIds><t:DistinguishedFolderId Id="calendar"/></m:ParentFolderIds>
    </m:FindItem>""")
    events = []
    for it in root.iterfind(".//t:CalendarItem", NS):
        if it.findtext("t:IsCancelled", "false", NS) == "true":
            continue
        s, e = parse_time(it.findtext("t:Start", "", NS)), parse_time(it.findtext("t:End", "", NS))
        if e <= now and not (e == s and s >= now):
            continue
        all_day = it.findtext("t:IsAllDayEvent", "false", NS) == "true"
        events.append((s, {"title": (it.findtext("t:Subject", "", NS) or "").strip() or "(no title)",
                           "when": s.strftime("%a %d %b") + ("  all day" if all_day else s.strftime(" %H:%M"))}))
    events.sort(key=lambda x: x[0])
    return len(events), [e[1] for e in events[:limit]]


def open_web(cfg, page):
    if cfg["CLIENT"] == "evolution":
        subprocess.Popen(["evolution", "-c", "calendar" if page == "calendar" else "mail"], start_new_session=True)
        return
    url = cfg["WEB_URL"] or cfg["EWS_URL"].split("/EWS/")[0] + "/owa/"
    if page == "calendar":
        url = url.rstrip("/") + "/#path=/calendar"
    subprocess.Popen(["brave-browser", url], start_new_session=True)


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        cfg = config()
        if what == "mail":
            count, items = unread_mail(cfg)
            print(__import__("json").dumps({"mail": count, "items": items}))
        elif what == "calendar":
            count, items = events_this_week(cfg)
            print(__import__("json").dumps({"events": count, "items": items}))
        elif what == "open":
            open_web(cfg, sys.argv[2] if len(sys.argv) > 2 else "mail")
        else:
            print('{"error": "usage: outlook.py mail|calendar|open mail|calendar"}')
    except Exception as e:  # the bar only needs to know it failed
        print(__import__("json").dumps({"error": f"{type(e).__name__}: {e}"}))


if __name__ == "__main__":
    main()
