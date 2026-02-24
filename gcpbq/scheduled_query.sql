-- ============================================================================
-- COMPASS NPS Survey Data - Scheduled Query
-- ============================================================================
-- Purpose: Creates and refreshes NPS survey data table for COMPASS churn analysis
-- Schedule: Run daily to capture latest NPS responses
-- Dependencies: 
--   - rax-enterprisebi.report_tables.assigned_rackers
--   - rax-landing.nps_ods.vw_nps_master_extended
--   - rax-landing.nps_ods.vw_nps_account_data
-- Output: rax-datascience-dev.compass.nps_survey_data
-- ============================================================================

CREATE OR REPLACE TABLE `rax-datascience-dev.compass.nps_survey_data`
AS
WITH
  -- -------------------------------------------------------------------------
  -- CTE 1: Get distinct account owners (rackers) with normalized account types
  -- -------------------------------------------------------------------------
  distinct_rackers AS (
    SELECT DISTINCT
      account_number,
      -- Normalize account type: DEDICATED → MANAGED_HOSTING
      CASE
        WHEN UPPER(account_type) = 'DEDICATED' THEN 'MANAGED_HOSTING'
        ELSE account_type
      END AS account_type,
      racker_sso
    FROM `rax-enterprisebi.report_tables.assigned_rackers`
    WHERE
      assignment_start_date IS NOT NULL
      AND LOWER(racker_role) IN ('account owner')  -- Only account owners
      AND account_number IS NOT NULL
      AND assignment_current_record = 1  -- Current assignments only
  ),
  
  -- -------------------------------------------------------------------------
  -- CTE 2: Rank NPS responses and calculate previous values using window functions
  -- -------------------------------------------------------------------------
  nps_ranked AS (
    SELECT
      nar.respondent_id,
      nad.account_number,
      nar.survey_response_date,
      nar.question_text,
      nar.survey_value,
      nar.survey_comment,
      nar.survey_status,
      nar.survey_source,

      -- Rank responses by date (most recent = 1)
      -- Used to filter for latest response per account
      ROW_NUMBER()
        OVER (
          PARTITION BY nad.account_number
          ORDER BY nar.survey_response_date DESC, nar.nps_id DESC
        ) AS nps_rank,

      -- Get previous NPS score using LAG window function
      -- This allows us to track NPS trends over time
      LAG(nar.survey_value)
        OVER (
          PARTITION BY nad.account_number
          ORDER BY nar.survey_response_date DESC, nar.nps_id DESC
        ) AS previous_nps,
      
      -- Get previous survey date
      LAG(nar.survey_response_date)
        OVER (
          PARTITION BY nad.account_number
          ORDER BY nar.survey_response_date DESC, nar.nps_id DESC
        ) AS previous_nps_date,
      
      -- Get previous survey comment for historical context
      LAG(nar.survey_comment)
        OVER (
          PARTITION BY nad.account_number
          ORDER BY nar.survey_response_date DESC, nar.nps_id DESC
        ) AS previous_survey_comment
        
    FROM `rax-landing.nps_ods.vw_nps_master_extended` AS nar
    INNER JOIN `rax-landing.nps_ods.vw_nps_account_data` AS nad
      ON nar.respondent_id = nad.respondent_id
    LEFT JOIN distinct_rackers AS ar
      ON
        nad.account_number = ar.account_number
        AND UPPER(nad.account_type) = UPPER(ar.account_type)
    WHERE
      -- Filter for the standard NPS question only
      nar.question_text
        LIKE 'How likely are you to recommend Rackspace to a friend or colleague?'
      AND nar.survey_response_date IS NOT NULL
      AND nar.survey_value IS NOT NULL  -- Exclude incomplete responses
  )

-- -------------------------------------------------------------------------
-- Final SELECT: Get latest NPS response per account with historical data
-- -------------------------------------------------------------------------
SELECT
  account_number,
  
  -- Latest NPS survey information
  survey_value AS latest_nps,
  survey_response_date AS latest_nps_date,
  question_text AS latest_question_text,
  survey_comment AS latest_survey_comment,
  survey_status AS latest_survey_status,
  survey_source AS latest_survey_source,

  -- Previous NPS information for trend analysis
  previous_nps,
  previous_nps_date,
  previous_survey_comment
  
FROM nps_ranked
WHERE nps_rank = 1  -- Only get the most recent response per account
ORDER BY
  account_number,
  latest_nps_date DESC;


