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

CPU_TEMP_CMD="sudo ec-probe read 176"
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
#  FUNCTION: stop and restore EC
# -------------------------
stop_fan_control() {
    echo "Stopping fan controller and restoring EC control..."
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
        CPU_TR=$($CPU_TEMP_CMD 2>/dev/null | tr -dc '0-9')
        GPU_TR=$($GPU_TEMP_CMD 2>/dev/null | tr -dc '0-9')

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
    echo "Usage: $0 [--run|--stop]"
    echo "  --run   Start the fan controller"
    echo "  --stop  Stop the fan controller and restore EC control"
    exit 1
fi

case "$1" in
    --run)
        start_fan_control
        ;;
    --stop)
        stop_fan_control
        ;;
    *)
        echo "Error: Unknown parameter '$1'"
        echo "Usage: $0 [--run|--stop]"
        exit 1
        ;;
esac
