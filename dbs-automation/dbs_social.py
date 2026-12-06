#!/usr/bin/env python3
"""
DBS Documents Clearing - Social Media Module
Automates social media posting with AI-generated captions via Claude.
"""

import os
import sys
import json
import logging
from datetime import datetime

import pytz
import requests
import anthropic
from google.oauth2.service_account import Credentials
from googleapiclient.discovery import build

LOG_FORMAT = "%(asctime)s [%(levelname)s] %(name)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("dbs_social")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = ["https://www.googleapis.com/auth/spreadsheets"]
PLATFORMS = ["facebook", "twitter", "linkedin", "instagram", "tiktok"]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "social_sheet": os.getenv("DBS_SOCIAL_SHEET", "Social"),
            "anthropic_api_key": os.getenv("ANTHROPIC_API_KEY", ""),
            "facebook_token": os.getenv("DBS_FB_TOKEN", ""),
            "twitter_bearer": os.getenv("DBS_TWITTER_BEARER", ""),
            "linkedin_token": os.getenv("DBS_LINKEDIN_TOKEN", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_sheets_service():
    creds = Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)
    return build("sheets", "v4", credentials=creds)


def generate_caption(title, description, platform, api_key):
    if not api_key:
        logger.warning("No Anthropic API key – using fallback caption.")
        return f"{title}\n\n{description[:200]}"

    client = anthropic.Anthropic(api_key=api_key)
    prompt = (
        f"Write a short, engaging {platform} post for this document:\n"
        f"Title: {title}\nDescription: {description}\n\n"
        f"Requirements:\n- Platform: {platform}\n"
        f"- Max 280 chars for twitter, 500 for others\n"
        f"- Include relevant hashtags\n"
        f"- Professional tone suitable for DBS financial documents"
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514",
        max_tokens=300,
        messages=[{"role": "user", "content": prompt}],
    )
    caption = message.content[0].text.strip()
    logger.info("Generated %s caption (%d chars).", platform, len(caption))
    return caption


def post_to_facebook(config, caption, link=""):
    token = config.get("facebook_token", "")
    page_id = config.get("facebook_page_id", "me")
    if not token:
        logger.warning("Facebook token not configured – skipping.")
        return False
    url = f"https://graph.facebook.com/v18.0/{page_id}/feed"
    payload = {"message": caption, "access_token": token}
    if link:
        payload["link"] = link
    resp = requests.post(url, data=payload, timeout=30)
    if resp.ok:
        logger.info("Posted to Facebook: %s", resp.json().get("id"))
        return True
    logger.error("Facebook post failed: %s", resp.text)
    return False


def post_to_twitter(config, caption):
    bearer = config.get("twitter_bearer", "")
    if not bearer:
        logger.warning("Twitter bearer token not configured – skipping.")
        return False
    url = "https://api.twitter.com/2/tweets"
    headers = {"Authorization": f"Bearer {bearer}", "Content-Type": "application/json"}
    resp = requests.post(url, headers=headers, json={"text": caption}, timeout=30)
    if resp.ok:
        logger.info("Posted to Twitter: %s", resp.json().get("data", {}).get("id"))
        return True
    logger.error("Twitter post failed: %s", resp.text)
    return False


def post_to_linkedin(config, caption):
    token = config.get("linkedin_token", "")
    if not token:
        logger.warning("LinkedIn token not configured – skipping.")
        return False
    logger.info("LinkedIn post queued (API integration pending): %s...", caption[:60])
    return True


def post_to_platform(config, platform, caption, link=""):
    dispatch = {
        "facebook": lambda: post_to_facebook(config, caption, link),
        "twitter": lambda: post_to_twitter(config, caption),
        "linkedin": lambda: post_to_linkedin(config, caption),
    }
    handler = dispatch.get(platform)
    if handler:
        return handler()
    logger.info("Platform '%s' not yet implemented – skipping.", platform)
    return False


def read_social_queue(service, spreadsheet_id, sheet_name):
    result = (
        service.spreadsheets()
        .values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:Z")
        .execute()
    )
    rows = result.get("values", [])
    if not rows:
        return [], []
    return rows[0], rows[1:]


def update_social_status(service, spreadsheet_id, sheet_name, row_index, status):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!F{row_index + 2}",
        valueInputOption="RAW", body={"values": [[status]]},
    ).execute()
    service.spreadsheets().values().update(
        spreadsheetId=spreadsheet_id, range=f"{sheet_name}!G{row_index + 2}",
        valueInputOption="RAW", body={"values": [[now]]},
    ).execute()


def run_social_posting():
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("social_sheet", "Social")
    api_key = config.get("anthropic_api_key", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id is not configured.")
        sys.exit(1)

    service = get_sheets_service()
    headers, data = read_social_queue(service, spreadsheet_id, sheet_name)
    if not headers:
        logger.info("Social queue is empty.")
        return

    for idx, row in enumerate(data):
        if len(row) < 6:
            row.extend([""] * (6 - len(row)))
        title, description, link, platform, scheduled, status = (
            row[0], row[1], row[2], row[3].lower(), row[4], row[5],
        )
        if status.strip().lower() in ("sent", "posted", "done"):
            continue

        logger.info("Processing social post: '%s' -> %s", title, platform)
        caption = generate_caption(title, description, platform, api_key)
        success = post_to_platform(config, platform, caption, link)
        new_status = "Sent" if success else "Failed"
        update_social_status(service, spreadsheet_id, sheet_name, idx, new_status)

    logger.info("Social posting run complete.")


if __name__ == "__main__":
    run_social_posting()
