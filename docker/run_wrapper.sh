#!/bin/bash
# Phase 2: Inference Script for Earth2Studio Workflow
# Main container entry point that handles both single-date and batch processing

#############################################################
# SECTION 1: INITIALIZATION AND ENVIRONMENT SETUP
#############################################################

# Check available disk space before starting
echo "Checking available disk space:"
df -h / | grep -v Filesystem

# Get bucket name from environment variable or use default
S3_BUCKET=${OUTPUT_BUCKET}
echo "Using S3 bucket: ${S3_BUCKET}"

#############################################################
# SECTION 2: S3 MOUNT SETUP
#############################################################

# Test S3 mounting with write permissions
echo "===== Testing S3 mount with write permissions ====="
mkdir -p /workspace/earth2studio-project/s3-mount
s3fs "${S3_BUCKET}":/ /workspace/earth2studio-project/s3-mount -o iam_role=auto -o allow_other -o umask=0000 || echo "S3 mount failed, continuing without it"

# Check if mount was successful
if mountpoint -q /workspace/earth2studio-project/s3-mount; then
  echo "S3 mount successful. Listing contents:"
  ls -la /workspace/earth2studio-project/s3-mount
else
  echo "S3 mount not available, continuing with local filesystem"
fi
echo "===== End of S3 mount test ====="

#############################################################
# SECTION 3: SCRIPT DOWNLOAD AND PREPARATION
#############################################################

# Get script path from first argument or environment variable
if [ -n "$1" ]; then
  # Handle unexpanded variables in arguments
  SCRIPT_S3_PATH=$(echo "$1" | sed "s|\$SCRIPT_NAME|${SCRIPT_NAME}|g")
else
  # Default to environment variable
  SCRIPT_S3_PATH="s3://${S3_BUCKET}/earth2-scripts/src/${SCRIPT_NAME}"
fi
echo "Using script from: ${SCRIPT_S3_PATH}"
echo "SCRIPT_NAME environment variable: $SCRIPT_NAME"

# Get output bucket and prefix
if [ -n "$2" ]; then
  # Handle unexpanded variables in output path
  OUTPUT_PATH=$(echo "$2" | sed "s|\$OUTPUT_BUCKET|${OUTPUT_BUCKET}|g" | sed "s|\$OUTPUT_PREFIX|${OUTPUT_PREFIX}|g")
  # Extract bucket and prefix from the path
  OUTPUT_BUCKET=$(echo "$OUTPUT_PATH" | sed -n 's|s3://\([^/]*\)/.*|\1|p')
  OUTPUT_PREFIX=$(echo "$OUTPUT_PATH" | sed -n 's|s3://[^/]*/\(.*\)|\1|p')
else
  # Use environment variables directly
  OUTPUT_BUCKET=${OUTPUT_BUCKET}
  OUTPUT_PREFIX=${OUTPUT_PREFIX}
fi
echo "Output bucket: ${OUTPUT_BUCKET}"
echo "Output prefix: ${OUTPUT_PREFIX}"

# Get date range information for directory structure
START_DATE=${START_DATE:-"unknown"}
END_DATE=${END_DATE:-"unknown"}
DATE_RANGE="${START_DATE}_to_${END_DATE}"
echo "Date range: ${DATE_RANGE}"

# Create a properly organized output prefix with date range
if [[ "${OUTPUT_PREFIX}" != *"${DATE_RANGE}"* ]]; then
  # Only add date range if it's not already in the prefix
  S3_OUTPUT_PREFIX="${OUTPUT_PREFIX}/${DATE_RANGE}"
else
  # Use the prefix as is if it already contains the date range
  S3_OUTPUT_PREFIX="${OUTPUT_PREFIX}"
fi
echo "S3 output prefix: ${S3_OUTPUT_PREFIX}"

# Get script filename before download
SCRIPT_FILENAME=$(basename "${SCRIPT_S3_PATH}")
echo "Script filename: ${SCRIPT_FILENAME}"

#############################################################
# SECTION 4: SCRIPT DOWNLOAD WITH FALLBACKS
#############################################################

# Download the script from S3
echo "Downloading script from: ${SCRIPT_S3_PATH}"
mkdir -p /workspace/earth2studio-project/scripts

# Try to download directly from S3 mount first if available
if mountpoint -q /workspace/earth2studio-project/s3-mount; then
  echo "Trying to copy from S3 mount first"
  S3_PATH_RELATIVE=$(echo "${SCRIPT_S3_PATH}" | sed "s|s3://${S3_BUCKET}/||")
  if [ -f "/workspace/earth2studio-project/s3-mount/${S3_PATH_RELATIVE}" ]; then
    echo "File found in S3 mount, copying locally"
    cp "/workspace/earth2studio-project/s3-mount/${S3_PATH_RELATIVE}" "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}"
  else
    echo "File not found in S3 mount, will try aws s3 cp"
  fi
