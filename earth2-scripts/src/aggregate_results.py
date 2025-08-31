#!/usr/bin/env python3
"""
Earth2Studio Results Aggregation Script

This script aggregates results from multiple Earth2Studio inference runs.
It can be run with command-line arguments or environment variables.
"""

import os
import sys
import json
import boto3
import logging
from pathlib import Path
import shutil
import argparse
from datetime import datetime

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger('earth2studio-aggregate')

def parse_args():
    """Parse command line arguments or environment variables."""
    parser = argparse.ArgumentParser(description='Aggregate Earth2Studio inference results')
    
    # Define arguments
    parser.add_argument('--input-bucket', help='S3 bucket containing inference results')
    parser.add_argument('--input-prefix', help='S3 prefix for inference results')
    parser.add_argument('--date-list', help='S3 path to date list JSON file')
    parser.add_argument('--output-bucket', help='S3 bucket for aggregated output')
    parser.add_argument('--output-prefix', help='S3 prefix for aggregated output')
    
    # Parse arguments
    args = parser.parse_args()
    
    # If any argument is missing, try to get it from environment variables
    if not args.input_bucket:
        args.input_bucket = os.environ.get('INPUT_BUCKET')
    if not args.input_prefix:
        args.input_prefix = os.environ.get('INPUT_PREFIX')
    if not args.date_list:
        args.date_list = os.environ.get('DATE_LIST')
    if not args.output_bucket:
        args.output_bucket = os.environ.get('OUTPUT_BUCKET')
    if not args.output_prefix:
        args.output_prefix = os.environ.get('OUTPUT_PREFIX')
    
    # Validate required arguments
    missing_args = []
    if not args.input_bucket:
        missing_args.append('--input-bucket or INPUT_BUCKET')
    if not args.input_prefix:
        missing_args.append('--input-prefix or INPUT_PREFIX')
    if not args.date_list:
        missing_args.append('--date-list or DATE_LIST')
    if not args.output_bucket:
        missing_args.append('--output-bucket or OUTPUT_BUCKET')
    if not args.output_prefix:
        missing_args.append('--output-prefix or OUTPUT_PREFIX')
    
    if missing_args:
        logger.error(f"Missing required arguments: {', '.join(missing_args)}")
        parser.print_help()
        sys.exit(1)
    
    return args

def download_from_s3(s3_path, local_path):
    """Download a file or directory from S3 to a local path."""
    logger.info(f"Downloading from {s3_path} to {local_path}")
    
    # Parse S3 path
    if s3_path.startswith('s3://'):
        s3_path = s3_path[5:]
    
    bucket_name, key = s3_path.split('/', 1)
    
    s3 = boto3.resource('s3')
    bucket = s3.Bucket(bucket_name)
    
    # Check if it's a directory (prefix) or a file
    objects = list(bucket.objects.filter(Prefix=key))
    
    if not objects:
        raise FileNotFoundError(f"No objects found at {s3_path}")
    
    # Create local directory if it doesn't exist
    os.makedirs(os.path.dirname(local_path), exist_ok=True)
    
    if len(objects) == 1 and objects[0].key == key:
        # It's a single file
        bucket.download_file(key, local_path)
    else:
        # It's a directory
        os.makedirs(local_path, exist_ok=True)
        for obj in objects:
            # Get the relative path
            rel_path = obj.key[len(key):].lstrip('/')
            if not rel_path:  # Skip the directory itself
                continue
            
            # Create local directory structure
            local_file_path = os.path.join(local_path, rel_path)
            os.makedirs(os.path.dirname(local_file_path), exist_ok=True)
            
            # Download the file
            bucket.download_file(obj.key, local_file_path)
    
    logger.info(f"Download completed to {local_path}")

