import json
import boto3
import datetime
import math
from dateutil.relativedelta import relativedelta

def lambda_handler(event, context):
    """
    Lambda function to generate a list of dates for Earth2Studio processing
    
    Parameters:
    - event: Contains the following fields:
        - startDate: Start date in YYYY-MM-DD format
        - endDate: End date in YYYY-MM-DD format
        - interval: Interval between dates (default: 1)
        - intervalUnit: Unit for interval (days, months, years) (default: days)
        - outputBucket: S3 bucket for output
        - outputPrefix: S3 prefix for output
        - maxGPUs: Maximum number of GPUs to use (default: None, which means one GPU per date)
    
    Returns:
    - Dictionary with dates array, date batches array, and dateListFile path
    """
    # Extract parameters
    start_date_str = event.get('startDate')
    end_date_str = event.get('endDate')
    interval = int(event.get('interval', 1))
    interval_unit = event.get('intervalUnit', 'days')
    output_bucket = event.get('outputBucket')
    output_prefix = event.get('outputPrefix')
    max_gpus = event.get('maxGPUs')  # Parameter for GPU optimization
    
    # Generate dates
    dates = generate_dates(start_date_str, end_date_str, interval, interval_unit)
    
    # Create date batches if maxGPUs is specified
    date_batches = []
    use_gpu_batching = False
    
    if max_gpus and max_gpus > 0 and len(dates) > max_gpus:
        # If maxGPUs is specified and there are more dates than GPUs,
        # batch the dates to run multiple dates per GPU
        date_batches = create_date_batches(dates, max_gpus)
        use_gpu_batching = True
    else:
        # If maxGPUs is not specified or there are fewer dates than GPUs,
        # create one batch per date (original behavior)
        date_batches = [[date] for date in dates]
    
    # Create date list object
    date_list = {
        "dates": dates,
        "dateBatches": date_batches,
        "count": len(dates),
        "batchCount": len(date_batches)
    }
    
    # Upload to S3
    s3_client = boto3.client('s3')
    s3_path = f"{output_prefix}/date_list.json"
    
    s3_client.put_object(
        Bucket=output_bucket,
        Key=s3_path,
        Body=json.dumps(date_list),
        ContentType='application/json'
    )
    
    # Get script name if provided, otherwise use default
    script_name = event.get('scriptName', 'earth2_inference.py')
    
    # Return output for Step Functions
    return {
        "dates": dates,
        "dateBatches": date_batches,
        "dateListFile": f"s3://{output_bucket}/{s3_path}",
        "scriptName": script_name,
        "useGPUBatching": use_gpu_batching
    }

def generate_dates(start_date_str, end_date_str, interval, interval_unit):
    """Generate a list of dates between start_date and end_date with the given interval"""
    start_date = datetime.datetime.strptime(start_date_str, '%Y-%m-%d').date()
    end_date = datetime.datetime.strptime(end_date_str, '%Y-%m-%d').date()
    
    dates = []
    current_date = start_date
    
    while current_date <= end_date:
        dates.append(current_date.strftime('%Y-%m-%d'))
        
        if interval_unit == 'days':
            current_date += datetime.timedelta(days=interval)
        elif interval_unit == 'months':
            current_date += relativedelta(months=interval)
        elif interval_unit == 'years':
            current_date += relativedelta(years=interval)
    
    return dates

def create_date_batches(dates, max_gpus):
    """
    Group dates into batches to optimize GPU usage
    
    Parameters:
    - dates: List of date strings
    - max_gpus: Maximum number of GPUs to use
    
    Returns:
    - List of date batches, where each batch is a list of date strings
    """
    # Calculate how many dates per GPU (batch size)
    dates_per_gpu = math.ceil(len(dates) / max_gpus)
    
    # Create batches with dates_per_gpu dates in each batch
    batches = []
    for i in range(0, len(dates), dates_per_gpu):
        batch = dates[i:i + dates_per_gpu]
        batches.append(batch)
    
    return batches