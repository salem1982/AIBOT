#!/usr/bin/env python3
"""
DBS Documents Clearing - Audit Module
Tamper-evident audit trail with SHA-256 checksums for all automation actions.
"""

import os
import sys
import json
import logging
import hashlib
from datetime import datetime

import pytz
from google.oauth2.service_account import Credentials
from googleapiclient.discovery import build

LOG_FORMAT = "%(asctime)s [%(levelname)s] %(name)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("dbs_audit")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = ["https://www.googleapis.com/auth/spreadsheets"]

AUDIT_HEADERS = [
    "Timestamp", "Action", "Module", "Document", "Status",
    "Details", "User", "Checksum",
]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "audit_sheet": os.getenv("DBS_AUDIT_SHEET", "Audit"),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_sheets_service():
    creds = Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)
    return build("sheets", "v4", credentials=creds)


def _checksum(data_str):
    return hashlib.sha256(data_str.encode("utf-8")).hexdigest()[:16]


def log_action(action, module, document="", status="OK", details="", user="system"):
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("audit_sheet", "Audit")

    if not spreadsheet_id:
        logger.warning("spreadsheet_id not configured – audit entry logged locally only.")
        logger.info("AUDIT | %s | %s | %s | %s | %s | %s", action, module, document, status, details, user)
        return

    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    row_data = f"{now}|{action}|{module}|{document}|{status}|{details}|{user}"
    checksum = _checksum(row_data)
    row = [now, action, module, document, status, details, user, checksum]

    service = get_sheets_service()
    _ensure_headers(service, spreadsheet_id, sheet_name)

    service.spreadsheets().values().append(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1",
        valueInputOption="RAW", insertDataOption="INSERT_ROWS",
        body={"values": [row]},
    ).execute()
    logger.info("Audit logged: [%s] %s – %s (%s)", module, action, document, status)


def _ensure_headers(service, spreadsheet_id, sheet_name):
    result = (
        service.spreadsheets().values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:H1")
        .execute()
    )
    if not result.get("values", []):
        service.spreadsheets().values().update(
            spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1",
            valueInputOption="RAW", body={"values": [AUDIT_HEADERS]},
        ).execute()
        logger.info("Audit headers written to '%s'.", sheet_name)


def generate_audit_report(days=30):
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("audit_sheet", "Audit")
    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        return {}

    service = get_sheets_service()
    result = (
        service.spreadsheets().values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:H")
        .execute()
    )
    rows = result.get("values", [])
    if len(rows) <= 1:
        logger.info("No audit entries found.")
        return {}

    data = rows[1:]
    module_counts = {}
    status_counts = {"OK": 0, "ERROR": 0, "WARNING": 0}
    for row in data:
        module = row[2] if len(row) > 2 else "unknown"
        status = row[4] if len(row) > 4 else "OK"
        module_counts[module] = module_counts.get(module, 0) + 1
        if status.upper() in status_counts:
            status_counts[status.upper()] += 1

    report = {
        "total_entries": len(data),
        "by_module": module_counts,
        "by_status": status_counts,
        "generated_at": datetime.now(TIMEZONE).isoformat(),
    }
    logger.info("Audit report: %s", json.dumps(report, indent=2))
    return report


def verify_integrity():
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("audit_sheet", "Audit")
    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        return False

    service = get_sheets_service()
    result = (
        service.spreadsheets().values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:H")
        .execute()
    )
    rows = result.get("values", [])
    if len(rows) <= 1:
        logger.info("No rows to verify.")
        return True

    data = rows[1:]
    tampered = 0
    for i, row in enumerate(data):
        if len(row) < 8:
            continue
        row_data = "|".join(row[:7])
        expected = _checksum(row_data)
        if expected != row[7]:
            logger.warning("Row %d checksum mismatch: expected=%s actual=%s", i + 2, expected, row[7])
            tampered += 1

    if tampered:
        logger.warning("%d row(s) failed integrity check.", tampered)
        return False
    logger.info("All %d audit rows passed integrity check.", len(data))
    return True


def log_publish(document, status="OK", details=""):
    log_action("PUBLISH", "dbs_publish", document, status, details)

def log_social(document, platform, status="OK", details=""):
    log_action(f"SOCIAL_{platform.upper()}", "dbs_social", document, status, details)

def log_analytics(status="OK", details=""):
    log_action("ANALYTICS_RUN", "dbs_analytics", "", status, details)

def log_gsc_sync(status="OK", details=""):
    log_action("GSC_SYNC", "dbs_gsc_sync", "", status, details)

def log_research(topic, status="OK", details=""):
    log_action("RESEARCH", "dbs_research", topic, status, details)

def log_tiktok(document, status="OK", details=""):
    log_action("TIKTOK_POST", "dbs_tiktok", document, status, details)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="DBS Audit Logger")
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("report", help="Generate audit report")
    sub.add_parser("verify", help="Verify audit log integrity")
    log_p = sub.add_parser("log", help="Log a manual action")
    log_p.add_argument("--action", required=True)
    log_p.add_argument("--module", default="manual")
    log_p.add_argument("--document", default="")
    log_p.add_argument("--status", default="OK")
    log_p.add_argument("--details", default="")
    args = parser.parse_args()

    if args.command == "report":
        generate_audit_report()
    elif args.command == "verify":
        sys.exit(0 if verify_integrity() else 1)
    elif args.command == "log":
        log_action(args.action, args.module, args.document, args.status, args.details)
    else:
        parser.print_help()
