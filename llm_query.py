import os
import argparse
import time
from dotenv import load_dotenv
from google.cloud import bigquery
from google import genai
import pandas as pd

# --------------------------------
# Load environment variables
# --------------------------------
load_dotenv()

PROJECT_ID = os.getenv("PROJECT_ID")
TABLE_ID = os.getenv("TABLE_ID")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-2.0-flash")
VERTEX_LOCATION = os.getenv("VERTEX_LOCATION", "us-central1")

if not PROJECT_ID or not TABLE_ID:
    raise ValueError("Missing required environment variables: PROJECT_ID, TABLE_ID")

# --------------------------------
# Global clients (connection pooling)
# --------------------------------
_bq_client = None
_genai_client = None

def get_bigquery_client():
    global _bq_client
    if _bq_client is None:
        _bq_client = bigquery.Client(project=PROJECT_ID)
    return _bq_client

def get_genai_client():
    global _genai_client
    if _genai_client is None:
        _genai_client = genai.Client(
            vertexai=True,
            project=PROJECT_ID,
            location=VERTEX_LOCATION,
            # Using default stable API version instead of v1alpha
        )
    return _genai_client

# --------------------------------
# Query: Get latest account row (without Gemini in SQL)
# --------------------------------
QUERY = f"""
SELECT 
  account_number,
  account_name,
  account_region,
  company_owner,
  account_manager,
  current_products,
  recommended_products,
  ROUND(probability_of_churn, 2) AS probability_of_churn,
  churn_risk_group,
  customer_macro_segment,
  customer_micro_segment1,
  ROUND(probability_of_growth, 2) AS probability_of_growth,
  number_active_devices,
  line_of_business,
  acc_tenure_in_months AS tenure_months,
  average_invoiced_last_12_months,
  avg_invoiced_in_last_6_months_vs_prior_6_months,
  pct_of_invoice_bandwidth_overages,
  current_nps,
  previous_nps,
  pct_devices_in_contract,
  average_active_device_tenure_months,
  updated_on
FROM (
  SELECT
    *,
    ROW_NUMBER() OVER (
      PARTITION BY account_number
      ORDER BY updated_on DESC
    ) AS rn
  FROM `{TABLE_ID}`
  WHERE account_number = @account_number
) t
WHERE rn = 1;
"""

# --------------------------------
# Prompt instruction for Gemini
# --------------------------------
PROMPT_INSTRUCTION = """You are an executive churn analyst. Write a clean, structured report for UI rendering.

Formatting rules:
- Use ONLY the section headers provided below.
- Each section header must be on its own line and end with a colon.
- After each header, write content on the next line(s).
- In the Actions section, use bullet points starting with "- ".
- Do not add extra sections or alternative headers.

**client profile:** using account data and region, tenure, current products and segment
**churn risk level:** Churn risk level using churn probability and segment
**churn risk explanation:** using risk factors like number of active devices, tenure, nps, avg_invoiced_in_last_6_months_vs_prior_6_months ratio, overages which are features of the churn prediction model
**actions:** Recommend activities to deal with account churn risk level and offer business opportunities
**email draft:** Brief note to account manager
"""

# --------------------------------
# Format account data for Gemini prompt
# --------------------------------
def format_account_data(row_dict: dict) -> str:
    """Format account data into a readable string for Gemini"""
    return f"""
Account Number: {row_dict.get('account_number')}
Account Name: {row_dict.get('account_name')}
Region: {row_dict.get('account_region')}
Company Owner: {row_dict.get('company_owner')}
Account Manager: {row_dict.get('account_manager')}

Current Products: {row_dict.get('current_products')}
Recommended Products: {row_dict.get('recommended_products')}

Churn Metrics:
- Probability of Churn: {row_dict.get('probability_of_churn')}
- Churn Risk Group: {row_dict.get('churn_risk_group')}
- Probability of Growth: {row_dict.get('probability_of_growth')}

Customer Segment:
- Macro Segment: {row_dict.get('customer_macro_segment')}
- Micro Segment: {row_dict.get('customer_micro_segment1')}

Account Details:
- Number of Active Devices: {row_dict.get('number_active_devices')}
- Line of Business: {row_dict.get('line_of_business')}
- Tenure (months): {row_dict.get('tenure_months')}
- Average Invoiced Last 12 Months: ${row_dict.get('average_invoiced_last_12_months', 0):,.2f}
- Avg Invoiced Last 6 Months vs Prior 6 Months Ratio: {row_dict.get('avg_invoiced_in_last_6_months_vs_prior_6_months')}
- % of Invoice Bandwidth Overages: {row_dict.get('pct_of_invoice_bandwidth_overages')}%

NPS Scores:
- Current NPS: {row_dict.get('current_nps')}
- Previous NPS: {row_dict.get('previous_nps')}

Device Metrics:
- % Devices in Contract: {row_dict.get('pct_devices_in_contract')}%
- Average Active Device Tenure (months): {row_dict.get('average_active_device_tenure_months')}

Last Updated: {row_dict.get('updated_on')}
"""

