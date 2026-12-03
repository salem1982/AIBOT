#!/usr/bin/env python3
"""
DBS Documents Clearing - Google Search Console Sync Module
Fetches search performance data from GSC and syncs to Google Sheets.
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
logger = logging.getLogger("dbs_gsc_sync")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = [
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/webmasters.readonly",
]

GSC_HEADERS = ["Query", "Page", "Clicks", "Impressions", "CTR", "Position", "Sync Date"]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "gsc_sheet": os.getenv("DBS_GSC_SHEET", "GSC"),
            "gsc_site_url": os.getenv("DBS_GSC_SITE_URL", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_credentials():
    return Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)

def get_sheets_service(creds):
    return build("sheets", "v4", credentials=creds)

def get_gsc_service(creds):
    return build("searchconsole", "v1", credentials=creds)


def fetch_search_analytics(gsc_service, site_url, days=28, row_limit=500):
    end_date = datetime.now(TIMEZONE) - timedelta(days=3)
    start_date = end_date - timedelta(days=days)

    request_body = {
        "startDate": start_date.strftime("%Y-%m-%d"),
        "endDate": end_date.strftime("%Y-%m-%d"),
        "dimensions": ["query", "page"],
        "rowLimit": row_limit,
        "startRow": 0,
    }

    response = (
        gsc_service.searchanalytics()
        .query(siteUrl=site_url, body=request_body)
        .execute()
    )

    rows = []
    for row in response.get("rows", []):
        keys = row.get("keys", [])
        query = keys[0] if len(keys) > 0 else ""
        page = keys[1] if len(keys) > 1 else ""
        clicks = row.get("clicks", 0)
        impressions = row.get("impressions", 0)
        ctr = round(row.get("ctr", 0) * 100, 2)
        position = round(row.get("position", 0), 1)
        rows.append([query, page, clicks, impressions, ctr, position])

    logger.info("Fetched %d GSC rows for %s (%s to %s).",
                len(rows), site_url, start_date.strftime("%Y-%m-%d"), end_date.strftime("%Y-%m-%d"))
    return rows


def fetch_url_inspection(gsc_service, site_url, urls):
    results = []
    for url in urls:
        try:
            response = (
                gsc_service.urlInspection().index()
                .inspect(body={"inspectionUrl": url, "siteUrl": site_url})
                .execute()
            )
            result = response.get("inspectionResult", {})
            index_status = result.get("indexStatusResult", {})
            results.append({
                "url": url,
                "verdict": index_status.get("verdict", "UNKNOWN"),
                "coverage_state": index_status.get("coverageState", ""),
                "indexing_state": index_status.get("indexingState", ""),
                "last_crawl_time": index_status.get("lastCrawlTime", ""),
            })
            logger.info("Inspected %s: %s", url, index_status.get("verdict"))
        except Exception as exc:
            logger.error("URL inspection failed for %s: %s", url, exc)
            results.append({"url": url, "verdict": "ERROR", "error": str(exc)})
    return results


def write_gsc_to_sheet(sheets_service, spreadsheet_id, sheet_name, rows):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    body_rows = [GSC_HEADERS]
    for row in rows:
        body_rows.append(row + [now])

    sheets_service.spreadsheets().values().clear(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:Z",
    ).execute()
    sheets_service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1",
        valueInputOption="RAW", body={"values": body_rows},
    ).execute()
    logger.info("Wrote %d GSC rows to '%s'.", len(rows), sheet_name)


def compute_top_queries(rows, top_n=20):
    query_map = {}
    for row in rows:
        query = row[0]
        clicks = int(row[2]) if row[2] else 0
        impressions = int(row[3]) if row[3] else 0
        if query not in query_map:
            query_map[query] = {"clicks": 0, "impressions": 0}
        query_map[query]["clicks"] += clicks
        query_map[query]["impressions"] += impressions

    sorted_queries = sorted(query_map.items(), key=lambda x: x[1]["clicks"], reverse=True)
    top = sorted_queries[:top_n]
    logger.info("Top %d queries by clicks:", min(top_n, len(top)))
    for q, m in top:
        logger.info("  %s -> %d clicks, %d impressions", q, m["clicks"], m["impressions"])
    return top


def run_gsc_sync(days=28):
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("gsc_sheet", "GSC")
    site_url = config.get("gsc_site_url", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        sys.exit(1)
    if not site_url:
        logger.error("gsc_site_url not configured.")
        sys.exit(1)

    creds = get_credentials()
    sheets = get_sheets_service(creds)
    gsc = get_gsc_service(creds)

    rows = fetch_search_analytics(gsc, site_url, days=days)
    write_gsc_to_sheet(sheets, spreadsheet_id, sheet_name, rows)
    compute_top_queries(rows)
    logger.info("GSC sync complete.")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="DBS GSC Sync")
    parser.add_argument("--days", type=int, default=28, help="Look-back days (default 28)")
    args = parser.parse_args()
    run_gsc_sync(days=args.days)
