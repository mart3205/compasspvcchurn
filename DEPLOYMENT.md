# Cloud Run Deployment Guide

## Prerequisites

1. **Google Cloud Project** with billing enabled
2. **gcloud CLI** installed and authenticated
3. **Required APIs** (automatically enabled by deployment scripts):
   - Cloud Run API
   - Cloud Build API
   - BigQuery API
   - Vertex AI API
4. **BigQuery Setup**:
   - A table with churn analysis data

**Note**: No BigQuery remote model needed! The application calls Vertex AI directly.

## Quick Deployment

### Option 1: Using the deployment script (Recommended)

1. Edit the deployment script for your platform:
   - **Linux/Mac**: Edit `deploy.sh`
   - **Windows PowerShell**: Edit `deploy.ps1`
   - **Windows CMD**: Edit `deploy.cmd`

   Update these variables:
   ```bash
   PROJECT_ID="your-gcp-project-id"
   TABLE_ID="your-project.dataset.table"
   GEMINI_MODEL="gemini-2.0-flash"
   VERTEX_LOCATION="us-central1"
   ```

2. Run the deployment script:
   ```bash
   # Linux/Mac
   chmod +x deploy.sh
   ./deploy.sh
   
   # Windows PowerShell (VS Code)
   ./deploy.ps1
   
   # Windows CMD
   deploy.cmd
   ```

The script will automatically:
- Enable required APIs
- Create a dedicated service account (`compass-cloudrun-sa`)
- Grant minimal required permissions
- Deploy to Cloud Run with proper configuration

### Option 2: Manual deployment

1. **Set your GCP project**:
   ```bash
   gcloud config set project YOUR_PROJECT_ID
   ```

2. **Enable required APIs**:
   ```bash
   gcloud services enable cloudbuild.googleapis.com
   gcloud services enable run.googleapis.com
   gcloud services enable bigquery.googleapis.com
   gcloud services enable aiplatform.googleapis.com
   ```

3. **Create dedicated service account**:
   ```bash
   gcloud iam service-accounts create compass-cloudrun-sa \
     --display-name="Compass Cloud Run Service Account"
   ```

4. **Grant required permissions**:
   ```bash
   gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
     --member="serviceAccount:compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com" \
     --role="roles/bigquery.dataViewer"
   
   gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
     --member="serviceAccount:compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com" \
     --role="roles/bigquery.jobUser"
   
   gcloud projects add-iam-policy-binding YOUR_PROJECT_ID \
     --member="serviceAccount:compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com" \
     --role="roles/aiplatform.user"
   ```

5. **Deploy to Cloud Run**:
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
     --max-instances 10 \
     --set-env-vars "PROJECT_ID=YOUR_PROJECT_ID,TABLE_ID=your-project.dataset.table,GEMINI_MODEL=gemini-2.0-flash,VERTEX_LOCATION=us-central1"
   ```

## Environment Variables

The application requires these environment variables (set via `--set-env-vars`):

| Variable | Description | Example |
|----------|-------------|---------|
| `PROJECT_ID` | Your GCP project ID | `my-project-123` |
| `TABLE_ID` | BigQuery table (project.dataset.table) | `my-project.dataset.churn_data` |
| `GEMINI_MODEL` | Gemini model name | `gemini-2.0-flash` |
| `VERTEX_LOCATION` | Vertex AI region | `us-central1` |

**Available Gemini Models**:
- `gemini-2.0-flash` - Latest, fastest (recommended)
- `gemini-1.5-flash` - Fast and efficient
- `gemini-1.5-pro` - More capable, slower

## Security & Service Accounts

### ✅ Recommended Approach (Production)

The deployment scripts create a **dedicated service account** with minimal permissions:

- **Service Account**: `compass-cloudrun-sa@PROJECT_ID.iam.gserviceaccount.com`
- **Permissions**: Only BigQuery read access and Vertex AI usage
- **Credentials**: Managed automatically by Cloud Run (no JSON keys)

### 🔐 How Authentication Works

**Local Development**:
```bash
# Use your personal credentials
gcloud auth application-default login

