# Lambda Functions for Earth2Studio Workflow

This directory contains AWS Lambda functions used in the Earth2Studio workflow.

## Overview

The Lambda functions serve as the first phase of the Earth2Studio workflow, preparing the dates to be processed by the Earth2 inference jobs.

## Functions

### extract_dates_lambda.py

This Lambda function generates a list of dates for Earth2Studio processing based on input parameters. It's the first step in the workflow and determines which dates will be processed.

#### Key Features

- Generates dates based on start date, end date, interval, and interval unit
- Supports GPU optimization by batching dates when there are more dates than available GPUs
- Creates and uploads a date list file to S3 for use by subsequent workflow steps
- Returns structured output for Step Functions to process

#### Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `startDate` | Start date in YYYY-MM-DD format | Required |
| `endDate` | End date in YYYY-MM-DD format | Required |
| `interval` | Interval between dates | 1 |
| `intervalUnit` | Unit for interval (days, months, years) | "days" |
| `outputBucket` | S3 bucket for output | Required |
| `outputPrefix` | S3 prefix for output | Required |
| `maxGPUs` | Maximum number of GPUs to use | None (one GPU per date) |
| `scriptName` | Name of the script to run | "earth2_inference.py" |

#### Return Value

The function returns a dictionary with:

```json
{
  "dates": ["2023-05-01", "2023-05-02", ...],
  "dateBatches": [["2023-05-01", "2023-05-02"], ...],
  "dateListFile": "s3://bucket/prefix/date_list.json",
  "scriptName": "earth2_inference.py",
  "useGPUBatching": true|false
}
```

#### GPU Optimization

When `maxGPUs` is specified and there are more dates than GPUs, the function will batch dates to optimize GPU usage:

1. Calculates how many dates should be processed per GPU
2. Groups dates into batches accordingly
3. Sets `useGPUBatching` to true, which triggers the batch processing path in the Step Functions workflow

## Dependencies

The Lambda function requires the following dependencies, specified in `requirements.txt`:

- `boto3`: AWS SDK for Python
- `python-dateutil`: For date manipulation and calculations

## Integration with Step Functions

This Lambda function is integrated into the Step Functions workflow as the first step:

1. The Lambda function is invoked with parameters from the workflow input
2. It generates the date list and batches if needed
3. The output is used by Step Functions to determine:
   - Which path to take (batch or individual processing)
   - What dates to process
   - Which script to run

## Deployment

The Lambda function is deployed as part of the Earth2Studio CDK stack. See the `cdk/lib/lambda-stack.ts` file for deployment details.