#!/usr/bin/env python3
"""
DBS Documents Clearing - TikTok Module
AI-generated video scripts, captions, and TikTok posting queue management.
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
logger = logging.getLogger("dbs_tiktok")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = ["https://www.googleapis.com/auth/spreadsheets"]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "tiktok_sheet": os.getenv("DBS_TIKTOK_SHEET", "TikTok"),
            "anthropic_api_key": os.getenv("ANTHROPIC_API_KEY", ""),
            "tiktok_access_token": os.getenv("DBS_TIKTOK_TOKEN", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_sheets_service():
    creds = Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)
    return build("sheets", "v4", credentials=creds)


def generate_video_script(title, description, api_key, duration=60):
    if not api_key:
        logger.warning("No API key – returning placeholder script.")
        return {"hook": title, "body": description[:200], "cta": "Learn more!"}

    client = anthropic.Anthropic(api_key=api_key)
    prompt = (
        f"Create a TikTok video script ({duration} seconds) for this document:\n\n"
        f"Title: {title}\nDescription: {description}\n\n"
        f"Structure:\n1. Hook (first 3 seconds)\n2. Problem/Context (10 seconds)\n"
        f"3. Key Points (30 seconds) - 3 main takeaways\n4. Call to Action (5 seconds)\n\n"
        f"Return as JSON: {{hook, problem, key_points: [str], cta, suggested_visuals: [str]}}\n"
        f"Tone: professional but engaging, suitable for finance audience on TikTok."
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=1000,
        messages=[{"role": "user", "content": prompt}],
    )
    text = message.content[0].text.strip()
    try:
        if "```json" in text:
            text = text.split("```json")[1].split("```")[0].strip()
        elif "```" in text:
            text = text.split("```")[1].split("```")[0].strip()
        script = json.loads(text)
        logger.info("Generated video script for '%s'.", title)
        return script
    except (json.JSONDecodeError, IndexError):
        return {"raw_script": text}


def generate_tiktok_caption(title, description, api_key):
    if not api_key:
        return f"{title} #DBS #Finance #Singapore"

    client = anthropic.Anthropic(api_key=api_key)
    prompt = (
        f"Write a TikTok caption for this financial document:\n"
        f"Title: {title}\nDescription: {description}\n\n"
        f"Requirements:\n- Max 150 characters before hashtags\n"
        f"- Include 5-8 relevant hashtags\n"
        f"- Professional but approachable for finance content"
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=300,
        messages=[{"role": "user", "content": prompt}],
    )
    caption = message.content[0].text.strip()
    logger.info("Generated TikTok caption (%d chars).", len(caption))
    return caption


def suggest_hashtags(topic, api_key, count=10):
    if not api_key:
        return ["#DBS", "#Finance", "#Singapore", "#Banking", "#FinTech"]
    client = anthropic.Anthropic(api_key=api_key)
    prompt = (
        f"Suggest {count} trending TikTok hashtags for: {topic}\n"
        f"Focus on finance, banking, Singapore market.\n"
        f"Return as a JSON array of strings."
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=300,
        messages=[{"role": "user", "content": prompt}],
    )
    text = message.content[0].text.strip()
    try:
        if "```json" in text:
            text = text.split("```json")[1].split("```")[0].strip()
        elif "```" in text:
            text = text.split("```")[1].split("```")[0].strip()
        return json.loads(text)
    except (json.JSONDecodeError, IndexError):
        return text.split("\n")


def init_video_upload(access_token, video_path):
    if not access_token:
        logger.warning("TikTok access token not configured.")
        return None

    info_url = "https://open.tiktokapis.com/v2/post/publish/creator_info/query/"
    headers = {"Authorization": f"Bearer {access_token}", "Content-Type": "application/json"}
    try:
        resp = requests.post(info_url, headers=headers, json={}, timeout=30)
        if not resp.ok:
            logger.error("Creator info query failed: %s", resp.text)
            return None
        logger.info("Creator info retrieved successfully.")
    except requests.RequestException as exc:
        logger.error("TikTok API error: %s", exc)
        return None

    file_size = os.path.getsize(video_path) if os.path.exists(video_path) else 0
    init_url = "https://open.tiktokapis.com/v2/post/publish/video/init/"
    init_body = {
        "post_info": {"privacy_level": "SELF_ONLY", "title": ""},
        "source_info": {
            "source": "FILE_UPLOAD", "video_size": file_size,
            "chunk_size": min(file_size, 10 * 1024 * 1024),
            "total_chunk_count": max(1, file_size // (10 * 1024 * 1024) + 1),
        },
    }
    try:
        resp = requests.post(init_url, headers=headers, json=init_body, timeout=30)
        if resp.ok:
            data = resp.json().get("data", {})
            logger.info("Upload initialized: publish_id=%s", data.get("publish_id"))
            return data
        logger.error("Upload init failed: %s", resp.text)
    except requests.RequestException as exc:
        logger.error("TikTok upload init error: %s", exc)
    return None


def read_tiktok_queue(service, spreadsheet_id, sheet_name):
    result = (
        service.spreadsheets().values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:Z")
        .execute()
    )
    rows = result.get("values", [])
    if not rows:
        return [], []
    return rows[0], rows[1:]


def update_tiktok_status(service, spreadsheet_id, sheet_name, row_index, status, script="", caption=""):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    updates = [
        (f"{sheet_name}!E{row_index + 2}", [[json.dumps(script) if isinstance(script, dict) else script]]),
        (f"{sheet_name}!F{row_index + 2}", [[caption]]),
        (f"{sheet_name}!G{row_index + 2}", [[status]]),
        (f"{sheet_name}!H{row_index + 2}", [[now]]),
    ]
    for cell_range, body in updates:
        service.spreadsheets().values().update(
            spreadsheetId=spreadsheet_id, range=cell_range,
            valueInputOption="RAW", body={"values": body},
        ).execute()


def run_tiktok():
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("tiktok_sheet", "TikTok")
    api_key = config.get("anthropic_api_key", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        sys.exit(1)

    service = get_sheets_service()
    headers, data = read_tiktok_queue(service, spreadsheet_id, sheet_name)
    if not headers:
        logger.info("TikTok queue is empty.")
        return

    for idx, row in enumerate(data):
        if len(row) < 7:
            row.extend([""] * (7 - len(row)))
        title = row[0]
        description = row[1]
        duration = int(row[3]) if row[3].isdigit() else 60
        status = row[6]

        if status.strip().lower() in ("done", "posted", "processed"):
            continue

        logger.info("Processing TikTok content: '%s'", title)
        script = generate_video_script(title, description, api_key, duration=duration)
        caption = generate_tiktok_caption(title, description, api_key)

        update_tiktok_status(
            service, spreadsheet_id, sheet_name, idx,
            status="Processed", script=script, caption=caption,
        )

    logger.info("TikTok processing run complete.")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="DBS TikTok Module")
    parser.add_argument("--title", help="Generate script for a single title (standalone)")
    parser.add_argument("--description", default="", help="Document description")
    parser.add_argument("--duration", type=int, default=60, help="Video duration in seconds")
    args = parser.parse_args()

    if args.title:
        cfg = load_config()
        key = cfg.get("anthropic_api_key", "")
        script = generate_video_script(args.title, args.description, key, args.duration)
        print(json.dumps(script, indent=2))
        caption = generate_tiktok_caption(args.title, args.description, key)
        print(f"\nCaption: {caption}")
    else:
        run_tiktok()