def upload_to_s3(local_path, s3_path):
    """Upload a file or directory to S3."""
    logger.info(f"Uploading from {local_path} to {s3_path}")
    
    # Parse S3 path
    if s3_path.startswith('s3://'):
        s3_path = s3_path[5:]
    
    bucket_name, key = s3_path.split('/', 1)
    
    s3 = boto3.resource('s3')
    bucket = s3.Bucket(bucket_name)
    
    if os.path.isfile(local_path):
        # Upload a single file
        bucket.upload_file(local_path, key)
    else:
        # Upload a directory
        for root, _, files in os.walk(local_path):
            for file in files:
                local_file_path = os.path.join(root, file)
                # Get the relative path
                rel_path = os.path.relpath(local_file_path, local_path)
                s3_file_path = f"{key}/{rel_path}"
                
                bucket.upload_file(local_file_path, s3_file_path)
    
    logger.info(f"Upload completed to {s3_path}")

def download_date_list(date_list_path, local_path):
    """Download and parse the date list file from S3."""
    logger.info(f"Downloading date list from {date_list_path}")
    download_from_s3(date_list_path, local_path)
    
    with open(local_path, 'r', encoding='utf-8') as f:
        date_list = json.load(f)
    
    return date_list

def collect_inference_results(bucket, prefix, dates, local_dir):
    """Collect inference results for all dates from Earth2Studio zarr/PNG outputs."""
    s3 = boto3.client('s3')
    results = []
    missing_dates = []
    
    # Check for date range folder structure first
    date_range_prefix = f"{min(dates)}_to_{max(dates)}"
    range_prefix = f"{prefix}/{date_range_prefix}/"
    
    logger.info(f"Checking for date range structure: {range_prefix}")
    
    try:
        response = s3.list_objects_v2(Bucket=bucket, Prefix=range_prefix, MaxKeys=1)
        if 'Contents' in response:
            logger.info("Found date range structure, scanning for zarr datasets")
            
            for date in dates:
                date_prefix = f"{range_prefix}{date}/"
                try:
                    # List all objects for this date
                    paginator = s3.get_paginator('list_objects_v2')
                    page_iterator = paginator.paginate(Bucket=bucket, Prefix=date_prefix)
                    
                    zarr_files = []
                    png_files = []
                    total_size = 0
                    variables = set()
                    
                    for page in page_iterator:
                        if 'Contents' in page:
                            for obj in page['Contents']:
                                key = obj['Key']
                                size = obj['Size']
                                total_size += size
                                
                                if '.zarr/' in key:
                                    zarr_files.append(key)
                                    # Extract variable name from zarr path
                                    parts = key.split('.zarr/')
                                    if len(parts) > 1 and '/' in parts[1]:
                                        var_name = parts[1].split('/')[0]
                                        if var_name not in ['lat', 'lon', 'time', 'lead_time', 'ensemble']:
                                            variables.add(var_name)
                                elif key.endswith('.png'):
                                    png_files.append(key)
                    
                    if zarr_files or png_files:
                        result = {
                            'date': date,
                            'zarr_files': len(zarr_files),
                            'png_files': len(png_files),
                            'total_files': len(zarr_files) + len(png_files),
                            'total_size_mb': round(total_size / (1024 * 1024), 2),
                            'variables': list(variables)
                        }
                        results.append(result)
                        logger.info(f"Found {len(zarr_files)} zarr files and {len(png_files)} PNG files for {date}")
                    else:
                        missing_dates.append(date)
                        logger.warning(f"No zarr or PNG files found for {date}")
                        
                except Exception as e:
                    logger.warning(f"Error processing date {date}: {str(e)}")
                    missing_dates.append(date)
        else:
            # Fallback to individual date folders
            logger.info("No date range structure found, checking individual date folders")
            for date in dates:
                missing_dates.append(date)
                logger.warning(f"No results found for {date} in individual folder structure")
                
    except Exception as e:
        logger.error(f"Error scanning S3 bucket: {str(e)}")
        missing_dates = dates.copy()
    
    if missing_dates:
        logger.warning(f"Missing results for dates: {missing_dates}")
    
    return results, missing_dates

