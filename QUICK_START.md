# Quick Start Guide

## Installation

1. **Install required packages:**

   **Arch Linux:**
   ```bash
   sudo pacman -S ec-probe nvidia-utils bc
   ```

   **Debian/Ubuntu:**
   ```bash
   sudo apt install nvidia-utils bc
   # ec-probe may need to be built from source
   ```

2. **Make script executable:**
   ```bash
   chmod +x fan-controller-1.0.0.sh
   ```

## Usage

### Start fan controller:
```bash
sudo ./fan-controller-1.0.0.sh --run
```
Press `Ctrl+C` to stop (will automatically restore EC control)

### Stop fan controller:
```bash
sudo ./fan-controller-1.0.0.sh --stop
```

### Check status:
```bash
sudo ./fan-controller-1.0.0.sh --check
```
Shows if custom curve or auto control is active

## Tested Hardware

✅ **Acer Nitro AN515-55**

⚠️ **Do not use on other laptop models** without verifying EC register compatibility!

## Push to GitHub

1. Create a new repository on GitHub
2. Run these commands:
   ```bash
   git remote add origin https://github.com/YOUR_USERNAME/fan-controller.git
   git branch -M main
   git push -u origin main
   ```

For more details, see [README.md](README.md)