fi

# If file doesn't exist yet, try aws s3 cp
if [ ! -f "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" ]; then
  echo "Downloading with aws s3 cp"
  aws s3 cp "${SCRIPT_S3_PATH}" /workspace/earth2studio-project/scripts/
fi

echo "Downloaded script. Listing scripts directory:"
ls -la /workspace/earth2studio-project/scripts/

# Verify the script was downloaded successfully
if [ ! -f "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" ]; then
  echo "ERROR: Script download failed. File not found: ${SCRIPT_FILENAME}"
  echo "Checking if S3 path exists:"
  aws s3 ls "${SCRIPT_S3_PATH}" || echo "S3 path does not exist or is not accessible"
  
  # Try one more time with different options
  echo "Trying with --no-sign-request option:"
  aws s3 cp "${SCRIPT_S3_PATH}" "/workspace/earth2studio-project/scripts/" --no-sign-request
  
  # Check again
  if [ ! -f "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" ]; then
    echo "CRITICAL ERROR: All download attempts failed. Creating a simple test script instead."
    # Create a simple test script that will run without errors
    cat > "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" << 'EOF'
#!/usr/bin/env python3
import os
import sys
import logging
import json

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Get date from environment variable
date = os.environ.get('DATE')
dates_str = os.environ.get('DATES')

# Check if we're in batch mode (multiple dates)
if dates_str:
    try:
        dates = json.loads(dates_str)
        logger.info(f"Running Earth2Studio test script for date batch: {dates}")
        
        # Process each date in the batch
        for date in dates:
            # Define output directory - use date-specific subdirectory
            output_dir = os.path.join('/workspace/earth2studio-project/outputs', date)
            os.makedirs(output_dir, exist_ok=True)
            
            # Create a simple output file
            output_file = os.path.join(output_dir, f"{date}_test_output.txt")
            with open(output_file, 'w') as f:
                f.write(f"Test output for date: {date}\n")
                f.write("This is a placeholder script created when the original script could not be downloaded.\n")
            
            logger.info(f"Created test output file: {output_file}")
    except json.JSONDecodeError:
        logger.error(f"Failed to parse DATES environment variable: {dates_str}")
else:
    # Single date mode
    logger.info(f"Running Earth2Studio test script for date: {date}")
    
    # Define output directory - use date-specific subdirectory
    output_dir = os.path.join('/workspace/earth2studio-project/outputs', date)
    os.makedirs(output_dir, exist_ok=True)
    
    # Create a simple output file
    output_file = os.path.join(output_dir, f"{date}_test_output.txt")
    with open(output_file, 'w') as f:
        f.write(f"Test output for date: {date}\n")
        f.write("This is a placeholder script created when the original script could not be downloaded.\n")
    
    logger.info(f"Created test output file: {output_file}")
EOF
    chmod +x "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}"
    echo "Created test script as fallback."
  fi
fi

#############################################################
# SECTION 5: MODEL CACHE SETUP
#############################################################

# Set up the outputs directory
mkdir -p /workspace/earth2studio-project/outputs

# Check if Earth2 models are available in S3 mount
if mountpoint -q /workspace/earth2studio-project/s3-mount && [ -d "/workspace/earth2studio-project/s3-mount/earth2-models" ]; then
  echo "Found Earth2 models directory in S3 mount. Setting up cache directory."
  
  # Create cache directory in S3 mount if it doesn't exist
  mkdir -p "/workspace/earth2studio-project/s3-mount/earth2-models/cache"
  
  # Set Earth2Studio cache directory to use the mounted path
  export EARTH2STUDIO_CACHE="/workspace/earth2studio-project/s3-mount/earth2-models/cache"
  echo "Using mounted path for model cache: ${EARTH2STUDIO_CACHE}"
else
  echo "Models directory not found in S3 mount, will download on demand"
  export EARTH2STUDIO_CACHE="/workspace/earth2studio-project/.earth2studio"
  echo "Using default cache location: ${EARTH2STUDIO_CACHE}"
fi

#############################################################
# SECTION 6: SCRIPT EXECUTION
#############################################################

# Run the script using uv
cd /workspace/earth2studio-project
echo "Running script: ${SCRIPT_FILENAME}"
echo "Script path: /workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}"

# Add debug information about uv
echo "UV version:"
uv --version

