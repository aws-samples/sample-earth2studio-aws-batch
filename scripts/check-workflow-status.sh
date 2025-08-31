#!/bin/bash
# Check the status of an Earth2Studio workflow execution
# Usage: ./check-workflow-status.sh <execution-arn-or-id>

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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

# Check if execution ARN/ID is provided
if [ -z "$1" ]; then
    log_error "Usage: $0 <execution-arn-or-id>"
    echo
    echo "Examples:"
    echo "  $0 abc123-def456-789"
    echo "  $0 arn:aws:states:us-west-2:123456789012:execution:Earth2StudioWorkflow:abc123-def456-789"
    exit 1
fi

EXECUTION_INPUT="$1"

# If input looks like just an ID, try to construct the full ARN
if [[ ! "$EXECUTION_INPUT" == arn:* ]]; then
    # Get the region from AWS CLI config
    REGION=$(aws configure get region 2>/dev/null || echo "us-west-2")
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>/dev/null)
    
    if [ -z "$ACCOUNT_ID" ]; then
        log_error "Could not determine AWS account ID. Please ensure AWS CLI is configured."
        exit 1
    fi
    
    # Try to find the state machine ARN using CloudFormation
    STATE_MACHINE_ARN=$(aws cloudformation describe-stacks --stack-name Earth2StudioStepFunctionsStack --query "Stacks[0].Outputs[?OutputKey=='StateMachineArn'].OutputValue" --output text 2>/dev/null)
    
    if [ -z "$STATE_MACHINE_ARN" ]; then
        log_error "Could not find Earth2Studio state machine. Please provide the full execution ARN."
        exit 1
    fi
    
    # Extract state machine name from ARN
    STATE_MACHINE_NAME=$(echo "$STATE_MACHINE_ARN" | cut -d':' -f6)
    
    # Construct execution ARN
    EXECUTION_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:execution:${STATE_MACHINE_NAME}:${EXECUTION_INPUT}"
else
    EXECUTION_ARN="$EXECUTION_INPUT"
fi

log_info "Checking workflow status..."
echo "Execution ARN: $EXECUTION_ARN"
echo

# Get execution details
EXECUTION_DETAILS=$(aws stepfunctions describe-execution --execution-arn "$EXECUTION_ARN" 2>/dev/null)

if [ $? -ne 0 ]; then
    log_error "Could not find execution. Please check the execution ARN/ID."
    exit 1
fi

# Parse execution details
STATUS=$(echo "$EXECUTION_DETAILS" | jq -r '.status')
START_DATE=$(echo "$EXECUTION_DETAILS" | jq -r '.startDate')
STOP_DATE=$(echo "$EXECUTION_DETAILS" | jq -r '.stopDate // "N/A"')

# Display status with appropriate color
case "$STATUS" in
    "RUNNING")
        log_info "Status: RUNNING 🔄"
        ;;
    "SUCCEEDED")
        log_success "Status: SUCCEEDED 🎉"
        ;;
    "FAILED")
        log_error "Status: FAILED 💥"
        ;;
    "TIMED_OUT")
        log_error "Status: TIMED OUT ⏰"
        ;;
    "ABORTED")
        log_warning "Status: ABORTED 🛑"
        ;;
    *)
        echo "Status: $STATUS"
        ;;
esac

echo "Started: $START_DATE"
if [ "$STOP_DATE" != "N/A" ]; then
    echo "Stopped: $STOP_DATE"
fi

# If execution is complete, show results summary
if [[ "$STATUS" == "SUCCEEDED" ]]; then
    echo
    log_success "Workflow completed successfully!"
    
    # Try to extract output bucket and prefix from input
    INPUT_JSON=$(echo "$EXECUTION_DETAILS" | jq -r '.input')
    OUTPUT_BUCKET=$(echo "$INPUT_JSON" | jq -r '.outputBucket // empty')
    OUTPUT_PREFIX=$(echo "$INPUT_JSON" | jq -r '.outputPrefix // empty')
    
    if [ -n "$OUTPUT_BUCKET" ] && [ -n "$OUTPUT_PREFIX" ]; then
        echo
        log_info "Results available at:"
        echo "  s3://$OUTPUT_BUCKET/$OUTPUT_PREFIX/"
        echo
        echo "📁 View results:"
        echo "  aws s3 ls s3://$OUTPUT_BUCKET/$OUTPUT_PREFIX/ --recursive"
        echo
        echo "📊 Download results:"
        echo "  aws s3 sync s3://$OUTPUT_BUCKET/$OUTPUT_PREFIX/ ./results/"
    fi
elif [[ "$STATUS" == "FAILED" ]]; then
    echo
    log_error "Workflow failed. Check the execution details in AWS Console:"
    REGION=$(echo "$EXECUTION_ARN" | cut -d':' -f4)
    echo "  https://console.aws.amazon.com/states/home?region=$REGION#/executions/details/$EXECUTION_ARN"
elif [[ "$STATUS" == "RUNNING" ]]; then
    echo
    log_info "Workflow is still running. Check again in a few minutes:"
    echo "  $0 $1"
    echo
    echo "🌐 Monitor in AWS Console:"
    REGION=$(echo "$EXECUTION_ARN" | cut -d':' -f4)
    echo "  https://console.aws.amazon.com/states/home?region=$REGION#/executions/details/$EXECUTION_ARN"
fi