#!/usr/bin/env bash

# -------------------------
#  CONFIG
# -------------------------

SMOOTHY_THING=0.20        # smoothing (0.1 = very smooth, 0.7 = fast response)
SLEEP_TIME=0.5    # seconds between checks
HYST=3            # diff to move from one statge to another 

# 20 25 35 40 50 60 70 80
CURVE_TEMPS=(20 25 35 40 50 60 70 80)
CURVE_SPEEDS=(0 10 15 25 35 45 60 80 100)

CPU_TEMP_CMD="sudo ec-probe read 176 | awk '{print \$1}'"
GPU_TEMP_CMD="nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits"

CPU_FAN_CMD="sudo ec-probe write 055"
GPU_FAN_CMD="sudo ec-probe write 058"

# -------------------------
#  INTERNAL STATE
# -------------------------

CPU_TF=0
GPU_TF=0

CPU_LAST=0
GPU_LAST=0


# -------------------------
#  FUNCTION: interpolate curve
# -------------------------
interpolate_speed() {
    local T="$1"

    # Below lowest: return first speed
    if (( T <= "${CURVE_TEMPS[0]}" )); then
        echo "${CURVE_SPEEDS[0]}"
        return
    fi

    # Above highest: return last speed
    local last_index=$(( ${#CURVE_TEMPS[@]} - 1 ))
    if (( T >= "${CURVE_TEMPS[$last_index]}" )); then
        echo "${CURVE_SPEEDS[$last_index]}"
        return
    fi

    # Linear interpolation
    for (( i=0; i<${#CURVE_TEMPS[@]}-1; i++ )); do
        local T1=${CURVE_TEMPS[i]}
        local T2=${CURVE_TEMPS[i+1]}

        if (( T >= T1 && T <= T2 )); then
            local S1=${CURVE_SPEEDS[i]}
            local S2=${CURVE_SPEEDS[i+1]}

            local num=$(( (T - T1) * (S2 - S1) ))
            local den=$(( T2 - T1 ))

            local result=$(( S1 + num / den ))
            echo "$result"
            return
        fi
    done
}

# -------------------------
#  FUNCTION: EMA smoothing
# -------------------------
ema() {
    local raw="$1"
    local prev="$2"

    # EMA: new = α*raw + (1-α)*prev
    local new=$(echo "$SMOOTHY_THING*$raw + (1-$SMOOTHY_THING)*$prev" | bc -l)
    printf "%.0f\n" "$new"
}

# -------------------------
#  FUNCTION: apply hysteresis
# -------------------------
apply_hysteresis() {
    local current="$1"
    local last="$2"

    if (( current > last + HYST )); then
        echo "$current"
    elif (( current < last - HYST )); then
        echo "$current"
    else
        echo "$last"
    fi
}

# -------------------------
#  FUNCTION: check EC control status
# -------------------------
check_fan_control() {
    echo "Checking EC fan control status..."
    echo ""
    
    REG_033=$(sudo ec-probe read 033 2>/dev/null | awk '{print $1}')
    REG_034=$(sudo ec-probe read 034 2>/dev/null | awk '{print $1}')
    
    echo "EC Register 033: $REG_033"
    echo "EC Register 034: $REG_034"
    echo ""
    
    # Check if custom control is active
    if [[ "$REG_033" == "48" && "$REG_034" == "12" ]]; then
        echo "Status: ✓ CUSTOM FAN CURVE ACTIVE"
        echo "Fan control is under your custom curve."
    elif [[ "$REG_033" == "16" && "$REG_034" == "4" ]]; then
        echo "Status: ✓ AUTO (EC DEFAULT) ACTIVE"
        echo "Fan control is managed by the EC (automatic)."
    else
        echo "Status: ⚠ UNKNOWN CONFIGURATION"
        echo "EC registers don't match expected values."
        echo "Expected: 033=48 & 034=12 (custom) OR 033=16 & 034=4 (auto)"
    fi
    
    echo ""
    echo "--- Current Fan Speeds ---"
    
    # Read current fan speeds from EC
    CPU_FAN_SPEED=$(sudo ec-probe read 055 2>/dev/null | awk '{print $1}')
    GPU_FAN_SPEED=$(sudo ec-probe read 058 2>/dev/null | awk '{print $1}')
    
    # Read temperatures
    CPU_TEMP=$(eval $CPU_TEMP_CMD 2>/dev/null)
    GPU_TEMP=$(eval $GPU_TEMP_CMD 2>/dev/null)
    
    [[ -z "$CPU_FAN_SPEED" ]] && CPU_FAN_SPEED="N/A"
    [[ -z "$GPU_FAN_SPEED" ]] && GPU_FAN_SPEED="N/A"
    [[ -z "$CPU_TEMP" ]] && CPU_TEMP="N/A"
    [[ -z "$GPU_TEMP" ]] && GPU_TEMP="N/A"
    
    echo "CPU Fan: ${CPU_FAN_SPEED}% (Temp: ${CPU_TEMP}°C)"
    echo "GPU Fan: ${GPU_FAN_SPEED}% (Temp: ${GPU_TEMP}°C)"
    
    exit 0
}

# -------------------------
#  FUNCTION: stop and restore EC
# -------------------------
stop_fan_control() {
    echo "Stopping fan controller and restoring EC control..."
    
    # Kill any running instances of this script (except current process)
    SCRIPT_NAME=$(basename "$0")
    CURRENT_PID=$$
    
    # Find and kill other instances
    PIDS=$(pgrep -f "$SCRIPT_NAME --run" | grep -v "^${CURRENT_PID}$")
    
    if [[ -n "$PIDS" ]]; then
        echo "Found running fan controller instances. Stopping them..."
        echo "$PIDS" | xargs -r kill -TERM 2>/dev/null
        sleep 1
        
        # Force kill if still running
        REMAINING=$(pgrep -f "$SCRIPT_NAME --run" | grep -v "^${CURRENT_PID}$")
        if [[ -n "$REMAINING" ]]; then
            echo "Force stopping remaining processes..."
            echo "$REMAINING" | xargs -r kill -KILL 2>/dev/null
        fi
        
        echo "All fan controller instances stopped."
    else
        echo "No running fan controller instances found."
    fi
    
    # Restore EC control
    sudo ec-probe write 034 004
    sudo ec-probe write 033 016
    echo "EC control restored. Exiting."
    exit 0
}

# -------------------------
#  FUNCTION: start fan control
# -------------------------
start_fan_control() {
    echo "Starting custom fan controller..."
    
    # Initial EC setup
    sudo ec-probe write 033 048
    sudo ec-probe write 034 012
    
    echo "Fan controller running. Press Ctrl+C to stop."
    
    # Trap SIGINT and SIGTERM to cleanup
    trap stop_fan_control SIGINT SIGTERM
    
    # Main loop
    while true; do
        # Read temps
        CPU_TR=$(eval $CPU_TEMP_CMD 2>/dev/null)
        GPU_TR=$(eval $GPU_TEMP_CMD 2>/dev/null)

        # Fallback zero protection
        [[ -z "$CPU_TR" ]] && CPU_TR=0
        [[ -z "$GPU_TR" ]] && GPU_TR=0

        # Smooth
        CPU_TF=$(ema "$CPU_TR" "$CPU_TF")
        GPU_TF=$(ema "$GPU_TR" "$GPU_TF")

        # Curve evaluation
        CPU_TARGET=$(interpolate_speed "$CPU_TF")
        GPU_TARGET=$(interpolate_speed "$GPU_TF")

        # Hysteresis
        CPU_OUT=$(apply_hysteresis "$CPU_TARGET" "$CPU_LAST")
        GPU_OUT=$(apply_hysteresis "$GPU_TARGET" "$GPU_LAST")

        CPU_LAST="$CPU_OUT"
        GPU_LAST="$GPU_OUT"

        # Limit to 0–100
        (( CPU_OUT < 0 )) && CPU_OUT=0
        (( CPU_OUT > 100 )) && CPU_OUT=100

        (( GPU_OUT < 0 )) && GPU_OUT=0
        (( GPU_OUT > 100 )) && GPU_OUT=100

        # Apply to EC
        $CPU_FAN_CMD "$CPU_OUT"
        $GPU_FAN_CMD "$GPU_OUT"

        sleep "$SLEEP_TIME"
    done
}

# -------------------------
#  PARAMETER HANDLING
# -------------------------

if [[ $# -eq 0 ]]; then
    echo "Usage: $0 [--run|--stop|--check]"
    echo "  --run    Start the fan controller"
    echo "  --stop   Stop the fan controller and restore EC control"
    echo "  --check  Check current fan control status"
    exit 1
fi

case "$1" in
    --run)
        start_fan_control
        ;;
    --stop)
        stop_fan_control
        ;;
    --check)
        check_fan_control
        ;;
    *)
        echo "Error: Unknown parameter '$1'"
        echo "Usage: $0 [--run|--stop|--check]"
        exit 1
        ;;
esac
