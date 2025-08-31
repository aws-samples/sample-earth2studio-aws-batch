# Setup Guide

## Prerequisites
- AWS account with admin permissions
- AWS CLI v2 configured
- Node.js 18+, Docker, Git

## Quick Setup

1. **Clone and install**
   ```bash
   git clone <repository-url>
   cd e2s-cdk
   npm install -g aws-cdk
   cd cdk && npm install && cd ..
   ```

2. **Configure**
   ```bash
   cp config/config.example.yaml config/config.yaml
   # Edit config/config.yaml with your region and email
   ./scripts/validate-deployment.sh
   ```

3. **Deploy**
   ```bash
   ./docker/setup-containers.sh
   cdk bootstrap  # first time only
   ./scripts/deploy.sh
   ```

4. **Test**
   ```bash
   ./scripts/run-earth2-workflow.sh \
     "2023-05-01" "2023-05-01" "1" "days" \
     "your-bucket-name" "test-run" \
     "earth2_ensemble_inference.py" "1"
   ```

## Verify It's Working

```bash
# Check workflow status
./scripts/check-workflow-status.sh

# View results
aws s3 ls s3://your-bucket-name/test-run/

# Check logs if needed
./scripts/check_batch_job_logs.py --recent 5
```

## Next Steps
- Scale up with more dates/GPUs using the same run command
- See [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for issues
- When done, see [CLEANUP.md](CLEANUP.md) to remove all resources