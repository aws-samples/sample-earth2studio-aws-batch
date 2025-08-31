#!/usr/bin/env python3
import boto3
import argparse
import sys
import time

def get_log_stream_for_job(job_id):
    """Get the CloudWatch log stream for a batch job"""
    batch_client = boto3.client('batch', region_name='us-west-2')
    logs_client = boto3.client('logs', region_name='us-west-2')
    
    try:
        # Get job details
        response = batch_client.describe_jobs(jobs=[job_id])
        if not response['jobs']:
            print(f"Job {job_id} not found")
            return None
        
        job = response['jobs'][0]
        
        # Get log stream name
        if 'logStreamName' in job.get('container', {}):
            return job['container']['logStreamName']
        
        # If logStreamName is not directly available, try to construct it
        attempts = job.get('attempts', [])
        if attempts:
            latest_attempt = attempts[-1]
            if 'container' in latest_attempt and 'logStreamName' in latest_attempt['container']:
                return latest_attempt['container']['logStreamName']
        
        print(f"Log stream not found for job {job_id}")
        return None
        
    except Exception as e:
        print(f"Error getting log stream: {e}")
        return None

def get_logs_for_job(job_id):
    """Get the logs for a batch job"""
    logs_client = boto3.client('logs', region_name='us-west-2')
    
    log_stream = get_log_stream_for_job(job_id)
    if not log_stream:
        return
    
    try:
        # Get log events
        response = logs_client.get_log_events(
            logGroupName='/aws/batch/job',
            logStreamName=log_stream,
            limit=1000  # Adjust as needed
        )
        
        # Print log events
        print(f"=== Logs for job {job_id} ===")
        for event in response['events']:
            print(event['message'])
        
        # Check if there are more logs
        if response.get('nextForwardToken'):
            print("\n(More logs available, use AWS Console to view all logs)")
            
    except Exception as e:
        print(f"Error getting logs: {e}")

def check_job_for_date(job_id):
    """Check if a job processed a specific date"""
    logs_client = boto3.client('logs', region_name='us-west-2')
    
    log_stream = get_log_stream_for_job(job_id)
    if not log_stream:
        return
    
    try:
        # Get log events
        response = logs_client.get_log_events(
            logGroupName='/aws/batch/job',
            logStreamName=log_stream,
            limit=1000
        )
        
        # Look for date processing in logs
        dates_processed = []
        batch_content = None
        
        for event in response['events']:
            message = event['message']
            
            # Check for batch mode
            if "Running in batch mode with multiple dates:" in message:
                batch_content = message.split("Running in batch mode with multiple dates:")[1].strip()
                print(f"Batch content: {batch_content}")
            
            # Check for processing date
            if "Processing date:" in message:
                date = message.split("Processing date:")[1].strip()
                dates_processed.append(date)
            
            # Check for failures
            if "WARNING: Script failed for date" in message:
                failed_date = message.split("WARNING: Script failed for date")[1].split(",")[0].strip()
                print(f"Failed date: {failed_date}")
        
        if dates_processed:
            print(f"Dates processed by job {job_id}: {', '.join(dates_processed)}")
        else:
            print(f"No dates found in logs for job {job_id}")
            
    except Exception as e:
        print(f"Error checking job: {e}")

def main():
    parser = argparse.ArgumentParser(description='Check logs for a batch job')
    parser.add_argument('--job-id', required=True, help='Batch job ID')
    parser.add_argument('--full-logs', action='store_true', help='Show full logs')
    
    args = parser.parse_args()
    
    if args.full_logs:
        get_logs_for_job(args.job_id)
    else:
        check_job_for_date(args.job_id)

if __name__ == "__main__":
    main()