# Earth2Studio Scripts

This directory contains Python scripts for running Earth2Studio inference workflows.

## Overview

These scripts are used by the Earth2Studio workflow to run weather forecasting models on AWS Batch. The scripts are uploaded to S3 and executed by the container during the workflow.

## Primary Script

### earth2_ensemble_inference.py

This is the main script used in the current workflow and the only one tested with the latest CDK setup. It runs an ensemble forecast using Earth2Studio's FCN model.

```bash
python earth2_ensemble_inference.py --date "2023-05-01" --output-dir "/path/to/output"
```

Key features:
- Runs an ensemble forecast with 8 members
- Uses the FCN model from Earth2Studio
- Creates visualizations of the ensemble members and spread
- Saves results in Zarr format
- **Tested and working** with the current infrastructure

## Required Scripts

### aggregate_results.py

This script is used in the aggregation phase of the workflow to combine results from multiple dates.

## Usage in Workflow

These scripts are uploaded to S3 and referenced in the Step Functions workflow:

1. The workflow starts with a date range
2. For each date, a Batch job is submitted
3. The job runs the specified script (typically `earth2_ensemble_inference.py`)
4. Results are saved to S3

## Parameters

All scripts accept the following parameters (either as command-line arguments or environment variables):

| Parameter | Description | Default |
|-----------|-------------|---------|
| `--date` | Date to process in YYYY-MM-DD format | From DATE env var |
| `--output-dir` | Directory to save outputs | /workspace/earth2studio-project/outputs |
| `--output-bucket` | S3 bucket for results | From OUTPUT_BUCKET env var |
| `--output-prefix` | S3 prefix for results | From OUTPUT_PREFIX env var |

## Example

To run the workflow with the ensemble script:

```bash
./scripts/run-earth2-workflow.sh "2023-05-01" "2023-05-02" "1" "days" "your-bucket" "earth2-studio/test" "earth2_ensemble_inference.py" "2"
```

## Upload to S3

Before running the workflow, upload the required scripts to S3:

```bash
# Upload the main inference script
aws s3 cp src/earth2_ensemble_inference.py s3://your-bucket/earth2-scripts/src/

# Upload the aggregation script
aws s3 cp src/aggregate_results.py s3://your-bucket/earth2-scripts/src/
```

## Notes

- The `earth2_ensemble_inference.py` script is the only one tested and working with the latest CDK setup
- Scripts in the `archive/` directory are deprecated and not actively maintained
- The container downloads these scripts from S3 at runtime, so they must be uploaded before running the workflow