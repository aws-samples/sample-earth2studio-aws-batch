# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2025-01-23

### Added
- Initial release of Earth2Studio AWS Batch workflow
- Complete CDK infrastructure for AWS Batch and Step Functions
- Earth2Studio ensemble inference with FCN model
- Multi-day workflow support with intelligent date batching
- Zarr dataset output with PNG visualizations
- Results aggregation script for workflow summaries
- Production-ready Docker containers with optimized builds
- Comprehensive documentation and setup guides
- IAM roles and policies for secure AWS operations
- Workflow monitoring and status checking tools

### Features
- **Earth2Studio Integration**: Full support for NVIDIA Earth2Studio ensemble forecasting
- **AWS Batch Processing**: Scalable GPU-based computation on AWS
- **Step Functions Orchestration**: Reliable workflow management with error handling
- **Multi-day Workflows**: Process date ranges with automatic batching
- **Data Storage**: Efficient Zarr format output with S3 integration
- **Visualization**: Automatic PNG generation for forecast visualization
- **Result Aggregation**: Summary statistics and metadata collection
- **Monitoring**: CloudWatch integration and workflow status tracking

### Infrastructure
- CDK-based infrastructure as code
- VPC with public/private subnet configuration
- AWS Batch compute environments with GPU support
- Step Functions state machine for workflow orchestration
- Lambda functions for date processing and workflow management
- S3 integration for data storage and script distribution
- IAM roles with least-privilege access

### Documentation
- Complete setup and deployment guide
- Architecture documentation with diagrams
- Configuration reference
- Troubleshooting guide
- API documentation for all components

### Supported Models
- FCN (Fully Convolutional Network) ensemble forecasting
- Support for additional Earth2Studio models (SFNO, DLWP, etc.)

### Supported Variables
- 2-meter temperature (t2m)
- Total column water vapor (tcwv)
- Extensible for additional meteorological variables

[1.0.0]: https://github.com/your-org/earth2studio-aws-batch/releases/tag/v1.0.0