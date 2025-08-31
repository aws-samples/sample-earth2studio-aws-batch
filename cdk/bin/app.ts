#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib';
import { VpcStack } from '../lib/vpc-stack';
import { BatchStack } from '../lib/batch-stack';
import { Earth2JobDefinitionStack } from '../lib/earth2-job-definition-stack';
import { Earth2StepFunctionsStack } from '../lib/earth2-step-functions-stack';
import { Earth2LambdaStack } from '../lib/lambda-stack';
import { ConfigLoader } from '../lib/config';

const app = new cdk.App();

// Load configuration
const configLoader = ConfigLoader.getInstance();

try {
  // Load and validate configuration
  const config = configLoader.loadConfig();
  const accountId = configLoader.getAccountId();
  
  console.log(`🚀 Deploying Earth2Studio to region: ${config.deployment.region}`);
  console.log(`📧 Notifications will be sent to: ${config.notifications.email}`);
  console.log(`🪣 S3 bucket: ${config.storage.bucketName}`);
  console.log(`🏗️ Account: ${accountId}`);

  // Environment configuration from config file
  const env = { 
    account: accountId, 
    region: config.deployment.region 
  };

  // Create VPC stack
  const vpcStack = new VpcStack(app, 'Earth2StudioVpcStack', { env });

  // Create Batch stack with G6e and C5 compute environments
  const batchStack = new BatchStack(app, 'Earth2StudioBatchStack', {
    vpc: vpcStack.vpc,
    env
  });

  // Create Lambda stack
  const lambdaStack = new Earth2LambdaStack(app, 'Earth2LambdaStack', { env });

  // Create Earth2 Job Definition stack with script flexibility
  const earth2JobDefStack = new Earth2JobDefinitionStack(app, 'Earth2JobDefinitionStack', { 
    env,
    configLoader 
  });

  // Create Earth2 Step Functions stack with script flexibility
  const earth2StepFunctionsStack = new Earth2StepFunctionsStack(app, 'Earth2StudioStepFunctionsStack', {
    prepareDatesJobDefinition: earth2JobDefStack.prepareDatesJobDef.ref,
    earth2StudioJobDefinition: earth2JobDefStack.earth2StudioJobDef.ref,
    aggregateResultsJobDefinition: earth2JobDefStack.aggregateResultsJobDef.ref,
    c5JobQueue: batchStack.c5JobQueue.ref,
    g6eJobQueue: batchStack.g6eJobQueue.ref,
    extractDatesLambda: lambdaStack.extractDatesLambda,
    notificationEmail: config.notifications.email,
    configLoader: configLoader,
    env
  });

  // Add dependencies
  batchStack.addDependency(vpcStack);
  earth2JobDefStack.addDependency(vpcStack);
  earth2StepFunctionsStack.addDependency(earth2JobDefStack);
  earth2StepFunctionsStack.addDependency(batchStack);
  earth2StepFunctionsStack.addDependency(lambdaStack);

  // Add tags to all resources
  cdk.Tags.of(app).add('Project', 'Earth2Studio');
  cdk.Tags.of(app).add('Environment', 'Production');
  cdk.Tags.of(app).add('ManagedBy', 'CDK');
  cdk.Tags.of(app).add('Region', config.deployment.region);

} catch (error) {
  console.error('❌ Configuration Error:');
  console.error(error instanceof Error ? error.message : 'Unknown error');
  console.error('\n💡 Quick fix:');
  console.error('1. cp config/config.example.yaml config/config.yaml');
  console.error('2. Edit config/config.yaml with your settings');
  console.error('3. Ensure AWS CLI is configured: aws sts get-caller-identity');
  process.exit(1);
}