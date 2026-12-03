#!/usr/bin/env python3
"""
DBS Documents Clearing - Publish Module
Automates document publishing to Google Sheets and distribution channels.
"""

import os
import sys
import json
import logging
from datetime import datetime

import pytz
import requests
from google.oauth2.service_account import Credentials
from googleapiclient.discovery import build

SCOPES = [
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/drive",
]

CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")

LOG_FORMAT = "%(asctime)s [%(levelname)s] %(name)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("dbs_publish")

TIMEZONE = pytz.timezone("Asia/Singapore")


def load_config():
    if not os.path.exists(CONFIG_PATH):
        logger.warning("config.json not found – using environment variables")
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "sheet_name": os.getenv("DBS_SHEET_NAME", "Documents"),
            "webhook_url": os.getenv("DBS_WEBHOOK_URL", ""),
            "anthropic_api_key": os.getenv("ANTHROPIC_API_KEY", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_sheets_service():
    if not os.path.exists(CREDENTIALS_PATH):
        logger.error("credentials.json not found at %s", CREDENTIALS_PATH)
        sys.exit(1)
    creds = Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)
    return build("sheets", "v4", credentials=creds)


def read_documents(service, spreadsheet_id, sheet_name):
    range_notation = f"{sheet_name}!A1:Z"
    result = (
        service.spreadsheets()
        .values()
        .get(spreadsheetId=spreadsheet_id, range=range_notation)
        .execute()
    )
    rows = result.get("values", [])
    if not rows:
        logger.info("No data found in sheet.")
        return [], []
    headers = rows[0]
    data = rows[1:]
    logger.info("Read %d documents from sheet '%s'.", len(data), sheet_name)
    return headers, data


def filter_pending(headers, data):
    try:
        status_idx = headers.index("Status")
    except ValueError:
        logger.error("'Status' column not found in headers: %s", headers)
        return []
    return [row for row in data if len(row) > status_idx and row[status_idx].strip().lower() == "pending"]


def mark_published(service, spreadsheet_id, sheet_name, headers, row_index):
    try:
        status_idx = headers.index("Status")
    except ValueError:
        return
    cell = f"{sheet_name}!{chr(65 + status_idx)}{row_index + 2}"
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id,
        range=cell,
        valueInputOption="RAW",
        body={"values": [["Published"]]},
    ).execute()

    ts_cell = f"{sheet_name}!{chr(65 + status_idx + 1)}{row_index + 2}"
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id,
        range=ts_cell,
        valueInputOption="RAW",
        body={"values": [[now]]},
    ).execute()
    logger.info("Row %d marked Published at %s.", row_index + 2, now)


def notify_webhook(webhook_url, document_title, status="published"):
    if not webhook_url:
        return
    payload = {
        "text": f"DBS Document *{document_title}* has been {status}.",
        "timestamp": datetime.now(TIMEZONE).isoformat(),
    }
    try:
        resp = requests.post(webhook_url, json=payload, timeout=15)
        resp.raise_for_status()
        logger.info("Webhook notification sent for '%s'.", document_title)
    except requests.RequestException as exc:
        logger.error("Webhook notification failed: %s", exc)


def publish_documents():
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("sheet_name", "Documents")
    webhook_url = config.get("webhook_url", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id is not configured.")
        sys.exit(1)

    service = get_sheets_service()
    headers, data = read_documents(service, spreadsheet_id, sheet_name)
    if not headers:
        return

    pending = filter_pending(headers, data)
    logger.info("Found %d pending document(s).", len(pending))

    title_idx = headers.index("Title") if "Title" in headers else 0

    for row in pending:
        row_index = data.index(row)
        title = row[title_idx] if len(row) > title_idx else f"Row {row_index + 2}"
        logger.info("Publishing: %s", title)
        mark_published(service, spreadsheet_id, sheet_name, headers, row_index)
        notify_webhook(webhook_url, title)

    logger.info("Publish run complete – %d document(s) processed.", len(pending))


if __name__ == "__main__":
    publish_documents()