-- ============================================================================
-- COMPASS Test Data - Scheduled Query
-- ============================================================================
-- Purpose: Creates COMPASS test dataset with integrated NPS data
-- Schedule: Run daily after nps_survey_data refresh
-- Dependencies:
--   - rax-enterprisebi.dataform.persona_program
--   - rax-datascience-dev.compass.nps_survey_data (created above)
-- Output: rax-datascience-dev.compass.compass_test
-- Notes: Filtered for specific account managers (test/pilot group)
-- ============================================================================

CREATE OR REPLACE TABLE `rax-datascience-dev.compass.compass_test` AS
SELECT
  -- -------------------------------------------------------------------------
  -- Account identification and metadata
  -- -------------------------------------------------------------------------
  p.account_number,
  p.account_status,
  p.account_name,
  p.line_of_business,
  p.account_manager,
  p.account_region,
  p.company_owner,
  
  -- -------------------------------------------------------------------------
  -- Account metrics (rounded for consistency)
  -- -------------------------------------------------------------------------
  ROUND(p.acc_tenure_in_months, 0) AS acc_tenure_in_months,
  p.current_products,
  p.recommended_products,
  
  -- Financial metrics
  ROUND(p.average_invoiced_last_12_months, 2) AS average_invoiced_last_12_months,
  ROUND(p.avg_invoiced_in_last_6_months_vs_prior_6_months, 2) AS avg_invoiced_in_last_6_months_vs_prior_6_months,
  ROUND(p.avg_invoiced_in_last_3_months_vs_prior_3_months, 2) AS avg_invoiced_in_last_3_months_vs_prior_3_months,
  ROUND(p.pct_of_invoice_bandwidth_overages, 2) AS pct_of_invoice_bandwidth_overages,
  
  -- -------------------------------------------------------------------------
  -- NPS scores from survey data (LEFT JOIN - may be NULL if no survey exists)
  -- -------------------------------------------------------------------------
  ROUND(CAST(nps.latest_nps AS INT64), 0) AS current_nps,
  ROUND(CAST(nps.previous_nps AS INT64), 0) AS previous_nps,
  
  -- -------------------------------------------------------------------------
  -- Device and contract metrics
  -- -------------------------------------------------------------------------
  ROUND(p.pct_devices_in_contract, 2) AS pct_devices_in_contract,
  ROUND(p.average_active_device_tenure_months, 2) AS average_active_device_tenure_months,
  
  -- -------------------------------------------------------------------------
  -- Churn and growth predictions
  -- -------------------------------------------------------------------------
  ROUND(p.probability_of_churn, 2) AS probability_of_churn,
  ROUND(p.probability_of_growth, 2) AS probability_of_growth,
  
  -- -------------------------------------------------------------------------
  -- Customer segmentation
  -- -------------------------------------------------------------------------
  p.customer_macro_segment,
  p.customer_micro_segment1,
  p.account_owner_segment,
  
  -- -------------------------------------------------------------------------
  -- Additional metrics and metadata
  -- -------------------------------------------------------------------------
  p.number_active_devices,
  p.churn_risk_group,
  p.updated_on

FROM `rax-enterprisebi.dataform.persona_program` p

-- Join with NPS survey data (LEFT JOIN to include accounts without surveys)
LEFT JOIN `rax-datascience-dev.compass.nps_survey_data` nps
  ON p.account_number = CAST(nps.account_number AS INT64)

WHERE
  -- Only get the most recent data snapshot
  p.updated_on = (SELECT MAX(updated_on) FROM `rax-enterprisebi.dataform.persona_program`)
  
  -- Filter for pilot/test account managers
  -- TODO: Remove or expand this filter for production deployment
  AND p.account_manager IN (
    'Joe Wiese',
    'Jen Ianniello',
    'George Sepulveda',
    'Tony Long',
    'Erica Rodriguez',
    'Christian Wolfe'
  );

-- ============================================================================
-- Scheduled Query Configuration Notes
-- ============================================================================
-- Recommended Schedule: Daily at 2:00 AM (after persona_program refresh)
-- Notification: Email on failure
-- Retry Policy: 3 retries with exponential backoff
-- Timeout: 10 minutes
-- 
-- To create this as a scheduled query in BigQuery:
-- 1. Go to BigQuery Console → Scheduled Queries
-- 2. Click "Create Scheduled Query"
-- 3. Paste this SQL
-- 4. Set schedule: "0 2 * * *" (daily at 2 AM)
-- 5. Set destination dataset: rax-datascience-dev.compass
-- 6. Enable email notifications for failures
-- 7. Set service account with appropriate permissions
-- ============================================================================
