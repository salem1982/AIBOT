# DBS Documents Clearing Automation

## Overview
Automated document publishing, social media distribution, analytics tracking,
and content research pipeline for DBS Documents Clearing.

## Architecture
All scripts live in `dbs-automation/` and share:
- `config.json` – runtime configuration (spreadsheet IDs, API keys, site URLs)
- `credentials.json` – Google service account credentials (never commit this)
- Google Sheets as the central data store / dashboard

## Scripts

| Script | Purpose |
|---|---|
| `dbs_publish.py` | Reads pending documents from Sheets, marks Published, sends webhook notifications |
| `dbs_social.py` | AI-generated social media captions via Claude, multi-platform posting |
| `dbs_analytics.py` | GA4 analytics collection and summary reporting to Sheets |
| `dbs_audit.py` | Tamper-evident audit trail with SHA-256 checksums |
| `dbs_gsc_sync.py` | Google Search Console data sync and top query analysis |
| `dbs_research.py` | Claude-powered topic research, keyword generation, content briefs |
| `dbs_tiktok.py` | TikTok video script/caption generation and posting queue |

## Setup (Windows)

```powershell
mkdir C:\dbs-automation
pip install anthropic requests pytz google-auth google-auth-httplib2 google-api-python-client
# Place credentials.json in C:\dbs-automation\
# Copy config.json.example to config.json and fill in your values
```

## config.json

```json
{
  "spreadsheet_id": "YOUR_GOOGLE_SHEET_ID",
  "sheet_name": "Documents",
  "social_sheet": "Social",
  "analytics_sheet": "Analytics",
  "audit_sheet": "Audit",
  "gsc_sheet": "GSC",
  "research_sheet": "Research",
  "tiktok_sheet": "TikTok",
  "webhook_url": "",
  "anthropic_api_key": "sk-ant-...",
  "ga4_property_id": "123456789",
  "gsc_site_url": "https://yoursite.com",
  "facebook_token": "",
  "facebook_page_id": "",
  "twitter_bearer": "",
  "linkedin_token": "",
  "tiktok_access_token": ""
}
```

## Environment Variables (alternative)
`DBS_SPREADSHEET_ID`, `DBS_SHEET_NAME`, `ANTHROPIC_API_KEY`,
`DBS_GA4_PROPERTY`, `DBS_GSC_SITE_URL`, etc.

## Usage

```bash
python dbs_publish.py                                        # Publish pending docs
python dbs_social.py                                         # Post to social media
python dbs_analytics.py --days 7                             # Fetch analytics
python dbs_gsc_sync.py --days 28                             # Sync GSC data
python dbs_research.py                                       # Process research queue
python dbs_research.py --topic "DBS trends" --depth deep     # Single topic
python dbs_tiktok.py                                         # Process TikTok queue
python dbs_audit.py report                                   # Audit report
python dbs_audit.py verify                                   # Verify integrity
```

## Security
- Never commit `credentials.json` or `config.json` with real API keys
- Use environment variables in production
- TikTok uploads default to `SELF_ONLY` privacy
- Audit log uses SHA-256 checksums for tamper detection
