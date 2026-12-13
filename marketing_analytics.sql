/*
Marketing Analytics 2025 - SQL Server script
Run marketing_analytics.py first, then import:
  campaigns_clean.csv       -> dbo.campaigns
  ad_performance_clean.csv  -> dbo.ad_performance


*/

IF DB_ID('Marketing_Analytics_2025') IS NULL
    CREATE DATABASE Marketing_Analytics_2025;
GO
USE Marketing_Analytics_2025;
GO

IF OBJECT_ID('dbo.ad_performance', 'U') IS NOT NULL DROP TABLE dbo.ad_performance;
IF OBJECT_ID('dbo.campaigns', 'U') IS NOT NULL DROP TABLE dbo.campaigns;
GO

CREATE TABLE dbo.campaigns (
    campaign_id   INT NOT NULL PRIMARY KEY,
    campaign_name NVARCHAR(200) NULL
);
GO

CREATE TABLE dbo.ad_performance (
    record_id                  NVARCHAR(100) NULL,
    report_date                DATE NULL,
    campaign_id                INT NULL,
    channel                    NVARCHAR(100) NULL,
    region                     NVARCHAR(100) NULL,
    device                     NVARCHAR(100) NULL,
    age_group                  NVARCHAR(100) NULL,
    impressions                BIGINT NULL,
    clicks                     BIGINT NULL,
    conversions                BIGINT NULL,
    spend                      DECIMAL(18,2) NULL,
    revenue                    DECIMAL(18,2) NULL,
    campaign_id_valid          BIT NULL,
    negative_spend_flag        BIT NULL,
    clicks_gt_impressions_flag BIT NULL,
    conversions_gt_clicks_flag BIT NULL,
    negative_impressions_flag  BIT NULL,
    negative_clicks_flag       BIT NULL,
    negative_conversions_flag  BIT NULL,
    negative_revenue_flag      BIT NULL
);
GO



-- 1. Basic exploration and quality checks
SELECT COUNT(*) AS performance_records
FROM dbo.ad_performance;

SELECT COUNT(*) AS campaign_count
FROM dbo.campaigns;

SELECT channel, COUNT(*) AS record_count
FROM dbo.ad_performance
GROUP BY channel
ORDER BY record_count DESC;

SELECT
    SUM(CASE WHEN report_date IS NULL THEN 1 ELSE 0 END) AS missing_dates,
    SUM(CASE WHEN spend IS NULL THEN 1 ELSE 0 END) AS missing_spend,
    SUM(CASE WHEN campaign_id_valid = 0 THEN 1 ELSE 0 END) AS invalid_campaign_rows,
    SUM(CASE WHEN negative_spend_flag = 1 THEN 1 ELSE 0 END) AS negative_spend_rows
FROM dbo.ad_performance;

-- 2. Campaign join check: LEFT JOIN retains every performance record
SELECT
    p.campaign_id,
    c.campaign_name,
    p.channel,
    SUM(p.revenue) AS total_revenue,
    SUM(p.spend) AS total_spend
FROM dbo.ad_performance AS p
LEFT JOIN dbo.campaigns AS c
    ON p.campaign_id = c.campaign_id
GROUP BY p.campaign_id, c.campaign_name, p.channel
ORDER BY total_revenue DESC;

-- 3. Overall marketing KPIs
SELECT
    SUM(impressions) AS total_impressions,
    SUM(clicks) AS total_clicks,
    SUM(conversions) AS total_conversions,
    SUM(spend) AS total_spend,
    SUM(revenue) AS total_revenue,
    CAST(1.0 * SUM(clicks) / NULLIF(SUM(impressions), 0) AS DECIMAL(12,4)) AS ctr,
    CAST(1.0 * SUM(conversions) / NULLIF(SUM(clicks), 0) AS DECIMAL(12,4)) AS conversion_rate,
    CAST(1.0 * SUM(revenue) / NULLIF(SUM(spend), 0) AS DECIMAL(12,4)) AS roas,
    CAST(1.0 * SUM(spend) / NULLIF(SUM(clicks), 0) AS DECIMAL(12,2)) AS cpc,
    CAST(1.0 * SUM(spend) / NULLIF(SUM(conversions), 0) AS DECIMAL(12,2)) AS cpa
