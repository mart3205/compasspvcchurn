@echo off
setlocal enabledelayedexpansion
REM Cloud Run Deployment Script for COMPASS Churn Analysis (Windows)

REM ===== Configuration - UPDATE THESE VALUES =====
set PROJECT_ID=rax-datascience-dev
set REGION=us-central1
set SERVICE_NAME=compass-churn-analysis
set TABLE_ID=rax-datascience-dev.compass.compass_test
set GEMINI_MODEL=gemini-2.5-flash
set VERTEX_LOCATION=us-central1
set SERVICE_ACCOUNT=compass-cloudrun-sa@%PROJECT_ID%.iam.gserviceaccount.com

echo.
echo ========================================
echo   Cloud Run Deployment
echo ========================================
echo.

REM Check if gcloud is installed
where gcloud >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo ERROR: gcloud CLI is not installed. Please install it first.
    exit /b 1
)

REM Set the project
echo Setting GCP project to: %PROJECT_ID%
gcloud config set project %PROJECT_ID%

REM Enable required APIs
echo.
echo Enabling required APIs...
gcloud services enable cloudbuild.googleapis.com
gcloud services enable run.googleapis.com
gcloud services enable bigquery.googleapis.com
gcloud services enable aiplatform.googleapis.com

REM Create service account if it doesn't exist
echo.
echo Creating service account...
gcloud iam service-accounts describe compass-cloudrun-sa@%PROJECT_ID%.iam.gserviceaccount.com >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    gcloud iam service-accounts create compass-cloudrun-sa ^
        --display-name="Compass Cloud Run Service Account"
    echo Service account created
) else (
    echo Service account already exists
)

REM Grant required permissions
echo.
echo Granting permissions...
gcloud projects add-iam-policy-binding %PROJECT_ID% ^
    --member="serviceAccount:compass-cloudrun-sa@%PROJECT_ID%.iam.gserviceaccount.com" ^
    --role="roles/bigquery.dataViewer"

gcloud projects add-iam-policy-binding %PROJECT_ID% ^
    --member="serviceAccount:compass-cloudrun-sa@%PROJECT_ID%.iam.gserviceaccount.com" ^
    --role="roles/bigquery.jobUser"

gcloud projects add-iam-policy-binding %PROJECT_ID% ^
    --member="serviceAccount:compass-cloudrun-sa@%PROJECT_ID%.iam.gserviceaccount.com" ^
    --role="roles/aiplatform.user"

REM Build and deploy to Cloud Run
echo.
echo Building and deploying to Cloud Run...
gcloud run deploy %SERVICE_NAME% ^
  --source . ^
  --platform managed ^
  --region %REGION% ^
  --allow-unauthenticated ^
  --service-account %SERVICE_ACCOUNT% ^
  --memory 1Gi ^
  --cpu 1 ^
  --timeout 300 ^
  --max-instances 10 ^
  --set-env-vars "PROJECT_ID=%PROJECT_ID%,TABLE_ID=%TABLE_ID%,GEMINI_MODEL=%GEMINI_MODEL%,VERTEX_LOCATION=%VERTEX_LOCATION%"

REM Get the service URL
echo.
echo Getting service URL...
for /f "delims=" %%i in ('gcloud run services describe %SERVICE_NAME% --region %REGION% --format "value(status.url)"') do set SERVICE_URL=%%i

echo.
echo ========================================
echo   Deployment Complete!
echo ========================================
echo.
echo Service URL: %SERVICE_URL%
echo.
echo Next steps:
echo 1. Visit %SERVICE_URL% to access the application
echo 2. Test with an account number
echo 3. Monitor logs: gcloud run logs tail %SERVICE_NAME% --region %REGION%
echo.
pause
