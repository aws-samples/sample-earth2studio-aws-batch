# 🆘 Troubleshooting Guide

Common issues and solutions for Earth2Studio AWS deployment.

## 🔍 Quick Diagnostics

### Health Check Commands
```bash
# Check AWS credentials
aws sts get-caller-identity

# Check Docker
docker info

# Check Node.js
node --version

# Validate configuration
./scripts/validate-deployment.sh

# Check recent batch jobs
./scripts/check_batch_job_logs.py --recent 5
```

## 🚨 Common Issues

### 1. Deployment Issues

#### CDK Bootstrap Error
**Error:**
```
❌ Need to perform AWS CDK bootstrap
```

**Solution:**
```bash
# Bootstrap CDK for your account/region
cdk bootstrap aws://YOUR-ACCOUNT-ID/YOUR-REGION

# Then retry deployment
./scripts/deploy.sh
```

#### Permission Denied
**Error:**
```
❌ User is not authorized to perform: iam:CreateRole
```

**Solution:**
- Ensure your AWS user has administrative permissions
- Check IAM policies attached to your user/role
- Verify you're using the correct AWS profile

#### Region Not Supported
**Error:**
```
❌ Instance type g6e.4xlarge not available in region
```

**Solution:**
```bash
# Check instance availability
aws ec2 describe-instance-type-offerings \
  --location-type region \
  --filters Name=instance-type,Values=g6e.4xlarge \
  --region YOUR-REGION

# Use supported regions: us-west-2, us-east-1, eu-west-1
```

### 2. Container Issues

#### Docker Build Fails
**Error:**
```
❌ Docker build failed: no space left on device
```

**Solution:**
```bash
# Clean Docker cache
docker system prune -a

# Check disk space
df -h

# Free up space and retry
./docker/setup-containers.sh
```

#### ECR Push Fails
**Error:**
```
❌ denied: requested access to the resource is denied
```

**Solution:**
```bash
# Re-authenticate with ECR
aws ecr get-login-password --region YOUR-REGION | \
  docker login --username AWS --password-stdin \
  YOUR-ACCOUNT.dkr.ecr.YOUR-REGION.amazonaws.com

# Retry container setup
./docker/setup-containers.sh
```





### 4. Resource Issues





#### S3 Access Denied
**Error:**
```
❌ Access Denied: s3://your-bucket/results/
```

**Solution:**
```bash
# Check bucket exists
aws s3 ls s3://your-bucket/

# Check bucket policy
aws s3api get-bucket-policy --bucket your-bucket

# Verify IAM role permissions
aws iam get-role-policy --role-name Earth2BatchExecutionRole --policy-name S3Access
```

## 🔧 Debugging Tools

### 1. Log Analysis
```bash
# Get recent batch job logs
./scripts/check_batch_job_logs.py --recent 10

# Get specific job logs
./scripts/check_batch_job_logs.py --job-id abc123

# Search logs for errors
./scripts/check_batch_job_logs.py --search "ERROR"

# Get Step Functions execution logs
aws stepfunctions describe-execution --execution-arn YOUR-EXECUTION-ARN
```

### 2. Resource Monitoring
```bash
# Check batch compute environment
aws batch describe-compute-environments --region YOUR-REGION

# Check running instances
aws ec2 describe-instances --filters "Name=tag:aws:batch:compute-environment,Values=*"

# Monitor costs
aws ce get-cost-and-usage --time-period Start=2023-05-01,End=2023-05-02 --granularity DAILY --metrics BlendedCost
```

### 3. Configuration Validation
```bash
# Validate full configuration
./scripts/validate-deployment.sh

# Check specific sections
./scripts/validate-deployment.sh --section containers
./scripts/validate-deployment.sh --section storage

# Test configuration parsing
python3 -c "import yaml; print(yaml.safe_load(open('config/config.yaml')))"
```