# --------------------------------
# Call Gemini API with account data
# --------------------------------
def generate_gemini_analysis(account_data: dict) -> str:
    """Call Vertex AI Gemini API to generate churn analysis"""
    import logging
    log = logging.getLogger("llm_query")
    
    t0 = time.time()
    
    # Get Gemini client
    t_client_start = time.time()
    client = get_genai_client()
    t_client = time.time() - t_client_start
    log.info(f"⏱️  Gemini client init: {t_client:.3f}s")
    
    # Format the account data
    formatted_data = format_account_data(account_data)
    
    # Build the complete prompt
    full_prompt = f"{PROMPT_INSTRUCTION}\n\nAccount Data:\n{formatted_data}"
    
    # Call Gemini API with retries
    t_api_start = time.time()
    max_retries = 3
    retry_delay = 1
    
    for attempt in range(max_retries):
        try:
            response = client.models.generate_content(
                model=GEMINI_MODEL,
                contents=full_prompt,
                config={
                    "temperature": 0.2,
                    "max_output_tokens": 2048,
                    "top_p": 0.95,
                }
            )
            
            analysis = response.text
            t_api = time.time() - t_api_start
            log.info(f"⏱️  Gemini API call: {t_api:.3f}s (attempt {attempt + 1})")
            
            total_time = time.time() - t0
            log.info(f"🤖 GEMINI TOTAL: {total_time:.3f}s")
            
            return analysis
            
        except Exception as e:
            if attempt == max_retries - 1:  # Last attempt
                log.error(f"❌ Gemini API error after {max_retries} attempts: {e}")
                raise
            else:
                log.warning(f"⚠️  Gemini API attempt {attempt + 1} failed: {e}, retrying in {retry_delay}s...")
                time.sleep(retry_delay)
                retry_delay *= 2  # Exponential backoff

# --------------------------------
# Main function: Get account data + Gemini analysis
# --------------------------------
def get_latest_account_row(account_number: int) -> pd.DataFrame:
    import logging
    log = logging.getLogger("llm_query")
    
    t0 = time.time()
    
    # Step 1: Get data from BigQuery
    t_bq_start = time.time()
    
    # Timing: Client initialization
    t_client_start = time.time()
    client = get_bigquery_client()
    t_client = time.time() - t_client_start
    log.info(f"⏱️  BigQuery client init: {t_client:.3f}s")

    # Timing: Job config setup
    t_config_start = time.time()
    job_config = bigquery.QueryJobConfig(
        query_parameters=[
            bigquery.ScalarQueryParameter("account_number", "INT64", account_number),
        ],
        use_query_cache=True,
        use_legacy_sql=False,
        maximum_bytes_billed=1*10**9,  # 1GB limit
        priority=bigquery.QueryPriority.INTERACTIVE,
    )
    t_config = time.time() - t_config_start
    log.info(f"⏱️  Job config setup: {t_config:.3f}s")

    # Timing: Query execution
    t_query_start = time.time()
    query_job = client.query(QUERY, job_config=job_config)
    t_query_submit = time.time() - t_query_start
    log.info(f"⏱️  Query submission: {t_query_submit:.3f}s")
    
    # Timing: Wait for results
    t_wait_start = time.time()
    df = query_job.to_dataframe()
    t_wait = time.time() - t_wait_start
    log.info(f"⏱️  Query execution + data fetch: {t_wait:.3f}s")

    t_bq_total = time.time() - t_bq_start
    log.info(f"🔍 BIGQUERY TOTAL: {t_bq_total:.3f}s")
    
    # Step 2: If we have data, call Gemini
    if not df.empty:
        row_dict = df.iloc[0].to_dict()
        
        # Call Gemini API
        gemini_analysis = generate_gemini_analysis(row_dict)
        
        # Add analysis to dataframe
        df['gemini_analysis'] = gemini_analysis
    
    total_time = time.time() - t0
    log.info(f"✅ TOTAL (BigQuery + Gemini): {total_time:.3f}s")

    return df

# --------------------------------
# Main
# --------------------------------
if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Fetch latest account row from BigQuery"
    )
    parser.add_argument("--account-number", required=True, help="Account number (INT64)")

    args = parser.parse_args()
    account_number = int(args.account_number)

    df = get_latest_account_row(account_number)

    if df.empty:
        print(f"No records found for account_number={account_number}")
        raise SystemExit(0)

    pd.set_option("display.max_colwidth", None)
    pd.set_option("display.width", 2000)

    print(df.to_string(index=False))
