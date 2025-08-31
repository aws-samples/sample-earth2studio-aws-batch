import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as batch from 'aws-cdk-lib/aws-batch';
import { ConfigLoader } from './config';

/**
 * Props for Earth2JobDefinitionStack
 */
export interface Earth2JobDefinitionStackProps extends cdk.StackProps {
  configLoader: ConfigLoader;
}

/**
 * Stack for Earth2Studio job definitions with script flexibility
 */
export class Earth2JobDefinitionStack extends cdk.Stack {
  public readonly earth2StudioJobDef: batch.CfnJobDefinition;
  public readonly prepareDatesJobDef: batch.CfnJobDefinition;
  public readonly aggregateResultsJobDef: batch.CfnJobDefinition;

  constructor(scope: Construct, id: string, props: Earth2JobDefinitionStackProps) {
    super(scope, id, props);

    // Create a unique ID for this deployment to avoid naming conflicts
    const uniqueId = cdk.Names.uniqueId(this).substring(0, 8);
    const timestamp = Date.now();

    // Create IAM role for job execution with S3 access
    const jobRole = new iam.Role(this, 'Earth2BatchJobRole', {
      roleName: `Earth2BatchJobRoleV2-${uniqueId}`,
      assumedBy: new iam.ServicePrincipal('ecs-tasks.amazonaws.com'),
    });

    // Get configuration values
    const bucketName = props.configLoader.getBucketName();
    const pythonUtilsImage = props.configLoader.getECRImageUrl('pythonUtils');
    const earth2StudioImage = props.configLoader.getECRImageUrl('earth2studio');

    // Add S3 permissions to job role
    jobRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        's3:GetObject',
        's3:PutObject',
        's3:ListBucket'
      ],
      resources: [
        `arn:aws:s3:::${bucketName}`,
        `arn:aws:s3:::${bucketName}/*`
      ]
    }));
    
    // Add CloudWatch permissions to job role for metrics
    jobRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'cloudwatch:PutMetricData',
        'cloudwatch:GetMetricData',
        'cloudwatch:GetMetricStatistics',
        'cloudwatch:ListMetrics'
      ],
      resources: ['*']
    }));
    
    // Add ECR permissions to job role
    jobRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'ecr:GetAuthorizationToken',
        'ecr:BatchCheckLayerAvailability',
        'ecr:GetDownloadUrlForLayer',
        'ecr:BatchGetImage',
        'ecr:DescribeRepositories',
        'ecr:ListImages',
        'ecr:DescribeImages'
      ],
      resources: ['*']
    }));

    // Create job definition for prepare-earth2-dates.py using wrapper script with environment variables
    this.prepareDatesJobDef = new batch.CfnJobDefinition(this, 'PrepareDatesJobDefinition', {
      jobDefinitionName: `earth2-prepare-dates-job-v2-${timestamp}`,
      type: 'container',
      containerProperties: {
        image: pythonUtilsImage,
        vcpus: 1,
        memory: 2048,
        command: [
          "echo", "Date preparation now handled by Lambda function", 
          `s3://${bucketName}/earth2-scripts/src/prepare_earth2_dates.py`
        ],
        environment: [
          { name: 'START_DATE', value: '$param1' },
          { name: 'END_DATE', value: '$param2' },
          { name: 'INTERVAL', value: '$param3' },
          { name: 'INTERVAL_UNIT', value: '$param4' },
          { name: 'OUTPUT_BUCKET', value: '$param5' },
          { name: 'OUTPUT_PREFIX', value: '$param6' }
        ],
        jobRoleArn: jobRole.roleArn
      },
      timeout: {
        attemptDurationSeconds: 300
      },
      retryStrategy: {
        attempts: 1
      }
    });

    // Create job definition for Earth2Studio inference using the Earth2Studio container
    // Updated to use a simplified wrapper script with direct environment variables
    this.earth2StudioJobDef = new batch.CfnJobDefinition(this, 'Earth2StudioJobDefinition', {
      jobDefinitionName: `earth2-run-inference-job-v2-${timestamp}`,
      type: 'container',
      containerProperties: {
        image: earth2StudioImage,
        vcpus: 4,
        memory: 16384, // 16GB memory
        // Use wrapper script without arguments to avoid variable expansion issues in AWS Batch
        command: [
          "/workspace/earth2studio-project/run_wrapper.sh"
        ],
        privileged: true, // Required for FUSE access
        environment: [
          { name: 'DATE', value: '$param1' },
          { name: 'SCRIPT_NAME', value: '$param2' },
          { name: 'OUTPUT_BUCKET', value: '$param3' },
          { name: 'OUTPUT_PREFIX', value: '$param4' },
          { name: 'S3_BUCKET', value: '${OUTPUT_BUCKET}' }, // Use OUTPUT_BUCKET variable instead of $param3
          { name: 'ENABLE_GPU_MONITORING', value: '$param5' }, // Optional: true/false
          { name: 'GPU_METRICS_INTERVAL', value: '$param6' } // Optional: interval in seconds
        ],
        jobRoleArn: jobRole.roleArn,
        resourceRequirements: [
          {
            type: 'GPU',
            value: '1'
          }
        ]
      },
      timeout: {
        attemptDurationSeconds: 86400 // 24 hours
      },
      retryStrategy: {
        attempts: 1
      }
    });

    // Create job definition for aggregating Earth2Studio results using wrapper script with environment variables
    this.aggregateResultsJobDef = new batch.CfnJobDefinition(this, 'AggregateResultsJobDefinition', {
      jobDefinitionName: `earth2-aggregate-results-job-v2-${timestamp}`,
      type: 'container',
      containerProperties: {
        image: pythonUtilsImage,
        vcpus: 2,
        memory: 4096,
        command: [
          "/app/run_earth2_aggregate_script.sh", 
          `s3://${bucketName}/earth2-scripts/src/aggregate_results.py`
        ],
        environment: [
          { name: 'INPUT_BUCKET', value: '$param1' },
          { name: 'INPUT_PREFIX', value: '$param2' },
          { name: 'DATE_LIST', value: '$param3' },
          { name: 'OUTPUT_BUCKET', value: '$param4' },
          { name: 'OUTPUT_PREFIX', value: '$param5' }
        ],
        jobRoleArn: jobRole.roleArn
      },
      timeout: {
        attemptDurationSeconds: 3600 // 1 hour
      },
      retryStrategy: {
        attempts: 1
      }
    });

    // Outputs with unique export names to avoid conflicts
    new cdk.CfnOutput(this, 'PrepareDatesJobDefinitionArn', {
      value: this.prepareDatesJobDef.ref,
      description: 'The ARN of the Earth2 Prepare Dates Job Definition V2',
      exportName: `Earth2PrepareDatesJobDefinitionArnV2-${uniqueId}`
    });

    new cdk.CfnOutput(this, 'Earth2StudioJobDefinitionArn', {
      value: this.earth2StudioJobDef.ref,
      description: 'The ARN of the Earth2Studio Inference Job Definition V2',
      exportName: `Earth2StudioJobDefinitionArnV2-${uniqueId}`
    });

    new cdk.CfnOutput(this, 'AggregateResultsJobDefinitionArn', {
      value: this.aggregateResultsJobDef.ref,
      description: 'The ARN of the Earth2 Aggregate Results Job Definition V2',
      exportName: `Earth2AggregateResultsJobDefinitionArnV2-${uniqueId}`
    });
  }
}