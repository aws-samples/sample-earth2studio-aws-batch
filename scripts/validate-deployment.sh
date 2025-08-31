#!/bin/bash
# Pre-deployment validation script for Earth2Studio
# Checks configuration, AWS credentials, ECR repositories, and S3 bucket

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

# Main validation function
main() {
    log_info "Starting Earth2Studio deployment validation..."
    echo

    # Check prerequisites
    check_prerequisites
    
    # Check configuration
    check_configuration
    
    # Check AWS credentials
    check_aws_credentials
    
    # Load configuration values
    load_config_values
    
    # Check ECR repositories
    check_ecr_repositories
    
    # Check AWS service limits
    check_aws_limits
    
    # Check/create S3 bucket
    check_s3_bucket
    
    # Upload Earth2Studio scripts
    upload_earth2_scripts
    
    # Final summary
    echo
    log_success "All validation checks passed! ✨"
    log_info "You can now run: ./scripts/deploy.sh"
}

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check Node.js
    if command_exists node; then
        NODE_VERSION=$(node --version)
        log_success "Node.js found: $NODE_VERSION"
    else
        log_error "Node.js not found. Please install Node.js v18+"
        exit 1
    fi
    
    # Check AWS CLI
    if command_exists aws; then
        AWS_VERSION=$(aws --version 2>&1 | cut -d/ -f2 | cut -d' ' -f1)
        log_success "AWS CLI found: $AWS_VERSION"
    else
        log_error "AWS CLI not found. Please install AWS CLI v2"
        exit 1
    fi
    
    # Check Docker
    if command_exists docker; then
        DOCKER_VERSION=$(docker --version | cut -d' ' -f3 | cut -d',' -f1)
        log_success "Docker found: $DOCKER_VERSION"
    else
        log_error "Docker not found. Please install Docker"
        exit 1
    fi
    
    echo
}

check_configuration() {
    log_info "Checking configuration..."
    
    # Check if config file exists
    if [ ! -f "config/config.yaml" ]; then
        log_error "Configuration file not found: config/config.yaml"
        log_info "Please run: cp config/config.example.yaml config/config.yaml"
        log_info "Then edit config/config.yaml with your settings"
        exit 1
    fi
    
    log_success "Configuration file found"
    echo
}

check_aws_credentials() {
    log_info "Checking AWS credentials..."
    
    # Test AWS credentials
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        log_error "AWS credentials not configured or invalid"
        log_info "Please run: aws configure"
        log_info "Or set up AWS credentials via environment variables"
        exit 1
    fi
    
    # Get account info
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    USER_ARN=$(aws sts get-caller-identity --query Arn --output text)
    
    log_success "AWS credentials valid"
    log_info "Account ID: $ACCOUNT_ID"
    log_info "User/Role: $USER_ARN"
    echo
}

load_config_values() {
    log_info "Loading configuration values..."
    
    # Parse YAML config (basic parsing - assumes standard format)
    if command_exists yq; then
        REGION=$(yq eval '.deployment.region' config/config.yaml)
        EMAIL=$(yq eval '.notifications.email' config/config.yaml)
        EARTH2_CONTAINER=$(yq eval '.containers.earth2studio' config/config.yaml)
        PYTHON_CONTAINER=$(yq eval '.containers.pythonUtils' config/config.yaml)
    else
        # Fallback: basic parsing with awk
        REGION=$(awk -F'"' '/^[[:space:]]*region:/ {print $2}' config/config.yaml)
        EMAIL=$(awk -F'"' '/^[[:space:]]*email:/ {print $2}' config/config.yaml)
        EARTH2_CONTAINER=$(awk -F'"' '/earth2studio:/ {split($2, parts, ":"); print parts[1]}' config/config.yaml)
        PYTHON_CONTAINER=$(awk -F'"' '/pythonUtils:/ {split($2, parts, ":"); print parts[1]}' config/config.yaml)
    fi
    
    # Clean any remaining control characters
    REGION=$(echo "$REGION" | tr -d '[:cntrl:]')
    EMAIL=$(echo "$EMAIL" | tr -d '[:cntrl:]')
    EARTH2_CONTAINER=$(echo "$EARTH2_CONTAINER" | tr -d '[:cntrl:]')
    PYTHON_CONTAINER=$(echo "$PYTHON_CONTAINER" | tr -d '[:cntrl:]')
    
    # Validate parsed values
    if [ -z "$REGION" ] || [ -z "$EMAIL" ] || [ -z "$EARTH2_CONTAINER" ] || [ -z "$PYTHON_CONTAINER" ]; then
        log_error "Failed to parse configuration values"
        log_info "Please check your config/config.yaml format"
        log_info "Parsed values:"
        log_info "  Region: '$REGION'"
        log_info "  Email: '$EMAIL'"
        log_info "  Earth2Studio: '$EARTH2_CONTAINER'"
        log_info "  Python Utils: '$PYTHON_CONTAINER'"
        exit 1
    fi
    
    log_success "Configuration loaded"
    log_info "Region: $REGION"
    log_info "Email: $EMAIL"
    log_info "Earth2Studio container: $EARTH2_CONTAINER"
    log_info "Python utils container: $PYTHON_CONTAINER"
    echo
}

