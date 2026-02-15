# Steam-Ollama Process Manager

A simple Bash script to automatically manage the Ollama service based on whether Steam is running, system idle time, and GPU activity. The primary goal is to free up VRAM for gaming by stopping Ollama when Steam is active and restarting it when the system is idle or Steam is closed.

## Features

-   **Automatic Start/Stop:** Stops the `ollama.service` when Steam is launched and restarts it when Steam is closed.
-   **Idle Timeout:** If Steam is left running but the system has been idle for a configured amount of time (default: 5 minutes), the script will attempt to close Steam and restart Ollama.
-   **GPU-Aware:** It checks for GPU activity using `rocm-smi` to avoid closing Steam if a game is likely still running, even if the user is "idle" (e.g., using a controller).
-   **Logging:** Keeps a log of its activities in `~/steam-ollama-manager.log`.

## How It Works

The script runs in a continuous loop with the following logic:

1.  **Is Steam open?**
    -   **No:** The script ensures the `ollama.service` is running.
    -   **Yes:** The script proceeds to the next check.
2.  **If Steam is open, has the system been idle for the configured threshold?**
    -   **No:** The user is actively using the system. The script ensures `ollama.service` is stopped to reserve resources for gaming.
    -   **Yes:** The user is idle. The script proceeds to the next check to see if it's safe to close Steam.
3.  **If the system is idle, is the GPU busy?**
    -   **No:** The GPU is not under load. The script gracefully closes the Steam process, waits a few seconds, and then starts the `ollama.service`.
    -   **Yes:** The GPU is still active (e.g., a game is running). The script does nothing, assuming the user is still engaged, and keeps Ollama stopped.

This cycle repeats at a defined interval (default: 60 seconds).

## Dependencies

Before running the script, you need to install a few command-line utilities.

-   **`xprintidle`**: Used to determine how long the system has been idle.
    ```bash
    # For Debian/Ubuntu-based systems
    sudo apt-get install xprintidle
    ```
-   **`rocm-smi`**: Used to check GPU utilization for AMD GPUs. This script is tailored for AMD GPUs using the ROCm stack. If you have an NVIDIA card, you will need to modify the `is_gpu_busy` function to use `nvidia-smi`.
    *(Installation instructions for ROCm are specific to your distribution and hardware.)*

## Setup

### 1. Save the Script

Save the code into a file named `steam-ollama-manager.sh` in a directory of your choice (e.g., `~/scripts/`).

### 2. Make it Executable

Open a terminal and make the script executable:

```bash
chmod +x /path/to/your/steam-ollama-manager.sh
```

### 3. Sudoers Configuration

The script needs to start and stop a system service, which requires `sudo`. To allow it to run without asking for a password every time, you need to add a sudoers rule.

**Run `sudo visudo`** and add the following line at the end of the file, replacing `your_username` with your actual username:

```
your_username ALL=(ALL) NOPASSWD: /usr/bin/systemctl stop ollama.service, /usr/bin/systemctl start ollama.service
```

### 4. Running as a Background Service (Recommended)

To have the script run automatically in the background, you can create a systemd user service.

**a. Create the service file:**

Create a new file at `~/.config/systemd/user/steam-ollama-manager.service`:

```ini
[Unit]
Description=Steam-Ollama Process Manager
After=graphical-session.target

[Service]
ExecStart=/path/to/your/steam-ollama-manager.sh
Restart=always
RestartSec=10

[Install]
WantedBy=default.target
```

**b. Enable and Start the Service:**

Run the following commands in your terminal:

```bash
systemctl --user daemon-reload
systemctl --user enable --now steam-ollama-manager.service
```

This will start the script immediately and ensure it launches automatically every time you log in.

### 5. Check the Logs

You can monitor the script's activity by watching its log file:
```bash
tail -f ~/steam-ollama-manager.log
```

## Configuration

You can tweak the script's behavior by changing the variables at the top of the `steam-ollama-manager.sh` file:

-   `IDLE_TIME_THRESHOLD_SECONDS`: How many seconds of inactivity should pass before the script tries to close Steam. The default is `300` (5 minutes).
-   `SLEEP_INTERVAL_SECONDS`: How often the script should perform its checks. The default is `60` (1 minute).
-   `usage_threshold` (inside `is_gpu_busy` function): The GPU usage percentage above which the GPU is considered "busy". Default is `10`%.

## Disclaimer

This script is provided as-is. It directly interacts with system services and processes. Review the code carefully to ensure it meets your needs and environment. Always back up important data before use.
