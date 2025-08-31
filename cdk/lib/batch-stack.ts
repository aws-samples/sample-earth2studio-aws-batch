import * as cdk from 'aws-cdk-lib';
import { Construct } from 'constructs';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as batch from 'aws-cdk-lib/aws-batch';

/**
 * Props for BatchStack
 */
export interface BatchStackProps extends cdk.StackProps {
  vpc: ec2.IVpc;
}

/**
 * AWS Batch Stack with G6e and C5 compute environments
 */
export class BatchStack extends cdk.Stack {
  public readonly g6eJobQueue: batch.CfnJobQueue;
  public readonly c5JobQueue: batch.CfnJobQueue;

  constructor(scope: Construct, id: string, props: BatchStackProps) {
    super(scope, id, props);

    // Create IAM role for Batch service
    const batchServiceRole = new iam.Role(this, 'BatchServiceRole', {
      assumedBy: new iam.ServicePrincipal('batch.amazonaws.com'),
      managedPolicies: [
        iam.ManagedPolicy.fromAwsManagedPolicyName('service-role/AWSBatchServiceRole')
      ]
    });

    // Create IAM role for EC2 instances
    const ec2Role = new iam.Role(this, 'BatchEC2Role', {
      assumedBy: new iam.ServicePrincipal('ec2.amazonaws.com'),
      managedPolicies: [
        iam.ManagedPolicy.fromAwsManagedPolicyName('service-role/AmazonECSTaskExecutionRolePolicy'),
        iam.ManagedPolicy.fromAwsManagedPolicyName('service-role/AmazonEC2ContainerServiceforEC2Role'),
        iam.ManagedPolicy.fromAwsManagedPolicyName('AmazonS3FullAccess'),
        iam.ManagedPolicy.fromAwsManagedPolicyName('AmazonEC2ContainerRegistryFullAccess'),
        iam.ManagedPolicy.fromAwsManagedPolicyName('AmazonSSMManagedInstanceCore')
      ]
    });

    // Create IAM instance profile
    const instanceProfile = new iam.CfnInstanceProfile(this, 'BatchInstanceProfile', {
      roles: [ec2Role.roleName]
    });

    // Get private subnets
    const privateSubnets = props.vpc.privateSubnets.map(subnet => subnet.subnetId);

    // Create security group for Batch compute environments
    const securityGroup = new ec2.SecurityGroup(this, 'BatchSecurityGroup', {
      vpc: props.vpc,
      description: 'Security group for AWS Batch compute environments',
      allowAllOutbound: true
    });

    // Create launch template for G6e instances with larger EBS volume
    const g6eLaunchTemplate = new ec2.CfnLaunchTemplate(this, 'G6eLaunchTemplate', {
      launchTemplateData: {
        blockDeviceMappings: [
          {
            deviceName: '/dev/xvda',
            ebs: {
              volumeSize: 200,
              volumeType: 'gp3',
              deleteOnTermination: true
            }
          }
        ]
      }
    });

    // Create G6e compute environment
    const g6eComputeEnv = new batch.CfnComputeEnvironment(this, 'G6eComputeEnvironment', {
      computeEnvironmentName: 'earth2studio-g6e-compute',
      type: 'MANAGED',
      state: 'ENABLED',
      serviceRole: batchServiceRole.roleArn,
      computeResources: {
        type: 'EC2',
        allocationStrategy: 'BEST_FIT_PROGRESSIVE',
        maxvCpus: 512,
        minvCpus: 16, // Increased from 0 to 16 to keep one g6e.4xlarge instance warm
        desiredvCpus: 80,
        instanceTypes: ['g6e.4xlarge'],
        subnets: privateSubnets,
        securityGroupIds: [securityGroup.securityGroupId],
        instanceRole: instanceProfile.attrArn,
        ec2Configuration: [
          {
            imageType: 'ECS_AL2_NVIDIA'
          }
        ],
        launchTemplate: {
          launchTemplateId: g6eLaunchTemplate.ref
        }
      }
    });

    // Create C5 compute environment
    const c5ComputeEnv = new batch.CfnComputeEnvironment(this, 'C5ComputeEnvironment', {
      computeEnvironmentName: 'simple-c5-compute-env',
      type: 'MANAGED',
      state: 'ENABLED',
      serviceRole: batchServiceRole.roleArn,
      computeResources: {
        type: 'EC2',
        allocationStrategy: 'BEST_FIT_PROGRESSIVE',
        maxvCpus: 16,
        minvCpus: 0,
        desiredvCpus: 4,
        instanceTypes: ['c5.4xlarge'],
        subnets: privateSubnets,
        securityGroupIds: [securityGroup.securityGroupId],
        instanceRole: instanceProfile.attrArn,
        ec2Configuration: [
          {
            imageType: 'ECS_AL2'
          }
        ]
      }
    });

    // Create G6e job queue
    this.g6eJobQueue = new batch.CfnJobQueue(this, 'G6eJobQueue', {
      jobQueueName: 'earth2studio-g6e-queue',
      priority: 1,
      state: 'ENABLED',
      computeEnvironmentOrder: [
        {
          computeEnvironment: g6eComputeEnv.attrComputeEnvironmentArn,
          order: 1
        }
      ]
    });

    // Create C5 job queue
    this.c5JobQueue = new batch.CfnJobQueue(this, 'C5JobQueue', {
      jobQueueName: 'simple-c5-job-queue',
      priority: 1,
      state: 'ENABLED',
      computeEnvironmentOrder: [
        {
          computeEnvironment: c5ComputeEnv.attrComputeEnvironmentArn,
          order: 1
        }
      ]
    });

    // Outputs
    new cdk.CfnOutput(this, 'G6eJobQueueArn', {
      value: this.g6eJobQueue.ref,
      description: 'The ARN of the G6e Job Queue',
      exportName: 'Earth2StudioG6eJobQueueArn'
    });

    new cdk.CfnOutput(this, 'C5JobQueueArn', {
      value: this.c5JobQueue.ref,
      description: 'The ARN of the C5 Job Queue',
      exportName: 'Earth2StudioC5JobQueueArn'
    });
  }
}