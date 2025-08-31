# Docker Configuration for Earth2Studio

This directory contains Docker configuration files and scripts for building and running Earth2Studio containers.

## Overview

The Docker setup provides containerized environments for running Earth2Studio inference jobs with:
- GPU support via NVIDIA containers
- S3 integration for data access and storage
- Support for both single-date and batch processing
- Caching mechanisms for Earth2 models

## Key Files

### Dockerfiles

- **Dockerfile.earth2**: Main Dockerfile for Earth2Studio inference container
  - Based on NVIDIA's physicsnemo image
  - Installs Earth2Studio and dependencies
  - Sets up the environment for GPU-accelerated inference

- **Dockerfile.earth2-python-utils**: Lightweight container for Python utilities
  - Used for non-GPU tasks in the workflow
  - Handles data preparation and aggregation

### Build Scripts

- **build-and-push-earth2.sh**: Builds and pushes the Earth2Studio container to ECR
  - Creates ECR repository if needed
  - Handles authentication with ECR
  - Tags the image appropriately

- **build-and-push-python-utils.sh**: Builds and pushes the Python utilities container

### Runtime Scripts

- **run_wrapper.sh**: Main container entry point script (Phase 2: Inference)
  - Downloads scripts from S3
  - Sets up S3 mounting for data access
  - Manages Earth2Studio cache directories
  - Handles both single-date and batch processing
  - Uploads results back to S3

- **workflow_phase1_prepare.sh**: Date preparation script
  - First phase of the workflow
  - Generates list of dates to process
  - Formats output for Step Functions

- **workflow_phase3_aggregate.sh**: Results aggregation script
  - Final phase of the workflow
  - Combines results from all processed dates
  - Creates final outputs

## Usage

### Building the Container

```bash
./build-and-push-earth2.sh
```

### Running the Container Locally

```bash
docker run --gpus all -v /path/to/data:/workspace/data \
  -e DATE="2023-05-01" \
  -e OUTPUT_BUCKET="your-bucket" \
  -e OUTPUT_PREFIX="your-prefix" \
  your-account-id.dkr.ecr.region.amazonaws.com/earth2studio:latest \
  /workspace/earth2studio-project/run_wrapper.sh s3://your-bucket/path/to/script.py
```

## Environment Variables

The container supports the following environment variables:

| Variable | Description | Default |
|----------|-------------|---------|
| `DATE` | Single date to process | Required for single-date mode |
| `DATES` | JSON array of dates for batch processing | Required for batch mode |
| `START_DATE` | Start date for date range | "unknown" |
| `END_DATE` | End date for date range | "unknown" |
| `OUTPUT_BUCKET` | S3 bucket for outputs | Required |
| `OUTPUT_PREFIX` | S3 prefix for outputs | Required |
| `SCRIPT_NAME` | Name of script to run | Required if not provided as argument |

## Integration with AWS Batch

These containers are designed to be run as AWS Batch jobs, orchestrated by Step Functions. The workflow:

1. Prepares dates for processing
2. Runs Earth2Studio inference on each date (or batch of dates)
3. Aggregates results from all dates

See the Step Functions workflow definition for the complete orchestration.