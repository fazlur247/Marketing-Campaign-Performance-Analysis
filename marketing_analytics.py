"""
Marketing Analytics 2025 - Python / Pandas cleaning script
Inputs : campaigns.csv, ad_performance.csv
Outputs: campaigns_clean.csv, ad_performance_clean.csv
Install: pip install pandas numpy
Run:    python marketing_analytics.py

Important case-study rules:
- Missing date: retain as NaT; exclude from time-trend analysis unless recovered.
- Missing age group / region: label Unknown.
- Missing spend: retain missing; do not replace with zero or median.
- Negative spend: flag for finance review; do not automatically overwrite.
- Campaign IDs: validate against campaigns.csv; do not silently invent IDs.
"""

from pathlib import Path
import pandas as pd
import numpy as np

CAMPAIGNS_FILE = Path("campaigns.csv")
PERFORMANCE_FILE = Path("ad_performance.csv")
CAMPAIGNS_OUT = Path("campaigns_clean.csv")
PERFORMANCE_OUT = Path("ad_performance_clean.csv")

# 1. Load and inspect
campaigns = pd.read_csv(CAMPAIGNS_FILE)
df = pd.read_csv(PERFORMANCE_FILE)

print("CAMPAIGNS:", campaigns.shape)
print(campaigns.head())
print("\nAD PERFORMANCE:", df.shape)
print(df.head())
print("\nMissing values:\n", df.isna().sum())
print("\nExact duplicate rows:", df.duplicated().sum())

# 2. Standardise column names
campaigns.columns = campaigns.columns.str.strip().str.lower()
df.columns = df.columns.str.strip().str.lower()

expected_campaign_cols = {"campaign_id", "campaign_name"}
expected_performance_cols = {
    "record_id", "report_date", "campaign_id", "channel", "region",
    "device", "age_group", "impressions", "clicks", "conversions",
    "spend", "revenue"
}
if not expected_campaign_cols.issubset(campaigns.columns):
    raise ValueError(f"campaigns.csv must contain: {sorted(expected_campaign_cols)}")
missing = expected_performance_cols - set(df.columns)
if missing:
    raise ValueError(f"ad_performance.csv is missing columns: {sorted(missing)}")

# 3. Clean campaign lookup
campaigns["campaign_id"] = pd.to_numeric(
    campaigns["campaign_id"], errors="coerce"
).astype("Int64")
campaigns["campaign_name"] = campaigns["campaign_name"].astype("string").str.strip()
campaigns = campaigns.drop_duplicates()
if campaigns["campaign_id"].duplicated().any():
    raise ValueError("campaigns.csv has duplicate campaign_id values; resolve lookup keys first.")

# 4. Convert date and numeric fields
df["report_date"] = pd.to_datetime(df["report_date"], errors="coerce")
numeric_cols = [
    "campaign_id", "impressions", "clicks", "conversions", "spend", "revenue"
]
for col in numeric_cols:
    df[col] = pd.to_numeric(df[col], errors="coerce")

# Keep campaign_id nullable integer where possible
df["campaign_id"] = df["campaign_id"].astype("Int64")

# 5. Standardise text fields
for col in ["channel", "region", "device", "age_group"]:
    df[col] = df[col].astype("string").str.strip()

df["region"] = df["region"].replace("", pd.NA).fillna("Unknown")
df["age_group"] = df["age_group"].replace("", pd.NA).fillna("Unknown")
df["device"] = df["device"].replace("", pd.NA).fillna("Unknown")

# 6. Standardise channel spellings using the case-study mapping
def channel_key(value):
    if pd.isna(value):
        return pd.NA
    return (
        str(value).strip().lower()
        .replace(" ", "").replace("_", "").replace("-", "")
    )

channel_map = {
    "instagram": "Instagram",
    "insta": "Instagram",
    "facebook": "Facebook",
    "fb": "Facebook",
    "googleads": "Google Ads",
    "email": "Email",
    "youtube": "YouTube",
    "linkedin": "LinkedIn",
}
channel_keys = df["channel"].map(channel_key)
df["channel"] = channel_keys.map(channel_map).fillna(
    df["channel"].replace("", pd.NA)
)

# 7. Check campaign IDs against lookup
valid_campaign_ids = set(campaigns["campaign_id"].dropna().astype(int))
df["campaign_id_valid"] = df["campaign_id"].isin(valid_campaign_ids)
print("\nInvalid/unmatched campaign ID rows:",
      (~df["campaign_id_valid"]).sum())

# 8. Flag suspicious values; do not silently change financial or funnel data
df["negative_spend_flag"] = df["spend"] < 0
df["clicks_gt_impressions_flag"] = (
    df["clicks"].notna() & df["impressions"].notna()
    & (df["clicks"] > df["impressions"])
)
df["conversions_gt_clicks_flag"] = (
    df["conversions"].notna() & df["clicks"].notna()
    & (df["conversions"] > df["clicks"])
)
df["negative_impressions_flag"] = df["impressions"] < 0
df["negative_clicks_flag"] = df["clicks"] < 0
df["negative_conversions_flag"] = df["conversions"] < 0
df["negative_revenue_flag"] = df["revenue"] < 0

print("\nQUALITY FLAGS")
for col in [
    "negative_spend_flag", "clicks_gt_impressions_flag",
    "conversions_gt_clicks_flag", "negative_impressions_flag",
    "negative_clicks_flag", "negative_conversions_flag",
    "negative_revenue_flag"
]:
    print(col, int(df[col].sum()))

# 9. Remove exact duplicate rows only
before = len(df)
df = df.drop_duplicates().copy()
removed = before - len(df)

# 10. Save cleaned outputs; raw files are not modified
campaigns.to_csv(CAMPAIGNS_OUT, index=False)
df.to_csv(PERFORMANCE_OUT, index=False, date_format="%Y-%m-%d")

# 11. Print reconciliation summary
print("\nCLEANING SUMMARY")
print("Performance rows before:", before)
print("Exact duplicates removed:", removed)
print("Performance rows after:", len(df))
print("Campaign lookup rows:", len(campaigns))
print("Missing dates:", df["report_date"].isna().sum())
print("Missing spend:", df["spend"].isna().sum())
print("Negative spend rows flagged:", int(df["negative_spend_flag"].sum()))
print("Output files:", CAMPAIGNS_OUT.resolve(), PERFORMANCE_OUT.resolve())

# Campaigns with no performance rows are not invalid IDs; show separately.
performance_ids = set(df["campaign_id"].dropna().astype(int))
campaigns_without_rows = campaigns[
    ~campaigns["campaign_id"].isin(performance_ids)
]
print("\nCampaigns with no performance rows:")
print(campaigns_without_rows[["campaign_id", "campaign_name"]].to_string(index=False))
