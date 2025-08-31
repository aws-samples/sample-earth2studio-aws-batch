# Earth2Studio CDK Infrastructure

This directory contains the AWS Cloud Development Kit (CDK) code that defines the infrastructure for the Earth2Studio workflow.

## Architecture Overview

The Earth2Studio infrastructure consists of several stacks that work together to create a complete workflow:

1. **VPC Stack**: Creates the networking infrastructure
2. **Batch Stack**: Sets up AWS Batch compute environments and job queues
3. **Lambda Stack**: Deploys the Lambda function for date extraction
4. **Job Definition Stack**: Creates AWS Batch job definitions for different workflow phases
5. **Step Functions Stack**: Orchestrates the entire workflow

## Stack Details

### VPC Stack (`vpc-stack.ts`)

Creates a VPC with public and private subnets for running the Earth2Studio workloads.

- **Public Subnets**: For NAT Gateways and other public-facing resources
- **Private Subnets**: For running AWS Batch jobs securely

### Batch Stack (`batch-stack.ts`)

Sets up AWS Batch compute environments and job queues:

- **G6e Compute Environment**: For GPU-accelerated Earth2Studio inference jobs
  - Uses G6e instances with NVIDIA GPUs
  - Auto-scales based on workload
  
- **C5 Compute Environment**: For CPU-only preprocessing and aggregation jobs
  - Uses C5 instances for cost-effective CPU processing
  - Auto-scales based on workload

- **Job Queues**: Separate queues for GPU and CPU workloads

### Lambda Stack (`lambda-stack.ts`)

Deploys the Lambda function for date extraction:

- **Extract Dates Lambda**: Generates dates for processing based on input parameters
- Includes support for GPU optimization through date batching

### Job Definition Stack (`earth2-job-definition-stack.ts`)

Creates AWS Batch job definitions for different workflow phases:

- **Prepare Dates Job**: For preprocessing and date preparation
- **Earth2Studio Job**: For running Earth2Studio inference with GPU acceleration
- **Aggregate Results Job**: For combining results from multiple dates

### Step Functions Stack (`earth2-step-functions-stack.ts`)

Orchestrates the entire workflow:

- **State Machine**: Defines the workflow logic
  - Extracts dates using Lambda
  - Processes dates in parallel using AWS Batch
  - Aggregates results
  - Sends notifications

- **IAM Roles**: Creates necessary permissions for Step Functions execution
- **SNS Topic**: For workflow notifications

## Deployment

The infrastructure is deployed using the CDK CLI:

```bash
# Install dependencies
npm install

# Build TypeScript code
npm run build

# Deploy all stacks
cdk deploy --all
```

Or use the provided deployment script:

```bash
./scripts/deploy.sh
```

## Configuration

The main configuration is in `bin/app.ts`:

- **AWS Account and Region**: Set in the `env` object
- **Email Notifications**: Configure the `notificationEmail` parameter
- **Stack Dependencies**: Defined using `addDependency()`

## Stack Outputs

After deployment, the following outputs are available:

- **StateMachineArn**: ARN of the Step Functions state machine
- **NotificationTopicArn**: ARN of the SNS notification topic
- **JobQueueArns**: ARNs of the AWS Batch job queues
- **JobDefinitionArns**: ARNs of the AWS Batch job definitions

## Dependencies Between Stacks

The stacks have the following dependencies:

1. Batch Stack depends on VPC Stack
2. Job Definition Stack depends on VPC Stack
3. Step Functions Stack depends on:
   - Job Definition Stack
   - Batch Stack
   - Lambda Stack

## Versioning

The stacks include version numbers in resource names to support updates without conflicts:

- Resources are named with a version suffix (e.g., `Earth2StudioWorkflowV3`)
- A unique ID is generated for each deployment to avoid naming conflicts

## Tags

All resources are tagged with:

- **Project**: Earth2Studio
- **Environment**: Production
- **ManagedBy**: CDK

## IAM Roles and Permissions

The CDK creates several IAM roles with specific permissions for different components. For a complete breakdown of all roles and their permissions, see:

**[IAM Roles and Policies Reference](../docs/IAM_ROLES_AND_POLICIES.md)**

This document explains:
- What each role does and why it needs specific permissions
- Common permission issues and how to troubleshoot them
- Security best practices implemented
- Monitoring and troubleshooting guidance