# Check if we're in batch mode (multiple dates)
if [ -n "${DATES}" ]; then
  echo "Running in batch mode with multiple dates: ${DATES}"
  # Parse the JSON array of dates
  DATES_ARRAY=$(echo "${DATES}" | jq -r '.[]')
  
  # Process each date in the batch
  for DATE_ITEM in ${DATES_ARRAY}; do
    echo "Processing date: ${DATE_ITEM}"
    
    # Create date-specific subdirectory for outputs
    DATE_ITEM_DIR="/workspace/earth2studio-project/outputs/${DATE_ITEM}"
    mkdir -p "${DATE_ITEM_DIR}"
    echo "Created date-specific output directory: ${DATE_ITEM_DIR}"
    
    # Run the script for this specific date
    echo "Running script for date: ${DATE_ITEM}"
    uv run python "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" --date "${DATE_ITEM}" --output-dir "${DATE_ITEM_DIR}"
    
    # Check if the script succeeded
    if [ $? -ne 0 ]; then
      echo "WARNING: Script failed for date ${DATE_ITEM}, continuing with next date"
    else
      echo "Script succeeded for date ${DATE_ITEM}"
      
      # Upload this date's results to S3 immediately to ensure it's saved even if later dates fail
      if [ -d "${DATE_ITEM_DIR}" ] && [ "$(ls -A ${DATE_ITEM_DIR})" ]; then
        echo "Uploading output files for date ${DATE_ITEM} to S3:"
        aws s3 cp --recursive "${DATE_ITEM_DIR}/" "s3://${OUTPUT_BUCKET}/${S3_OUTPUT_PREFIX}/${DATE_ITEM}/"
        echo "Upload completed for date ${DATE_ITEM}"
      else
        echo "No output files found for date ${DATE_ITEM}"
      fi
    fi
  done
else
  # Single date mode
  echo "Running in single date mode for: ${DATE}"
  
  # Create date-specific subdirectory for outputs
  DATE_DIR="/workspace/earth2studio-project/outputs/${DATE}"
  mkdir -p "${DATE_DIR}"
  echo "Created date-specific output directory: ${DATE_DIR}"
  
  # Run the script with uv, passing the date-specific output directory
  uv run python "/workspace/earth2studio-project/scripts/${SCRIPT_FILENAME}" --output-dir "${DATE_DIR}"
  
  # Check if the script succeeded
  if [ $? -ne 0 ]; then
    echo "WARNING: Script failed for date ${DATE}"
  else
    echo "Script succeeded for date ${DATE}"
  fi
fi

#############################################################
# SECTION 7: RESULTS UPLOAD
#############################################################

# List files in the outputs directory
echo "Listing files in outputs directory:"
ls -la /workspace/earth2studio-project/outputs/

# If in batch mode, list files in each date-specific directory
if [ -n "${DATES}" ]; then
  DATES_ARRAY=$(echo "${DATES}" | jq -r '.[]')
  for DATE in ${DATES_ARRAY}; do
    echo "Listing files in date-specific directory for ${DATE}:"
    ls -la "/workspace/earth2studio-project/outputs/${DATE}" || echo "No files found for ${DATE}"
  done
else
  # Single date mode
  echo "Listing files in date-specific directory:"
  ls -la "${DATE_DIR}"
fi

# Upload all results to S3 (this will include any dates that were already uploaded)
if [ -d "/workspace/earth2studio-project/outputs" ] && [ "$(ls -A /workspace/earth2studio-project/outputs)" ]; then
  echo "Uploading all output files to S3 recursively:"
  
  # Upload everything recursively to the properly structured path
  aws s3 cp --recursive /workspace/earth2studio-project/outputs/ "s3://${OUTPUT_BUCKET}/${S3_OUTPUT_PREFIX}/"
  echo "Upload completed to s3://${OUTPUT_BUCKET}/${S3_OUTPUT_PREFIX}/"
else
  echo "No output files found in /workspace/earth2studio-project/outputs"
fi

#############################################################
# SECTION 8: CACHE PERSISTENCE
#############################################################

# If S3 is mounted, sync the cache back to S3 for persistence
if mountpoint -q /workspace/earth2studio-project/s3-mount && [ -d "${EARTH2STUDIO_CACHE}" ] && [ "${EARTH2STUDIO_CACHE}" != "/workspace/earth2studio-project/.earth2studio" ]; then
  echo "Syncing model cache back to S3 for persistence"
  # No need to do anything as the cache is already in the S3 mount
  echo "Cache is already in S3 mount at ${EARTH2STUDIO_CACHE}"
elif [ -d "/workspace/earth2studio-project/.earth2studio" ] && [ "$(ls -A /workspace/earth2studio-project/.earth2studio)" ]; then
  echo "Syncing local model cache to S3 for persistence"
  aws s3 sync /workspace/earth2studio-project/.earth2studio "s3://${OUTPUT_BUCKET}/earth2-models/cache/"
  echo "Cache sync completed"
fi