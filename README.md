# Fan Controller

A smooth, hysteresis-based fan curve controller for Linux laptops with EC (Embedded Controller) access. Controls both CPU and GPU fans based on temperature readings with intelligent smoothing and anti-oscillation logic.

**Tested on:** Acer Nitro AN515-55

**Note:** This application uses EC register information that was reverse-engineered by the community. I created the fan control software based on publicly available EC register mappings for the Acer Nitro AN515-55.

## Features

- **Custom fan curves** with linear interpolation
- **EMA (Exponential Moving Average) smoothing** to prevent jittery fan behavior
- **Hysteresis** to avoid rapid speed oscillations
- **Independent CPU and GPU fan control**
- **Configurable update intervals and smoothing factors**

## How It Works

### Temperature to Speed Mapping

The script uses a configurable curve with linear interpolation:

```bash
CURVE_TEMPS=(20 25 35 40 50 60 70 80)
CURVE_SPEEDS=(0 10 15 25 35 45 60 80 100)
```

For temperatures between defined points, fan speed is linearly interpolated. For example:
- 20°C → 0% fan speed
- 30°C → ~12.5% (interpolated between 25°C=10% and 35°C=15%)
- 80°C+ → 100% fan speed

### Smoothing Algorithm

Uses EMA to smooth temperature readings:

```
smoothed_temp = α × raw_temp + (1 - α) × previous_temp
```

Where `α = 0.20` (configurable via `SMOOTHY_THING`). Lower values = smoother but slower response.

### Hysteresis

Prevents rapid fan speed changes by requiring a ±3 unit difference before changing speeds. This eliminates oscillation around temperature thresholds.

## Requirements

### System Requirements
- Linux operating system
- Acer Nitro AN515-55 (or compatible laptop with same EC registers)
- Root/sudo access

### Required Packages
- **ec-probe** - EC register access utility
- **nvidia-smi** - NVIDIA GPU management (part of nvidia-utils/nvidia-driver)
- **bc** - Basic calculator for floating-point math

Install on Arch-based systems:
```bash
sudo pacman -S ec-probe nvidia-utils bc
```

Install on Debian/Ubuntu-based systems:
```bash
# ec-probe may need to be built from source
sudo apt install nvidia-utils bc
```

## Installation

1. Clone this repository:
```bash
git clone https://github.com/yourusername/fan-controller.git
cd fan-controller
```

2. Make the script executable:
```bash
chmod +x fan-controller-1.0.0.sh
```

## Usage

### Start the fan controller:
```bash
sudo ./fan-controller-1.0.0.sh --run
```

This will:
- Initialize the EC registers for custom fan control
- Start the temperature monitoring loop
- Apply the custom fan curve
- Press `Ctrl+C` to stop and restore EC control

### Stop the fan controller:
```bash
sudo ./fan-controller-1.0.0.sh --stop
```

This will:
- Kill any running fan controller instances
- Restore default EC fan control
- Exit the program cleanly

### Check fan control status:
```bash
sudo ./fan-controller-1.0.0.sh --check
```

This will:
- Read EC registers 033 and 034
- Display whether custom curve or auto control is active
- Show current fan speeds (CPU and GPU in %)
- Show current temperatures

## Configuration

Edit the configuration section at the top of the script:

```bash
SMOOTHY_THING=0.20    # Smoothing factor (0.1 = very smooth, 0.7 = fast response)
SLEEP_TIME=0.5        # Seconds between temperature checks
HYST=3                # Hysteresis threshold (prevents oscillation)

# Temperature curve (°C)
CURVE_TEMPS=(20 25 35 40 50 60 70 80)
# Fan speed curve (%)
CURVE_SPEEDS=(0 10 15 25 35 45 60 80 100)
```

### Customizing Your Fan Curve

1. Add or modify temperature points in `CURVE_TEMPS`
2. Add corresponding fan speeds in `CURVE_SPEEDS`
3. Ensure both arrays have the same length
4. Keep temperatures in ascending order

## Running as a Service

To run the fan controller automatically on boot, create a systemd service:

1. Copy the script to a system location:
```bash
sudo cp fan-controller-1.0.0.sh /usr/local/bin/
sudo chmod +x /usr/local/bin/fan-controller-1.0.0.sh
```

2. Create `/etc/systemd/system/fan-controller.service`:
```ini
[Unit]
Description=Custom Fan Controller
After=multi-user.target

[Service]
Type=simple
ExecStart=/usr/local/bin/fan-controller-1.0.0.sh --run
ExecStop=/usr/local/bin/fan-controller-1.0.0.sh --stop
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

3. Enable and start the service:
```bash
sudo systemctl daemon-reload
sudo systemctl enable fan-controller.service
sudo systemctl start fan-controller.service
```

4. Check service status:
```bash
sudo systemctl status fan-controller.service
```

## EC Register Information

The script uses these EC registers for **Acer Nitro AN515-55**:

- **CPU Temperature**: Register 176 (0xB0)
- **GPU Temperature**: Via nvidia-smi
- **CPU Fan Speed**: Register 055 (0x37)
- **GPU Fan Speed**: Register 058 (0x3A)
- **EC Init (Custom Control)**: 
  - Register 033 (0x21) = 048 (0x30)
  - Register 034 (0x22) = 012 (0x0C)
- **EC Restore (Default Control)**:
  - Register 034 (0x22) = 004 (0x04)
  - Register 033 (0x21) = 016 (0x10)

**⚠️ Warning**: These register addresses are specific to the Acer Nitro AN515-55. Using this script on other laptop models may cause hardware issues or not work at all. The EC register information was reverse-engineered by the community and is available online.

## Troubleshooting

### Fans not responding
- Verify EC register addresses for your laptop model
- Check that `ec-probe` has proper permissions
- Ensure the script is running with sudo

### Temperature readings show 0
- Verify `ec-probe` and `nvidia-smi` are installed
- Check command outputs manually
- Adjust temperature read commands for your hardware

### Fans too aggressive/slow
- Adjust `SMOOTHY_THING` (lower = smoother, higher = faster response)
- Modify `CURVE_TEMPS` and `CURVE_SPEEDS` to match your preferences
- Increase `HYST` if fans oscillate too much

## License

MIT License - See LICENSE file for details

## Disclaimer

This script directly controls hardware via EC registers. Use at your own risk. Improper configuration may cause overheating or hardware damage. Always monitor temperatures when testing new configurations.

**Important Notes:**
- This script is specifically designed for the **Acer Nitro AN515-55**
- EC register mappings were reverse-engineered by the community (not by me)
- I created the fan control application based on publicly available EC information
- Using this on other laptop models without proper EC register information may damage your hardware
- Always test with `--run` first and monitor temperatures before setting up as a service

## Contributing

Contributions are welcome! Please open an issue or submit a pull request.