check_ecr_repositories() {
    log_info "Checking ECR repositories in region: $REGION"
    
    # Extract container names (remove :tag if present)
    EARTH2_REPO=$(echo "$EARTH2_CONTAINER" | cut -d':' -f1)
    PYTHON_REPO=$(echo "$PYTHON_CONTAINER" | cut -d':' -f1)
    
    # Check Earth2Studio repository
    if aws ecr describe-repositories --repository-names "$EARTH2_REPO" --region "$REGION" >/dev/null 2>&1; then
        log_success "ECR repository found: $EARTH2_REPO"
    else
        log_warning "ECR repository not found: $EARTH2_REPO"
        log_info "You'll need to create it and push your Docker image"
        log_info "Run: ./docker/setup-containers.sh"
    fi
    
    # Check Python utils repository
    if aws ecr describe-repositories --repository-names "$PYTHON_REPO" --region "$REGION" >/dev/null 2>&1; then
        log_success "ECR repository found: $PYTHON_REPO"
    else
        log_warning "ECR repository not found: $PYTHON_REPO"
        log_info "You'll need to create it and push your Docker image"
        log_info "Run: ./docker/setup-containers.sh"
    fi
    
    echo
}

check_aws_limits() {
    log_info "Checking AWS service limits..."
    
    # Check VPC limit
    VPC_COUNT=$(aws ec2 describe-vpcs --region "$REGION" --query 'length(Vpcs)' --output text 2>/dev/null || echo "0")
    VPC_LIMIT=5  # Default VPC limit
    
    if [ "$VPC_COUNT" -ge "$VPC_LIMIT" ]; then
        log_warning "VPC limit reached: $VPC_COUNT/$VPC_LIMIT VPCs in use"
        log_info "You may need to delete unused VPCs or request a limit increase"
        log_info "Check: aws ec2 describe-vpcs --region $REGION"
    else
        log_success "VPC limit OK: $VPC_COUNT/$VPC_LIMIT VPCs in use"
    fi
    
    # Check Elastic IP limit
    EIP_COUNT=$(aws ec2 describe-addresses --region "$REGION" --query 'length(Addresses)' --output text 2>/dev/null || echo "0")
    EIP_LIMIT=5  # Default EIP limit
    
    if [ "$EIP_COUNT" -ge "$EIP_LIMIT" ]; then
        log_warning "Elastic IP limit reached: $EIP_COUNT/$EIP_LIMIT EIPs in use"
        log_info "You may need to release unused EIPs or request a limit increase"
        log_info "Check: aws ec2 describe-addresses --region $REGION"
    else
        log_success "Elastic IP limit OK: $EIP_COUNT/$EIP_LIMIT EIPs in use"
    fi
    
    # Check Internet Gateway limit
    IGW_COUNT=$(aws ec2 describe-internet-gateways --region "$REGION" --query 'length(InternetGateways)' --output text 2>/dev/null || echo "0")
    IGW_LIMIT=5  # Default IGW limit
    
    if [ "$IGW_COUNT" -ge "$IGW_LIMIT" ]; then
        log_warning "Internet Gateway limit reached: $IGW_COUNT/$IGW_LIMIT IGWs in use"
        log_info "You may need to delete unused IGWs or request a limit increase"
        log_info "Check: aws ec2 describe-internet-gateways --region $REGION"
    else
        log_success "Internet Gateway limit OK: $IGW_COUNT/$IGW_LIMIT IGWs in use"
    fi
    
    echo
}

check_s3_bucket() {
    log_info "Checking S3 bucket..."
    
    # Generate bucket name (simplified version of ConfigLoader logic)
    ACCOUNT_SUFFIX=${ACCOUNT_ID: -4}
    BUCKET_NAME="earth2-studio-${REGION}-${ACCOUNT_SUFFIX}"
    
    # Check if bucket exists
    if aws s3api head-bucket --bucket "$BUCKET_NAME" --region "$REGION" >/dev/null 2>&1; then
        log_success "S3 bucket exists: $BUCKET_NAME"
    else
        log_info "S3 bucket doesn't exist: $BUCKET_NAME"
        log_info "Creating S3 bucket..."
        
        # Create bucket
        if [ "$REGION" = "us-east-1" ]; then
            # us-east-1 doesn't need LocationConstraint
            aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$REGION" >/dev/null 2>&1
        else
            aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$REGION" \
                --create-bucket-configuration LocationConstraint="$REGION" >/dev/null 2>&1
        fi
        
        if [ $? -eq 0 ]; then
            log_success "S3 bucket created: $BUCKET_NAME"
        else
            log_error "Failed to create S3 bucket: $BUCKET_NAME"
            log_info "Please check your permissions or create it manually"
            exit 1
        fi
    fi
    
    echo
}

upload_earth2_scripts() {
    log_info "Uploading Earth2Studio scripts to S3..."
    
    # Check if earth2-scripts/src directory exists
    if [ ! -d "earth2-scripts/src" ]; then
        log_error "Directory not found: earth2-scripts/src"
        exit 1
    fi
    
    # Check if there are any Python scripts to upload
    PYTHON_SCRIPTS=$(find earth2-scripts/src -name "*.py" -type f)
    if [ -z "$PYTHON_SCRIPTS" ]; then
        log_error "No Python scripts found in earth2-scripts/src/"
        exit 1
    fi
    
    # Upload all Python scripts in the directory
    log_info "Uploading Earth2Studio Python scripts..."
    UPLOAD_SUCCESS=true
    
    for script in $PYTHON_SCRIPTS; do
        script_name=$(basename "$script")
        log_info "Uploading $script_name..."
        
        if aws s3 cp "$script" "s3://$BUCKET_NAME/earth2-scripts/src/" --region "$REGION" >/dev/null 2>&1; then
            log_success "Uploaded: $script_name"
        else
            log_error "Failed to upload $script_name"
            UPLOAD_SUCCESS=false
        fi
    done
    
    if [ "$UPLOAD_SUCCESS" = false ]; then
        log_error "One or more script uploads failed"
        exit 1
    fi
    
    log_success "All Earth2Studio scripts uploaded to S3"
    log_info "Scripts available at: s3://$BUCKET_NAME/earth2-scripts/src/"
    echo
}

# Run main function
main "$@"