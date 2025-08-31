#!/usr/bin/env python3
import boto3
import argparse
import sys
import json
from datetime import datetime, timedelta

def list_recent_batch_jobs(hours=24):
    """List recent batch jobs"""
    batch_client = boto3.client('batch', region_name='us-west-2')
    
    try:
        # List jobs
        response = batch_client.list_jobs(
            jobQueue='earth2studio-g6e-queue',
            filters=[
                {
                    'name': 'JOB_NAME',
                    'values': ['earth2-inference-batch']
                }
            ],
            maxResults=100
        )
        
        return response.get('jobSummaryList', [])
    except Exception as e:
        print(f"Error listing batch jobs: {e}")
        return []

def get_job_details(job_id):
    """Get details for a batch job"""
    batch_client = boto3.client('batch', region_name='us-west-2')
    
    try:
        response = batch_client.describe_jobs(jobs=[job_id])
        if not response['jobs']:
            return None
        
        return response['jobs'][0]
    except Exception as e:
        print(f"Error getting job details: {e}")
        return None

def get_log_stream_for_job(job_id):
    """Get the CloudWatch log stream for a batch job"""
    job = get_job_details(job_id)
    if not job:
        return None
    
    # Get log stream name
    if 'logStreamName' in job.get('container', {}):
        return job['container']['logStreamName']
    
    # If logStreamName is not directly available, try to construct it
    attempts = job.get('attempts', [])
    if attempts:
        latest_attempt = attempts[-1]
        if 'container' in latest_attempt and 'logStreamName' in latest_attempt['container']:
            return latest_attempt['container']['logStreamName']
    
    return None

def get_logs_for_job(job_id):
    """Get the logs for a batch job"""
    logs_client = boto3.client('logs', region_name='us-west-2')
    
    log_stream = get_log_stream_for_job(job_id)
    if not log_stream:
        print(f"No log stream found for job {job_id}")
        return None
    
    try:
        # Get log events
        response = logs_client.get_log_events(
            logGroupName='/aws/batch/job',
            logStreamName=log_stream,
            limit=1000
        )
        
        return response['events']
            
    except Exception as e:
        print(f"Error getting logs: {e}")
        return None

def find_jobs_with_date(jobs, target_date):
    """Find jobs that processed a specific date"""
    matching_jobs = []
    
    for job in jobs:
        job_id = job['jobId']
        job_details = get_job_details(job_id)
        
        if not job_details:
            continue
        
        # Check environment variables for DATES
        for env in job_details.get('container', {}).get('environment', []):
            if env['name'] == 'DATES':
                try:
                    dates = json.loads(env['value'])
                    if target_date in dates:
                        matching_jobs.append({
                            'job_id': job_id,
                            'dates': dates,
                            'status': job_details['status'],
                            'created_at': job_details['createdAt'],
                            'started_at': job_details.get('startedAt'),
                            'stopped_at': job_details.get('stoppedAt')
                        })
                except:
                    # If not JSON, check if it's the single date
                    if env['value'] == target_date:
                        matching_jobs.append({
                            'job_id': job_id,
                            'dates': [target_date],
                            'status': job_details['status'],
                            'created_at': job_details['createdAt'],
                            'started_at': job_details.get('startedAt'),
                            'stopped_at': job_details.get('stoppedAt')
                        })
    
    return matching_jobs

def analyze_logs_for_date(job_id, target_date):
    """Analyze logs for a specific date in a batch job"""
    logs = get_logs_for_job(job_id)
    if not logs:
        return None
    
    # Process logs
    date_logs = []
    processing_target_date = False
    upload_attempted = False
    upload_succeeded = False
    error_messages = []
    
    for event in logs:
        message = event['message']
        
        # Check if we're processing the target date
        if f"Processing date: {target_date}" in message:
            processing_target_date = True
        
        # If we're processing the target date, collect logs
        if processing_target_date:
            date_logs.append(message)
            
            # Check for script success
            if f"Script succeeded for date {target_date}" in message:
                processing_target_date = False  # Reset for next occurrence
            
            # Check for upload attempt
            if f"Uploading output files for date {target_date}" in message:
                upload_attempted = True
            
            # Check for upload success
            if f"Upload completed for date {target_date}" in message:
                upload_succeeded = True
            
            # Check for errors
            if "ERROR:" in message or "Error:" in message or "error:" in message:
                error_messages.append(message)
            
            # Check for warnings
            if "WARNING:" in message and target_date in message:
                error_messages.append(message)
    
    return {
        'job_id': job_id,
        'target_date': target_date,
        'logs': date_logs,
        'upload_attempted': upload_attempted,
        'upload_succeeded': upload_succeeded,
        'error_messages': error_messages
    }

def main():
    parser = argparse.ArgumentParser(description='Find batch jobs for a specific date')
    parser.add_argument('--date', required=True, help='Date to find jobs for (YYYY-MM-DD)')
    parser.add_argument('--hours', type=int, default=48, help='Hours to look back for jobs')
    parser.add_argument('--verbose', action='store_true', help='Show all logs for the date')
    
    args = parser.parse_args()
    
    # List recent batch jobs
    print(f"Listing batch jobs from the last {args.hours} hours...")
    jobs = list_recent_batch_jobs(args.hours)
    
    if not jobs:
        print("No batch jobs found")
        sys.exit(1)
    
    print(f"Found {len(jobs)} batch jobs")
    
    # Find jobs that processed the target date
    print(f"Finding jobs that processed date: {args.date}")
    matching_jobs = find_jobs_with_date(jobs, args.date)
    
    if not matching_jobs:
        print(f"No jobs found that processed date: {args.date}")
        sys.exit(1)
    
    print(f"Found {len(matching_jobs)} jobs that processed date: {args.date}")
    
    # Analyze logs for each job
    for job in matching_jobs:
        print(f"\nAnalyzing logs for job {job['job_id']} (status: {job['status']})")
        result = analyze_logs_for_date(job['job_id'], args.date)
        
        if not result:
            print("No logs found for this job")
            continue
        
        print(f"Upload attempted: {result['upload_attempted']}")
        print(f"Upload succeeded: {result['upload_succeeded']}")
        
        if result['error_messages']:
            print("Error messages:")
            for msg in result['error_messages']:
                print(f"  - {msg}")
        
        if args.verbose and result['logs']:
            print("\nAll logs for this date:")
            for log in result['logs']:
                print(log)

if __name__ == "__main__":
    main()