# Earth2Studio AWS Deployment

> **⚠️ Legal Disclaimer**  
> Sample code, software libraries, command line tools, proofs of concept, templates, or other related technology are provided as AWS Content or Third-Party Content under the AWS Customer Agreement, or the relevant written agreement between you and AWS (whichever applies). You should not use this AWS Content or Third-Party Content in your production accounts, or on production or other critical data. You are responsible for testing, securing, and optimizing the AWS Content or Third-Party Content, such as sample code, as appropriate for production grade use based on your specific quality control practices and standards. Deploying AWS Content or Third-Party Content may incur AWS charges for creating or using AWS chargeable resources, such as running Amazon EC2 instances or using Amazon S3 storage.

A complete AWS infrastructure solution for deploying and running [NVIDIA Earth2Studio](https://github.com/NVIDIA/earth2studio) at scale. Built with AWS CDK, this solution orchestrates containerized Earth2Studio workflows using AWS Batch for GPU compute, Step Functions for workflow management, Lambda for dynamic processing, S3 for persistent data storage, and SNS for notifications.

## 🌍 What is Earth2Studio?

Earth2Studio is NVIDIA's Python framework for weather and climate modeling using AI. This project provides the AWS infrastructure to run Earth2Studio inference jobs in parallel across multiple dates, automatically scaling compute resources and aggregating results.

## ✨ Key Features

- **🚀 Scalable Parallel Processing**: Run Earth2Studio inference across multiple dates simultaneously using AWS Batch
- **☁️ Infrastructure as Code**: Complete AWS CDK deployment for reproducible, version-controlled infrastructure
- **🐳 Containerized Workflows**: Pre-built Docker containers with Earth2Studio dependencies stored in Amazon ECR
- **📊 Intelligent Resource Management**: GPU optimization and automatic batching via Lambda functions
- **🔄 Serverless Orchestration**: AWS Step Functions for reliable, visual workflow management
- **💾 Persistent Data Storage**: Amazon S3 for scalable input/output data management with lifecycle policies
- **📈 Comprehensive Monitoring**: CloudWatch integration for logging, metrics, and alerting
- **📧 Smart Notifications**: SNS-based notifications for workflow completion and failures


## 🔄 Workflow Architecture

**Infrastructure as Code:** Deployed via AWS CDK for reproducible, version-controlled infrastructure.

![Earth2Studio Workflow Architecture](images/DTN-StepFunction-Workflow-Page_v2.png)

**Workflow Steps:**
1. **User Input**: Specify date range and parameters
2. **Lambda**: Generate list of dates to process
3. **Step Functions**: Orchestrate parallel execution
4. **AWS Batch (GPU)**: Run Earth2Studio inference on GPU instances
5. **S3 Storage**: Store individual results from each date
6. **AWS Batch (CPU)**: Aggregate all results into final output
7. **S3 Storage**: Store final aggregated results
8. **SNS Notification**: Alert user of completion

**Key AWS Services:**
- **AWS CDK**: Infrastructure as Code deployment
- **Lambda**: Dynamic date range generation and processing logic
- **Step Functions**: Workflow orchestration and state management
- **AWS Batch**: Scalable GPU compute and CPU aggregation
- **S3**: Persistent storage for inputs, outputs, and intermediate results
- **SNS**: Workflow completion notifications
- **ECR**: Container image registry for Earth2Studio environments
- **CloudWatch**: Comprehensive monitoring, logging, and alerting

## 🚀 Quick Start

### Prerequisites

- AWS Account with administrative permissions
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) configured
- [Node.js 18+](https://nodejs.org/) installed
- [Docker](https://docs.docker.com/get-docker/) installed and running

### 1. Clone and Configure

```bash
git clone <repository-url>
cd earth2studio-aws-batch

# Copy and customize configuration
cp config/config.example.yaml config/config.yaml
```

Edit `config/config.yaml` with your AWS region and notification email.

### 2. Install Dependencies

```bash
# Install CDK dependencies
cd cdk
npm install
cd ..
```

### 3. Deploy Infrastructure

```bash
# Build and push Docker containers to ECR
./docker/setup-containers.sh

# Deploy complete AWS infrastructure via CDK
./scripts/deploy.sh
```

### 4. Run Your First Workflow

```bash
# Process 3 days of weather data with 2 GPUs
# Note: Replace bucket name with the one created by CDK deployment
./scripts/run-earth2-workflow.sh \
  "2023-05-01" "2023-05-03" "1" "days" \
  "earth2-studio-us-west-2-XXXX" "earth2-results" \
  "earth2_ensemble_inference.py" "2"
```

**Parameter Explanation:**
- `"1" "days"` - Generate forecasts every 1 day between start/end dates (options: days/months/years)
- `"earth2_ensemble_inference.py"` - Weather modeling script (located in `earth2-scripts/src/`) that runs NVIDIA's FCN model with ensemble forecasting
- `"2"` - Maximum GPUs for parallel processing; batches dates across available GPUs for cost optimization

**Custom Scripts:** The example above runs the default ensemble workflow. To use your own custom weather modeling script, place any Python script in the `earth2-scripts/src/` directory and it will be automatically uploaded to S3 during deployment. If you've already deployed the infrastructure, manually copy your script to S3: `aws s3 cp your_script.py s3://your-bucket/earth2-scripts/src/`

## 📖 Documentation

| Guide | Description |
|-------|-------------|
| [Setup Guide](docs/SETUP_GUIDE.md) | Complete deployment walkthrough |
| [Configuration](docs/CONFIGURATION.md) | Configuration file reference |
| [IAM Roles](docs/IAM_ROLES_AND_POLICIES.md) | Security and permissions overview |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Common issues and solutions |
| [Cleanup Guide](docs/CLEANUP.md) | Remove all AWS resources |

## 🛠️ Project Structure

```
earth2studio-aws-batch/
├── 📁 config/              # Configuration files
├── 📁 docker/              # Container definitions and scripts
├── 📁 cdk/                 # AWS CDK infrastructure code
├── 📁 lambda/              # Lambda function source code
├── 📁 scripts/             # Deployment and utility scripts
├── 📁 earth2-scripts/      # Earth2Studio Python workflows
└── 📁 docs/                # Documentation
```

## 🔧 Configuration

The system is configured via `config/config.yaml`:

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



## 📄 License

This project is licensed under the [MIT-0 License](LICENSE).



## 🙏 Acknowledgments

This open source framework was developed by the HPC team within Amazon Web Services (AWS) Worldwide Specialist Organization (WWSO), led by Satheesh Maheswaran. The author acknowledges and thanks Soham Garg (AWS) and Tim Brown (AWS) for their invaluable contributions and insights that helped shape this project, and Stefan Weissenberger (NVIDIA) for his expertise and guidance related to Earth2Studio.



---

**Ready to deploy Earth2Studio on AWS?** Start with our [Setup Guide](docs/SETUP_GUIDE.md)!