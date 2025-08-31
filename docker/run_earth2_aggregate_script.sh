#!/bin/bash
# Wrapper script to run Earth2 aggregate results script with parameters from environment variables

# Check if a script path is provided
if [ -z "$1" ]; then
  echo "Error: No script path provided"
  echo "Usage: $0 <script_path>"
  exit 1
fi

SCRIPT_PATH=$1

# Download the script from S3 if it's an S3 URL
if [[ $SCRIPT_PATH == s3://* ]]; then
  LOCAL_PATH="/tmp/$(basename "$SCRIPT_PATH")"
  echo "Downloading script from $SCRIPT_PATH to $LOCAL_PATH"
  aws s3 cp "$SCRIPT_PATH" "$LOCAL_PATH"
  chmod +x "$LOCAL_PATH"
  SCRIPT_PATH="$LOCAL_PATH"
fi

# Debug output
echo "Using parameters:"
echo "INPUT_BUCKET: $INPUT_BUCKET"
echo "INPUT_PREFIX: $INPUT_PREFIX"
echo "DATE_LIST: $DATE_LIST"
echo "OUTPUT_BUCKET: $OUTPUT_BUCKET"
echo "OUTPUT_PREFIX: $OUTPUT_PREFIX"

# Create a temporary file for the script output
OUTPUT_FILE="/tmp/script_output.json"

# Execute the script and capture its output
python "$SCRIPT_PATH" \
  --input-bucket "$INPUT_BUCKET" \
  --input-prefix "$INPUT_PREFIX" \
  --date-list "$DATE_LIST" \
  --output-bucket "$OUTPUT_BUCKET" \
  --output-prefix "$OUTPUT_PREFIX" > "$OUTPUT_FILE"

# Get the exit code
EXIT_CODE=$?

# If the script succeeded, print the output for Step Functions to capture
if [ $EXIT_CODE -eq 0 ]; then
  # Print a marker that Step Functions can use to extract the JSON
  echo "EARTH2_OUTPUT_START"
  cat "$OUTPUT_FILE"
  echo "EARTH2_OUTPUT_END"
fi

# Exit with the script's exit code
exit $EXIT_CODE