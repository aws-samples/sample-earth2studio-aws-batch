#!/bin/bash
# Unified script to build and push Docker images
# Usage: ./build-and-push.sh <dockerfile-name>
# Example: ./build-and-push.sh Dockerfile.earth2

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

log_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

log_error() {
    echo -e "${RED}❌ $1${NC}"
}

# Check if dockerfile parameter is provided
if [ -z "$1" ]; then
    log_error "Usage: $0 <dockerfile-name>"
    log_info "Examples:"
    log_info "  $0 Dockerfile.earth2"
    log_info "  $0 Dockerfile.earth2-python-utils"
    exit 1
fi

DOCKERFILE="$1"

# Check if dockerfile exists
if [ ! -f "$DOCKERFILE" ]; then
    log_error "Dockerfile not found: $DOCKERFILE"
    exit 1
fi

log_info "Building and pushing Docker image using: $DOCKERFILE"

# Load configuration from parent directory
if [ -f "../config/config.yaml" ]; then
    # Parse YAML config with comment handling
    AWS_REGION=$(awk -F'"' '/^[[:space:]]*region:/ {print $2}' ../config/config.yaml)
    
    # Determine repository name based on dockerfile
    if [[ "$DOCKERFILE" == *"earth2-python-utils"* ]]; then
        ECR_REPOSITORY=$(awk -F'"' '/pythonUtils:/ {split($2, parts, ":"); print parts[1]}' ../config/config.yaml)
    elif [[ "$DOCKERFILE" == *"earth2"* ]]; then
        ECR_REPOSITORY=$(awk -F'"' '/earth2studio:/ {split($2, parts, ":"); print parts[1]}' ../config/config.yaml)
    else
        log_error "Cannot determine repository name from dockerfile: $DOCKERFILE"
        exit 1
    fi
else
    log_error "Configuration file not found: ../config/config.yaml"
    log_info "Please ensure config/config.yaml exists in the parent directory"
    exit 1
fi

# Get AWS account ID
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

log_info "Configuration loaded:"
log_info "  Region: $AWS_REGION"
log_info "  Repository: $ECR_REPOSITORY"
log_info "  Account: $AWS_ACCOUNT_ID"
log_info "  Dockerfile: $DOCKERFILE"

# Check if repository exists, create if it doesn't
log_info "Checking ECR repository..."
if aws ecr describe-repositories --repository-names "$ECR_REPOSITORY" --region "$AWS_REGION" >/dev/null 2>&1; then
    log_success "ECR repository exists: $ECR_REPOSITORY"
else
    log_info "Creating ECR repository: $ECR_REPOSITORY"
    aws ecr create-repository --repository-name "$ECR_REPOSITORY" --region "$AWS_REGION" >/dev/null 2>&1
    log_success "ECR repository created: $ECR_REPOSITORY"
fi

# Build the Docker image with platform flag for cross-platform compatibility
log_info "Building Docker image..."
docker build --platform linux/amd64 -t "$ECR_REPOSITORY:latest" -f "$DOCKERFILE" .

# Log in to ECR
log_info "Logging in to ECR..."
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"

# Tag the image for ECR
log_info "Tagging image for ECR..."
docker tag "$ECR_REPOSITORY:latest" "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY:latest"

# Push the image to ECR
log_info "Pushing image to ECR..."
docker push "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY:latest"

log_success "Image built and pushed successfully! 🐳"
log_info "Image URI: $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPOSITORY:latest"