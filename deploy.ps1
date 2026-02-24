#!/usr/bin/env pwsh
# Cloud Run Deployment Script for COMPASS Churn Analysis (PowerShell)

# ===== Configuration - UPDATE THESE VALUES =====
$PROJECT_ID = "rax-datascience-dev"
$REGION = "us-central1"
$SERVICE_NAME = "compass-churn-analysis"
$TABLE_ID = "rax-datascience-dev.compass.compass_test"
$GEMINI_MODEL = "gemini-2.5-flash"
$VERTEX_LOCATION = "us-central1"
$SERVICE_ACCOUNT = "compass-cloudrun-sa@$PROJECT_ID.iam.gserviceaccount.com"

# Colors for output
$ESC = [char]27
$GREEN = "$ESC[32m"
$BLUE = "$ESC[34m"
$RED = "$ESC[31m"
$NC = "$ESC[0m"

Write-Host ""
Write-Host "${BLUE}🚀 Starting Cloud Run Deployment${NC}"
Write-Host "================================================"
Write-Host ""

# Check if gcloud is installed
if (-not (Get-Command gcloud -ErrorAction SilentlyContinue)) {
    Write-Host "${RED}❌ gcloud CLI is not installed. Please install it first.${NC}"
    exit 1
}

# Set the project
Write-Host "${BLUE}📋 Setting GCP project to: $PROJECT_ID${NC}"
gcloud config set project $PROJECT_ID


# Build and deploy to Cloud Run
Write-Host ""
Write-Host "${BLUE}🏗️  Building and deploying to Cloud Run...${NC}"
gcloud run deploy $SERVICE_NAME `
    --source . `
    --platform managed `
    --region $REGION `
    --allow-unauthenticated `
    --service-account $SERVICE_ACCOUNT `
    --memory 1Gi `
    --cpu 1 `
    --timeout 300 `
    --max-instances 10 `
    --set-env-vars "PROJECT_ID=$PROJECT_ID,TABLE_ID=$TABLE_ID,GEMINI_MODEL=$GEMINI_MODEL,VERTEX_LOCATION=$VERTEX_LOCATION"

# Get the service URL
Write-Host ""
Write-Host "Getting service URL..."
$SERVICE_URL = gcloud run services describe $SERVICE_NAME --region $REGION --format "value(status.url)"

Write-Host ""
Write-Host "================================================"
Write-Host "${GREEN}✅ Deployment Complete!${NC}"
Write-Host "${GREEN}🌐 Service URL: $SERVICE_URL${NC}"
Write-Host "================================================"
Write-Host ""
Write-Host "Next steps:"
Write-Host "1. Visit $SERVICE_URL to access the application"
Write-Host "2. Test with an account number"
Write-Host "3. Monitor logs: gcloud run logs tail $SERVICE_NAME --region $REGION"
Write-Host ""
