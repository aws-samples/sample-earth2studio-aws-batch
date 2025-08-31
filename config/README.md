# Earth2Studio Configuration

This directory contains the configuration files for your Earth2Studio deployment.

## Quick Setup

1. **Copy the example configuration**:
   ```bash
   cp config/config.example.yaml config/config.yaml
   ```

2. **Edit your configuration**:
   ```bash
   vim config/config.yaml
   ```

3. **Customize the following**:
   - `deployment.region`: Your preferred AWS region
   - `notifications.email`: Your email for workflow notifications
   - `containers.*`: Container names (usually keep defaults)
   - `storage.bucketName`: S3 bucket name pattern (usually keep default)

## Configuration Reference

### `deployment`
- **region**: AWS region where you want to deploy (e.g., `us-east-1`, `eu-west-1`)

### `containers`
- **earth2studio**: Name of the Earth2Studio container in your ECR
- **pythonUtils**: Name of the Python utilities container in your ECR

### `storage`
- **bucketName**: S3 bucket name pattern. Use `${region}` and `${account-suffix}` for dynamic naming

### `notifications`
- **email**: Email address to receive workflow completion/failure notifications

## Example Configurations

### US East (Virginia)
```yaml
deployment:
  region: us-east-1
notifications:
  email: "user@company.com"
```

### Europe (Ireland)
```yaml
deployment:
  region: eu-west-1
notifications:
  email: "user@company.com"
```

### Asia Pacific (Sydney)
```yaml
deployment:
  region: ap-southeast-2
notifications:
  email: "user@company.com"
```

## Next Steps

After configuring, run:
1. `./scripts/setup-containers.sh` - Push containers to ECR
2. `./scripts/deploy.sh` - Deploy the infrastructure

## Troubleshooting

- **Missing config.yaml**: Copy from `config.example.yaml`
- **Invalid region**: Check [AWS Regions](https://docs.aws.amazon.com/general/latest/gr/rande.html)
- **Email not working**: Verify email address and check SNS subscription confirmation