# IAM Roles

The deployment creates these IAM roles automatically:

1. **Lambda Execution Role** - Runs the date extraction function
2. **Batch Service Role** - Manages compute environments  
3. **Batch EC2 Instance Role** - For EC2 instances running jobs
4. **Batch Job Execution Role** - For containers processing data
5. **Step Functions Role** - Orchestrates the workflow

## Common Issues

**"Access Denied" uploading to S3**: Check that your bucket name matches the config  
**"Cannot submit job"**: Batch service may still be starting up, wait a few minutes  
**Docker pull failures**: ECR permissions issue, try redeploying

Run `./scripts/validate-deployment.sh` to check your AWS permissions.