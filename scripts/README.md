# Earth2Studio Workflow Scripts

This directory contains essential scripts for deploying and running the Earth2Studio workflow.

## Core Scripts

### Deployment

- **deploy.sh**: Deploys the entire Earth2Studio infrastructure using CDK
  ```bash
  ./deploy.sh
  ```

### Workflow Execution

- **run-earth2-workflow.sh**: Starts the Earth2Studio workflow and returns immediately
  ```bash
  ./run-earth2-workflow.sh <startDate> <endDate> <interval> <intervalUnit> <outputBucket> <outputPrefix> <scriptName> [maxGPUs]
  ```
  
  Example:
  ```bash
  ./run-earth2-workflow.sh "2023-05-01" "2023-05-10" "1" "days" "your-bucket" "earth2-studio/test" "earth2_ensemble_inference.py" "2"
  ```

- **check-workflow-status.sh**: Check the status of a running workflow
  ```bash
  ./check-workflow-status.sh <execution-arn>
  ```
  
  Example:
  ```bash
  ./check-workflow-status.sh arn:aws:states:us-west-2:123456789012:execution:Earth2StudioWorkflow:abc123-def456-789
  ```

### Utility Scripts

- **check_batch_job_logs.py**: Views logs from AWS Batch jobs
  ```bash
  python check_batch_job_logs.py --job-id <job-id>
  ```

- **find_batch_jobs.py**: Finds AWS Batch jobs by status or date
  ```bash
  python find_batch_jobs.py --status SUCCEEDED
  ```

## Parameters for run-earth2-workflow.sh

| Parameter | Description | Example |
|-----------|-------------|---------|
| startDate | Start date in YYYY-MM-DD format | "2023-05-01" |
| endDate | End date in YYYY-MM-DD format | "2023-05-10" |
| interval | Interval between dates | "1" |
| intervalUnit | Unit for interval (days, months, years) | "days" |
| outputBucket | S3 bucket for output | "your-bucket" |
| outputPrefix | S3 prefix for output | "earth2-studio/test" |
| scriptName | Name of the script to run | "earth2_ensemble_inference.py" |
| maxGPUs | (Optional) Maximum number of GPUs to use | "2" |

## Examples

### Basic Workflow

Process a single date:

```bash
# Start workflow
./run-earth2-workflow.sh "2023-05-01" "2023-05-01" "1" "days" "your-bucket" "earth2-studio/single-test" "earth2_ensemble_inference.py"

# Check status (use execution ARN from output)
./check-workflow-status.sh arn:aws:states:us-west-2:123456789012:execution:Earth2StudioWorkflow:abc123-def456-789
```

### Multi-Day Workflow

Process multiple dates with one GPU per date:

```bash
# Start workflow
./run-earth2-workflow.sh "2023-05-01" "2023-05-10" "1" "days" "your-bucket" "earth2-studio/multi-test" "earth2_ensemble_inference.py"

# Monitor progress
./check-workflow-status.sh arn:aws:states:us-west-2:123456789012:execution:Earth2StudioWorkflow:abc123-def456-789
```

### GPU-Optimized Workflow

Process multiple dates with GPU optimization (2 GPUs):

```bash
# Start workflow
./run-earth2-workflow.sh "2023-05-01" "2023-05-10" "1" "days" "your-bucket" "earth2-studio/gpu-opt" "earth2_ensemble_inference.py" "2"

# Check status and results
./check-workflow-status.sh arn:aws:states:us-west-2:123456789012:execution:Earth2StudioWorkflow:abc123-def456-789
```

## Archive

The `archive/` directory contains older scripts that were used during development and debugging but are no longer needed for regular operation.