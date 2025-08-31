# Configuration

Edit `config/config.yaml` with your settings:

```yaml
deployment:
  region: us-west-2

containers:
  earth2studio: "earth2studio:latest"
  pythonUtils: "earth2-python-utils:latest"

storage:
  bucketName: "earth2-studio-${region}-${account-suffix}"

notifications:
  email: "your-email@example.com"
```

Run `./scripts/validate-deployment.sh` to check your config.