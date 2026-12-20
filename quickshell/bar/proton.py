#!/usr/bin/env python3
"""Proton counters for the bar. Prints one JSON line.

  proton.py mail       -> {"mail": <unread in INBOX>}     via Proton Mail Bridge (IMAP, localhost)
  proton.py calendar   -> {"events": <remaining events this week>}  via a Proton Calendar share link (ICS)

On any failure prints {"error": "..."} instead, so the bar can keep its last value.

Secrets are read from the GNOME keyring (never stored in files). Store them once with:
  secret-tool store --label="Proton bar: Bridge username" service proton-bar key bridge-user
  secret-tool store --label="Proton bar: Bridge password" service proton-bar key bridge-password
  secret-tool store --label="Proton bar: Calendar link 1" service proton-bar key calendar-ics-1
  secret-tool store --label="Proton bar: Calendar link 2" service proton-bar key calendar-ics-2   (one per calendar)
"""
import datetime as dt
import email
import email.header
import email.utils
import imaplib
import json
import ssl
import subprocess
import sys
import urllib.request

BRIDGE_HOST, BRIDGE_IMAP_PORT = "127.0.0.1", 1143


def secret(key):
    r = subprocess.run(
        ["secret-tool", "lookup", "service", "proton-bar", "key", key],
        capture_output=True, text=True, timeout=10,
    )
    value = r.stdout.strip()
    if r.returncode != 0 or not value:
        raise RuntimeError(f"missing keyring secret '{key}'")
    return value


def _imap_login():
    # Bridge only listens on localhost and uses a self-signed certificate
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE

    imap = imaplib.IMAP4(BRIDGE_HOST, BRIDGE_IMAP_PORT, timeout=15)
    imap.starttls(ssl_context=ctx)
    imap.login(secret("bridge-user"), secret("bridge-password"))
    return imap


def _header(value):
    return str(email.header.make_header(email.header.decode_header(value or ""))).strip()


def unread_mail(limit=10):
    """Unread count in INBOX + the newest `limit` unread messages (sender, subject, date).
    The mailbox is opened read-only and headers are fetched with PEEK: nothing gets marked read."""
    imap = _imap_login()
    try:
        status, _ = imap.select("INBOX", readonly=True)
        if status != "OK":
            raise RuntimeError("cannot open INBOX")
        status, data = imap.uid("SEARCH", None, "UNSEEN")
        if status != "OK":
            raise RuntimeError("IMAP SEARCH failed")
        uids = data[0].split()

        items = []
        newest = uids[-limit:][::-1]  # highest UIDs are the most recent
        if newest:
            status, data = imap.uid("FETCH", b",".join(newest),
                                    "(BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)])")
            for part in data:
                if not isinstance(part, tuple):
                    continue
                msg = email.message_from_bytes(part[1])
                name, addr = email.utils.parseaddr(_header(msg.get("From")))
                try:
                    when = email.utils.parsedate_to_datetime(msg.get("Date")).astimezone()
                except Exception:
                    when = None
                items.append({
                    "from": name or addr,
                    "subject": _header(msg.get("Subject")) or "(no subject)",
                    "when": when.strftime("%a %d %b %H:%M") if when else "",
                    "_sort": when.timestamp() if when else 0,
                })
        items.sort(key=lambda i: i.pop("_sort"), reverse=True)
        return len(uids), items
    finally:
        try:
            imap.logout()
        except Exception:
            pass


def calendar_links():
    """All stored calendar links: calendar-ics-1, calendar-ics-2, … (stops at the first gap).
    A single plain 'calendar-ics' entry is also accepted."""
    links = []
    for key in ["calendar-ics"] + [f"calendar-ics-{i}" for i in range(1, 10)]:
        try:
            links.append(secret(key))
        except RuntimeError:
            if key != "calendar-ics":
                break
    if not links:
        raise RuntimeError("missing keyring secret 'calendar-ics-1'")
    return links


def _local(value):
    """iCal date or datetime -> timezone-aware local datetime (all-day = midnight)."""
    if isinstance(value, dt.datetime):
        return value.astimezone()  # naive datetimes are taken as local time
    return dt.datetime.combine(value, dt.time.min).astimezone()


def events_this_week(limit=10):
    """Number of events this week (Mon–Sun) that haven't finished yet, across all calendars,
    + the first `limit` of them."""
    import icalendar              # pacman: python-icalendar
    import recurring_ical_events   # pacman: python-recurring-ical-events

    today = dt.date.today()
    start = today - dt.timedelta(days=today.weekday())
    end = start + dt.timedelta(days=7)
    now = dt.datetime.now().astimezone()

    # An event present in several calendars (e.g. an invite) has the same UID and
    # start time, so it is only counted once.
    events = {}
    links = calendar_links()
    failures = []
    for url in links:
        try:
            with urllib.request.urlopen(url, timeout=20) as resp:
                cal = icalendar.Calendar.from_ical(resp.read())
        except Exception as e:
            failures.append(e)
            continue
        # .between() expands recurring events into their individual occurrences
        for ev in recurring_ical_events.of(cal).between(start, end):
            raw_start = ev.get("DTSTART").dt
            key = (str(ev.get("UID")), str(raw_start))
            if key in events:
                continue
            ev_start = _local(raw_start)
            if ev.get("DTEND") is not None:
                ev_end = _local(ev.get("DTEND").dt)
            elif ev.get("DURATION") is not None:
                ev_end = ev_start + ev.get("DURATION").dt
            else:
                ev_end = ev_start
            all_day = not isinstance(raw_start, dt.datetime)
            events[key] = {
                "title": str(ev.get("SUMMARY") or "(busy)"),
                "when": ev_start.strftime("%a %d %b") + ("  all day" if all_day else ev_start.strftime(" %H:%M")),
                "_start": ev_start,
                "_end": ev_end,
            }

    if failures and len(failures) == len(links):
        raise RuntimeError(f"all calendar links failed: {failures[0]}")

    # Only events that haven't finished yet (ongoing ones still count)
    def not_passed(e):
        return e["_end"] > now or (e["_end"] == e["_start"] and e["_start"] >= now)

    upcoming = sorted((e for e in events.values() if not_passed(e)), key=lambda e: e["_start"])
    items = [{"title": e["title"], "when": e["when"]} for e in upcoming[:limit]]
    return len(upcoming), items


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if what == "mail":
            count, items = unread_mail()
            print(json.dumps({"mail": count, "items": items}))
        elif what == "calendar":
            count, items = events_this_week()
            print(json.dumps({"events": count, "items": items}))
        else:
            print(json.dumps({"error": "usage: proton.py mail|calendar"}))
    except Exception as e:  # the bar only needs to know it failed
        print(json.dumps({"error": f"{type(e).__name__}: {e}"}))


if __name__ == "__main__":
    main()
