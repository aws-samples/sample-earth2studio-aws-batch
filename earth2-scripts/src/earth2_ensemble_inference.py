#!/usr/bin/env python
# Earth2Studio Ensemble Inference Script
# Adapted from https://github.com/NVIDIA/earth2studio/blob/main/examples/03_ensemble_workflow.py

import os
import sys
import argparse
import logging
import numpy as np
import matplotlib.pyplot as plt
import cartopy.crs as ccrs
from pathlib import Path
import boto3
import json

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

def parse_arguments():
    parser = argparse.ArgumentParser(description='Run Earth2Studio ensemble inference')
    parser.add_argument('--date', type=str, default=None, 
                        help='Date in YYYY-MM-DD format for inference')
    parser.add_argument('--output-dir', type=str, 
                        default='/workspace/earth2studio-project/outputs',
                        help='Directory to save outputs')
    parser.add_argument('--output-bucket', type=str, default=None,
                        help='S3 bucket to upload results')
    parser.add_argument('--output-prefix', type=str, default=None,
                        help='S3 prefix for uploaded results')
    return parser.parse_args()

def main():
    args = parse_arguments()
    
    # Get date from arguments or environment variable
    if args.date:
        date_str = args.date
    else:
        date_str = os.environ.get('DATE', '2023-01-01')
    
    logger.info(f"Running Earth2Studio ensemble inference for date: {date_str}")
    
    # Create output directory
    output_dir = Path(args.output_dir)
    output_dir.mkdir(exist_ok=True, parents=True)
    
    # Import Earth2Studio components
    try:
        from earth2studio.data import GFS
        from earth2studio.io import ZarrBackend
        from earth2studio.models.px import FCN
        from earth2studio.perturbation import SphericalGaussian
        from earth2studio.run import ensemble
    except ImportError as e:
        logger.error(f"Failed to import Earth2Studio: {e}")
        sys.exit(1)
    
    # Load the default model package which downloads the check point from NGC
    logger.info("Loading FCN model...")
    package = FCN.load_default_package()
    model = FCN.load_model(package)
    
    # Instantiate the perturbation method
    sg = SphericalGaussian(noise_amplitude=0.15)
    
    # Create the data source
    data = GFS()
    
    # Create the IO handler
    chunks = {"ensemble": 1, "time": 1, "lead_time": 1}
    zarr_path = output_dir / f"ensemble_{date_str.replace('-', '')}.zarr"
    io = ZarrBackend(
        file_name=str(zarr_path),
        chunks=chunks,
        backend_kwargs={"overwrite": True},
    )
    
    # Execute the Workflow
    nsteps = 10  # For FCN, this is 60 hours
    nensemble = 8
    batch_size = 2
    
    logger.info(f"Running ensemble with {nensemble} members for {nsteps} steps...")
    
    try:
        io = ensemble(
            [date_str],
            nsteps,
            nensemble,
            model,
            data,
            io,
            sg,
            batch_size=batch_size,
            output_coords={"variable": np.array(["t2m", "tcwv"])},
        )
        
        # Post Processing - Create visualizations
        logger.info("Creating visualizations...")
        
        for variable, cmap in zip(["tcwv"], ["Blues"]):
            step = 4  # lead time = 24 hrs
            
            # Create a Robinson projection
            projection = ccrs.Robinson()
            
            # Create a figure and axes with the specified projection
            fig, (ax1, ax2, ax3) = plt.subplots(
                nrows=1, ncols=3, subplot_kw={"projection": projection}, figsize=(16, 3)
            )
            
            def plot_(axi, data, title, cmap):
                """Convenience function for plotting pcolormesh."""
                # Plot the field using pcolormesh
                im = axi.pcolormesh(
                    io["lon"][:],
                    io["lat"][:],
                    data,
                    transform=ccrs.PlateCarree(),
                    cmap=cmap,
                )
                plt.colorbar(im, ax=axi, shrink=0.6, pad=0.04)
                # Set title
                axi.set_title(title)
                # Add coastlines and gridlines
                axi.coastlines()
                axi.gridlines()
            
            plot_(
                ax1,
                io[variable][0, 0, step],
                f"{date_str} - Lead time: {6*step}hrs - Member: {0}",
                cmap,
            )
            plot_(
                ax2,
                io[variable][1, 0, step],
                f"{date_str} - Lead time: {6*step}hrs - Member: {1}",
                cmap,
            )
            plot_(
                ax3,
                np.std(io[variable][:, 0, step], axis=0),
                f"{date_str} - Lead time: {6*step}hrs - Std",
                cmap,
            )
            
            output_file = output_dir / f"ensemble_{date_str.replace('-', '')}_{variable}_{step}.png"
            fig.savefig(output_file, dpi=300, bbox_inches="tight")
            logger.info(f"Saved visualization to {output_file}")
        
        logger.info("Ensemble inference completed successfully")
        
    except Exception as e:
        logger.error(f"Error during ensemble generation: {e}")
        sys.exit(1)

if __name__ == "__main__":
    main()