#!/bin/bash

# Cloud Run Deployment Script for COMPASS Churn Analysis

#!/usr/bin/env bash
set -euo pipefail

# ===== Configuration - UPDATE THESE VALUES =====
PROJECT_ID="rax-datascience-dev"
REGION="us-central1"
SERVICE_NAME="compass-churn-analysis"
TABLE_ID="rax-datascience-dev.compass.compass_test"
GEMINI_MODEL="gemini-2.5-flash"
VERTEX_LOCATION="us-central1"
SERVICE_ACCOUNT="compass-cloudrun-sa@${PROJECT_ID}.iam.gserviceaccount.com"

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 Starting Cloud Run Deployment${NC}"
echo "================================================"

# Check if gcloud is installed
if ! command -v gcloud &> /dev/null; then
    echo -e "${RED}❌ gcloud CLI is not installed. Please install it first.${NC}"
    exit 1
fi

# Set the project
echo -e "${BLUE}📋 Setting GCP project to: ${PROJECT_ID}${NC}"
gcloud config set project ${PROJECT_ID}

# Enable required APIs
echo -e "${BLUE}🔧 Enabling required APIs...${NC}"
gcloud services enable cloudbuild.googleapis.com
gcloud services enable run.googleapis.com
gcloud services enable bigquery.googleapis.com
gcloud services enable aiplatform.googleapis.com

# Create service account if it doesn't exist
echo -e "${BLUE}🔐 Creating service account...${NC}"
if ! gcloud iam service-accounts describe compass-cloudrun-sa@${PROJECT_ID}.iam.gserviceaccount.com &>/dev/null; then
    gcloud iam service-accounts create compass-cloudrun-sa \
        --display-name="Compass Cloud Run Service Account"
    echo -e "${GREEN}✅ Service account created${NC}"
else
    echo -e "${GREEN}✅ Service account already exists${NC}"
fi

# Grant required permissions
echo -e "${BLUE}🔑 Granting permissions...${NC}"
gcloud projects add-iam-policy-binding ${PROJECT_ID} \
    --member="serviceAccount:compass-cloudrun-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataViewer"

gcloud projects add-iam-policy-binding ${PROJECT_ID} \
    --member="serviceAccount:compass-cloudrun-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
    --role="roles/bigquery.jobUser"

gcloud projects add-iam-policy-binding ${PROJECT_ID} \
    --member="serviceAccount:compass-cloudrun-sa@${PROJECT_ID}.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

# Build and deploy to Cloud Run
echo -e "${BLUE}🏗️  Building and deploying to Cloud Run...${NC}"
gcloud run deploy ${SERVICE_NAME} \
  --source . \
  --platform managed \
  --region ${REGION} \
  --allow-unauthenticated \
  --service-account ${SERVICE_ACCOUNT} \
  --memory 1Gi \
  --cpu 1 \
  --timeout 300 \
  --max-instances 10 \
  --set-env-vars "PROJECT_ID=${PROJECT_ID},TABLE_ID=${TABLE_ID},GEMINI_MODEL=${GEMINI_MODEL},VERTEX_LOCATION=${VERTEX_LOCATION}"

# Get the service URL
SERVICE_URL=$(gcloud run services describe ${SERVICE_NAME} --region ${REGION} --format 'value(status.url)')

echo ""
echo "================================================"
echo -e "${GREEN}✅ Deployment Complete!${NC}"
echo -e "${GREEN}🌐 Service URL: ${SERVICE_URL}${NC}"
echo "================================================"
echo ""
echo "Next steps:"
echo "1. Visit ${SERVICE_URL} to access the application"
echo "2. Test with an account number"
echo "3. Monitor logs: gcloud run logs tail ${SERVICE_NAME} --region ${REGION}"
