# COMPASS - AI Churn Analysis

An AI-powered churn analysis tool that uses BigQuery and Gemini (via Vertex AI) to provide executive-level insights on customer churn risk.

## Features

- 🎯 **Real-time Analysis**: Query BigQuery and generate AI-powered churn analysis on demand
- 🤖 **Gemini Integration**: Uses Gemini Flash model via Vertex AI API (direct)
- 📊 **Structured Reports**: Generates consistent, formatted reports with:
  - Client Profile
  - Churn Risk Level
  - Risk Explanation
  - Recommended Actions
  - Email Draft for Account Manager
- ⚡ **Performance Optimized**: 
  - In-memory caching (5-minute TTL)
  - Connection pooling
  - Detailed performance metrics
- 🎨 **Modern UI**: Clean, responsive interface with real-time feedback

## Architecture

```
User Input (Account Number)
    ↓
Flask Web Server
    ↓
BigQuery Query
    └─ Fetch account data
    ↓
Vertex AI API
    └─ Call Gemini directly
    ↓
Structured Response
    ↓
Web UI Display
```

## Prerequisites

- Google Cloud Project with billing enabled
- BigQuery dataset with churn data
- Vertex AI API enabled
- gcloud CLI installed (for deployment)

## Quick Start

### 1. Local Development

1. **Clone and setup**:
   ```bash
   # Copy environment template
   cp .env.example .env
   
   # Edit .env with your values
   # PROJECT_ID=your-project-id
   # TABLE_ID=your-project.dataset.table
   # GEMINI_MODEL=gemini-2.0-flash
   ```

2. **Install dependencies**:
   ```bash
   pip install -r requirements.txt
   ```

3. **Authenticate with Google Cloud**:
   ```bash
   gcloud auth application-default login
   ```

4. **Run locally**:
   ```bash
   python server.py
   ```

5. **Access the app**:
   Open `http://localhost:8080` in your browser

### 2. Deploy to Cloud Run

**Quick deployment**: See [QUICKSTART.md](QUICKSTART.md) for 5-minute guide

**Detailed deployment**: See [DEPLOYMENT.md](DEPLOYMENT.md) for comprehensive instructions

#### Linux/Mac:
```bash
# Edit deploy.sh with your configuration
chmod +x deploy.sh
./deploy.sh
```

#### Windows PowerShell (VS Code):
```powershell
# Edit deploy.ps1 with your configuration
./deploy.ps1
```

#### Windows CMD:
```cmd
REM Edit deploy.cmd with your configuration
deploy.cmd
```

See [DEPLOYMENT.md](DEPLOYMENT.md) for detailed deployment instructions.

## Vertex AI Setup

### Enable Vertex AI API

```bash
gcloud services enable aiplatform.googleapis.com
```

### Grant Permissions

```bash
# Get your project number
PROJECT_NUMBER=$(gcloud projects describe YOUR_PROJECT_ID --format="value(projectNumber)")

# Grant Vertex AI User role to Cloud Run service account
gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
  --member="serviceAccount:${PROJECT_NUMBER}-compute@developer.gserviceaccount.com" \
  --role="roles/aiplatform.user"
```

**Note**: No BigQuery remote model needed! The application calls Vertex AI directly.

### Required Table Schema

Your BigQuery table should include these fields:
- `account_number` (INT64)
- `account_name` (STRING)
- `account_region` (STRING)
- `company_owner` (STRING)
- `account_manager` (STRING)
- `current_products` (STRING)
- `recommended_products` (STRING)
- `probability_of_churn` (FLOAT64)
- `churn_risk_group` (STRING)
- `customer_macro_segment` (STRING)
- `customer_micro_segment1` (STRING)
- `probability_of_growth` (FLOAT64)
- `number_active_devices` (INT64)
- `line_of_business` (STRING)
- `acc_tenure_in_months` (INT64)
- `average_invoiced_last_12_months` (FLOAT64)
- `avg_invoiced_in_last_6_months_vs_prior_6_months` (FLOAT64)
- `pct_of_invoice_bandwidth_overages` (FLOAT64)
- `current_nps` (FLOAT64)
- `previous_nps` (FLOAT64)
- `pct_devices_in_contract` (FLOAT64)
- `average_active_device_tenure_months` (FLOAT64)
- `updated_on` (TIMESTAMP)

## API Endpoints

### `GET /`
Serves the web UI

### `GET /api/analyze?account_number={number}`
Analyzes churn risk for the specified account

**Parameters:**
- `account_number` (required): Integer account number

**Response:**
```json
{
  "account_number": 1859,
  "analysis": "**client profile:**\n...",
  "fields": {
    "account_name": "Example Corp",
    "probability_of_churn": 0.75,
    ...
  }
}
```

## Performance Features

- **Caching**: 5-minute in-memory cache for repeated queries
- **Connection Pooling**: Reuses BigQuery client connections
- **Detailed Timing**: Logs performance breakdown for each request
- **Optimized Queries**: Uses query cache and parameterized queries

## Environment Variables

| Variable | Description | Example |
|----------|-------------|---------|
| `PROJECT_ID` | GCP Project ID | `my-project-123` |
| `TABLE_ID` | BigQuery table | `my-project.dataset.churn_data` |
| `GEMINI_MODEL` | Gemini model name | `gemini-2.0-flash` |
| `PORT` | Server port (optional) | `8080` |

## Project Structure

```
.
├── server.py              # Flask web server
├── llm_query.py          # BigQuery + Gemini integration
├── requirements.txt      # Python dependencies
├── Dockerfile           # Container configuration
├── deploy.sh            # Linux/Mac deployment script
├── deploy.cmd           # Windows deployment script
├── .env.example         # Environment template
├── DEPLOYMENT.md        # Detailed deployment guide
└── web/                 # Frontend assets
    ├── index.html       # Main UI
    ├── app.js          # Client-side logic
    ├── styles.css      # Styling
    └── assets/         # Images and icons
```

## Monitoring

### View Logs (Cloud Run)
```bash
gcloud run logs tail compass-churn-analysis --region us-central1
```

### Performance Metrics
The application logs detailed performance breakdowns:
- BigQuery client initialization
- Query execution time
- Data processing time
- Cache operations
- Total response time

## Troubleshooting

### "No records found"
- Verify the account number exists in your BigQuery table
- Check that `TABLE_ID` environment variable is correct

### "Permission denied"
- Ensure the service account has BigQuery permissions: `roles/bigquery.dataViewer` and `roles/bigquery.jobUser`
- Ensure the service account has Vertex AI permission: `roles/aiplatform.user`

### Slow responses
- Check BigQuery query performance
- Verify Vertex AI API is responding quickly
- Review Cloud Run instance configuration (CPU/memory)
- Check Vertex AI API quotas

### Cache issues
- Cache TTL is 5 minutes
- Cache is in-memory (cleared on restart)
- Maximum 100 cached entries

## Security Considerations

- **Authentication**: By default, the service is public. For production, enable authentication
- **Input Validation**: Account numbers are validated as positive integers
- **Rate Limiting**: Consider adding rate limiting for production use
- **Data Access**: Service account needs minimal BigQuery permissions

## Cost Optimization

1. **Caching**: Reduces BigQuery and Gemini API calls
2. **Min Instances**: Set to 0 for development (accepts cold starts)
3. **Query Optimization**: Uses parameterized queries and query cache
4. **Resource Limits**: Configure appropriate CPU/memory for your workload

## License

[Your License Here]

## Support

For issues or questions, please contact [Your Contact Info]
