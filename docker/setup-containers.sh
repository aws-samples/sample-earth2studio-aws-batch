#!/bin/bash
# Container setup script for Earth2Studio
# Creates ECR repositories and builds/pushes Docker images

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Helper functions
log_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

log_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

log_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

log_error() {
    echo -e "${RED}❌ $1${NC}"
}

# Check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

main() {
    log_info "Setting up Earth2Studio containers..."
    echo

    # Change to docker directory if not already there
    if [[ "$(basename "$PWD")" != "docker" ]]; then
        log_info "Changing to docker directory..."
        cd docker || exit 1
    fi

    # Check prerequisites
    check_prerequisites
    
    # Check configuration
    check_configuration
    
    # Load configuration
    load_config_values
    
    # Setup ECR repositories
    setup_ecr_repositories
    
    # Build and push images
    build_and_push_images
    
    # Final summary
    echo
    log_success "Container setup complete! 🐳"
    log_info "You can now run: ./scripts/deploy.sh"
}

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check Docker
    if ! command_exists docker; then
        log_error "Docker not found. Please install Docker"
        exit 1
    fi
    
    # Check if Docker is running
    if ! docker info >/dev/null 2>&1; then
        log_error "Docker is not running. Please start Docker"
        exit 1
    fi
    
    # Check AWS CLI
    if ! command_exists aws; then
        log_error "AWS CLI not found. Please install AWS CLI v2"
        exit 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        log_error "AWS credentials not configured"
        exit 1
    fi
    
    log_success "Prerequisites check passed"
    echo
}

check_configuration() {
    log_info "Checking configuration..."
    
    if [ ! -f "../config/config.yaml" ]; then
        log_error "Configuration file not found: ../config/config.yaml"
        log_info "Please run: cp config/config.example.yaml config/config.yaml"
        exit 1
    fi
    
    log_success "Configuration file found"
    echo
}

load_config_values() {
    log_info "Loading configuration..."
    
    # Parse YAML config (basic parsing)
    if command_exists yq; then
        REGION=$(yq eval '.deployment.region' ../config/config.yaml)
        EARTH2_CONTAINER=$(yq eval '.containers.earth2studio' ../config/config.yaml)
        PYTHON_CONTAINER=$(yq eval '.containers.pythonUtils' ../config/config.yaml)
    else
        # Fallback: basic parsing with awk
        REGION=$(awk -F'"' '/^[[:space:]]*region:/ {print $2}' ../config/config.yaml)
        EARTH2_CONTAINER=$(awk -F'"' '/earth2studio:/ {split($2, parts, ":"); print parts[1]}' ../config/config.yaml)
        PYTHON_CONTAINER=$(awk -F'"' '/pythonUtils:/ {split($2, parts, ":"); print parts[1]}' ../config/config.yaml)
    fi
    
    # Get account ID
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    
    # Extract repository names (remove :tag if present)
    EARTH2_REPO=$(echo "$EARTH2_CONTAINER" | cut -d':' -f1)
    PYTHON_REPO=$(echo "$PYTHON_CONTAINER" | cut -d':' -f1)
    
    log_success "Configuration loaded"
    log_info "Region: $REGION"
    log_info "Account: $ACCOUNT_ID"
    log_info "Earth2Studio: $EARTH2_CONTAINER"
    log_info "Python Utils: $PYTHON_CONTAINER"
    echo
}

setup_ecr_repositories() {
    log_info "Setting up ECR repositories..."
    
    # Create Earth2Studio repository
    if aws ecr describe-repositories --repository-names "$EARTH2_REPO" --region "$REGION" >/dev/null 2>&1; then
        log_success "ECR repository exists: $EARTH2_REPO"
    else
        log_info "Creating ECR repository: $EARTH2_REPO"
        aws ecr create-repository --repository-name "$EARTH2_REPO" --region "$REGION"
        log_success "ECR repository created: $EARTH2_REPO"
    fi
    
    # Create Python utils repository
    if aws ecr describe-repositories --repository-names "$PYTHON_REPO" --region "$REGION" >/dev/null 2>&1; then
        log_success "ECR repository exists: $PYTHON_REPO"
    else
        log_info "Creating ECR repository: $PYTHON_REPO"
        aws ecr create-repository --repository-name "$PYTHON_REPO" --region "$REGION"
        log_success "ECR repository created: $PYTHON_REPO"
    fi
    
    echo
}

build_and_push_images() {
    log_info "Building and pushing Docker images using unified script..."
    
    # Build and push Earth2Studio image
    if [ -f "Dockerfile.earth2" ]; then
        log_info "Building Earth2Studio image..."
        ./build-and-push.sh Dockerfile.earth2
        log_success "Earth2Studio image completed"
    else
        log_warning "Dockerfile.earth2 not found - skipping Earth2Studio image"
    fi
    
    echo
    
    # Build and push Python utils image
    if [ -f "Dockerfile.earth2-python-utils" ]; then
        log_info "Building Python utils image..."
        ./build-and-push.sh Dockerfile.earth2-python-utils
        log_success "Python utils image completed"
    else
        log_warning "Dockerfile.earth2-python-utils not found - skipping Python utils image"
    fi
    
    echo
}

# Run main function
main "$@"