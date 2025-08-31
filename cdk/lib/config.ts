import * as fs from 'fs';
import * as path from 'path';
import * as yaml from 'js-yaml';
import { execSync } from 'child_process';

export interface Earth2Config {
  deployment: {
    region: string;
  };
  containers: {
    earth2studio: string;
    pythonUtils: string;
  };
  storage: {
    bucketName: string;
  };
  notifications: {
    email: string;
  };
}

export class ConfigLoader {
  private static instance: ConfigLoader;
  private config: Earth2Config | null = null;
  private accountId: string | null = null;

  private constructor() {}

  public static getInstance(): ConfigLoader {
    if (!ConfigLoader.instance) {
      ConfigLoader.instance = new ConfigLoader();
    }
    return ConfigLoader.instance;
  }

  public loadConfig(): Earth2Config {
    if (this.config) {
      return this.config;
    }

    const configPath = path.join(__dirname, '../../config/config.yaml');
    
    // Check if config file exists
    if (!fs.existsSync(configPath)) {
      throw new Error(`
Configuration file not found: ${configPath}

Please create your configuration file:
1. cp config/config.example.yaml config/config.yaml
2. Edit config/config.yaml with your settings

See config/README.md for detailed instructions.
      `);
    }

    try {
      const configContent = fs.readFileSync(configPath, 'utf8');
      const rawConfig = yaml.load(configContent) as any;
      
      // Validate configuration structure
      this.validateConfig(rawConfig);
      
      // Process dynamic values
      this.config = this.processConfig(rawConfig);
      
      return this.config;
    } catch (error) {
      if (error instanceof Error) {
        throw new Error(`Failed to load configuration: ${error.message}`);
      }
      throw new Error('Failed to load configuration: Unknown error');
    }
  }

  public getAccountId(): string {
    if (this.accountId) {
      return this.accountId;
    }

    try {
      const result = execSync('aws sts get-caller-identity --query Account --output text', { 
        encoding: 'utf8',
        stdio: ['pipe', 'pipe', 'pipe']
      });
      this.accountId = result.trim();
      return this.accountId;
    } catch (error) {
      throw new Error(`
Failed to get AWS account ID. Please ensure:
1. AWS CLI is installed and configured
2. You have valid AWS credentials
3. Run: aws sts get-caller-identity

Error: ${error instanceof Error ? error.message : 'Unknown error'}
      `);
    }
  }

  private validateConfig(config: any): void {
    const requiredFields = [
      'deployment.region',
      'containers.earth2studio',
      'containers.pythonUtils',
      'storage.bucketName',
      'notifications.email'
    ];

    for (const field of requiredFields) {
      const value = this.getNestedValue(config, field);
      if (!value || typeof value !== 'string' || value.trim() === '') {
        throw new Error(`
Configuration validation failed: Missing or empty field '${field}'

Please check your config/config.yaml file and ensure all required fields are set.
See config/README.md for configuration examples.
        `);
      }
    }

    // Validate email format (basic check)
    const email = config.notifications.email;
    if (!email.includes('@') || !email.includes('.')) {
      throw new Error(`
Configuration validation failed: Invalid email format '${email}'

Please provide a valid email address for notifications.
      `);
    }

    // Validate region format (basic check)
    const region = config.deployment.region;
    if (!/^[a-z]{2}-[a-z]+-\d+$/.test(region)) {
      console.warn(`Warning: Region '${region}' doesn't match typical AWS region format (e.g., us-east-1)`);
    }
  }

  private processConfig(rawConfig: any): Earth2Config {
    const accountId = this.getAccountId();
    const region = rawConfig.deployment.region;
    
    // Generate account suffix (last 4 digits for uniqueness)
    const accountSuffix = accountId.slice(-4);
    
    // Process bucket name with variable substitution
    let bucketName = rawConfig.storage.bucketName;
    bucketName = bucketName.replace('${region}', region);
    bucketName = bucketName.replace('${account-suffix}', accountSuffix);
    
    return {
      deployment: {
        region: region
      },
      containers: {
        earth2studio: rawConfig.containers.earth2studio,
        pythonUtils: rawConfig.containers.pythonUtils
      },
      storage: {
        bucketName: bucketName
      },
      notifications: {
        email: rawConfig.notifications.email
      }
    };
  }

  private getNestedValue(obj: any, path: string): any {
    return path.split('.').reduce((current, key) => current?.[key], obj);
  }

  // Helper methods for CDK stacks
  public getECRImageUrl(containerName: 'earth2studio' | 'pythonUtils'): string {
    const config = this.loadConfig();
    const accountId = this.getAccountId();
    const region = config.deployment.region;
    const imageName = config.containers[containerName];
    
    return `${accountId}.dkr.ecr.${region}.amazonaws.com/${imageName}`;
  }

  public getBucketName(): string {
    const config = this.loadConfig();
    return config.storage.bucketName;
  }

  public getRegion(): string {
    const config = this.loadConfig();
    return config.deployment.region;
  }

  public getNotificationEmail(): string {
    const config = this.loadConfig();
    return config.notifications.email;
  }
}