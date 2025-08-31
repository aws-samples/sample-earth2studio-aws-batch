#!/bin/bash
set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Check if all required parameters are provided
if [ $# -lt 8 ]; then
    echo -e "${RED}Usage: $0 <startDate> <endDate> <interval> <intervalUnit> <outputBucket> <outputPrefix> <scriptName> <maxGPUs>${NC}"
    echo -e "${YELLOW}Example: $0 2023-03-01 2023-03-15 3 days your-bucket-name earth2-studio/march-experiment earth2_ensemble_inference.py 5${NC}"
    exit 1
fi

# Parse parameters
START_DATE=$1
END_DATE=$2
INTERVAL=$3
INTERVAL_UNIT=$4
OUTPUT_BUCKET=$5
OUTPUT_PREFIX=$6
SCRIPT_NAME=$7
MAX_GPUS=$8

echo -e "${GREEN}=== Earth2Studio Workflow Execution ===${NC}"
echo -e "Parameters:"
echo -e "  Start Date: $START_DATE"
echo -e "  End Date: $END_DATE"
echo -e "  Interval: $INTERVAL $INTERVAL_UNIT"
echo -e "  Output Bucket: $OUTPUT_BUCKET"
echo -e "  Output Prefix: $OUTPUT_PREFIX"
echo -e "  Script Name: $SCRIPT_NAME"
echo -e "  Max GPUs: $MAX_GPUS"

# Get the Step Functions ARN
echo -e "${YELLOW}Getting Step Functions ARN...${NC}"
STATE_MACHINE_ARN=$(aws cloudformation describe-stacks --stack-name Earth2StudioStepFunctionsStack --query "Stacks[0].Outputs[?OutputKey=='StateMachineArn'].OutputValue" --output text)

if [ -z "$STATE_MACHINE_ARN" ]; then
    echo -e "${RED}Failed to get Step Functions ARN. Check if the stack was deployed correctly.${NC}"
    exit 1
fi

echo -e "${GREEN}Step Functions ARN: $STATE_MACHINE_ARN${NC}"

# Prepare the input JSON
if [ "$MAX_GPUS" -gt 0 ]; then
    # With GPU optimization
    INPUT_JSON=$(cat <<EOF
{
    "parameters": {
        "startDate": "$START_DATE",
        "endDate": "$END_DATE",
        "interval": $INTERVAL,
        "intervalUnit": "$INTERVAL_UNIT",
        "outputBucket": "$OUTPUT_BUCKET",
        "outputPrefix": "$OUTPUT_PREFIX",
        "scriptName": "$SCRIPT_NAME",
        "maxGPUs": $MAX_GPUS
    }
}
EOF
)
else
    # Without GPU optimization
    INPUT_JSON=$(cat <<EOF
{
    "parameters": {
        "startDate": "$START_DATE",
        "endDate": "$END_DATE",
        "interval": $INTERVAL,
        "intervalUnit": "$INTERVAL_UNIT",
        "outputBucket": "$OUTPUT_BUCKET",
        "outputPrefix": "$OUTPUT_PREFIX",
        "scriptName": "$SCRIPT_NAME"
    }
}
EOF
)
fi

# Start the workflow
echo -e "${YELLOW}Starting workflow...${NC}"
EXECUTION_ARN=$(aws stepfunctions start-execution \
    --state-machine-arn "$STATE_MACHINE_ARN" \
    --input "$INPUT_JSON" \
    --query 'executionArn' \
    --output text)

# Extract execution ID for easier reference
EXECUTION_ID=$(echo "$EXECUTION_ARN" | rev | cut -d':' -f1 | rev)

echo
echo -e "${GREEN}🚀 Earth2Studio Workflow Started${NC}"
echo -e "   Execution ID: ${YELLOW}$EXECUTION_ID${NC}"
echo -e "   Execution ARN: $EXECUTION_ARN"
echo
echo -e "${GREEN}📊 Monitor progress:${NC}"
echo -e "   ./scripts/check-workflow-status.sh $EXECUTION_ARN"
echo
echo -e "${GREEN}📁 View results when complete:${NC}"
echo -e "   aws s3 ls s3://$OUTPUT_BUCKET/$OUTPUT_PREFIX/ --recursive"
echo
echo -e "${GREEN}🌐 AWS Console:${NC}"
REGION=$(echo "$EXECUTION_ARN" | cut -d':' -f4)
echo -e "   https://console.aws.amazon.com/states/home?region=$REGION#/executions/details/$EXECUTION_ARN"
echo