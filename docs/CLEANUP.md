# Cleanup Guide

This guide shows how to completely remove Earth2Studio infrastructure from your AWS account.

## What Gets Deleted

### CDK Infrastructure (Automatic)
```bash
cd cdk
cdk destroy --all --force
```

This removes:
- VPC, subnets, NAT gateway, internet gateway
- VPC endpoints (S3, ECR, CloudWatch)
- Batch compute environments and job queues
- Step Functions state machine
- Lambda functions
- IAM roles and policies
- SNS topics

### Manual Cleanup Required

CDK cannot delete these resources automatically:

#### S3 Buckets
```bash
# List your bucket contents
aws s3 ls s3://your-bucket-name --recursive

# Delete all objects first
aws s3 rm s3://your-bucket-name --recursive

# Delete the bucket
aws s3 rb s3://your-bucket-name
```

#### ECR Repositories
```bash
# Delete Earth2Studio repository
aws ecr delete-repository --repository-name earth2studio --force

# Delete Python utils repository  
aws ecr delete-repository --repository-name earth2-python-utils --force
```



## Complete Cleanup Steps

1. **Destroy CDK stacks**
   ```bash
   cd cdk
   cdk destroy --all --force
   ```

2. **Clean up S3 data**
   ```bash
   aws s3 rm s3://your-bucket-name --recursive
   aws s3 rb s3://your-bucket-name
   ```

3. **Remove container images**
   ```bash
   aws ecr delete-repository --repository-name earth2studio --force
   aws ecr delete-repository --repository-name earth2-python-utils --force
   ```

4. **Verify cleanup**
   ```bash
   # Check no stacks remain
   aws cloudformation list-stacks --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE
   
   # Check no buckets remain
   aws s3 ls | grep earth2
   
   # Check no ECR repos remain
   aws ecr describe-repositories | grep earth2
   ```



