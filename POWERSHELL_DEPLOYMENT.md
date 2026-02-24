# PowerShell Deployment Guide (VS Code)

## Quick Start for Windows PowerShell Users

This guide is specifically for deploying COMPASS Churn Analysis using PowerShell in Visual Studio Code.

---

## Prerequisites

1. **PowerShell 7+** (recommended) or Windows PowerShell 5.1
2. **gcloud CLI** installed and in PATH
3. **Visual Studio Code** with PowerShell extension (optional but recommended)

### Check PowerShell Version
```powershell
$PSVersionTable.PSVersion
```

### Check gcloud Installation
```powershell
gcloud --version
```

---

## Deployment Steps

### 1. Open Project in VS Code

```powershell
# Navigate to project directory
cd path\to\compass-churn-analysis

# Open in VS Code
code .
```

### 2. Configure Deployment

Edit `deploy.ps1` and update these variables:

```powershell
$PROJECT_ID = "your-gcp-project-id"
$TABLE_ID = "your-project.your-dataset.your-table"
$GEMINI_MODEL = "gemini-2.0-flash"
$VERTEX_LOCATION = "us-central1"
```

### 3. Set Execution Policy (If Needed)

If you get an execution policy error:

```powershell
# Check current policy
Get-ExecutionPolicy

# Set policy for current user (recommended)
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser

# Or bypass for this session only
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
```

### 4. Run Deployment

In VS Code terminal (PowerShell):

```powershell
./deploy.ps1
```

Or with explicit PowerShell:

```powershell
pwsh ./deploy.ps1
```

---

## What the Script Does

1. ✅ Validates gcloud CLI is installed
2. ✅ Sets active GCP project
3. ✅ Enables required APIs (Cloud Run, BigQuery, Vertex AI)
4. ✅ Creates dedicated service account (`compass-cloudrun-sa`)
5. ✅ Grants minimal required permissions
6. ✅ Deploys to Cloud Run with proper configuration
7. ✅ Displays service URL

---

## Troubleshooting

### "Cannot be loaded because running scripts is disabled"

**Solution**: Set execution policy
```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

### "gcloud: The term 'gcloud' is not recognized"

**Solution**: Add gcloud to PATH or use full path
```powershell
# Find gcloud installation
where.exe gcloud

# Or use full path
& "C:\Program Files (x86)\Google\Cloud SDK\google-cloud-sdk\bin\gcloud.cmd" --version
```

### Script runs but colors don't show

**Solution**: Use Windows Terminal or VS Code integrated terminal (not CMD)

### Permission denied errors during deployment

**Solution**: The script handles permissions automatically. If errors persist:
```powershell
# Verify you're authenticated
gcloud auth list

# Re-authenticate if needed
gcloud auth login
```

---

## VS Code Integration

### Recommended Extensions

1. **PowerShell** (ms-vscode.powershell)
2. **Google Cloud Code** (googlecloudtools.cloudcode)

### Run from VS Code

1. Open `deploy.ps1` in VS Code
2. Press `F5` to run with debugger, or
3. Right-click → "Run Selection" in terminal

### Terminal Configuration

Set PowerShell as default terminal in VS Code:

1. Press `Ctrl+Shift+P`
2. Type "Terminal: Select Default Profile"
3. Choose "PowerShell"

---

## Script Features

### Color Output
The script uses ANSI color codes for better readability:
- 🔵 Blue: Information messages
- 🟢 Green: Success messages
- 🔴 Red: Error messages

### Error Handling
- Checks for gcloud CLI installation
- Validates service account creation
- Provides clear error messages

### Idempotent Operations
- Safe to run multiple times
- Skips service account creation if it exists
- Updates existing deployment

---

## Alternative: Manual Commands

If you prefer to run commands manually in PowerShell:

```powershell
# Set variables
$PROJECT_ID = "your-project-id"
$SERVICE_ACCOUNT = "compass-cloudrun-sa@$PROJECT_ID.iam.gserviceaccount.com"

# Set project
gcloud config set project $PROJECT_ID

# Enable APIs
gcloud services enable cloudbuild.googleapis.com
gcloud services enable run.googleapis.com
gcloud services enable bigquery.googleapis.com
gcloud services enable aiplatform.googleapis.com

# Create service account
gcloud iam service-accounts create compass-cloudrun-sa `
    --display-name="Compass Cloud Run Service Account"

# Grant permissions
gcloud projects add-iam-policy-binding $PROJECT_ID `
    --member="serviceAccount:$SERVICE_ACCOUNT" `
    --role="roles/bigquery.dataViewer"

gcloud projects add-iam-policy-binding $PROJECT_ID `
    --member="serviceAccount:$SERVICE_ACCOUNT" `
    --role="roles/bigquery.jobUser"

gcloud projects add-iam-policy-binding $PROJECT_ID `
    --member="serviceAccount:$SERVICE_ACCOUNT" `
    --role="roles/aiplatform.user"

# Deploy
gcloud run deploy compass-churn-analysis `
    --source . `
    --platform managed `
    --region us-central1 `
    --allow-unauthenticated `
    --service-account $SERVICE_ACCOUNT `
    --memory 1Gi `
    --cpu 1 `
    --timeout 300 `
    --max-instances 10 `
    --set-env-vars "PROJECT_ID=$PROJECT_ID,TABLE_ID=your-project.dataset.table,GEMINI_MODEL=gemini-2.0-flash,VERTEX_LOCATION=us-central1"
```

---

## Post-Deployment

### View Service URL
```powershell
gcloud run services describe compass-churn-analysis --region us-central1 --format "value(status.url)"
```

### Monitor Logs
```powershell
gcloud run logs tail compass-churn-analysis --region us-central1
```

### Test the Service
```powershell
$SERVICE_URL = gcloud run services describe compass-churn-analysis --region us-central1 --format "value(status.url)"
Start-Process $SERVICE_URL
```

---

## Comparison: PowerShell vs CMD vs Bash

| Feature | deploy.ps1 | deploy.cmd | deploy.sh |
|---------|-----------|-----------|-----------|
| **Platform** | Windows | Windows | Linux/Mac |
| **Shell** | PowerShell | CMD | Bash |
| **Colors** | ✅ Yes | ❌ No | ✅ Yes |
| **Variables** | `$VAR` | `%VAR%` | `$VAR` |
| **Line Continuation** | `` ` `` | `^` | `\` |
| **Error Handling** | Advanced | Basic | Advanced |
| **VS Code Integration** | ✅ Excellent | ⚠️ Limited | ✅ Excellent |

---

## Best Practices

1. **Use PowerShell 7+** for best compatibility
2. **Run in VS Code terminal** for better experience
3. **Keep scripts in version control** (but not with real credentials)
4. **Test locally first** before deploying to production
5. **Review script output** for any warnings or errors

---

## Quick Reference

### Common Commands

```powershell
# Check deployment status
gcloud run services list

# View service details
gcloud run services describe compass-churn-analysis --region us-central1

# Update service
./deploy.ps1  # Re-run to update

# Delete service
gcloud run services delete compass-churn-analysis --region us-central1

# View logs
gcloud run logs tail compass-churn-analysis --region us-central1 --limit 50
```

---

## Summary

The PowerShell deployment script (`deploy.ps1`) provides:

✅ **Windows-native** deployment experience  
✅ **VS Code integration** for seamless development  
✅ **Color output** for better readability  
✅ **Error handling** with clear messages  
✅ **Idempotent** operations (safe to re-run)  
✅ **Automated** service account creation and permissions  

**Ready to deploy!** 🚀