#!/usr/bin/env python3
"""
DBS Documents Clearing - Research Module
Claude AI-powered topic research, keyword generation, and content briefs.
"""

import os
import sys
import json
import logging
from datetime import datetime

import pytz
import anthropic
from google.oauth2.service_account import Credentials
from googleapiclient.discovery import build

LOG_FORMAT = "%(asctime)s [%(levelname)s] %(name)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("dbs_research")

TIMEZONE = pytz.timezone("Asia/Singapore")
CONFIG_PATH = os.path.join(os.path.dirname(__file__), "config.json")
CREDENTIALS_PATH = os.path.join(os.path.dirname(__file__), "credentials.json")
SCOPES = ["https://www.googleapis.com/auth/spreadsheets"]


def load_config():
    if not os.path.exists(CONFIG_PATH):
        return {
            "spreadsheet_id": os.getenv("DBS_SPREADSHEET_ID", ""),
            "research_sheet": os.getenv("DBS_RESEARCH_SHEET", "Research"),
            "anthropic_api_key": os.getenv("ANTHROPIC_API_KEY", ""),
        }
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def get_sheets_service():
    creds = Credentials.from_service_account_file(CREDENTIALS_PATH, scopes=SCOPES)
    return build("sheets", "v4", credentials=creds)


def research_topic(topic, api_key, depth="standard"):
    if not api_key:
        logger.error("Anthropic API key not configured.")
        return None

    client = anthropic.Anthropic(api_key=api_key)

    system_prompt = (
        "You are a financial documents research assistant specializing in DBS "
        "Bank and Singapore financial regulations. Provide structured, "
        "actionable research briefs."
    )
    detail_instruction = {
        "quick": "Provide a brief 2-3 paragraph overview.",
        "standard": "Provide a detailed research brief with sections: Overview, Key Points, Market Context, Action Items.",
        "deep": "Provide comprehensive research with: Executive Summary, Detailed Analysis, Regulatory Context, Competitive Landscape, Recommendations, Sources to verify.",
    }.get(depth, "standard")

    prompt = (
        f"Research the following topic for DBS Documents Clearing automation:\n\n"
        f"Topic: {topic}\n\n{detail_instruction}\n\n"
        f"Format your response with clear markdown headers and bullet points."
    )

    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=2000,
        system=system_prompt,
        messages=[{"role": "user", "content": prompt}],
    )
    result = message.content[0].text.strip()
    logger.info("Research completed for '%s' (%d chars, depth=%s).", topic, len(result), depth)
    return result


def generate_keywords(topic, api_key, count=20):
    if not api_key:
        logger.error("Anthropic API key not configured.")
        return []

    client = anthropic.Anthropic(api_key=api_key)
    prompt = (
        f"Generate {count} SEO keyword phrases related to this topic:\n\n"
        f"Topic: {topic}\n\nFor each keyword provide:\n"
        f"1. The keyword phrase\n2. Estimated search intent (informational/transactional/navigational)\n"
        f"3. Difficulty estimate (low/medium/high)\n\n"
        f"Return as a JSON array of objects with keys: keyword, intent, difficulty"
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=1500,
        messages=[{"role": "user", "content": prompt}],
    )
    text = message.content[0].text.strip()
    try:
        if "```json" in text:
            text = text.split("```json")[1].split("```")[0].strip()
        elif "```" in text:
            text = text.split("```")[1].split("```")[0].strip()
        keywords = json.loads(text)
        logger.info("Generated %d keyword suggestions.", len(keywords))
        return keywords
    except (json.JSONDecodeError, IndexError):
        logger.warning("Could not parse keyword JSON – returning raw text.")
        return [{"keyword": text, "intent": "unknown", "difficulty": "unknown"}]


def generate_content_brief(topic, keywords, api_key):
    if not api_key:
        return None
    client = anthropic.Anthropic(api_key=api_key)
    kw_list = ", ".join(k["keyword"] if isinstance(k, dict) else str(k) for k in keywords[:10])
    prompt = (
        f"Create a content brief for a document about:\n\nTopic: {topic}\n"
        f"Target keywords: {kw_list}\n\nInclude:\n"
        f"1. Suggested title (SEO-optimised)\n2. Meta description (155 chars max)\n"
        f"3. Content outline with H2/H3 headers\n4. Target word count\n"
        f"5. Internal linking suggestions\n\n"
        f"Format as JSON with keys: title, meta_description, outline, word_count, internal_links"
    )
    message = client.messages.create(
        model="claude-sonnet-4-20250514", max_tokens=1500,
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
        return {"raw": text}


def read_research_queue(service, spreadsheet_id, sheet_name):
    result = (
        service.spreadsheets().values()
        .get(spreadsheetId=spreadsheet_id, range=f"{sheet_name}!A1:Z")
        .execute()
    )
    rows = result.get("values", [])
    if not rows:
        return [], []
    return rows[0], rows[1:]


def write_research_result(service, spreadsheet_id, sheet_name, row_index, result_text, keywords_json):
    now = datetime.now(TIMEZONE).strftime("%Y-%m-%d %H:%M:%S %Z")
    updates = [
        (f"{sheet_name}!C{row_index + 2}", [[result_text[:50000]]]),
        (f"{sheet_name}!D{row_index + 2}", [[json.dumps(keywords_json)[:50000]]]),
        (f"{sheet_name}!E{row_index + 2}", [["Completed"]]),
        (f"{sheet_name}!F{row_index + 2}", [[now]]),
    ]
    for cell_range, body in updates:
        service.spreadsheets().values().update(
            spreadsheetId=spreadsheet_id, range=cell_range,
            valueInputOption="RAW", body={"values": body},
        ).execute()


def run_research():
    config = load_config()
    spreadsheet_id = config.get("spreadsheet_id")
    sheet_name = config.get("research_sheet", "Research")
    api_key = config.get("anthropic_api_key", "")

    if not spreadsheet_id:
        logger.error("spreadsheet_id not configured.")
        sys.exit(1)
    if not api_key:
        logger.error("anthropic_api_key not configured.")
        sys.exit(1)

    service = get_sheets_service()
    headers, data = read_research_queue(service, spreadsheet_id, sheet_name)
    if not headers:
        logger.info("Research queue is empty.")
        return

    for idx, row in enumerate(data):
        if len(row) < 5:
            row.extend([""] * (5 - len(row)))
        topic = row[0]
        depth = row[1] if row[1] else "standard"
        status = row[4] if len(row) > 4 else ""
        if status.strip().lower() in ("completed", "done"):
            continue

        logger.info("Researching: '%s' (depth=%s)", topic, depth)
        result = research_topic(topic, api_key, depth=depth)
        keywords = generate_keywords(topic, api_key)
        if result:
            write_research_result(service, spreadsheet_id, sheet_name, idx, result, keywords)
            logger.info("Research complete for '%s'.", topic)

    logger.info("Research run complete.")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="DBS Research Module")
    parser.add_argument("--topic", help="Research a single topic (standalone mode)")
    parser.add_argument("--depth", default="standard", choices=["quick", "standard", "deep"])
    args = parser.parse_args()

    if args.topic:
        cfg = load_config()
        key = cfg.get("anthropic_api_key", "")
        res = research_topic(args.topic, key, depth=args.depth)
        if res:
            print(res)
        kws = generate_keywords(args.topic, key)
        if kws:
            print("\n--- Keywords ---")
            print(json.dumps(kws, indent=2))
    else:
        run_research()