FROM dbo.ad_performance;

-- 4. Channel performance
SELECT
    channel,
    SUM(impressions) AS impressions,
    SUM(clicks) AS clicks,
    SUM(conversions) AS conversions,
    SUM(spend) AS spend,
    SUM(revenue) AS revenue,
    CAST(1.0 * SUM(clicks) / NULLIF(SUM(impressions), 0) AS DECIMAL(12,4)) AS ctr,
    CAST(1.0 * SUM(conversions) / NULLIF(SUM(clicks), 0) AS DECIMAL(12,4)) AS conversion_rate,
    CAST(1.0 * SUM(revenue) / NULLIF(SUM(spend), 0) AS DECIMAL(12,4)) AS roas
FROM dbo.ad_performance
GROUP BY channel
ORDER BY revenue DESC;

-- 5. Campaign performance
SELECT
    p.campaign_id,
    c.campaign_name,
    SUM(p.spend) AS spend,
    SUM(p.revenue) AS revenue,
    SUM(p.conversions) AS conversions,
    CAST(1.0 * SUM(p.revenue) / NULLIF(SUM(p.spend), 0) AS DECIMAL(12,4)) AS roas,
    CAST(1.0 * SUM(p.spend) / NULLIF(SUM(p.conversions), 0) AS DECIMAL(12,2)) AS cpa
FROM dbo.ad_performance AS p
LEFT JOIN dbo.campaigns AS c
    ON p.campaign_id = c.campaign_id
GROUP BY p.campaign_id, c.campaign_name
ORDER BY roas DESC;

-- 6. Region performance
SELECT
    region,
    SUM(revenue) AS revenue,
    SUM(spend) AS spend,
    SUM(conversions) AS conversions,
    CAST(1.0 * SUM(revenue) / NULLIF(SUM(spend), 0) AS DECIMAL(12,4)) AS roas
FROM dbo.ad_performance
GROUP BY region
ORDER BY revenue DESC;

-- 7. Device performance
SELECT
    device,
    SUM(clicks) AS clicks,
    SUM(conversions) AS conversions,
    CAST(1.0 * SUM(conversions) / NULLIF(SUM(clicks), 0) AS DECIMAL(12,4)) AS conversion_rate
FROM dbo.ad_performance
GROUP BY device
ORDER BY conversions DESC;

-- 8. Age-group performance
SELECT
    age_group,
    SUM(clicks) AS clicks,
    SUM(conversions) AS conversions,
    SUM(revenue) AS revenue,
    CAST(1.0 * SUM(conversions) / NULLIF(SUM(clicks), 0) AS DECIMAL(12,4)) AS conversion_rate
FROM dbo.ad_performance
GROUP BY age_group
ORDER BY conversions DESC;

-- 9. Monthly trend (undated rows are excluded from date analysis)
SELECT
    YEAR(report_date) AS report_year,
    MONTH(report_date) AS report_month,
    SUM(spend) AS spend,
    SUM(revenue) AS revenue,
    SUM(conversions) AS conversions,
    CAST(1.0 * SUM(revenue) / NULLIF(SUM(spend), 0) AS DECIMAL(12,4)) AS roas
FROM dbo.ad_performance
WHERE report_date IS NOT NULL
GROUP BY YEAR(report_date), MONTH(report_date)
ORDER BY report_year, report_month;

-- 10. Funnel and suspicious-record review
SELECT
    SUM(CASE WHEN clicks > impressions THEN 1 ELSE 0 END) AS rows_clicks_over_impressions,
    SUM(CASE WHEN conversions > clicks THEN 1 ELSE 0 END) AS rows_conversions_over_clicks,
    SUM(CASE WHEN spend < 0 THEN 1 ELSE 0 END) AS rows_negative_spend
FROM dbo.ad_performance;

-- 11. Campaigns listed in lookup but with no performance rows
SELECT c.campaign_id, c.campaign_name
FROM dbo.campaigns AS c
LEFT JOIN dbo.ad_performance AS p
    ON c.campaign_id = p.campaign_id
WHERE p.campaign_id IS NULL
ORDER BY c.campaign_id;

