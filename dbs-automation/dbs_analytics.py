#!/usr/bin/env python3
"""
DBS Documents Clearing - Analytics Module
Collects GA4 analytics and writes reports to Google Sheets.
"""

import os
import sys
import json
import logging
from datetime import datetime, timedelta

import pytz
from google.oauth2.service_account import Credentials
from googleapiclient.discovery import build

LOG_FORMAT = "%(asctime)s [%(levelname)s] %(name)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("dbs_analytics")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = [
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/analytics.readonly",
]

ANALYTICS_HEADERS = [
    "Page Path", "Page Title", "Page Views", "Active Users",
    "Avg Session Duration", "Bounce Rate", "Engagement Rate", "Report Date",
]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "analytics_sheet": os.getenv("DBS_ANALYTICS_SHEET", "Analytics"),
            "ga4_property_id": os.getenv("DBS_GA4_PROPERTY", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_credentials():
    return Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)


def get_sheets_service(creds):
    return build("sheets", "v4", credentials=creds)


def fetch_ga4_report(creds, property_id, days=7):
    service = build("analyticsdata", "v1beta", credentials=creds)
    start_date = (datetime.now(TIMEZONE) - timedelta(days=days)).strftime("%Y-%m-%d")
    end_date = datetime.now(TIMEZONE).strftime("%Y-%m-%d")

    request_body = {
        "dateRanges": [{"startDate": start_date, "endDate": end_date}],
        "dimensions": [{"name": "pagePath"}, {"name": "pageTitle"}],
        "metrics": [
            {"name": "screenPageViews"}, {"name": "activeUsers"},
            {"name": "averageSessionDuration"}, {"name": "bounceRate"},
            {"name": "engagementRate"},
        ],
        "orderBys": [{"metric": {"metricName": "screenPageViews"}, "desc": True}],
        "limit": 100,
    }

    response = (
        service.properties()
        .runReport(property=f"properties/{property_id}", body=request_body)
        .execute()
    )

    rows = []
    for row in response.get("rows", []):
        dims = [d.get("value", "") for d in row.get("dimensionValues", [])]
        metrics = [m.get("value", "0") for m in row.get("metricValues", [])]
        rows.append(dims + metrics)

    logger.info("Fetched %d analytics rows for %s to %s.", len(rows), start_date, end_date)
    return rows


def write_analytics_to_sheet(service, spreadsheet_id, sheet_name, rows):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    body_rows = [ANALYTICS_HEADERS]
    for row in rows:
        body_rows.append(row + [now])

    service.spreadsheets().values().clear(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:Z",
    ).execute()
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1",
        valueInputOption="RAW", body={"values": body_rows},
    ).execute()
    logger.info("Wrote %d rows to sheet '%s'.", len(rows), sheet_name)


def compute_summary(rows):
    total_views = 0
    total_users = 0
    for row in rows:
        try:
            total_views += int(row[2]) if len(row) > 2 else 0
            total_users += int(row[3]) if len(row) > 3 else 0
        except (ValueError, IndexError):
            continue
    summary = {
        "total_pages": len(rows),
        "total_views": total_views,
        "total_users": total_users,
        "avg_views_per_page": round(total_views / max(len(rows), 1), 1),
    }
    logger.info("Summary: %s", json.dumps(summary))
    return summary


def write_summary_to_sheet(service, spreadsheet_id, sheet_name, summary):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    rows = [
        ["Metric", "Value", "Updated"],
        ["Total Pages Tracked", str(summary["total_pages"]), now],
        ["Total Page Views", str(summary["total_views"]), now],
        ["Total Active Users", str(summary["total_users"]), now],
        ["Avg Views/Page", str(summary["avg_views_per_page"]), now],
    ]
    summary_sheet = f"{sheet_name}_Summary"
    service.spreadsheets().values().clear(
        spreadsheetId=spreadsheet_id, range=f"{summary_sheet}!A1:Z",
    ).execute()
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id, range=f"{summary_sheet}!A1",
        valueInputOption="RAW", body={"values": rows},
    ).execute()
    logger.info("Summary written to '%s'.", summary_sheet)


def run_analytics(days=7):
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("analytics_sheet", "Analytics")
    property_id = config.get("ga4_property_id", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        sys.exit(1)
    if not property_id:
        logger.error("ga4_property_id not configured.")
        sys.exit(1)

    creds = get_credentials()
    sheets = get_sheets_service(creds)
    rows = fetch_ga4_report(creds, property_id, days=days)
    write_analytics_to_sheet(sheets, spreadsheet_id, sheet_name, rows)
    summary = compute_summary(rows)
    write_summary_to_sheet(sheets, spreadsheet_id, sheet_name, summary)
    logger.info("Analytics run complete.")
    return summary


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="DBS Analytics Collector")
    parser.add_argument("--days", type=int, default=7, help="Look-back window in days")
    args = parser.parse_args()
    run_analytics(days=args.days)
