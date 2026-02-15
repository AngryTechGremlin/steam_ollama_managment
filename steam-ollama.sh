#!/bin/bash

# A script to manage the Ollama service based on Steam's activity and system idle time.

LOG_FILE="$HOME/steam-ollama-manager.log"
IDLE_TIME_THRESHOLD_SECONDS=$((5 * 60)) # 5 minutes
SLEEP_INTERVAL_SECONDS=60 # Check every 60 seconds

# --- Functions ---

# Function to log messages
log_message() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

# Function to check if a process is running by name
is_process_running() {
    # Use -x for an exact match on the process name.
    # This prevents `pgrep -f "steam"` from matching this script's own filename.
    if pgrep -x "$1" > /dev/null; then
        return 0 # Process is running
    else
        return 1 # Process is not running
    fi
}

# Function to check Ollama user service status
is_ollama_running() {
    if systemctl is-active --quiet ollama.service; then
        return 0 # Ollama is running
    else
        return 1 # Ollama is not running
    fi
}

# Function to get system idle time in seconds from the X server
get_idle_time_seconds() {
    # This requires `xprintidle` and an active X session (DISPLAY variable).
    # It's why this script must run as a user service, not a system one.
    if command -v xprintidle >/dev/null 2>&1 && [[ -n "$DISPLAY" ]]; then
        echo $(( $(xprintidle) / 1000 ))
    else
        # If we can't check idle time, assume 0 (active) to be safe.
        # This prevents Ollama from starting if the environment is not set up correctly.
        if [[ -z "$DISPLAY" ]]; then
            log_message "Warning: \$DISPLAY environment variable not set. Cannot get idle time."
        else
            log_message "Warning: 'xprintidle' command not found. Please install it."
        fi
        echo 0
    fi
}

# Function to check if the GPU is actively in use via rocm-smi

# Returns 0 (true) if busy, 1 (false) if not busy.

is_gpu_busy() {

    local usage_threshold=10 # Consider GPU busy if usage is over 10%



    if ! command -v rocm-smi >/dev/null 2>&1; then

        log_message "Warning: 'rocm-smi' command not found. Assuming GPU is busy to be safe."

        return 0 # Assume busy (true)

    fi



    # Get usage for the first GPU from output like: "GPU[0] : GPU use (%): 2"

    # Use grep -F for a fixed string search, which is safer.

    local gpu_usage_raw=$(rocm-smi --showuse | grep -F 'GPU[0]' | awk '{print $NF}')

    log_message "Debug: Raw GPU usage value is: '$gpu_usage_raw'"



    if [[ ! "$gpu_usage_raw" =~ ^[0-9]+$ ]]; then

        log_message "Warning: Could not parse GPU usage from rocm-smi. Assuming GPU is busy."

        return 0 # Assume busy (true)

    fi



    if [ "$gpu_usage_raw" -gt "$usage_threshold" ]; then

        log_message "GPU is busy at ${gpu_usage_raw}%."

        return 0 # Is busy

    else

        log_message "GPU is not busy (usage: ${gpu_usage_raw}%)."

        return 1 # Is not busy

    fi

}



# Function to close Steam

close_steam() {

    log_message "Attempting to close Steam..."

    # pkill will send SIGTERM by default, which is a graceful shutdown signal

    pkill -f "steam"

}



# Function to stop the Ollama system service

stop_ollama() {

    if is_ollama_running; then

        log_message "Stopping Ollama system service."

        sudo systemctl stop ollama.service

    fi

}



# Function to start the Ollama system service

start_ollama() {

    if ! is_ollama_running; then

        log_message "Starting Ollama system service."

        sudo systemctl start ollama.service

    fi

}



# --- Main Loop ---



# Ensure log file exists and set correct permissions

touch "$LOG_FILE"

chmod 600 "$LOG_FILE"

log_message "=== Steam-Ollama Manager Started ==="



while true; do

    steam_is_running=$(is_process_running "steam" && echo "true" || echo "false")

    ollama_is_running=$(is_ollama_running && echo "true" || echo "false")

    idle_seconds=$(get_idle_time_seconds)

    is_idle_for_30_mins=$([ "$idle_seconds" -ge "$IDLE_TIME_THRESHOLD_SECONDS" ] && echo "true" || echo "false")



    log_message "Status check: Steam: $steam_is_running, Ollama: $ollama_is_running, Idle: $idle_seconds s"



    if [[ "$steam_is_running" == "false" ]]; then

        # --- Branch A: Steam is Closed ---

        # Start Ollama immediately.

        start_ollama

    else

        # --- Branch B: Steam is Open ---

        if [[ "$is_idle_for_30_mins" == "true" ]]; then

            # User is idle. Check if it's safe to close Steam.

            if ! is_gpu_busy; then

                # GPU is not busy, it's safe to close Steam.

                close_steam

                # Give Steam a moment to shut down before starting Ollama

                sleep 10

                start_ollama

            else

                # GPU is busy, so a game is likely running. Do nothing.

                # Just ensure Ollama is stopped.

                stop_ollama

            fi

        else

            # User is active and Steam is running. This is the "gaming" state.

            # Keep Ollama turned off.

            stop_ollama

        fi

    fi



    sleep "$SLEEP_INTERVAL_SECONDS"

done



# This part is never reached in the loop, but good practice for script termination

log_message "=== Steam-Ollama Manager Stopped ==="