# Use .env file for configuration
cp .env.example .env
# Edit .env with your values
```

**Cloud Run Production**:
- Service account assigned at deployment time
- Environment variables injected via `--set-env-vars`
- No `.env` file needed
- No JSON keys stored anywhere

## Post-Deployment

### Test the deployment

1. Get your service URL:
   ```bash
   gcloud run services describe compass-churn-analysis --region us-central1 --format 'value(status.url)'
   ```

2. Visit the URL in your browser

3. Test with an account number from your BigQuery table

### Monitor logs

```bash
gcloud run logs tail compass-churn-analysis --region us-central1
```

### View service details

```bash
gcloud run services describe compass-churn-analysis --region us-central1
```

## Configuration Options

### Memory and CPU

Adjust based on your needs:
- `--memory`: 512Mi, 1Gi, 2Gi, 4Gi
- `--cpu`: 1, 2, 4

### Scaling

- `--min-instances`: Minimum number of instances (default: 0)
- `--max-instances`: Maximum number of instances (default: 100)

### Timeout

- `--timeout`: Maximum request timeout in seconds (default: 300, max: 3600)

### Authentication

For internal use only, remove `--allow-unauthenticated` and add:
```bash
--no-allow-unauthenticated
```

Then grant access to specific users:
```bash
gcloud run services add-iam-policy-binding compass-churn-analysis \
  --region us-central1 \
  --member="user:email@example.com" \
  --role="roles/run.invoker"
```

## Troubleshooting

### Build fails

Check that all files are present:
- `Dockerfile`
- `requirements.txt`
- `server.py`
- `llm_query.py`
- `web/` directory with all assets

### Service fails to start

1. Check logs:
   ```bash
   gcloud run logs tail compass-churn-analysis --region us-central1
   ```

2. Verify environment variables are set correctly

3. Ensure BigQuery table exists and is accessible

### Permission errors

The deployment scripts handle permissions automatically. If you see permission errors:

1. Verify the service account was created:
   ```bash
   gcloud iam service-accounts describe compass-cloudrun-sa@YOUR_PROJECT_ID.iam.gserviceaccount.com
   ```

2. Check that the service account is assigned to the Cloud Run service:
   ```bash
   gcloud run services describe compass-churn-analysis --region us-central1 --format="value(spec.template.spec.serviceAccountName)"
   ```

3. Re-run the deployment script to ensure all permissions are granted

### "No records found"

- Verify the account number exists in your BigQuery table
- Check that `TABLE_ID` environment variable is correct format: `project.dataset.table`

### Vertex AI errors

- Verify `aiplatform.googleapis.com` is enabled
- Check service account has `roles/aiplatform.user`
- Verify `GEMINI_MODEL` name is correct

## Cost Optimization

1. **Set min-instances to 0** for development (cold starts acceptable)
2. **Enable request caching** (already implemented in the code)
3. **Set appropriate max-instances** to control costs
4. **Monitor usage** in Cloud Console

## Updating the Service

To deploy updates:

```bash
gcloud run deploy compass-churn-analysis --source . --region us-central1
```

Cloud Run will automatically build and deploy the new version.

## Local Testing

Before deploying, test locally:

1. Create a `.env` file:
   ```
   PROJECT_ID=your-project-id
   TABLE_ID=your-project.dataset.table
   GEMINI_MODEL=gemini-2.0-flash
   VERTEX_LOCATION=us-central1
   ```

2. Authenticate:
   ```bash
   gcloud auth application-default login
   ```

3. Install dependencies:
   ```bash
   pip install -r requirements.txt
   ```

4. Run locally:
   ```bash
   python server.py
   ```

5. Visit `http://localhost:8080`