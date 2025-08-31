import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as sfn from 'aws-cdk-lib/aws-stepfunctions';
import * as sns from 'aws-cdk-lib/aws-sns';
import * as subscriptions from 'aws-cdk-lib/aws-sns-subscriptions';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import { ConfigLoader } from './config';

export interface Earth2StepFunctionsStackProps extends cdk.StackProps {
  prepareDatesJobDefinition: string;
  earth2StudioJobDefinition: string;
  aggregateResultsJobDefinition: string;
  c5JobQueue: string;
  g6eJobQueue: string;
  extractDatesLambda: lambda.Function;
  notificationEmail?: string;
  configLoader: ConfigLoader;
}

export class Earth2StepFunctionsStack extends cdk.Stack {
  public readonly stateMachine: sfn.CfnStateMachine;
  public readonly stepFunctionsRole: iam.Role;
  public readonly notificationTopic: sns.Topic;

  constructor(scope: Construct, id: string, props: Earth2StepFunctionsStackProps) {
    super(scope, id, props);

    // Create a unique ID for this deployment to avoid naming conflicts
    const uniqueId = cdk.Names.uniqueId(this).substring(0, 8);
    
    // Get configuration values
    const bucketName = props.configLoader.getBucketName();

    // Create SNS topic for notifications
    this.notificationTopic = new sns.Topic(this, 'Earth2WorkflowNotificationTopic', {
      displayName: 'Earth2 Workflow Notifications'
    });

    // Add email subscription if provided
    if (props.notificationEmail) {
      this.notificationTopic.addSubscription(
        new subscriptions.EmailSubscription(props.notificationEmail)
      );
    }

    // Create IAM role for Step Functions
    this.stepFunctionsRole = new iam.Role(this, 'StepFunctionsRole', {
      roleName: `Earth2StepFunctionsRoleV3-${uniqueId}`,
      assumedBy: new iam.ServicePrincipal('states.amazonaws.com'),
    });

    // Add permissions to submit Batch jobs
    this.stepFunctionsRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'batch:SubmitJob',
        'batch:DescribeJobs',
        'batch:TerminateJob'
      ],
      resources: ['*']
    }));

    // Add permissions for CloudWatch Events
    this.stepFunctionsRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'events:PutTargets',
        'events:PutRule',
        'events:DescribeRule'
      ],
      resources: ['*']
    }));

    // Add permissions for SNS with more permissive resource policy
    this.stepFunctionsRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'sns:Publish'
      ],
      resources: ['*'] // More permissive to ensure it works
    }));
    
    // Add permissions to invoke Lambda functions
    this.stepFunctionsRole.addToPolicy(new iam.PolicyStatement({
      effect: iam.Effect.ALLOW,
      actions: [
        'lambda:InvokeFunction'
      ],
      resources: [props.extractDatesLambda.functionArn]
    }));

    // Attach the AWSStepFunctionsFullAccess policy
    this.stepFunctionsRole.addManagedPolicy(
      iam.ManagedPolicy.fromAwsManagedPolicyName('AWSStepFunctionsFullAccess')
    );

    // Define the workflow definition as a JSON object to properly handle $$ references
    const workflowDefinitionObj = {
      Comment: "Earth2Studio Parallel Processing Workflow with GPU Optimization",
      StartAt: "PrepareDates",
      States: {
        PrepareDates: {
          Type: "Task",
          Resource: "arn:aws:states:::lambda:invoke",
          Parameters: {
            FunctionName: props.extractDatesLambda.functionArn,
            Payload: {
              "startDate.$": "$.parameters.startDate",
              "endDate.$": "$.parameters.endDate",
              "interval.$": "$.parameters.interval",
              "intervalUnit.$": "$.parameters.intervalUnit",
              "outputBucket.$": "$.parameters.outputBucket",
              "outputPrefix.$": "$.parameters.outputPrefix",
              "scriptName.$": "$.parameters.scriptName",
              "maxGPUs.$": "$.parameters.maxGPUs"
            }
          },
          ResultPath: "$.dateList",
          Next: "CheckGPUBatchingMode",
          Catch: [
            {
              ErrorEquals: ["States.ALL"],
              Next: "SendFailureNotification"
            }
          ]
        },
        CheckGPUBatchingMode: {
          Type: "Choice",
          Choices: [
            {
              Variable: "$.dateList.Payload.useGPUBatching",
              BooleanEquals: true,
              Next: "ProcessDateBatches"
            }
          ],
          Default: "ProcessDates"
        },
        ProcessDateBatches: {
          Type: "Map",
          ItemsPath: "$.dateList.Payload.dateBatches",
          ItemSelector: {
            "dateBatch.$": "$$.Map.Item.Value", // Will be fixed by sed in deploy.sh
            "scriptName.$": "$.dateList.Payload.scriptName",
            "outputBucket.$": "$.parameters.outputBucket",
            "outputPrefix.$": "$.parameters.outputPrefix",
            "startDate.$": "$.parameters.startDate",
            "endDate.$": "$.parameters.endDate"
          },
          Iterator: {
            StartAt: "RunEarth2InferenceForBatch",
            States: {
              RunEarth2InferenceForBatch: {
                Type: "Task",
                Resource: "arn:aws:states:::batch:submitJob.sync",
                Parameters: {
                  JobName: "earth2-inference-batch",
                  JobDefinition: props.earth2StudioJobDefinition,
                  JobQueue: props.g6eJobQueue,
                  ContainerOverrides: {
                    Environment: [
                      { Name: "DATES", "Value.$": "States.JsonToString($.dateBatch)" },
                      { Name: "START_DATE", "Value.$": "$.startDate" },
                      { Name: "END_DATE", "Value.$": "$.endDate" },
                      { Name: "SCRIPT_NAME", "Value.$": "$.scriptName" },
                      { Name: "OUTPUT_BUCKET", "Value.$": "$.outputBucket" },
                      { Name: "OUTPUT_PREFIX", "Value.$": "$.outputPrefix" },
                      { Name: "S3_BUCKET", "Value.$": "$.outputBucket" }
                    ]
                  }
                },
                End: true
              }
            }
          },
          ResultPath: "$.processInferencesResult",
          Next: "AggregateResults",
          Catch: [
            {
              ErrorEquals: ["States.ALL"],
              Next: "SendFailureNotification"
            }
          ]
        },
        ProcessDates: {
          Type: "Map",
          ItemsPath: "$.dateList.Payload.dates",
          ItemSelector: {
            "date.$": "$$.Map.Item.Value", // Will be fixed by sed in deploy.sh
            "scriptName.$": "$.dateList.Payload.scriptName",
            "outputBucket.$": "$.parameters.outputBucket",
            "outputPrefix.$": "$.parameters.outputPrefix",
            "startDate.$": "$.parameters.startDate",
            "endDate.$": "$.parameters.endDate"
          },
          Iterator: {
            StartAt: "RunEarth2Inference",
            States: {
              RunEarth2Inference: {
                Type: "Task",
                Resource: "arn:aws:states:::batch:submitJob.sync",
                Parameters: {
                  JobName: "earth2-inference",
                  JobDefinition: props.earth2StudioJobDefinition,
                  JobQueue: props.g6eJobQueue,
                  ContainerOverrides: {
                    Environment: [
                      { Name: "DATE", "Value.$": "$.date" },
                      { Name: "START_DATE", "Value.$": "$.startDate" },
                      { Name: "END_DATE", "Value.$": "$.endDate" },
                      { Name: "SCRIPT_NAME", "Value.$": "$.scriptName" },
                      { Name: "OUTPUT_BUCKET", "Value.$": "$.outputBucket" },
                      { Name: "OUTPUT_PREFIX", "Value.$": "$.outputPrefix" },
                      { Name: "S3_BUCKET", "Value.$": "$.outputBucket" }
                    ]
                  }
                },
                End: true
              }
            }
          },
          ResultPath: "$.processInferencesResult",
          Next: "AggregateResults",
          Catch: [
            {
              ErrorEquals: ["States.ALL"],
              Next: "SendFailureNotification"
            }
          ]
        },
        AggregateResults: {
          Type: "Task",
          Resource: "arn:aws:states:::batch:submitJob.sync",
          Parameters: {
            JobName: "aggregate-earth2-results",
            JobDefinition: props.aggregateResultsJobDefinition,
            JobQueue: props.c5JobQueue,
            ContainerOverrides: {
              Command: [
                "/app/run_earth2_aggregate_script.sh",
                `s3://${bucketName}/earth2-scripts/src/aggregate_results.py`
              ],
              Environment: [
                { Name: "INPUT_BUCKET", "Value.$": "$.parameters.outputBucket" },
                { Name: "INPUT_PREFIX", "Value.$": "$.parameters.outputPrefix" },
                { Name: "START_DATE", "Value.$": "$.parameters.startDate" },
                { Name: "END_DATE", "Value.$": "$.parameters.endDate" },
                { Name: "DATE_LIST", "Value.$": "$.dateList.Payload.dateListFile" },
                { Name: "OUTPUT_BUCKET", "Value.$": "$.parameters.outputBucket" },
                { Name: "OUTPUT_PREFIX", "Value.$": "$.parameters.outputPrefix" }
              ]
            }
          },
          ResultPath: "$.aggregateResult",
          Next: "SendNotification",
          Catch: [
            {
              ErrorEquals: ["States.ALL"],
              Next: "SendFailureNotification"
            }
          ]
        },
        SendNotification: {
          Type: "Task",
          Resource: "arn:aws:states:::sns:publish",
          Parameters: {
            TopicArn: this.notificationTopic.topicArn,
            Message: {
              "WorkflowExecution.$": "$$.Execution.Id",
              Status: "COMPLETED",
              "StartTime.$": "$$.Execution.StartTime",
              "CompletionTime.$": "$$.State.EnteredTime",
              "Results.$": "$.aggregateResult"
            },
            Subject: "Earth2 Workflow Completed"
          },
          End: true
        },
        SendFailureNotification: {
          Type: "Task",
          Resource: "arn:aws:states:::sns:publish",
          Parameters: {
            TopicArn: this.notificationTopic.topicArn,
            Message: {
              "WorkflowExecution.$": "$$.Execution.Id",
              Status: "FAILED",
              "Error.$": "$.Error",
              "Cause.$": "$.Cause"
            },
            Subject: "Earth2 Workflow Failed"
          },
          End: true
        }
      }
    };
    
    // Convert the JSON object to a string for the state machine definition
    const workflowDefinition = JSON.stringify(workflowDefinitionObj);

    // Create the state machine
    this.stateMachine = new sfn.CfnStateMachine(this, 'Earth2StudioWorkflow', {
      stateMachineName: `Earth2StudioWorkflowV3-${uniqueId}`,
      roleArn: this.stepFunctionsRole.roleArn,
      definitionString: workflowDefinition
    });

    // Output the state machine ARN with unique export name
    new cdk.CfnOutput(this, 'StateMachineArn', {
      value: this.stateMachine.ref,
      description: 'The ARN of the Earth2Studio Workflow State Machine V3',
      exportName: `Earth2StudioWorkflowArnV3-${uniqueId}`
    });

    // Output the notification topic ARN with unique export name
    new cdk.CfnOutput(this, 'NotificationTopicArn', {
      value: this.notificationTopic.topicArn,
      description: 'The ARN of the SNS topic for workflow notifications V3',
      exportName: `Earth2NotificationTopicArnV3-${uniqueId}`
    });
  }
}