# COMPASS - AI Churn Analysis

## Quick Deployment to Cloud Run

Deploy this AI-powered churn analysis application to Google Cloud Run in 5 minutes.

---

## What This Does

- Takes an account number as input
- Queries BigQuery for customer data  
- Uses Gemini AI (Vertex AI API) to generate churn analysis
- Displays structured reports with actionable insights

---

## Step 1: Configure Your Project

Edit the deployment script for your platform:

- **Linux/Mac**: Edit `deploy.sh`
- **Windows PowerShell (VS Code)**: Edit `deploy.ps1`
- **Windows CMD**: Edit `deploy.cmd`

Update these values:
```bash
PROJECT_ID=your-gcp-project-id
TABLE_ID=your-project.your-dataset.your-table
GEMINI_MODEL=gemini-2.0-flash  # or gemini-1.5-flash
VERTEX_LOCATION=us-central1
```

## Step 2: Deploy

**Linux/Mac**:
```bash
chmod +x deploy.sh
./deploy.sh
```

**Windows PowerShell (VS Code)**:
```powershell
./deploy.ps1
```

**Windows CMD**:
```cmd
deploy.cmd
```

The deployment script will automatically:
- Enable required APIs (Cloud Run, BigQuery, Vertex AI)
- Create dedicated service account (`compass-cloudrun-sa`)
- Grant minimal required permissions
- Deploy to Cloud Run with proper configuration

**Manual deployment** (if needed):
```bash
gcloud run deploy compass-churn-analysis \
  --source . \
  --platform managed \
  --region us-central1 \
  --allow-unauthenticated \
  --service-account compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com \
  --memory 1Gi \
  --cpu 1 \
  --timeout 300 \
  --set-env-vars "PROJECT_ID=your-project,TABLE_ID=your-project.dataset.table,GEMINI_MODEL=gemini-2.0-flash,VERTEX_LOCATION=us-central1"
```

## Step 3: Test

1. The deployment will output a URL like: `https://compass-churn-analysis-xxxxx-uc.a.run.app`
2. Open it in your browser
3. Enter an account number from your BigQuery table
4. Click "Analyze"

## Troubleshooting

### "Permission denied" error
The deployment script handles permissions automatically. If you still see errors, check that:
- Your BigQuery table exists and is accessible
- The service account was created: `compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com`

### "No records found"
- Verify account number exists in your table
- Check TABLE_ID is correct format: `project.dataset.table`

### Build fails
- Ensure you're in the project root directory
- Check all files exist: `Dockerfile`, `requirements.txt`, `server.py`, `llm_query.py`, `web/`

## What's Deployed?

✅ Flask web server with Gunicorn  
✅ BigQuery integration  
✅ Gemini AI analysis via Vertex AI API (direct)  
✅ Responsive web UI  
✅ In-memory caching (5 min TTL)  
✅ Auto-scaling (0-10 instances)  
✅ 300s timeout for long queries  
✅ Dedicated service account with minimal permissions

## Next Steps

- **Monitor logs**: `gcloud run logs tail compass-churn-analysis --region us-central1`
- **Update service**: Re-run deployment script to deploy changes
- **Detailed guide**: See [DEPLOYMENT.md](DEPLOYMENT.md) for advanced configuration
- **Full documentation**: See [README.md](README.md) for complete reference

## Cost Estimate

Typical costs (us-central1):
- Cloud Run: ~$0.00002400/vCPU-second, ~$0.00000250/GiB-second
- BigQuery: $5/TB scanned (with query cache)
- Vertex AI (Gemini): ~$0.00025/1K input characters, ~$0.00075/1K output

With caching, expect low costs for moderate usage.

---

## Documentation

- **QUICKSTART.md** (this file) - Quick deployment guide
- **[DEPLOYMENT.md](DEPLOYMENT.md)** - Detailed deployment and configuration
- **[README.md](README.md)** - Complete project documentation