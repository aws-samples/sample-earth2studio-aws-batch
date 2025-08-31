import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as path from 'path';

export class Earth2LambdaStack extends cdk.Stack {
  public readonly extractDatesLambda: lambda.Function;

  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    // Create a role for the Lambda function
    const lambdaRole = new iam.Role(this, 'Earth2LambdaRole', {
      assumedBy: new iam.ServicePrincipal('lambda.amazonaws.com'),
      managedPolicies: [
        iam.ManagedPolicy.fromAwsManagedPolicyName('service-role/AWSLambdaBasicExecutionRole'),
      ],
    });

    // Add S3 permissions
    lambdaRole.addToPolicy(new iam.PolicyStatement({
      actions: [
        's3:GetObject',
        's3:PutObject',
        's3:ListBucket',
      ],
      resources: [
        'arn:aws:s3:::*',
      ],
    }));

    // Create the Lambda function for extracting dates
    this.extractDatesLambda = new lambda.Function(this, 'ExtractDatesLambda', {
      runtime: lambda.Runtime.PYTHON_3_9,
      handler: 'extract_dates_lambda.lambda_handler',
      code: lambda.Code.fromAsset(path.join(__dirname, '../../lambda')),
      timeout: cdk.Duration.seconds(30),
      memorySize: 128,
      role: lambdaRole,
    });

    // Output the Lambda function ARN
    new cdk.CfnOutput(this, 'ExtractDatesLambdaArn', {
      value: this.extractDatesLambda.functionArn,
      description: 'ARN of the Extract Dates Lambda function',
    });
  }
}