#!/bin/bash

# Exit on error
set -e

# Configuration
REGION="us-central1"
TAG="latest"

# Environment passwords
QA_PASSWORD="qa123"

# Function to validate password
validate_password() {
    local env=$1
    local password=""
    
    # Read password without echoing
    read -s -p "Enter password for $env environment: " password
    echo # New line after password input
    
    case $env in
        qa)
            if [[ "$password" != "$QA_PASSWORD" ]]; then
                echo "❌ Invalid password for QA environment"
                exit 1
            fi
            ;;
    esac
    
    echo "✅ Password verified"
}

# Function to display usage
usage() {
    echo "Usage: $0 ENVIRONMENT"
    echo ""
    echo "ENVIRONMENT can be: dev or qa"
    echo ""
    echo "Examples:"
    echo "  $0 dev    # Deploy to dev environment (zlavox-ai)"
    echo "  $0 qa     # Deploy to qa environment (zlavox-qa)"
}

# Check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check if environment argument is provided
if [ "$#" -ne 1 ]; then
    usage
    exit 1
fi

# Set and validate environment
ENVIRONMENT=$1
if [[ ! "$ENVIRONMENT" =~ ^(dev|qa)$ ]]; then
    echo "Error: Environment must be one of: dev, qa"
    usage
    exit 1
fi

# Set environment-specific project configuration
case "$ENVIRONMENT" in
    "dev")
        PROJECT_ID="zlavox-ai"
        PROJECT_NUMBER="339293333933"
        ;;
    "qa")
        PROJECT_ID="zlavox-qa"
        PROJECT_NUMBER="1073093827343"
        ;;
    *)
        echo "Error: Unknown environment $ENVIRONMENT"
        exit 1
        ;;
esac

# Password validation for qa
if [ "$ENVIRONMENT" = "qa" ]; then
    validate_password "$ENVIRONMENT"
fi

# Set service name and image
SERVICE_NAME="zlavox-sales-agent-${ENVIRONMENT}"
IMAGE="gcr.io/${PROJECT_ID}/${SERVICE_NAME}:${TAG}"

echo "Deploying to $ENVIRONMENT environment..."
echo "Project ID: $PROJECT_ID"
echo "Service: $SERVICE_NAME"
echo "Image: $IMAGE"

# Check for gcloud CLI
if ! command_exists gcloud; then
    echo "Error: gcloud CLI is required. Install from https://cloud.google.com/sdk/docs/install"
    exit 1
fi

# Set the active project
echo "Setting active project to $PROJECT_ID..."
gcloud config set project "$PROJECT_ID"

# Check authentication and project access
echo "Checking authentication..."
CURRENT_ACCOUNT=$(gcloud config get-value account 2>/dev/null || echo "Not authenticated")
echo "Current account: $CURRENT_ACCOUNT"

# Check if user has access to the project
echo "Verifying project access..."
if ! gcloud projects describe "$PROJECT_ID" >/dev/null 2>&1; then
    echo "❌ Error: You don't have access to project '$PROJECT_ID'"
    echo "Current authenticated account: $CURRENT_ACCOUNT"
    echo ""
    echo "To fix this issue:"
    echo "1. Ensure the project '$PROJECT_ID' exists"
    echo "2. Ensure your account has the necessary permissions (Editor or Owner role)"
    echo "3. If you need to switch accounts, run: gcloud auth login"
    echo "4. If you need to be granted access, contact the project owner"
    echo ""
    echo "Required roles for deployment:"
    echo "- Cloud Run Admin or Editor"
    echo "- Cloud Build Editor (for building images)"
    echo "- Storage Admin (for uploading build artifacts)"
    exit 1
fi

echo "✅ Project access verified"

# Check if Docker exists, if not use Cloud Build
if ! command_exists docker; then
    echo "Docker not found - using Cloud Build instead..."
    echo "Submitting to Cloud Build..."
    
    # Check if Cloud Build API is enabled
    if ! gcloud services list --enabled --filter="name:cloudbuild.googleapis.com" --format="value(name)" | grep -q cloudbuild; then
        echo "❌ Error: Cloud Build API is not enabled for project '$PROJECT_ID'"
        echo "Please enable it by visiting:"
        echo "https://console.developers.google.com/apis/api/cloudbuild.googleapis.com/overview?project=$PROJECT_ID"
        exit 1
    fi
    
    # Submit to Cloud Build with better error handling
    if ! gcloud builds submit \
        --project "$PROJECT_ID" \
        --tag "$IMAGE" \
        --quiet; then
        echo "❌ Cloud Build failed. This could be due to:"
        echo "1. Insufficient permissions in project '$PROJECT_ID'"
        echo "2. Cloud Build API not enabled"
        echo "3. Billing not enabled for the project"
        echo ""
        echo "Current authenticated account: $(gcloud config get-value account)"
        echo "Please ensure this account has Cloud Build Editor or Project Editor role in project '$PROJECT_ID'"
        exit 1
    fi
else
    # Use Docker local build
    echo "Building Docker image..."
    docker build -t "$IMAGE" .

    echo "Configuring docker authentication..."
    gcloud auth configure-docker --quiet

    echo "Pushing image to Container Registry..."
    docker push "$IMAGE"
fi

# Set environment-specific variables
case "$ENVIRONMENT" in
    "dev")
        MIN_INSTANCES=0
        MAX_INSTANCES=2
        MEMORY="512Mi"
        ;;
    "qa")
        MIN_INSTANCES=1
        MAX_INSTANCES=5
        MEMORY="1Gi"
        ;;
esac

# Deploy to Cloud Run with environment-specific settings
echo "Deploying to Cloud Run ($ENVIRONMENT environment)..."
gcloud run deploy "$SERVICE_NAME" \
    --image "$IMAGE" \
    --project "$PROJECT_ID" \
    --region "$REGION" \
    --platform managed \
    --allow-unauthenticated \
    --set-env-vars "ENVIRONMENT=$ENVIRONMENT,DATABASE_URL=postgresql://postgres:Admin%40011235@35.232.108.201:5432/website?sslmode=require" \
    --cpu 1 \
    --memory "$MEMORY" \
    --min-instances "$MIN_INSTANCES" \
    --max-instances "$MAX_INSTANCES" \
    --port 8080 \
    --quiet \
    --concurrency 80 \
    --timeout 300


echo "✅ Deployment successful!"
SERVICE_URL=$(gcloud run services describe "$SERVICE_NAME" --platform managed --region "$REGION" --project "$PROJECT_ID" --format="value(status.url)")
echo "Service URL: $SERVICE_URL"
echo "Documentation: $SERVICE_URL/docs"
