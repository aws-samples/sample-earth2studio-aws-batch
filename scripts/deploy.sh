#!/bin/bash
# Earth2Studio deployment script with validation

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

# Change to project root directory
cd "$(dirname "$0")/.." || exit 1

log_info "Starting Earth2Studio deployment..."
echo

# Run pre-deployment validation
log_info "Running pre-deployment validation..."
if ! ./scripts/validate-deployment.sh; then
    log_error "Validation failed. Please fix the issues above before deploying."
    exit 1
fi

log_success "Validation passed!"
echo

# Change to CDK directory
cd cdk || exit 1

# Install dependencies if needed
if [ ! -d "node_modules" ]; then
    log_info "Installing CDK dependencies..."
    npm install
fi

# Build the TypeScript code
log_info "Building TypeScript code..."
npm run build

# Deploy the stacks (no destroy - let users manage their own infrastructure)
log_info "Deploying CDK stacks..."
npx cdk deploy --all --require-approval never

echo
log_success "Deployment complete! 🚀"
echo
log_info "Next steps:"
log_info "Run your first workflow:"
log_info "   ./scripts/run-earth2-workflow.sh \"2023-05-01\" \"2023-05-03\" \"1\" \"days\" \"your-bucket\" \"earth2-studio/test\" \"earth2_ensemble_inference.py\" \"2\""
echo
log_info "Note: Earth2Studio scripts are automatically uploaded during validation"