def aggregate_results(results, missing_dates):
    """Aggregate the Earth2Studio inference results."""
    if not results:
        return {
            "status": "error",
            "message": "No results found to aggregate",
            "timestamp": datetime.now().isoformat()
        }
    
    # Aggregate Earth2Studio zarr/PNG results
    all_variables = set()
    total_zarr_files = 0
    total_png_files = 0
    total_files = 0
    total_size_mb = 0
    
    for result in results:
        all_variables.update(result.get('variables', []))
        total_zarr_files += result.get('zarr_files', 0)
        total_png_files += result.get('png_files', 0)
        total_files += result.get('total_files', 0)
        total_size_mb += result.get('total_size_mb', 0)
    
    aggregated = {
        "status": "success",
        "timestamp": datetime.now().isoformat(),
        "total_dates_processed": len(results),
        "dates_processed": [r.get("date") for r in results if "date" in r],
        "missing_dates": missing_dates,
        "datasets": {
            "variables": sorted(list(all_variables)),
            "total_zarr_files": total_zarr_files,
            "total_visualizations": total_png_files
        },
        "file_summary": {
            "total_files": total_files,
            "total_size_mb": round(total_size_mb, 2),
            "zarr_files": total_zarr_files,
            "png_files": total_png_files
        },
        "summary": "Earth2Studio ensemble forecasts aggregated successfully"
    }
    
    return aggregated

def main():
    """Main function to orchestrate the workflow."""
    args = parse_args()
    
    # Print the arguments for debugging
    logger.info(f"Input Bucket: {args.input_bucket}")
    logger.info(f"Input Prefix: {args.input_prefix}")
    logger.info(f"Date List: {args.date_list}")
    logger.info(f"Output Bucket: {args.output_bucket}")
    logger.info(f"Output Prefix: {args.output_prefix}")
    
    # Local paths for processing
    local_work_dir = "/workspace/earth2studio-aggregate"
    local_date_list = f"{local_work_dir}/date_list.json"
    local_results_dir = f"{local_work_dir}/results"
    local_output_dir = f"{local_work_dir}/output"
    
    try:
        # Clean up any existing data
        if os.path.exists(local_work_dir):
            shutil.rmtree(local_work_dir)
        
        # Create directories
        os.makedirs(local_work_dir, exist_ok=True)
        os.makedirs(local_results_dir, exist_ok=True)
        os.makedirs(local_output_dir, exist_ok=True)
        
        # Download date list
        date_list = download_date_list(args.date_list, local_date_list)
        dates = date_list.get("dates", [])
        
        logger.info(f"Processing results for {len(dates)} dates: {dates}")
        
        # Collect results
        results, missing_dates = collect_inference_results(
            args.input_bucket, 
            args.input_prefix, 
            dates, 
            local_results_dir
        )
        
        logger.info(f"Found {len(results)} results out of {len(dates)} dates")
        
        # Aggregate results
        aggregated = aggregate_results(results, missing_dates)
        
        # Save aggregated results
        output_file = f"{local_output_dir}/aggregated_results.json"
        with open(output_file, 'w', encoding='utf-8') as f:
            json.dump(aggregated, f, indent=2)
        
        # Upload to S3
        output_s3_path = f"s3://{args.output_bucket}/{args.output_prefix}/aggregated_results.json"
        upload_to_s3(output_file, output_s3_path)
        
        # Output for Step Functions
        output = {
            "status": "completed",
            "aggregated_file": output_s3_path,
            "dates_processed": len(results),
            "total_dates": len(dates),
            "missing_dates": len(missing_dates)
        }
        print(json.dumps(output))
        
        logger.info("Aggregation completed successfully")
    
    except Exception as e:
        logger.error(f"Error in aggregation workflow: {str(e)}")
        sys.exit(1)

if __name__ == "__main__":
    main()